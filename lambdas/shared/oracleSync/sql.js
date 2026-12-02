'use strict';
// Sentencias SQL con identificador y bind variables con nombre (minúsculas = nombre de columna).
// Sin E/S. Las columnas coinciden con las filas producidas por transform.toRows.

const CONTROL = ['RAW_DOC', 'DOC_HASH', 'SOURCE_EVENT_AT', 'IS_DELETED', 'DELETED_AT'];

const MAIN = {
  cases: {
    table: 'CASES',
    keys: ['CASE_ID'],
    cols: [
      'STATUS', 'OWNER_SUB', 'CREATED_AT', 'UPDATED_AT', 'PERSON_FULL_NAME', 'PERSON_NICKNAMES', 'PERSON_AGE',
      'PERSON_BIRTH_DATE', 'PERSON_GENDER', 'PERSON_NATIONALITY', 'PERSON_LANGUAGES', 'PHYS_HEIGHT_CM',
      'PHYS_BUILD', 'PHYS_HAIR', 'PHYS_FACIAL_FEATURES', 'PHYS_SKIN_TONE', 'PHYS_MARKS', 'DISAPP_LAST_SEEN_AT',
      'DISAPP_LAT', 'DISAPP_LON', 'DISAPP_ADDRESS', 'DISAPP_CLOTHING', 'DISAPP_CIRCUMSTANCES',
      'MED_NEEDS_URGENT_MEDICATION', 'MED_MEDICATION_DETAILS', 'MED_PHYSICAL_DISABILITIES',
      'MED_COGNITIVE_CONDITIONS', 'MED_NOTES', 'LEGAL_POLICE_REPORT_STATUS', 'LEGAL_OFFICIAL_CASE_NUMBER',
      'COMPLAINANT_NAME', 'COMPLAINANT_PHONE', 'COMPLAINANT_EMAIL',
    ].concat(CONTROL),
  },
  sightings: {
    table: 'SIGHTINGS',
    keys: ['SIGHTING_ID'],
    cols: [
      'CASE_ID', 'REPORTER_SUB', 'CREATED_AT', 'SEEN_AT', 'LOC_LAT', 'LOC_LON', 'LOC_ADDRESS', 'DESCRIPTION',
      'REPORTER_NAME', 'REPORTER_EMAIL', 'REPORTER_PHONE', 'MATCH_SCORE', 'MATCH_THRESHOLD', 'LIKELY_MATCH',
    ].concat(CONTROL),
  },
  history: {
    table: 'CASE_HISTORY',
    keys: ['CASE_ID', 'TS'],
    cols: ['EVENT_TYPE', 'BY_SUB', 'TO_STATUS', 'NOTE'].concat(CONTROL),
  },
};

const CHILD = {
  CASE_MEDIA: { keys: ['CASE_ID', 'KIND', 'POSITION'], cols: ['S3_KEY', 'IS_DELETED', 'DELETED_AT'], parent: ['CASE_ID'], soft: true },
  CASE_PUBLISH_RESULTS: {
    keys: ['CASE_ID', 'CHANNEL'],
    cols: ['STATUS', 'ATTEMPTED_AT', 'REASON', 'RAW_DOC', 'IS_DELETED', 'DELETED_AT'],
    parent: ['CASE_ID'],
    soft: true,
  },
  SIGHTING_MEDIA: { keys: ['SIGHTING_ID', 'POSITION'], cols: ['S3_KEY'], parent: ['SIGHTING_ID'], soft: false },
};

const b = (c) => `:${c.toLowerCase()}`;

function buildMerge(def, force) {
  const on = def.keys.map((k) => `t.${k} = s.${k}`).join(' AND ');
  const srcKeys = def.keys.map((k) => `${b(k)} AS ${k}`).join(', ');
  const sets = def.cols.map((c) => `t.${c} = ${b(c)}`)
    .concat('t.SYNCED_AT = SYSTIMESTAMP')
    .concat(force ? 't.LAST_SEQ = GREATEST(t.LAST_SEQ, s.LAST_SEQ)' : 't.LAST_SEQ = s.LAST_SEQ');
  const insCols = def.keys.concat(def.cols, ['LAST_SEQ', 'SYNCED_AT']);
  const insVals = def.keys.map((k) => `s.${k}`).concat(def.cols.map(b), ['s.LAST_SEQ', 'SYSTIMESTAMP']);
  return [
    `MERGE INTO ${def.table} t`,
    `USING (SELECT ${srcKeys}, TO_NUMBER(:last_seq) AS LAST_SEQ FROM dual) s`,
    `ON (${on})`,
    `WHEN MATCHED THEN UPDATE SET ${sets.join(', ')}${force ? '' : ' WHERE t.LAST_SEQ < s.LAST_SEQ'}`,
    `WHEN NOT MATCHED THEN INSERT (${insCols.join(', ')}) VALUES (${insVals.join(', ')})`,
  ].join('\n');
}

// STATEMENTS: id -> texto SQL
const STATEMENTS = {};
// META: id -> descriptor que usan los dobles de prueba
const META = {};

function add(id, text, meta) {
  STATEMENTS[id] = text;
  META[id] = Object.assign({ id }, meta);
}

for (const def of Object.values(MAIN)) {
  add(`MERGE_${def.table}`, buildMerge(def, false), { op: 'MERGE', table: def.table, keys: def.keys, force: false });
  add(`MERGE_${def.table}_FORCE`, buildMerge(def, true), { op: 'MERGE', table: def.table, keys: def.keys, force: true });
}

