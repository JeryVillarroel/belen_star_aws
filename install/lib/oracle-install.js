'use strict';
// Oracle installer helper (Requirements 17.7-17.17, 14.2, 14.3).
// Reads a JSON document from stdin, uses node-oracledb (thin, mTLS only) and exits with:
//   0 OK | 1 validation | 2 connection | 3 DDL/user/privilege failure | 4 ownership
// Connection 1 (ADMIN) only runs CREATE USER / ALTER USER / GRANT. Connection 2 (BELENSTAR) runs the DDL.
// Every message is built from err.code + stage and passed through redact(); err.message is never copied.

const fs = require('fs');
const path = require('path');
const { validatePassword, redact } = require('./password-policy');
const { verifyOwnership, OWNER } = require('./ownership');

const READER = 'BELENSTAR_READER';
const TABLESPACE = 'DATA';
const PRIVILEGES = ['CREATE SESSION', 'CREATE TABLE', 'CREATE VIEW', 'CREATE SEQUENCE', 'CREATE PROCEDURE', 'CREATE TYPE'];
const EXPECTED_OBJECTS = [
  'CASES', 'SIGHTINGS', 'CASE_HISTORY', 'CASE_MEDIA', 'CASE_PUBLISH_RESULTS', 'SIGHTING_MEDIA', 'SYNC_CONTROL', 'SYNC_ERROR_LOG',
  'V_CASES_ACTIVE', 'V_CASE_SIGHTINGS', 'V_CASE_SUMMARY', 'V_CASE_TIMELINE', 'V_SYNC_STATUS',
  'VR_CASES_ACTIVE', 'VR_CASE_SIGHTINGS', 'VR_CASE_SUMMARY', 'VR_CASE_TIMELINE', 'VR_SYNC_STATUS',
];
const DEFAULT_SQL_DIR = path.join(__dirname, '..', '..', 'database', 'oracle');

class Stop extends Error {
  constructor(code, message) {
    super(message);
    this.exitCode = code;
  }
}

function errCode(err) {
  const raw = err && (err.code || (err.errorNum ? `ORA-${String(err.errorNum).padStart(5, '0')}` : ''));
  return typeof raw === 'string' && /^[A-Z]{2,5}-\d{1,6}$/.test(raw) ? raw : 'SIN-CODIGO';
}

// Numeric-prefixed .sql files in order; 900_purge.sql and queries.example.sql are never installed.
function listScripts(fsMod, dir) {
  return fsMod
    .readdirSync(dir)
    .filter((f) => /^\d+_.+\.sql$/i.test(f) && f.toLowerCase() !== '900_purge.sql')
    .sort((a, b) => parseInt(a, 10) - parseInt(b, 10) || a.localeCompare(b));
}

// Statements are separated by a line containing only "/". Comment-only chunks are dropped.
function splitStatements(text) {
  return String(text)
    .split(/\r?\n[ \t]*\/[ \t]*(?:\r?\n|$)/)
    .map((s) => s.trim())
    .filter((s) => s.split(/\r?\n/).some((l) => l.trim() !== '' && !l.trim().startsWith('--')));
}

function validateInput(input) {
  const i = input || {};
  for (const [field, label] of [['schemaPassword', 'SchemaPassword'], ['readerPassword', 'ReaderPassword']]) {
    if (typeof i[field] !== 'string' || i[field] === '') throw new Stop(1, `Falta el parametro ${label}.`);
    const v = validatePassword(i[field]);
    if (!v.ok) throw new Stop(1, `${label} incumple la regla ${v.rule}.`);
  }
  for (const [field, label] of [['serviceName', 'ServiceName'], ['adminUser', 'AdminUser'], ['adminPassword', 'AdminPassword'], ['walletDir', 'directorio del Wallet']]) {
    if (typeof i[field] !== 'string' || i[field] === '') throw new Stop(1, `Falta ${label}.`);
  }
  const quota = i.tablespaceQuota === undefined ? '1G' : i.tablespaceQuota;
  if (typeof quota !== 'string' || !/^\d+[MG]$/.test(quota)) throw new Stop(1, 'TablespaceQuota invalida (formato esperado: 1G o 500M).');
  return { ...i, tablespaceQuota: quota, resetPassword: i.resetPassword === true };
}

