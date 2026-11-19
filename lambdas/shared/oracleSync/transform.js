'use strict';
// Transformación pura DynamoDB -> filas Oracle. Sin AWS, sin oracledb, sin E/S.
// Entrada: ítem ya deserializado con unmarshall. Salida: filas con nombres de columna en MAYÚSCULAS.

const crypto = require('crypto');

// Claves secretas que nunca deben llegar a Oracle (en ningún nivel del documento).
const SECRET_KEYS = new Set(['caseToken', 'codeHash', 'tokenHash']);

const TABLES = ['cases', 'sightings', 'history'];

class PermanentDataError extends Error {
  constructor(message, code) {
    super(message);
    this.name = 'PermanentDataError';
    this.code = code || 'PERMANENT_DATA';
  }
}

const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

// ---------- sanitizeItem / normalize / docHash ----------

// Copia profunda en JSON puro, sin claves secretas, sin undefined; conjuntos -> arreglo, binarios -> base64.
function sanitizeValue(v) {
  if (v === undefined || typeof v === 'function' || typeof v === 'symbol') return undefined;
  if (v === null) return null;
  if (typeof v === 'bigint') return Number(v);
  if (typeof v === 'number') return Number.isFinite(v) ? v : null;
  if (typeof v === 'string' || typeof v === 'boolean') return v;
  if (v instanceof Date) return v.toISOString();
  if (v instanceof Set) return Array.from(v).map(sanitizeValue).filter((x) => x !== undefined);
  if (v instanceof Uint8Array) return Buffer.from(v).toString('base64');
  if (Array.isArray(v)) return v.map((x) => { const s = sanitizeValue(x); return s === undefined ? null : s; });
  if (typeof v === 'object') {
    const out = {};
    for (const k of Object.keys(v)) {
      if (SECRET_KEYS.has(k)) continue;
      const s = sanitizeValue(v[k]);
      if (s !== undefined) out[k] = s;
    }
    return out;
  }
  return undefined;
}

function sanitizeItem(item) {
  const s = sanitizeValue(item);
  return isObj(s) ? s : {};
}

// JSON determinista: claves ordenadas en todos los niveles.
function stable(v) {
  if (Array.isArray(v)) return `[${v.map(stable).join(',')}]`;
  if (isObj(v)) {
    return `{${Object.keys(v).sort().map((k) => `${JSON.stringify(k)}:${stable(v[k])}`).join(',')}}`;
  }
  return JSON.stringify(v === undefined ? null : v);
}

function normalize(doc) {
  return stable(doc);
}

function docHash(item) {
  return crypto.createHash('sha256').update(normalize(sanitizeItem(item)), 'utf8').digest('hex');
}

function fromRawDoc(a, b) {
  const raw = b === undefined && !TABLES.includes(a) ? a : b;
  const parsed = typeof raw === 'string' ? JSON.parse(raw) : raw;
  return JSON.parse(JSON.stringify(parsed === undefined ? {} : parsed));
}

// ---------- conversiones de tipo ----------

function toDecimal(v) {
  if (typeof v === 'bigint') return v.toString();
  if (typeof v === 'string') return /^-?\d+(\.\d+)?([eE][+-]?\d+)?$/.test(v.trim()) ? v.trim() : null;
  if (typeof v !== 'number' || !Number.isFinite(v)) return null;
  const s = String(v);
  if (!/e/i.test(s)) return s;
  return v.toLocaleString('en-US', { useGrouping: false, maximumFractionDigits: 20 });
}

function toDate(v) {
  if (v instanceof Date) return Number.isNaN(v.getTime()) ? null : v;
  if (typeof v !== 'string' || v === '') return null;
  const t = Date.parse(v);
  return Number.isNaN(t) ? null : new Date(t);
}

function toYN(v) {
  if (v === true) return 'Y';
  if (v === false) return 'N';
  return null;
}

function toText(v) {
  if (typeof v === 'string') return v;
  if (typeof v === 'number' || typeof v === 'boolean' || typeof v === 'bigint') return String(v);
  return null;
}

function joinList(v, sep) {
  if (!Array.isArray(v)) return toText(v);
  const parts = v.map(toText).filter((x) => x !== null && x !== '');
  return parts.length ? parts.join(sep) : null;
}

function reqDate(v, name) {
  const d = toDate(v);
  if (!d) throw new PermanentDataError(`Fecha obligatoria inválida o ausente: ${name}`, 'INVALID_DATE');
  return d;
}

