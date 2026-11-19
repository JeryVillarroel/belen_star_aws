'use strict';
// Reconciler DynamoDB <-> Oracle ADB (esquema BELENSTAR).
// Evento: { repair?: boolean, tables?: ['cases'|'sightings'|'history', ...] }
// Compara conteos y DOC_HASH por clave, clasifica missing / different / orphans y, con repair=true,
// aplica en modo FORCE (nunca retrocede LAST_SEQ). El informe contiene solo claves, sin PII.
// Las dependencias son inyectables con createHandler(deps).
const { safeLog } = require('../shared/log');
const connectionMod = require('../shared/oracleSync/connection');
const applyMod = require('../shared/oracleSync/apply');
const transformMod = require('../shared/oracleSync/transform');
const metricsMod = require('../shared/oracleSync/metrics');

const TABLE_ENV = { cases: 'TABLE_CASES', sightings: 'TABLE_SIGHTINGS', history: 'TABLE_HISTORY' };
const ENTITY = { cases: 'CASES', sightings: 'SIGHTINGS', history: 'HISTORY' };
const KEY_FIELDS = { cases: ['caseId'], sightings: ['sightingId'], history: ['caseId', 'ts'] };
const ALL_TABLES = ['cases', 'sightings', 'history'];
const OUT_FORMAT_OBJECT = 4002; // oracledb.OUT_FORMAT_OBJECT
const REPAIR_CHUNK = 100;
const MAX_REPORT_KEYS = 500;
const KEY_SEP = '\u0001';

const ORA = {
  cases: { table: 'CASES', cols: ['CASE_ID'], where: 'CASE_ID = :k1' },
  sightings: { table: 'SIGHTINGS', cols: ['SIGHTING_ID'], where: 'SIGHTING_ID = :k1' },
  history: { table: 'CASE_HISTORY', cols: ['CASE_ID', 'TS'], where: 'CASE_ID = :k1 AND TS = :k2' },
};

const SQL_LIST = {};
const SQL_RAW = {};
for (const [t, d] of Object.entries(ORA)) {
  SQL_LIST[t] = `SELECT ${d.cols.join(', ')}, DOC_HASH, IS_DELETED FROM ${d.table}`;
  SQL_RAW[t] = `SELECT RAW_DOC FROM ${d.table} WHERE ${d.where}`;
}
const SQL_CONTROL = [
  'MERGE INTO SYNC_CONTROL c USING (SELECT :entity AS ENTITY FROM dual) s ON (c.ENTITY = s.ENTITY)',
  'WHEN MATCHED THEN UPDATE SET c.LAST_RECONCILE_AT = SYSTIMESTAMP, c.LAST_RECONCILE_SUMMARY = :summary',
  'WHEN NOT MATCHED THEN INSERT (ENTITY, LAST_RECONCILE_AT, LAST_RECONCILE_SUMMARY)',
  'VALUES (s.ENTITY, SYSTIMESTAMP, :summary)',
].join(' ');

// ---------- funciones puras ----------

/** Clave textual estable a partir de un ítem o fila (con los nombres de campo de DynamoDB). */
function keyString(table, obj) {
  const fields = KEY_FIELDS[table];
  if (!fields) throw new Error(`Tabla desconocida: ${String(table)}`);
  const parts = fields.map((f) => obj && obj[f]);
  if (parts.some((p) => typeof p !== 'string' || p === '')) return null;
  return parts.join(KEY_SEP);
}

/** Inverso de keyString: objeto con los campos de clave (sin PII). */
function keyObject(table, key) {
  const fields = KEY_FIELDS[table];
  const parts = String(key).split(KEY_SEP);
  const out = {};
  fields.forEach((f, i) => { out[f] = parts[i]; });
  return out;
}

function entries(m) {
  if (m instanceof Map) return Array.from(m.entries());
  return Object.entries(m || {});
}

function normOra(v) {
  if (typeof v === 'string') return { hash: v, isDeleted: false };
  return { hash: v && v.hash, isDeleted: !!(v && (v.isDeleted === true || v.isDeleted === 'Y')) };
}

