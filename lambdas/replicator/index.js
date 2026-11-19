'use strict';
// Replicador DynamoDB Streams -> Oracle ADB (esquema BELENSTAR).
// Eventos admitidos:
//   { Records: [...] }                      lote de DynamoDB Streams (flujo normal)
//   { action: 'REPLAY_DLQ', max?: 10 }      reproceso de la DLQ (mensajes RECORD y BATCH_INFO)
//   { action: 'QUERY_PROBE', keys?, ownership? }   solo lectura (validate.ps1)
// No existe la acción INIT_SCHEMA: el esquema lo crea install/oracle-install.ps1.
// Las dependencias son inyectables con createHandler(deps) para pruebas con dobles.
const { safeLog } = require('../shared/log');
const connectionMod = require('../shared/oracleSync/connection');
const applyMod = require('../shared/oracleSync/apply');
const transformMod = require('../shared/oracleSync/transform');
const errorsMod = require('../shared/oracleSync/errors');
const dlqMod = require('../shared/oracleSync/dlq');
const metricsMod = require('../shared/oracleSync/metrics');
const sequenceMod = require('../shared/oracleSync/sequence');

const TABLE_ENV = { cases: 'TABLE_CASES', sightings: 'TABLE_SIGHTINGS', history: 'TABLE_HISTORY' };
const ENTITY = { cases: 'CASES', sightings: 'SIGHTINGS', history: 'HISTORY' };
const KEY_FIELDS = { cases: ['caseId'], sightings: ['sightingId'], history: ['caseId', 'ts'] };
const OWNERSHIP_TABLES = ['CASES', 'SIGHTINGS', 'CASE_HISTORY', 'SYNC_CONTROL', 'SYNC_ERROR_LOG'];
const OUT_FORMAT_OBJECT = 4002; // oracledb.OUT_FORMAT_OBJECT
const MIN_SLOW_PATH_MS = 3000;
const MAX_STREAM_PAGES = 50;

const SQL_CONTROL = [
  'MERGE INTO SYNC_CONTROL c USING (SELECT :entity AS ENTITY FROM dual) s ON (c.ENTITY = s.ENTITY)',
  'WHEN MATCHED THEN UPDATE SET c.LAST_SEQ = GREATEST(NVL(c.LAST_SEQ, 0), TO_NUMBER(:last_seq)),',
  'c.LAST_SYNC_AT = SYSTIMESTAMP, c.ROWS_APPLIED = NVL(c.ROWS_APPLIED, 0) + :applied,',
  'c.ROWS_ERRORED = NVL(c.ROWS_ERRORED, 0) + :errored',
  'WHEN NOT MATCHED THEN INSERT (ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, ROWS_ERRORED)',
  'VALUES (s.ENTITY, TO_NUMBER(:last_seq), SYSTIMESTAMP, :applied, :errored)',
].join(' ');
const SQL_ERROR_LOG = 'INSERT INTO SYNC_ERROR_LOG (SOURCE_TABLE, ITEM_KEY, SEQUENCE_NUMBER, ERROR_CODE, ERROR_MESSAGE, ATTEMPTS, STATE) '
  + "VALUES (:source_table, :item_key, TO_NUMBER(:sequence_number), :error_code, :error_message, 1, 'PENDIENTE')";
const SQL_ERROR_REPROCESSED = "UPDATE SYNC_ERROR_LOG SET STATE = 'REPROCESADO' "
  + "WHERE SOURCE_TABLE = :source_table AND ITEM_KEY = :item_key AND STATE = 'PENDIENTE'";
const PROBE_SQL = {
  cases: 'SELECT CASE_ID, STATUS, IS_DELETED, TO_CHAR(LAST_SEQ) AS LAST_SEQ FROM CASES WHERE CASE_ID = :k1',
  sightings: 'SELECT SIGHTING_ID, CASE_ID, IS_DELETED, TO_CHAR(LAST_SEQ) AS LAST_SEQ FROM SIGHTINGS WHERE SIGHTING_ID = :k1',
  history: 'SELECT CASE_ID, TS, TO_STATUS AS STATUS, IS_DELETED, TO_CHAR(LAST_SEQ) AS LAST_SEQ FROM CASE_HISTORY WHERE CASE_ID = :k1 AND TS = :k2',
};