async function run(deps) {
  const d = deps || {};
  const input0 = d.input || {};
  const secrets = [input0.schemaPassword, input0.readerPassword, input0.adminPassword, input0.walletPassword];
  const messages = [];
  const log = (m) => messages.push(redact(m, secrets));
  let exitCode = 0;
  let admin = null;
  let app = null;
  const fsMod = d.fs || fs;
  const sqlDir = d.sqlDir || DEFAULT_SQL_DIR;

  const connect = async (oracledb, user, password, input) => {
    try {
      return await oracledb.getConnection({
        user,
        password,
        connectString: input.serviceName,
        configDir: input.walletDir,
        walletLocation: input.walletDir,
        walletPassword: input.walletPassword,
      });
    } catch (err) {
      const code = errCode(err);
      const hint = code === 'ORA-01017' ? ' Usuario o contraseña incorrectos.' : '';
      throw new Stop(2, `No se pudo conectar a Oracle como ${user} (${code}) con el alias ${input.serviceName}.${hint}`);
    }
  };

  const exec = async (conn, sql, stage, binds) => {
    try {
      return await conn.execute(sql, binds || [], { autoCommit: true });
    } catch (err) {
      throw new Stop(3, `Fallo en la etapa ${stage} (${errCode(err)}).`);
    }
  };

  const userExists = async (conn, name, stage) => {
    const r = await exec(conn, 'SELECT COUNT(*) FROM all_users WHERE username = :u', stage, { u: name });
    const row = r && r.rows && r.rows[0];
    const n = Array.isArray(row) ? row[0] : row && (row.COUNT || row['COUNT(*)']);
    return Number(n) > 0;
  };

  try {
    const input = validateInput(input0);
    const oracledb = d.oracledb || require('oracledb'); // lazy: not needed when validation fails

    // Connection 1: ADMIN, only for users and privileges (17.7).
    admin = await connect(oracledb, input.adminUser, input.adminPassword, input);
    if (!(await userExists(admin, OWNER, 'consulta de usuario BELENSTAR'))) {
      await exec(admin, `CREATE USER ${OWNER} IDENTIFIED BY "${input.schemaPassword}" DEFAULT TABLESPACE ${TABLESPACE} QUOTA ${input.tablespaceQuota} ON ${TABLESPACE}`, 'creacion de usuario BELENSTAR');
      log('Usuario BELENSTAR creado.');
    } else if (input.resetPassword) {
      await exec(admin, `ALTER USER ${OWNER} IDENTIFIED BY "${input.schemaPassword}"`, 'cambio de contrasena de BELENSTAR');
      log('Contrasena de BELENSTAR actualizada.');
    } else {
      log('Usuario BELENSTAR existente: se conserva usuario y contrasena.');
    }
    await exec(admin, `GRANT ${PRIVILEGES.join(', ')} TO ${OWNER}`, 'privilegios de BELENSTAR');
    await exec(admin, `GRANT DBA TO ${OWNER}`, 'rol DBA de BELENSTAR');

    if (!(await userExists(admin, READER, 'consulta de usuario BELENSTAR_READER'))) {
      await exec(admin, `CREATE USER ${READER} IDENTIFIED BY "${input.readerPassword}"`, 'creacion de usuario BELENSTAR_READER');
      log('Usuario BELENSTAR_READER creado.');
    } else if (input.resetPassword) {
      await exec(admin, `ALTER USER ${READER} IDENTIFIED BY "${input.readerPassword}"`, 'cambio de contrasena de BELENSTAR_READER');
      log('Contrasena de BELENSTAR_READER actualizada.');
    }
    await exec(admin, `GRANT CREATE SESSION TO ${READER}`, 'privilegios de BELENSTAR_READER');
    await admin.close();
    admin = null;

    // Connection 2: BELENSTAR runs the DDL so it owns every object (17.13).
    app = await connect(oracledb, OWNER, input.schemaPassword, input);
    for (const file of listScripts(fsMod, sqlDir)) {
      const statements = splitStatements(fsMod.readFileSync(path.join(sqlDir, file), 'utf8'));
      for (const sql of statements) await exec(app, sql, `script ${file}`);
      log(`Script ${file} ejecutado.`);
    }

    // Ownership verification (17.14).
    const binds = {};
    const names = EXPECTED_OBJECTS.map((n, idx) => {
      binds[`n${idx}`] = n;
      return `:n${idx}`;
    });
    const res = await exec(app, `SELECT object_name, object_type, owner FROM all_objects WHERE object_name IN (${names.join(', ')})`, 'verificacion de propiedad', binds);
    const check = verifyOwnership((res && res.rows) || [], EXPECTED_OBJECTS);
    if (!check.ok) {
      const detail = check.problems.map((p) => `${p.name} (${p.owner || 'ausente'})`).join(', ');
      throw new Stop(4, `Propietario incorrecto u objeto ausente: ${detail}.`);
    }
    log('Instalacion correcta: BELENSTAR es propietario de todos los objetos.');
  } catch (err) {
    exitCode = err instanceof Stop ? err.exitCode : 3;
    log(err instanceof Stop ? err.message : `Error inesperado (${errCode(err)}).`);
  } finally {
    for (const c of [admin, app]) {
      if (c) {
        try { await c.close(); } catch (_) { /* ignore */ }
      }
    }
  }
  return { exitCode, messages };
}

function readStdin() {
  return new Promise((resolve, reject) => {
    let data = '';
    process.stdin.setEncoding('utf8');
    process.stdin.on('data', (c) => { data += c; });
    process.stdin.on('end', () => resolve(data));
    process.stdin.on('error', reject);
  });
}

async function main() {
  let input;
  try {
    input = JSON.parse(await readStdin());
  } catch (_) {
    process.stderr.write('Entrada invalida: se esperaba JSON por entrada estandar.\n');
    process.exitCode = 1;
    return;
  }
  const { exitCode, messages } = await run({ input });
  for (const m of messages) (exitCode === 0 ? process.stdout : process.stderr).write(`${m}\n`);
  process.exitCode = exitCode;
}

if (require.main === module) main();

module.exports = { run, splitStatements, listScripts, validateInput, EXPECTED_OBJECTS, PRIVILEGES };
