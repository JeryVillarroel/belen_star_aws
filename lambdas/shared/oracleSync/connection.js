'use strict';
// Conexión a Oracle ADB: node-oracledb thin, solo mTLS (alias tcps del Wallet), pool de 1 conexión.
// Secretos en Secrets Manager (cacheados en memoria). Reintentos según errors.classify.

const { classify, TRANSIENT, AUTH } = require('./errors');
const walletMod = require('./wallet');

const TRANSIENT_RETRIES = 3;
const BACKOFF_BASE_MS = 200;
const BACKOFF_CAP_MS = 2000;

class ConnectionConfigError extends Error {
  constructor(message, cause) {
    super(message);
    this.name = 'ConnectionConfigError';
    if (cause) this.cause = cause;
  }
}

/** Espera con jitter completo: aleatorio en [0, min(cap, base * 2^n)). */
function backoffDelay(attempt, random = Math.random) {
  const ceiling = Math.min(BACKOFF_CAP_MS, BACKOFF_BASE_MS * Math.pow(2, attempt));
  return Math.floor(random() * ceiling);
}

const defaultSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * @param {object} [deps]
 * @param {object} [deps.oracledb] módulo node-oracledb (por defecto require('oracledb'))
 * @param {object} [deps.secrets] cliente con send(command) de Secrets Manager
 * @param {object} [deps.s3] cliente S3 para el Wallet
 * @param {Function} [deps.sleep] (ms) => Promise
 * @param {Function} [deps.random] () => [0,1)
 * @param {object} [deps.wallet] { ensureWallet, invalidateWallet } inyectable
 * @param {object} [deps.env] por defecto process.env
 * @param {Function} [deps.GetSecretValueCommand]
 */
function createConnectionManager(deps = {}) {
  const env = deps.env || process.env;
  const sleep = deps.sleep || defaultSleep;
  const random = deps.random || Math.random;
  const wallet = deps.wallet || walletMod;

  let oracledb = deps.oracledb || null;
  let secretsClient = deps.secrets || null;
  let s3Client = deps.s3 || null;
  let GetSecretValueCommand = deps.GetSecretValueCommand || null;

  let secretCache = null; // { walletPassword, user, password }
  let pool = null;
  let conn = null;

  function getOracledb() {
    if (!oracledb) oracledb = require('oracledb');
    return oracledb;
  }

  function getSecretsClient() {
    if (!secretsClient || !GetSecretValueCommand) {
      const sdk = require('@aws-sdk/client-secrets-manager');
      GetSecretValueCommand = GetSecretValueCommand || sdk.GetSecretValueCommand;
      if (!secretsClient) secretsClient = new sdk.SecretsManagerClient({});
    }
    return secretsClient;
  }

  function getS3Client() {
    if (!s3Client) {
      const sdk = require('@aws-sdk/client-s3');
      s3Client = new sdk.S3Client({});
    }
    return s3Client;
  }

  function requireEnv(name) {
    const v = env[name];
    if (!v) throw new ConnectionConfigError('Falta la variable de entorno ' + name);
    return v;
  }

  async function readSecret(id) {
    const client = getSecretsClient();
    let res;
    try {
      res = await client.send(new GetSecretValueCommand({ SecretId: id }));
    } catch (e) {
      throw new ConnectionConfigError('No se pudo leer un secreto de Oracle', e);
    }
    if (!res || typeof res.SecretString !== 'string' || !res.SecretString) {
      throw new ConnectionConfigError('El secreto de Oracle está vacío');
    }
    return res.SecretString;
  }

  async function loadSecrets() {
    if (secretCache) return secretCache;
    const walletPassword = await readSecret(requireEnv('SECRET_WALLET_PASSWORD'));
    const raw = await readSecret(requireEnv('SECRET_APP_CREDENTIALS'));
    let creds;
    try {
      creds = JSON.parse(raw);
    } catch (e) {
      throw new ConnectionConfigError('Las credenciales de la aplicación no son JSON válido');
    }
    if (!creds || typeof creds.user !== 'string' || typeof creds.password !== 'string' || !creds.user || !creds.password) {
      throw new ConnectionConfigError('Las credenciales de la aplicación deben incluir user y password');
    }
    secretCache = { walletPassword, user: creds.user, password: creds.password };
    return secretCache;
  }

  async function dropPoolAndConn() {
    const c = conn;
    const p = pool;
    conn = null;
    pool = null;
    if (c) { try { await c.close(); } catch (_) { /* ya cerrada */ } }
    if (p) { try { await p.close(0); } catch (_) { /* ya cerrado */ } }
  }

  function invalidateAll() {
    secretCache = null;
    try { wallet.invalidateWallet(); } catch (_) { /* nada que invalidar */ }
  }

  async function createPool() {
    const secrets = await loadSecrets();
    const { dir } = await wallet.ensureWallet({
      s3: getS3Client(),
      bucket: requireEnv('WALLET_BUCKET'),
      key: requireEnv('WALLET_KEY'),
    });
    const ora = getOracledb();
    ora.autoCommit = false;
    // connectString es el alias del tnsnames.ora del Wallet (protocolo tcps): solo mTLS.
    return ora.createPool({
      user: secrets.user,
      password: secrets.password,
      connectString: requireEnv('ORACLE_SERVICE_NAME'),
      configDir: dir,
      walletLocation: dir,
      walletPassword: secrets.walletPassword,
      poolMin: 0,
      poolMax: 1,
      poolPingInterval: 60,
    });
  }

  async function connectOnce() {
    if (!pool) pool = await createPool();
    return pool.getConnection();
  }

  /**
   * Devuelve la conexión del proceso (reutiliza la existente si sigue viva).
   * TRANSIENT: hasta 3 reintentos con espera exponencial y jitter.
   * AUTH: un solo reintento tras invalidar Wallet y secretos.
   */
  async function getConnection() {
    if (conn) {
      try {
        if (typeof conn.ping === 'function') await conn.ping();
        return conn;
      } catch (_) {
        await dropPoolAndConn();
      }
    }
    let transientRetries = 0;
    let authRetried = false;
    for (;;) {
      try {
        conn = await connectOnce();
        return conn;
      } catch (err) {
        await dropPoolAndConn();
        if (err instanceof ConnectionConfigError || err instanceof walletMod.WalletError) throw err;
        const kind = classify(err);
        if (kind === AUTH && !authRetried) {
          authRetried = true;
          invalidateAll();
          continue;
        }
        if (kind === TRANSIENT && transientRetries < TRANSIENT_RETRIES) {
          const wait = backoffDelay(transientRetries, random);
          transientRetries += 1;
          await sleep(wait);
          continue;
        }
        if (kind === AUTH) invalidateAll();
        throw err;
      }
    }
  }

  /** Cierra conexión y pool si ORACLE_KEEP_CONNECTION === 'false'. */
  async function closeIfNeeded() {
    if (String(env.ORACLE_KEEP_CONNECTION) === 'false') await dropPoolAndConn();
  }

  /** Descarta conexión, pool y cachés (tras un error de conexión en mitad de un lote). */
  async function reset() {
    await dropPoolAndConn();
    invalidateAll();
  }

  return { getConnection, closeIfNeeded, reset };
}

let defaultManager = null;
function manager() {
  if (!defaultManager) defaultManager = createConnectionManager();
  return defaultManager;
}

module.exports = {
  createConnectionManager,
  backoffDelay,
  ConnectionConfigError,
  getConnection: () => manager().getConnection(),
  closeIfNeeded: () => manager().closeIfNeeded(),
  reset: () => manager().reset(),
  TRANSIENT_RETRIES,
};