function reqText(v, name) {
  const t = toText(v);
  if (t === null || t === '') throw new PermanentDataError(`Atributo obligatorio ausente: ${name}`, 'MISSING_ATTRIBUTE');
  return t;
}

function keyText(v, name) {
  const t = typeof v === 'string' ? v : (typeof v === 'number' ? String(v) : null);
  if (t === null || t === '') throw new PermanentDataError(`Falta la clave primaria: ${name}`, 'MISSING_KEY');
  return t;
}

// ---------- toRows ----------

function control(doc, opts, rawDoc, hash) {
  const o = opts || {};
  const isDeleted = o.isDeleted === true;
  const eventAt = o.eventAt === undefined || o.eventAt === null ? null : toDate(o.eventAt);
  return {
    RAW_DOC: rawDoc,
    DOC_HASH: hash,
    LAST_SEQ: o.seq === undefined || o.seq === null ? '0' : String(o.seq),
    SOURCE_EVENT_AT: eventAt,
    IS_DELETED: isDeleted ? 'Y' : 'N',
    DELETED_AT: isDeleted ? eventAt : null,
  };
}

function casesRows(item, rawDoc, hash, opts) {
  const caseId = keyText(item.caseId, 'caseId');
  const p = isObj(item.person) ? item.person : {};
  const ph = isObj(item.physical) ? item.physical : {};
  const d = isObj(item.disappearance) ? item.disappearance : {};
  const loc = isObj(d.location) ? d.location : {};
  const m = isObj(item.medical) ? item.medical : {};
  const l = isObj(item.legal) ? item.legal : {};
  const c = isObj(item.complainant) ? item.complainant : {};
  const media = isObj(item.media) ? item.media : {};
  const pub = isObj(item.publishResults) ? item.publishResults : {};
  const ctl = control(item, opts, rawDoc, hash);
  const isDeleted = ctl.IS_DELETED;
  const deletedAt = ctl.DELETED_AT;

  const main = {
    CASE_ID: caseId,
    STATUS: reqText(item.status, 'status'),
    OWNER_SUB: toText(item.ownerSub),
    CREATED_AT: reqDate(item.createdAt, 'createdAt'),
    UPDATED_AT: toDate(item.updatedAt),
    PERSON_FULL_NAME: toText(p.fullName),
    PERSON_NICKNAMES: joinList(p.nicknames, '; '),
    PERSON_AGE: toDecimal(p.age),
    PERSON_BIRTH_DATE: toText(p.birthDate),
    PERSON_GENDER: toText(p.gender),
    PERSON_NATIONALITY: toText(p.nationality),
    PERSON_LANGUAGES: joinList(p.languages, '; '),
    PHYS_HEIGHT_CM: toDecimal(ph.heightCm),
    PHYS_BUILD: toText(ph.build),
    PHYS_HAIR: toText(ph.hair),
    PHYS_FACIAL_FEATURES: toText(ph.facialFeatures),
    PHYS_SKIN_TONE: toText(ph.skinTone),
    PHYS_MARKS: joinList(ph.distinguishingMarks, '; '),
    DISAPP_LAST_SEEN_AT: toDate(d.lastSeenAt),
    DISAPP_LAT: toDecimal(loc.lat),
    DISAPP_LON: toDecimal(loc.lon),
    DISAPP_ADDRESS: toText(loc.address),
    DISAPP_CLOTHING: toText(d.clothing),
    DISAPP_CIRCUMSTANCES: toText(d.circumstances),
    MED_NEEDS_URGENT_MEDICATION: toYN(m.needsUrgentMedication),
    MED_MEDICATION_DETAILS: toText(m.medicationDetails),
    MED_PHYSICAL_DISABILITIES: toText(m.physicalDisabilities),
    MED_COGNITIVE_CONDITIONS: toText(m.cognitiveConditions),
    MED_NOTES: toText(m.notes),
    LEGAL_POLICE_REPORT_STATUS: toText(l.policeReportStatus),
    LEGAL_OFFICIAL_CASE_NUMBER: toText(l.officialCaseNumber),
    COMPLAINANT_NAME: toText(c.fullName),
    COMPLAINANT_PHONE: toText(c.phone),
    COMPLAINANT_EMAIL: toText(c.email),
    ...ctl,
  };

  const mediaRows = [];
  if (typeof media.mainPhotoKey === 'string' && media.mainPhotoKey !== '') {
    mediaRows.push({ CASE_ID: caseId, KIND: 'MAIN', POSITION: 0, S3_KEY: media.mainPhotoKey, IS_DELETED: isDeleted, DELETED_AT: deletedAt });
  }
  (Array.isArray(media.secondaryKeys) ? media.secondaryKeys : []).forEach((k, i) => {
    if (typeof k === 'string' && k !== '') {
      mediaRows.push({ CASE_ID: caseId, KIND: 'SECONDARY', POSITION: i, S3_KEY: k, IS_DELETED: isDeleted, DELETED_AT: deletedAt });
    }
  });

  const pubRows = Object.keys(pub).sort().filter((ch) => isObj(pub[ch])).map((ch) => {
    const r = pub[ch];
    return {
      CASE_ID: caseId,
      CHANNEL: ch,
      STATUS: toText(r.status),
      ATTEMPTED_AT: toDate(r.attemptedAt),
      REASON: toText(r.reason),
      RAW_DOC: r,
      IS_DELETED: isDeleted,
      DELETED_AT: deletedAt,
    };
  });

  return { key: { caseId }, main, children: { CASE_MEDIA: mediaRows, CASE_PUBLISH_RESULTS: pubRows } };
}