function tableNameFromArn(arn) {
  const m = /:table\/([^/]+)\/stream\//.exec(String(arn || ''));
  return m ? m[1] : null;
}

function eventAtMs(v) {
  if (v instanceof Date) return v.getTime();
  if (typeof v === 'number' && Number.isFinite(v)) return v < 1e11 ? Math.round(v * 1000) : v;
  return null;
}

function oraCodeOf(err) {
  const text = [err && err.code, err && err.message].filter((x) => typeof x === 'string').join(' ');
  const m = /(ORA-\d{5}|NJS-\d{3})/.exec(text);
  return m ? m[1] : null;
}

/** Código de motivo sin PII ni texto del error, apto para la DLQ y SYNC_ERROR_LOG. */
function reasonOf(err, fallback) {
  const ora = oraCodeOf(err);
  if (ora) return ora;
  if (err && typeof err.code === 'string' && /^[A-Za-z0-9_.:-]{1,40}$/.test(err.code)) return err.code;
  return fallback;
}

function describeError(err) {
  const out = { errClass: err && err.name ? String(err.name) : 'Error', ora: oraCodeOf(err) };
  // Los errores propios (Wallet, configuración) llevan mensajes estáticos que identifican la causa.
  if (err && (err.name === 'WalletError' || err.name === 'ConnectionConfigError')) out.cause = String(err.message);
  return out;
}

