'use strict';
// Backfiller: carga inicial de DynamoDB -> Oracle (esquema BELENSTAR).
// Entrada:  { table?: 'cases'|'sightings'|'history', startKey?: object, pagesPerSecond?: number }
// Salida:   { table, done, lastEvaluatedKey, applied, nextTable }
// Cada ítem se aplica con seq = '0' (cualquier evento de stream posterior prevalece) reutilizando
// transform.js y apply.js. Dependencias inyectables con createHandler(deps) para pruebas.
const { safeLog } = require('../shared/log');
const connectionMod = require('../shared/oracleSync/connection');
const applyMod = require('../shared/oracleSync/apply');
const transformMod = require('../shared/oracleSync/transform');
const errorsMod = require('../shared/oracleSync/errors');

const TABLE_ORDER = ['cases', 'sightings', 'history'];
const TABLE_ENV = { cases: 'TABLE_CASES', sightings: 'TABLE_SIGHTINGS', history: 'TABLE_HISTORY' };
const ENTITY = { cases: 'CASES', sightings: 'SIGHTINGS', history: 'HISTORY' };
const PAGE_SIZE = 100;
const DEFAULT_PAGES_PER_SECOND = 25;
const MIN_REMAINING_MS = 20000;

const SQL_PROGRESS = [
  'MERGE INTO SYNC_CONTROL c USING (SELECT :entity AS ENTITY FROM dual) s ON (c.ENTITY = s.ENTITY)',
  'WHEN MATCHED THEN UPDATE SET c.BACKFILL_LAST_KEY = :last_key, c.LAST_SYNC_AT = SYSTIMESTAMP,',
  'c.ROWS_APPLIED = NVL(c.ROWS_APPLIED, 0) + :applied, c.ROWS_ERRORED = NVL(c.ROWS_ERRORED, 0) + :errored',
  'WHEN NOT MATCHED THEN INSERT (ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, ROWS_ERRORED, BACKFILL_LAST_KEY)',
  'VALUES (s.ENTITY, 0, SYSTIMESTAMP, :applied, :errored, :last_key)',
].join(' ');

function oraCodeOf(err) {
  const text = [err && err.code, err && err.message].filter((x) => typeof x === 'string').join(' ');
  const m = /(ORA-\d{5}|NJS-\d{3})/.exec(text);
  return m ? m[1] : null;
}