function sightingsRows(item, rawDoc, hash, opts) {
  const sightingId = keyText(item.sightingId, 'sightingId');
  const loc = isObj(item.location) ? item.location : {};
  const rep = isObj(item.reporter) ? item.reporter : {};
  const ctl = control(item, opts, rawDoc, hash);
  const main = {
    SIGHTING_ID: sightingId,
    CASE_ID: reqText(item.caseId, 'caseId'),
    REPORTER_SUB: toText(item.reporterSub),
    CREATED_AT: reqDate(item.createdAt, 'createdAt'),
    SEEN_AT: toDate(item.seenAt),
    LOC_LAT: toDecimal(loc.lat),
    LOC_LON: toDecimal(loc.lon),
    LOC_ADDRESS: toText(loc.address),
    DESCRIPTION: toText(item.description),
    REPORTER_NAME: toText(rep.name),
    REPORTER_EMAIL: toText(rep.email),
    REPORTER_PHONE: toText(rep.phone),
    MATCH_SCORE: toDecimal(item.matchScore),
    MATCH_THRESHOLD: toDecimal(item.matchThreshold),
    LIKELY_MATCH: toYN(item.likelyMatch),
    ...ctl,
  };
  const mediaRows = [];
  (Array.isArray(item.mediaKeys) ? item.mediaKeys : []).forEach((k, i) => {
    if (typeof k === 'string' && k !== '') mediaRows.push({ SIGHTING_ID: sightingId, POSITION: i, S3_KEY: k });
  });
  return { key: { sightingId }, main, children: { SIGHTING_MEDIA: mediaRows } };
}

function historyRows(item, rawDoc, hash, opts) {
  const caseId = keyText(item.caseId, 'caseId');
  const ts = keyText(item.ts, 'ts');
  const main = {
    CASE_ID: caseId,
    TS: ts,
    EVENT_TYPE: toText(item.type),
    BY_SUB: toText(item.by),
    TO_STATUS: toText(item.toStatus),
    NOTE: toText(item.note),
    ...control(item, opts, rawDoc, hash),
  };
  return { key: { caseId, ts }, main, children: {} };
}

// toRows(table, item, { seq, eventAt, isDeleted })
function toRows(table, item, opts) {
  if (!TABLES.includes(table)) throw new PermanentDataError(`Tabla de origen desconocida: ${String(table)}`, 'UNKNOWN_TABLE');
  if (!isObj(item)) throw new PermanentDataError('El ítem no es un objeto', 'INVALID_ITEM');
  const rawDoc = sanitizeItem(item);
  const hash = docHash(item);
  const build = table === 'cases' ? casesRows : (table === 'sightings' ? sightingsRows : historyRows);
  const r = build(rawDoc, rawDoc, hash, opts);
  return { table, key: r.key, main: r.main, children: r.children, rawDoc, docHash: hash };
}

module.exports = {
  toRows, fromRawDoc, sanitizeItem, normalize, docHash, PermanentDataError, SECRET_KEYS, TABLES,
};
