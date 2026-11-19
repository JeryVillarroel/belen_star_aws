'use strict';
// Wallet de Oracle: S3 -> /tmp/wallet. Solo se extraen archivos con nombre fijo (sin zip-slip),
// se reutiliza por ETag y nunca se escribe la contraseña del Wallet.

const nodeFs = require('node:fs');
const path = require('node:path');

const DEFAULT_DIR = '/tmp/wallet';
const ETAG_FILE = '.etag';
const REQUIRED = ['ewallet.pem', 'tnsnames.ora'];
const OPTIONAL = ['sqlnet.ora'];

class WalletError extends Error {
  constructor(message, cause) {
    super(message);
    this.name = 'WalletError';
    if (cause) this.cause = cause;
  }
}

function resolveDir(baseDir) {
  return baseDir || process.env.ORACLE_WALLET_DIR || DEFAULT_DIR;
}

function awsCommands(commands) {
  if (commands) return commands;
  try {
    const { HeadObjectCommand, GetObjectCommand } = require('@aws-sdk/client-s3');
    return { HeadObjectCommand, GetObjectCommand };
  } catch (e) {
    throw new WalletError('No se pudo cargar @aws-sdk/client-s3', e);
  }
}

function defaultUnzip(bytes) {
  try {
    return require('fflate').unzipSync(bytes);
  } catch (e) {
    if (e && e.code === 'MODULE_NOT_FOUND') throw new WalletError('No se pudo cargar fflate', e);
    throw e;
  }
}

async function readBody(body) {
  if (!body) throw new WalletError('El objeto Wallet no tiene contenido');
  if (Buffer.isBuffer(body) || body instanceof Uint8Array) return Buffer.from(body);
  if (typeof body.transformToByteArray === 'function') return Buffer.from(await body.transformToByteArray());
  if (typeof body[Symbol.asyncIterator] === 'function') {
    const chunks = [];
    for await (const c of body) chunks.push(Buffer.from(c));
    return Buffer.concat(chunks);
  }
  throw new WalletError('Formato de contenido del Wallet no admitido');
}

function isNotFound(err) {
  const status = err && err.$metadata && err.$metadata.httpStatusCode;
  return status === 404 || (err && ['NotFound', 'NoSuchKey', 'NoSuchBucket'].includes(err.name || err.Code));
}

function cachedEtag(fs, dir) {
  try {
    const file = path.join(dir, ETAG_FILE);
    if (!fs.existsSync(file)) return null;
    const etag = String(fs.readFileSync(file, 'utf8'));
    const complete = REQUIRED.every((n) => fs.existsSync(path.join(dir, n)));
    return complete && etag ? etag : null;
  } catch (_) {
    return null;
  }
}

/**
 * Garantiza que el Wallet esté extraído en `baseDir`.
 * @param {object} o
 * @param {object} o.s3 cliente con send(command)
 * @param {string} o.bucket
 * @param {string} o.key
 * @param {string} [o.baseDir] por defecto /tmp/wallet
 * @param {object} [o.fs] módulo fs inyectable
 * @param {Function} [o.unzipSync] (Uint8Array) => { [nombre]: Uint8Array }
 * @param {object} [o.commands] { HeadObjectCommand, GetObjectCommand }
 * @returns {Promise<{dir: string, etag: string, reused: boolean}>}
 */
async function ensureWallet({ s3, bucket, key, baseDir, fs = nodeFs, unzipSync = defaultUnzip, commands } = {}) {
  if (!s3 || !bucket || !key) throw new WalletError('Faltan s3, bucket o key para obtener el Wallet');
  const dir = resolveDir(baseDir);
  const { HeadObjectCommand, GetObjectCommand } = awsCommands(commands);

  let head;
  try {
    head = await s3.send(new HeadObjectCommand({ Bucket: bucket, Key: key }));
  } catch (e) {
    if (isNotFound(e)) throw new WalletError('El Wallet no existe en S3 (' + bucket + '/' + key + ')', e);
    throw new WalletError('No se pudo consultar el Wallet en S3', e);
  }
  const etag = head && head.ETag ? String(head.ETag) : '';
  if (etag && cachedEtag(fs, dir) === etag) return { dir, etag, reused: true };

  let bytes;
  try {
    const res = await s3.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
    bytes = await readBody(res && res.Body);
  } catch (e) {
    if (e instanceof WalletError) throw e;
    if (isNotFound(e)) throw new WalletError('El Wallet no existe en S3 (' + bucket + '/' + key + ')', e);
    throw new WalletError('No se pudo descargar el Wallet de S3', e);
  }

  let entries;
  try {
    entries = unzipSync(new Uint8Array(bytes));
  } catch (e) {
    if (e instanceof WalletError) throw e;
    throw new WalletError('El Wallet no es un ZIP válido', e);
  }
  if (!entries || typeof entries !== 'object') throw new WalletError('El Wallet no es un ZIP válido');

  // Solo nombres fijos en la raíz del ZIP; cualquier otra entrada (incluida ../x) se ignora.
  const found = {};
  for (const name of [...REQUIRED, ...OPTIONAL]) {
    if (Object.prototype.hasOwnProperty.call(entries, name) && entries[name]) found[name] = entries[name];
  }
  const missing = REQUIRED.filter((n) => !found[n]);
  if (missing.length) throw new WalletError('El Wallet no contiene: ' + missing.join(', '));

  try {
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    // Invalida el caché antes de reescribir para no dejar una marca de un Wallet a medias.
    try { fs.unlinkSync(path.join(dir, ETAG_FILE)); } catch (_) { /* no existía */ }
    for (const name of OPTIONAL) {
      if (!found[name]) { try { fs.unlinkSync(path.join(dir, name)); } catch (_) { /* no existía */ } }
    }
    for (const name of Object.keys(found)) {
      fs.writeFileSync(path.join(dir, name), Buffer.from(found[name]), { mode: 0o600 });
    }
    if (etag) fs.writeFileSync(path.join(dir, ETAG_FILE), etag, { mode: 0o600 });
  } catch (e) {
    throw new WalletError('No se pudo escribir el Wallet en ' + dir, e);
  }
  return { dir, etag, reused: false };
}

/** Borra la marca de ETag para forzar una descarga nueva (tras un error AUTH o de TLS). */
function invalidateWallet({ baseDir, fs = nodeFs } = {}) {
  try { fs.unlinkSync(path.join(resolveDir(baseDir), ETAG_FILE)); } catch (_) { /* nada que invalidar */ }
}

module.exports = { ensureWallet, invalidateWallet, WalletError, DEFAULT_DIR };