function createHandler(deps = {}) {
  const env = deps.env || process.env;
  const log = deps.safeLog || safeLog;
  const now = deps.now || deps.clock || (() => Date.now());
  const sleep = deps.sleep || ((ms) => new Promise((r) => setTimeout(r, ms)));
  const cm = deps.connection || connectionMod;
  const apply = deps.apply || applyMod;
  const transform = deps.transform || transformMod;
  const errors = deps.errors || errorsMod;

  let ddbClient = null;
  const ddbLib = () => deps.ddbCommands || require('@aws-sdk/client-dynamodb');
  const getDdb = () => deps.ddb || ddbClient || (ddbClient = new (ddbLib().DynamoDBClient)({}));
  const util = () => deps.util || require('@aws-sdk/util-dynamodb');

  const remainingMs = (context) => (context && typeof context.getRemainingTimeInMillis === 'function'
    ? context.getRemainingTimeInMillis() : Infinity);

  async function recordProgress(conn, table, lastKey, applied, errored) {
    try {
      await conn.execute(SQL_PROGRESS, {
        entity: ENTITY[table],
        last_key: lastKey ? JSON.stringify(lastKey).slice(0, 1000) : null,
        applied,
        errored,
      });
      await conn.commit();
    } catch (e) {
      try { await conn.rollback(); } catch (_) { /* conserva el error original */ }
      log('backfill_progress_failed', { table, ora: oraCodeOf(e) });
    }
  }

  /** Aplica una página: transacción única; si falla por datos/BD, ruta lenta por registro. */
  async function applyPage(conn, rows) {
    if (!rows.length) return { applied: 0, errored: 0 };
    try {
      await apply.applyBatch(conn, rows, { mode: 'STREAM' });
      return { applied: rows.length, errored: 0 };
    } catch (err) {
      const kind = errors.classify(err);
      if (kind !== errors.PERMANENT_DB && kind !== errors.PERMANENT_DATA) throw err;
      log('backfill_slow_path', { kind, ora: oraCodeOf(err) });
    }
    let applied = 0;
    let errored = 0;
    for (const row of rows) {
      try {
        await apply.applyOne(conn, row, { mode: 'STREAM' });
        applied++;
      } catch (err) {
        const kind = errors.classify(err);
        if (kind !== errors.PERMANENT_DB && kind !== errors.PERMANENT_DATA) throw err;
        errored++;
        log('backfill_record_failed', { table: row.table, key: row.key, ora: oraCodeOf(err) });
      }
    }
    return { applied, errored };
  }

  async function handler(event, context) {
    const ev = event || {};
    const table = ev.table === undefined || ev.table === null ? TABLE_ORDER[0] : ev.table;
    if (!TABLE_ORDER.includes(table)) return { ok: false, error: 'Tabla no soportada' };
    const tableName = env[TABLE_ENV[table]];
    if (!tableName) return { ok: false, error: `Variable ${TABLE_ENV[table]} no configurada` };
    const ppsRaw = Number(ev.pagesPerSecond !== undefined ? ev.pagesPerSecond : env.BACKFILL_PAGES_PER_SECOND);
    const pps = Number.isFinite(ppsRaw) && ppsRaw > 0 ? ppsRaw : DEFAULT_PAGES_PER_SECOND;
    const minIntervalMs = 1000 / pps;

    const { marshall, unmarshall } = util();
    const { ScanCommand } = ddbLib();
    const ddb = getDdb();
    let startKey = ev.startKey && typeof ev.startKey === 'object' ? ev.startKey : undefined;
    let lastKey = startKey || null;
    let done = false;
    let applied = 0;
    let errored = 0;
    let conn = null;

    try {
      conn = await cm.getConnection();
      while (true) {
        if (remainingMs(context) < MIN_REMAINING_MS) break;
        const pageStart = now();
        const res = await ddb.send(new ScanCommand({
          TableName: tableName,
          Limit: PAGE_SIZE,
          ConsistentRead: true,
          ExclusiveStartKey: lastKey ? marshall(lastKey) : undefined,
        }));

        const rows = [];
        let pageErrors = 0;
        for (const raw of (res && res.Items) || []) {
          try {
            rows.push(transform.toRows(table, unmarshall(raw), { seq: '0', eventAt: new Date(now()), isDeleted: false }));
          } catch (e) {
            if (e && e.name === 'PermanentDataError') {
              pageErrors++;
              log('backfill_item_invalid', { table, reason: e.code || 'PERMANENT_DATA' });
            } else {
              throw e;
            }
          }
        }
        const r = await applyPage(conn, rows);
        applied += r.applied;
        errored += r.errored + pageErrors;

        const next = res && res.LastEvaluatedKey ? unmarshall(res.LastEvaluatedKey) : null;
        await recordProgress(conn, table, next, r.applied, r.errored + pageErrors);
        lastKey = next;
        if (!next) { done = true; break; }

        const wait = minIntervalMs - (now() - pageStart);
        if (wait > 0) await sleep(wait);
      }
    } catch (err) {
      // Las páginas ya confirmadas quedan registradas; el operador reanuda con startKey.
      log('backfill_failed', { table, kind: errors.classify(err), ora: oraCodeOf(err), applied });
      try { if (typeof cm.reset === 'function') await cm.reset(); } catch (_) { /* nada */ }
      throw err;
    } finally {
      try { await cm.closeIfNeeded(); } catch (_) { /* nada que cerrar */ }
    }

    const idx = TABLE_ORDER.indexOf(table);
    const nextTable = done ? (TABLE_ORDER[idx + 1] || null) : table;
    log('backfill_done', { table, done, applied, errored });
    return { table, done, lastEvaluatedKey: done ? null : lastKey, applied, nextTable };
  }

  return handler;
}

exports.createHandler = createHandler;
exports.handler = createHandler();
