'use strict';
// Clasificación de errores de la sincronización. Falla segura: lo desconocido es TRANSIENT.

const TRANSIENT = 'TRANSIENT';
const AUTH = 'AUTH';
const PERMANENT_DATA = 'PERMANENT_DATA';
const PERMANENT_DB = 'PERMANENT_DB';

const ORA_TRANSIENT = new Set([12170, 12541, 3113, 3114, 12514]);
const ORA_AUTH = new Set([1017, 28000]);
const ORA_PERMANENT_DB = new Set([12899, 1438, 2290, 1861, 40441]);
const NJS_TRANSIENT = new Set([40, 500]);
const NET_TRANSIENT = new Set(['ETIMEDOUT', 'ECONNRESET', 'ECONNREFUSED']);

function codesOf(err) {
  const out = { ora: null, njs: null, net: null };
  const text = [err.code, err.message].filter((x) => typeof x === 'string').join(' ');
  let m = /ORA-(\d{5})/.exec(text);
  if (m) out.ora = Number(m[1]);
  else if (Number.isInteger(err.errorNum) && err.errorNum > 0) out.ora = err.errorNum;
  m = /NJS-(\d{3})/.exec(text);
  if (m) out.njs = Number(m[1]);
  if (typeof err.code === 'string' && NET_TRANSIENT.has(err.code)) out.net = err.code;
  else {
    m = /\b(ETIMEDOUT|ECONNRESET|ECONNREFUSED)\b/.exec(text);
    if (m) out.net = m[1];
  }
  return out;
}

/** @returns {'TRANSIENT'|'AUTH'|'PERMANENT_DATA'|'PERMANENT_DB'} */
function classify(err) {
  if (!err || typeof err !== 'object') return TRANSIENT;
  if (err.name === 'PermanentDataError' || err.permanent === true) return PERMANENT_DATA;
  const { ora, njs, net } = codesOf(err);
  if (ora !== null) {
    if (ORA_AUTH.has(ora)) return AUTH;
    if (ORA_PERMANENT_DB.has(ora)) return PERMANENT_DB;
    if (ORA_TRANSIENT.has(ora)) return TRANSIENT;
  }
  if (njs !== null && NJS_TRANSIENT.has(njs)) return TRANSIENT;
  if (net) return TRANSIENT;
  return TRANSIENT;
}

module.exports = { classify, TRANSIENT, AUTH, PERMANENT_DATA, PERMANENT_DB };