function createHandler(deps = {}) {
  const env = deps.env || process.env;
  const log = deps.safeLog || safeLog;
  const now = deps.now || (() => Date.now());
  const cm = deps.connection || connectionMod;
  const apply = deps.apply || applyMod;
  const transform = deps.transform || transformMod;
  const errors = deps.errors || errorsMod;
  const dlq = deps.dlq || dlqMod;
  const metrics = deps.metrics || metricsMod;
  const sequence = deps.sequence || sequenceMod;

  let sqsClient = null;
  let ddbClient = null;
  let streamsClient = null;
  const sqsLib = () => deps.sqsCommands || require('@aws-sdk/client-sqs');
  const ddbLib = () => deps.ddbCommands || require('@aws-sdk/client-dynamodb');
  const streamsLib = () => deps.streamsCommands || require('@aws-sdk/client-dynamodb-streams');
  const getSqs = () => deps.sqs || sqsClient || (sqsClient = new (sqsLib().SQSClient)({}));
  const getDdb = () => deps.ddb || ddbClient || (ddbClient = new (ddbLib().DynamoDBClient)({}));
  const getStreams = () => deps.streams || streamsClient || (streamsClient = new (streamsLib().DynamoDBStreamsClient)({}));
  const util = () => deps.util || require('@aws-sdk/util-dynamodb');

  const tableByName = () => {
    const m = {};
    for (const [t, v] of Object.entries(TABLE_ENV)) if (env[v]) m[env[v]] = t;
    return m;
  };
  const remainingMs = (context) => (context && typeof context.getRemainingTimeInMillis === 'function'
    ? context.getRemainingTimeInMillis() : Infinity);

  // ---------- normalización de registros ----------

  function buildItem(rec, table) {
    const d = rec.dynamodb || {};
    const seq = d.SequenceNumber == null ? '' : String(d.SequenceNumber);
    const item = { rec, table, seq, keys: {}, row: null, err: null, eventAt: eventAtMs(d.ApproximateCreationDateTime) };
    try {
      if (!/^\d{1,40}$/.test(seq)) throw new transform.PermanentDataError('SequenceNumber ausente o inválido', 'MISSING_SEQ');
      const { unmarshall } = util();
      const keys = unmarshall(d.Keys || {});
      item.keys = keys;
      const isRemove = rec.eventName === 'REMOVE';
      const image = isRemove ? d.OldImage : d.NewImage;
      if (!isRemove && !image) throw new transform.PermanentDataError('El registro no incluye NewImage', 'MISSING_IMAGE');
      const doc = Object.assign({}, image ? unmarshall(image) : {}, keys);
      item.row = transform.toRows(table, doc, {
        seq,
        eventAt: item.eventAt == null ? null : new Date(item.eventAt),
        isDeleted: isRemove,
      });
    } catch (e) {
      item.row = null;
      item.err = e && e.name === 'PermanentDataError' ? e : Object.assign(
        new transform.PermanentDataError('Registro no transformable', 'TRANSFORM_ERROR'), { cause: e });
    }
    return item;
  }

  // ---------- auxiliares de base de datos (mejor esfuerzo) ----------

  async function bestEffort(conn, label, fn) {
    try {
      await fn();
      await conn.commit();
    } catch (e) {
      try { await conn.rollback(); } catch (_) { /* conserva el error original */ }
      log(label, describeError(e));
    }
  }

  async function logError(conn, item, reason) {
    await bestEffort(conn, 'sync_error_log_failed', () => conn.execute(SQL_ERROR_LOG, {
      source_table: item.table,
      item_key: JSON.stringify(item.keys),
      sequence_number: item.seq || '0',
      error_code: reason,
      error_message: reason,
    }));
  }

  async function updateControl(conn, table, appliedItems, applied, errored) {
    if (!applied && !errored) return;
    let max = '0';
    for (const it of appliedItems) if (sequence.compareSeq(it.seq, max) > 0) max = it.seq;
    await bestEffort(conn, 'sync_control_failed', () => conn.execute(SQL_CONTROL, {
      entity: ENTITY[table], last_seq: max, applied, errored,
    }));
  }

  // ---------- lote de DynamoDB Streams ----------

  /**
   * Procesa registros de stream. Devuelve { batchItemFailures }.
   * Convención: failIdx es el índice (en `items`) del primer registro que debe reintentarse.
   */
  async function processRecords(records, context) {
    const started = now();
    const byName = tableByName();
    const items = [];
    for (const rec of records || []) {
      const name = tableNameFromArn(rec && rec.eventSourceARN);
      const table = name ? byName[name] : null;
      if (!table) {
        log('record_discarded_unknown_table', { eventSourceARN: rec && rec.eventSourceARN ? String(rec.eventSourceARN) : null });
        continue;
      }
      items.push(buildItem(rec, table));
    }
    if (!items.length) return { batchItemFailures: [] };

    const table = items[0].table;
    const withRow = items.filter((i) => i.row);
    let failIdx = -1;
    let authFailed = false;
    let conn = null;
    const applied = [];
    let skippedStale = 0;
    const toDlq = items.filter((i) => i.err);
    const setFail = (idx) => { if (failIdx < 0 || idx < failIdx) failIdx = idx; };

    try {
      conn = await cm.getConnection();
    } catch (err) {
      const kind = errors.classify(err);
      authFailed = kind === errors.AUTH;
      log('replicator_connect_failed', Object.assign({ kind }, describeError(err)));
      if (withRow.length) setFail(items.indexOf(withRow[0]));
    }

    if (conn && withRow.length) {
      try {
        const st = await apply.applyBatch(conn, withRow.map((i) => i.row));
        applied.push(...withRow);
        skippedStale = st.skippedStale || 0;
      } catch (err) {
        const kind = errors.classify(err);
        if (kind === errors.PERMANENT_DB || kind === errors.PERMANENT_DATA) {
          // Ruta lenta: una transacción por registro para aislar el defectuoso.
          log('replicator_slow_path', { kind, ora: oraCodeOf(err) });
          for (const it of withRow) {
            if (remainingMs(context) < MIN_SLOW_PATH_MS) { setFail(items.indexOf(it)); break; }
            try {
              const r = await apply.applyOne(conn, it.row);
              applied.push(it);
              if (r && r.stale) skippedStale++;
            } catch (e1) {
              const k1 = errors.classify(e1);
              if (k1 === errors.PERMANENT_DB || k1 === errors.PERMANENT_DATA) {
                it.err = Object.assign(new Error('DB'), { code: reasonOf(e1, 'PERMANENT_DB') });
                toDlq.push(it);
              } else {
                authFailed = authFailed || k1 === errors.AUTH;
                log('replicator_apply_failed', Object.assign({ kind: k1 }, describeError(e1)));
                setFail(items.indexOf(it));
                await safeReset();
                conn = null;
                break;
              }
            }
          }
        } else {
          authFailed = kind === errors.AUTH;
          log('replicator_apply_failed', Object.assign({ kind }, describeError(err)));
          setFail(items.indexOf(withRow[0]));
          await safeReset();
          conn = null;
        }
      }
    }

    // DLQ: solo los registros anteriores al primer fallo (los demás se reintentan y se evalúan de nuevo).
    toDlq.sort((a, b) => items.indexOf(a) - items.indexOf(b));
    let errored = 0;
    for (const it of toDlq) {
      const idx = items.indexOf(it);
      if (failIdx >= 0 && idx >= failIdx) continue;
      const reason = reasonOf(it.err, 'PERMANENT_DATA');
      try {
        await dlq.sendToDlq({
          type: 'RECORD', sourceTable: it.table, keys: it.keys, sequenceNumber: it.seq, reasonCode: reason, attempts: 1,
        }, {
          sqs: getSqs(), queueUrl: env.SYNC_DLQ_URL, SendMessageCommand: sqsLib().SendMessageCommand,
        });
      } catch (e) {
        log('dlq_send_failed', describeError(e));
        setFail(idx);
        break;
      }
      errored++;
      if (conn) await logError(conn, it, reason);
      log('record_sent_to_dlq', { table: it.table, reason });
    }

    const effective = applied.filter((i) => failIdx < 0 || items.indexOf(i) < failIdx);
    if (conn) await updateControl(conn, table, effective, effective.length, errored);

    const t = now();
    const lag = effective.reduce((mx, i) => (i.eventAt == null ? mx : Math.max(mx, (t - i.eventAt) / 1000)), 0);
    const failedCount = (failIdx < 0 ? 0 : items.length - failIdx) + errored;
    metrics.emitMetrics({
      RecordsApplied: effective.length,
      RecordsSkippedStale: skippedStale,
      RecordsFailed: failedCount,
      BatchDurationMs: t - started,
      ReplicationLagSeconds: Math.max(0, lag),
    }, { table });
    if (authFailed) metrics.emitMetrics({ AuthFailures: 1 }, { table });

    return { batchItemFailures: failIdx < 0 ? [] : [{ itemIdentifier: items[failIdx].seq }] };
  }

  async function safeReset() {
    try { if (typeof cm.reset === 'function') await cm.reset(); } catch (_) { /* conexión ya descartada */ }
  }

  // ---------- REPLAY_DLQ ----------

  async function replayRecordMessage(conn, body) {
    const table = body.sourceTable;
    const fields = KEY_FIELDS[table];
    if (!fields || !fields.every((f) => body.keys && typeof body.keys[f] === 'string' && body.keys[f])) {
      return { outcome: 'invalid' };
    }
    const tableName = env[TABLE_ENV[table]];
    if (!tableName) return { outcome: 'invalid' };
    const { marshall, unmarshall } = util();
    const keys = {};
    for (const f of fields) keys[f] = body.keys[f];
    const { GetItemCommand } = ddbLib();
    const res = await getDdb().send(new GetItemCommand({ TableName: tableName, Key: marshall(keys), ConsistentRead: true }));
    const seq = /^\d{1,40}$/.test(String(body.sequenceNumber || '')) ? String(body.sequenceNumber) : '0';
    let row;
    if (res && res.Item) {
      row = transform.toRows(table, unmarshall(res.Item), { seq, eventAt: new Date(now()), isDeleted: false });
    } else {
      try {
        row = transform.toRows(table, keys, { seq, eventAt: new Date(now()), isDeleted: true });
      } catch (e) {
        return { outcome: 'unapplicable' }; // sin imagen no se puede construir el tombstone: se deja en la cola
      }
    }
    await apply.applyOne(conn, row);
    return { outcome: 'applied', table, keys };
  }

  async function readStreamRange(info) {
    const { GetShardIteratorCommand, GetRecordsCommand } = streamsLib();
    const streams = getStreams();
    const it = await streams.send(new GetShardIteratorCommand({
      StreamArn: info.streamArn,
      ShardId: info.shardId,
      ShardIteratorType: 'AT_SEQUENCE_NUMBER',
      SequenceNumber: info.startSequenceNumber,
    }));
    const out = [];
    let iterator = it && it.ShardIterator;
    for (let page = 0; iterator && page < MAX_STREAM_PAGES; page++) {
      const r = await streams.send(new GetRecordsCommand({ ShardIterator: iterator, Limit: 100 }));
      const recs = (r && r.Records) || [];
      let done = false;
      for (const rec of recs) {
        if (sequence.compareSeq(rec.dynamodb.SequenceNumber, info.endSequenceNumber) > 0) { done = true; break; }
        out.push(Object.assign({}, rec, { eventSourceARN: info.streamArn }));
      }
      if (done || !recs.length) break;
      iterator = r.NextShardIterator;
    }
    return out;
  }

  async function replayDlq(event, context) {
    const max = Math.min(100, Math.max(1, parseInt(event.max, 10) || 10));
    const url = env.SYNC_DLQ_URL;
    const summary = { ok: true, received: 0, applied: 0, deleted: 0, left: 0 };
    if (!url) return { ok: false, error: 'DLQ no configurada (SYNC_DLQ_URL)' };
    let conn;
    try {
      conn = await cm.getConnection();
    } catch (err) {
      log('replay_connect_failed', describeError(err));
      return { ok: false, error: 'No se pudo conectar a Oracle', ora: oraCodeOf(err) };
    }
    const { ReceiveMessageCommand, DeleteMessageCommand } = sqsLib();
    const sqs = getSqs();
    const remove = async (m) => {
      await sqs.send(new DeleteMessageCommand({ QueueUrl: url, ReceiptHandle: m.ReceiptHandle }));
      summary.deleted++;
    };

    outer:
    while (summary.received < max && remainingMs(context) > 5000) {
      const res = await sqs.send(new ReceiveMessageCommand({
        QueueUrl: url, MaxNumberOfMessages: Math.min(10, max - summary.received), WaitTimeSeconds: 0, VisibilityTimeout: 120,
      }));
      const msgs = (res && res.Messages) || [];
      if (!msgs.length) break;
      for (const m of msgs) {
        summary.received++;
        let body;
        try { body = JSON.parse(m.Body); } catch (_) { body = null; }
        try {
          if (body && (body.type === 'BATCH_INFO' || body.DDBStreamBatchInfo)) {
            const b = body.DDBStreamBatchInfo || body;
            const info = {
              streamArn: b.streamArn, shardId: b.shardId,
              startSequenceNumber: b.startSequenceNumber, endSequenceNumber: b.endSequenceNumber,
            };
            let records;
            try {
              records = await readStreamRange(info);
            } catch (e) {
              // Rango expirado (más de 24 h) o inaccesible: el mensaje se conserva.
              log('replay_batch_range_unavailable', Object.assign({ advice: 'Ejecutar el Reconciler con repair' }, describeError(e)));
              summary.left++;
              continue;
            }
            const r = await processRecords(records, context);
            if (r.batchItemFailures.length) { summary.left++; continue; }
            summary.applied += records.length;
            await remove(m);
          } else if (body && body.type === 'RECORD') {
            const r = await replayRecordMessage(conn, body);
            if (r.outcome !== 'applied') { summary.left++; continue; }
            summary.applied++;
            await bestEffort(conn, 'sync_error_log_failed', () => conn.execute(SQL_ERROR_REPROCESSED, {
              source_table: r.table, item_key: JSON.stringify(r.keys),
            }));
            await remove(m);
          } else {
            summary.left++;
          }
        } catch (err) {
          const kind = errors.classify(err);
          log('replay_message_failed', Object.assign({ kind }, describeError(err)));
          summary.left++;
          if (kind === errors.TRANSIENT || kind === errors.AUTH) { await safeReset(); break outer; }
        }
      }
    }
    log('replay_dlq_done', summary);
    return summary;
  }

  // ---------- QUERY_PROBE (solo lectura) ----------

  async function queryProbe(event) {
    let conn;
    try {
      conn = await cm.getConnection();
    } catch (err) {
      log('probe_connect_failed', describeError(err));
      return { ok: false, error: 'No se pudo conectar a Oracle', ora: oraCodeOf(err) };
    }
    const lower = (row) => {
      const o = {};
      for (const k of Object.keys(row || {})) o[k.toLowerCase()] = row[k];
      return o;
    };
    const result = { ok: true, rows: { cases: [], sightings: [], history: [] } };
    const keys = (event && event.keys) || {};
    const opts = { outFormat: OUT_FORMAT_OBJECT };
    const run = async (table, binds) => {
      const r = await conn.execute(PROBE_SQL[table], binds, opts);
      for (const row of (r && r.rows) || []) result.rows[table].push(lower(row));
    };
    for (const id of (Array.isArray(keys.cases) ? keys.cases : []).slice(0, 50)) {
      if (typeof id === 'string') await run('cases', { k1: id });
    }
    for (const id of (Array.isArray(keys.sightings) ? keys.sightings : []).slice(0, 50)) {
      if (typeof id === 'string') await run('sightings', { k1: id });
    }
    for (const k of (Array.isArray(keys.history) ? keys.history : []).slice(0, 50)) {
      if (k && typeof k.caseId === 'string' && typeof k.ts === 'string') await run('history', { k1: k.caseId, k2: k.ts });
    }
    if (event && event.ownership) {
      const binds = {};
      const names = OWNERSHIP_TABLES.map((n, i) => { binds[`t${i}`] = n; return `:t${i}`; });
      const r = await conn.execute(
        `SELECT TABLE_NAME, OWNER FROM ALL_TABLES WHERE TABLE_NAME IN (${names.join(', ')})`, binds, opts);
      result.ownership = ((r && r.rows) || []).map((row) => {
        const o = lower(row);
        return { name: o.table_name, owner: o.owner };
      });
    }
    return result;
  }

  // ---------- punto de entrada ----------

  async function handler(event, context) {
    try {
      if (event && Array.isArray(event.Records)) {
        try {
          return await processRecords(event.Records, context);
        } catch (err) {
          // Falla segura: ante un error inesperado se reintenta desde el primer registro.
          log('replicator_unexpected_error', describeError(err));
          const first = event.Records.find((r) => r && r.dynamodb && r.dynamodb.SequenceNumber);
          return { batchItemFailures: first ? [{ itemIdentifier: String(first.dynamodb.SequenceNumber) }] : [] };
        }
      }
      if (event && event.action === 'REPLAY_DLQ') return await replayDlq(event, context);
      if (event && event.action === 'QUERY_PROBE') return await queryProbe(event);
      return { ok: false, error: 'Acción no soportada' };
    } finally {
      try { await cm.closeIfNeeded(); } catch (_) { /* nada que cerrar */ }
    }
  }

  return handler;
}

exports.createHandler = createHandler;
exports.handler = createHandler();