/**
 * Clasifica diferencias.
 * @param {Map|Object} ddb  clave -> hash (DynamoDB)
 * @param {Map|Object} ora  clave -> { hash, isDeleted } (Oracle); también acepta clave -> hash (vivo)
 * @returns {{missing: string[], different: string[], orphans: string[]}} listas ordenadas y disjuntas
 */
function diff(ddb, ora) {
  const d = new Map(entries(ddb));
  const o = new Map(entries(ora).map(([k, v]) => [k, normOra(v)]));
  const missing = [];
  const different = [];
  const orphans = [];
  for (const [k, h] of d) {
    const r = o.get(k);
    if (!r || r.isDeleted) missing.push(k);
    else if (r.hash !== h) different.push(k);
  }
  for (const [k, r] of o) {
    if (!r.isDeleted && !d.has(k)) orphans.push(k);
  }
  return { missing: missing.sort(), different: different.sort(), orphans: orphans.sort() };
}

function capKeys(table, keys) {
  return keys.slice(0, MAX_REPORT_KEYS).map((k) => keyObject(table, k));
}

// ---------- handler ----------

function createHandler(deps = {}) {
  const env = deps.env || process.env;
  const log = deps.safeLog || safeLog;
  const now = deps.now || (() => Date.now());
  const cm = deps.connection || connectionMod;
  const apply = deps.apply || applyMod;
  const transform = deps.transform || transformMod;
  const metrics = deps.metrics || metricsMod;

  let ddbClient = null;
  const ddbLib = () => deps.ddbCommands || require('@aws-sdk/client-dynamodb');
  const getDdb = () => deps.ddb || ddbClient || (ddbClient = new (ddbLib().DynamoDBClient)({}));
  const util = () => deps.util || require('@aws-sdk/util-dynamodb');

  async function scanDynamo(table, keepItems) {
    const tableName = env[TABLE_ENV[table]];
    if (!tableName) throw new Error(`Falta la variable de entorno ${TABLE_ENV[table]}`);
    const { ScanCommand } = ddbLib();
    const { unmarshall } = util();
    const hashes = new Map();
    const items = keepItems ? new Map() : null;
    let startKey;
    do {
      const res = await getDdb().send(new ScanCommand({ TableName: tableName, ExclusiveStartKey: startKey, ConsistentRead: true }));
      for (const raw of (res && res.Items) || []) {
        const item = unmarshall(raw);
        const key = keyString(table, item);
        if (key === null) continue; // sin clave primaria: no se puede conciliar
        hashes.set(key, transform.docHash(item));
        if (items) items.set(key, item);
      }
      startKey = res && res.LastEvaluatedKey;
    } while (startKey);
    return { hashes, items };
  }

  async function scanOracle(conn, table) {
    const d = ORA[table];
    const r = await conn.execute(SQL_LIST[table], {}, { outFormat: OUT_FORMAT_OBJECT });
    const map = new Map();
    for (const row of (r && r.rows) || []) {
      const obj = {};
      d.cols.forEach((c, i) => { obj[KEY_FIELDS[table][i]] = row[c]; });
      const key = keyString(table, obj);
      if (key === null) continue;
      map.set(key, { hash: row.DOC_HASH, isDeleted: row.IS_DELETED === 'Y' });
    }
    return map;
  }

  async function readRawDoc(conn, table, key) {
    const k = keyObject(table, key);
    const binds = { k1: k[KEY_FIELDS[table][0]] };
    if (KEY_FIELDS[table].length > 1) binds.k2 = k[KEY_FIELDS[table][1]];
    const r = await conn.execute(SQL_RAW[table], binds, { outFormat: OUT_FORMAT_OBJECT });
    const row = r && r.rows && r.rows[0];
    if (!row || row.RAW_DOC == null) return null;
    return transform.fromRawDoc(row.RAW_DOC);
  }

  /** Aplica en modo FORCE: missing/different con seq 0; orphans con tombstone. Devuelve cuántas filas se repararon. */
  async function repair(conn, table, result, items) {
    const rows = [];
    for (const key of result.missing.concat(result.different)) {
      const item = items.get(key);
      if (!item) continue;
      try {
        rows.push(transform.toRows(table, item, { seq: '0', eventAt: new Date(now()), isDeleted: false }));
      } catch (e) {
        log('reconcile_repair_skipped', { table, key: keyObject(table, key), code: e && e.code });
      }
    }
    for (const key of result.orphans) {
      try {
        const doc = await readRawDoc(conn, table, key);
        if (!doc) continue;
        rows.push(transform.toRows(table, Object.assign({}, doc, keyObject(table, key)),
          { seq: '0', eventAt: new Date(now()), isDeleted: true }));
      } catch (e) {
        log('reconcile_repair_skipped', { table, key: keyObject(table, key), code: e && e.code });
      }
    }
    for (let i = 0; i < rows.length; i += REPAIR_CHUNK) {
      await apply.applyBatch(conn, rows.slice(i, i + REPAIR_CHUNK), { mode: 'FORCE' });
    }
    return rows.length;
  }

  async function recordControl(conn, table, summary) {
    try {
      await conn.execute(SQL_CONTROL, { entity: ENTITY[table], summary: JSON.stringify(summary).slice(0, 1000) });
      await conn.commit();
    } catch (e) {
      try { await conn.rollback(); } catch (_) { /* conserva el error original */ }
      log('reconcile_control_failed', { table, errClass: e && e.name });
    }
  }

  async function reconcileTable(conn, table, doRepair) {
    const { hashes, items } = await scanDynamo(table, doRepair);
    const oracle = await scanOracle(conn, table);
    let oracleLive = 0;
    for (const v of oracle.values()) if (!v.isDeleted) oracleLive++;
    const result = diff(hashes, oracle);
    let repaired = 0;
    if (doRepair && (result.missing.length || result.different.length || result.orphans.length)) {
      repaired = await repair(conn, table, result, items);
    }
    const counts = {
      dynamoCount: hashes.size,
      oracleCount: oracleLive,
      missing: result.missing.length,
      different: result.different.length,
      orphans: result.orphans.length,
      repaired,
    };
    await recordControl(conn, table, Object.assign({ repair: doRepair }, counts));
    metrics.emitMetrics({
      ReconcileMissing: counts.missing,
      ReconcileDifferent: counts.different,
      ReconcileOrphans: counts.orphans,
    }, { table });
    // Informe: solo claves e identificadores.
    return Object.assign({
      table,
      countsMatch: counts.dynamoCount === counts.oracleCount,
      missingKeys: capKeys(table, result.missing),
      differentKeys: capKeys(table, result.different),
      orphanKeys: capKeys(table, result.orphans),
      truncated: Math.max(result.missing.length, result.different.length, result.orphans.length) > MAX_REPORT_KEYS,
    }, counts);
  }

  async function handler(event) {
    const doRepair = !!(event && event.repair === true);
    let tables = ALL_TABLES;
    if (event && event.tables !== undefined) {
      if (!Array.isArray(event.tables) || !event.tables.length || !event.tables.every((t) => ALL_TABLES.includes(t))) {
        return { ok: false, error: 'tables debe ser una lista con valores de cases, sightings o history' };
      }
      tables = ALL_TABLES.filter((t) => event.tables.includes(t));
    }
    try {
      let conn;
      try {
        conn = await cm.getConnection();
      } catch (err) {
        log('reconcile_connect_failed', { errClass: err && err.name, ora: err && err.code });
        return { ok: false, error: 'No se pudo conectar a Oracle' };
      }
      const report = { ok: true, repair: doRepair, tables: [] };
      for (const table of tables) {
        try {
          report.tables.push(await reconcileTable(conn, table, doRepair));
        } catch (err) {
          log('reconcile_table_failed', { table, errClass: err && err.name, ora: err && err.code });
          report.ok = false;
          report.tables.push({ table, error: 'Falló la conciliación' });
        }
      }
      log('reconcile_done', {
        repair: doRepair,
        tables: report.tables.map((t) => ({ table: t.table, missing: t.missing, different: t.different, orphans: t.orphans })),
      });
      return report;
    } finally {
      try { await cm.closeIfNeeded(); } catch (_) { /* nada que cerrar */ }
    }
  }

  return handler;
}

exports.createHandler = createHandler;
exports.diff = diff;
exports.keyString = keyString;
exports.keyObject = keyObject;
exports.handler = createHandler();