for (const [name, def] of Object.entries(CHILD)) {
  const where = def.parent.map((k) => `${k} = ${b(k)}`).join(' AND ');
  add(`DELETE_${name}`, `DELETE FROM ${name} WHERE ${where}`, { op: 'DELETE_CHILDREN', table: name, parent: def.parent });
  const cols = def.keys.concat(def.cols);
  add(`INSERT_${name}`, `INSERT INTO ${name} (${cols.join(', ')}) VALUES (${cols.map(b).join(', ')})`,
    { op: 'INSERT_CHILD', table: name, keys: def.keys });
  if (def.soft) {
    add(`TOMBSTONE_${name}`,
      `UPDATE ${name} SET IS_DELETED = 'Y', DELETED_AT = :deleted_at WHERE ${where}`,
      { op: 'TOMBSTONE_CHILDREN', table: name, parent: def.parent });
  }
}

const ID_BY_TEXT = new Map(Object.entries(STATEMENTS).map(([id, text]) => [text, id]));

const MAIN_BY_SOURCE = { cases: 'CASES', sightings: 'SIGHTINGS', history: 'CASE_HISTORY' };
const CHILD_TABLES_BY_SOURCE = {
  cases: ['CASE_MEDIA', 'CASE_PUBLISH_RESULTS'],
  sightings: ['SIGHTING_MEDIA'],
  history: [],
};

function mergeId(source, mode) {
  const t = MAIN_BY_SOURCE[source];
  if (!t) throw new Error(`Tabla de origen desconocida: ${String(source)}`);
  return `MERGE_${t}${mode === 'FORCE' ? '_FORCE' : ''}`;
}

function getStatement(id) {
  const text = STATEMENTS[id];
  if (!text) throw new Error(`Sentencia desconocida: ${String(id)}`);
  return text;
}

function idOf(text) { return ID_BY_TEXT.get(text); }

// node-oracledb no acepta objetos JS sin tipo como bind (NJS-044): los documentos (RAW_DOC) viajan como texto JSON
// y Oracle los convierte al tipo JSON de la columna. Date, Buffer, texto, números y null pasan sin cambios.
function bindValue(v) {
  if (v === null || v === undefined || v instanceof Date || Buffer.isBuffer(v)) return v;
  if (typeof v === 'object') return JSON.stringify(v);
  return v;
}
// Fila de transform -> binds con nombre en minúsculas. Las claves de transform ya están en MAYÚSCULAS.
function toBinds(row, extra) {
  const out = {};
  for (const k of Object.keys(row)) out[k.toLowerCase()] = bindValue(row[k]);
  return Object.assign(out, extra || {});
}

// --- Consultas de solo lectura del monitor de sincronización (admin). ---
// Solo se interpolan banderas de forma (hasCursor/hasStatus/hasState); todos los valores van por bind variables.
function sqlSyncStatus() {
  return [
    'SELECT ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, ROWS_ERRORED,',
    '       LAST_RECONCILE_AT, LAST_RECONCILE_SUMMARY, PENDING_ERRORS',
    '  FROM V_SYNC_STATUS',
    ' ORDER BY ENTITY',
  ].join('\n');
}

function sqlSyncCases({ hasCursor = false, hasStatus = false } = {}) {
  return [
    'SELECT CASE_ID, STATUS, PERSON_FULL_NAME, CREATED_AT,',
    '       SIGHTINGS_COUNT, LIKELY_MATCH_COUNT, LAST_SIGHTING_AT',
    '  FROM V_CASE_SUMMARY',
    ' WHERE 1 = 1',
    hasStatus ? '   AND STATUS = :status' : null,
    hasCursor ? '   AND CASE_ID < :cursor' : null,
    ' ORDER BY CASE_ID DESC',
    ' FETCH NEXT :limit ROWS ONLY',
  ].filter(Boolean).join('\n');
}

function sqlSyncErrors({ hasCursor = false, hasState = false } = {}) {
  return [
    'SELECT ERROR_ID, SOURCE_TABLE, ITEM_KEY, ERROR_CODE, ERROR_MESSAGE, ATTEMPTS, CREATED_AT, STATE',
    '  FROM SYNC_ERROR_LOG',
    ' WHERE 1 = 1',
    hasState ? '   AND STATE = :state' : null,
    // Keyset sobre (CREATED_AT, ERROR_ID) DESC; el cursor es solo ERROR_ID, su CREATED_AT se resuelve en la subconsulta.
    hasCursor ? '   AND (CREATED_AT < (SELECT CREATED_AT FROM SYNC_ERROR_LOG WHERE ERROR_ID = :cursor)' : null,
    hasCursor ? '        OR (CREATED_AT = (SELECT CREATED_AT FROM SYNC_ERROR_LOG WHERE ERROR_ID = :cursor) AND ERROR_ID < :cursor))' : null,
    ' ORDER BY CREATED_AT DESC, ERROR_ID DESC',
    ' FETCH NEXT :limit ROWS ONLY',
  ].filter(Boolean).join('\n');
}

module.exports = { sqlSyncStatus, sqlSyncCases, sqlSyncErrors, STATEMENTS, META, MAIN, CHILD, MAIN_BY_SOURCE, CHILD_TABLES_BY_SOURCE, mergeId, getStatement, idOf, toBinds };
