'use strict';
const { HttpError } = require('./http');

const STATUSES = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];
const POLICE_REPORT_STATES = ['NO_REPORTADO', 'EN_TRAMITE', 'REGISTRADO'];
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
// E.164: "+", first digit 1-9, 8 to 15 digits in total.
const PHONE_RE = /^\+[1-9][0-9]{7,14}$/;
const FUTURE_TOLERANCE_MS = 5 * 60 * 1000;
// Country_Code: ISO 3166-1 alpha-2, two uppercase letters. Case is normalized at the route edge, not here.
const COUNTRY_RE = /^[A-Z]{2}$/;

const isStr = (v) => typeof v === 'string';
// Required string: trimmed length within [min, max].
const str = (v, min = 1, max = 500) => isStr(v) && v.trim().length >= min && v.trim().length <= max;
// Optional string: absent (undefined/null) or a string of at most max characters.
const absent = (v) => v === undefined || v === null;
const optStr = (v, max = 500) => absent(v) || (isStr(v) && v.trim().length <= max);
const validDate = (v) => isStr(v) && v.trim() !== '' && !Number.isNaN(Date.parse(v));
const num = (v, min, max) => typeof v === 'number' && Number.isFinite(v) && v >= min && v <= max;
const int = (v, min, max) => Number.isInteger(v) && v >= min && v <= max;
const clean = (v) => (isStr(v) ? v.trim() : v);
const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
const validEmail = (v) => isStr(v) && v.length <= 254 && EMAIL_RE.test(v);
const validPhone = (v) => isStr(v) && PHONE_RE.test(v);
const isCountryCode = (v) => isStr(v) && COUNTRY_RE.test(v);

function checkCountry(v, path, e) {
  if (absent(v)) return;
  if (!isCountryCode(v)) e.push(`${path} debe ser un código de país de 2 letras mayúsculas (ISO 3166-1 alpha-2)`);
}

// List of strings: absent or array of 0..maxItems strings, each minLen..maxLen characters.
function checkList(v, path, maxItems, minLen, maxLen, e) {
  if (absent(v)) return;
  if (!Array.isArray(v)) return e.push(`${path} debe ser una lista`);
  if (v.length > maxItems) e.push(`${path} admite como máximo ${maxItems} elementos`);
  v.forEach((x, i) => {
    if (!isStr(x) || x.trim().length < minLen || x.trim().length > maxLen) e.push(`${path}[${i}] debe tener entre ${minLen} y ${maxLen} caracteres`);
  });
}
const cleanList = (v) => (Array.isArray(v) ? v.filter(isStr).map(clean) : []);

function checkOpt(v, path, max, e, min = 0) {
  if (absent(v)) return;
  if (!isStr(v) || v.trim().length > max || v.trim().length < min) e.push(`${path} debe tener entre ${min} y ${max} caracteres`);
}

function validateLocation(loc, errors, path, addressMax, addressMin = 0) {
  if (!loc || typeof loc !== 'object' || Array.isArray(loc)) return errors.push(`${path} requerido`);
  if (!num(loc.lat, -90, 90)) errors.push(`${path}.lat debe estar entre -90 y 90`);
  if (!num(loc.lon, -180, 180)) errors.push(`${path}.lon debe estar entre -180 y 180`);
  if (addressMin > 0) {
    if (!str(loc.address, addressMin, addressMax)) errors.push(`${path}.address requerido (${addressMin}-${addressMax})`);
  } else checkOpt(loc.address, `${path}.address`, addressMax, errors);
}

function validateCase(b) {
  const e = [];
  const body = obj(b);
  const p = obj(body.person), ph = obj(body.physical), d = obj(body.disappearance);
  const m = obj(body.medical), l = obj(body.legal), c = obj(body.complainant);

  checkCountry(body.country, 'country', e);

  // Identification (1.2)
  if (!str(p.fullName, 1, 200)) e.push('person.fullName requerido (1-200)');
  checkList(p.nicknames, 'person.nicknames', 10, 1, 100, e);
  if (!int(p.age, 0, 120)) e.push('person.age debe ser entero 0-120');
  if (!absent(p.birthDate) && !validDate(p.birthDate)) e.push('person.birthDate inválida');
  if (!str(p.gender, 1, 40)) e.push('person.gender requerido (1-40)');
  checkOpt(p.nationality, 'person.nationality', 100, e, 1);
  checkList(p.languages, 'person.languages', 10, 1, 50, e);

  // Physical traits (1.3)
  if (!absent(ph.heightCm) && !int(ph.heightCm, 20, 260)) e.push('physical.heightCm debe ser entero 20-260');
  ['build', 'hair', 'facialFeatures', 'skinTone'].forEach((k) => checkOpt(ph[k], `physical.${k}`, 500, e));
  checkList(ph.distinguishingMarks, 'physical.distinguishingMarks', 30, 0, 500, e);

  // Disappearance (1.4, 1.9, 1.10)
  if (!validDate(d.lastSeenAt)) e.push('disappearance.lastSeenAt requerida (ISO 8601)');
  else if (Date.parse(d.lastSeenAt) > Date.now() + FUTURE_TOLERANCE_MS) e.push('disappearance.lastSeenAt no puede ser futura');
  validateLocation(d.location, e, 'disappearance.location', 500, 1);
  if (!str(d.clothing, 1, 1000)) e.push('disappearance.clothing requerido (1-1000)');
  checkOpt(d.circumstances, 'disappearance.circumstances', 2000, e);

  // Medical (1.5)
  if (!absent(m.needsUrgentMedication) && typeof m.needsUrgentMedication !== 'boolean') e.push('medical.needsUrgentMedication debe ser booleano');
  checkOpt(m.medicationDetails, 'medical.medicationDetails', 1000, e);
  checkOpt(m.physicalDisabilities, 'medical.physicalDisabilities', 1000, e);
  checkOpt(m.cognitiveConditions, 'medical.cognitiveConditions', 1000, e);
  checkOpt(m.notes, 'medical.notes', 2000, e);

  // Legal and contact (1.6, 1.11, 1.12)
  if (!absent(l.policeReportStatus) && !POLICE_REPORT_STATES.includes(l.policeReportStatus)) {
    e.push(`legal.policeReportStatus debe ser uno de ${POLICE_REPORT_STATES.join(', ')}`);
  }
  checkOpt(l.officialCaseNumber, 'legal.officialCaseNumber', 50, e);
  if (!str(c.fullName, 1, 200)) e.push('complainant.fullName requerido (1-200)');
  if (!validPhone(c.phone)) e.push('complainant.phone inválido (formato E.164, ej. +50255512345)');
  if (!validEmail(c.email)) e.push('complainant.email inválido (máximo 254 caracteres)');

  if (e.length) throw new HttpError(400, 'Validación fallida', e);

  const result = {
    person: {
      fullName: clean(p.fullName), nicknames: cleanList(p.nicknames), age: p.age, birthDate: optClean(p.birthDate),
      gender: clean(p.gender), nationality: optClean(p.nationality), languages: cleanList(p.languages),
    },
    physical: {
      heightCm: ph.heightCm, build: optClean(ph.build), hair: optClean(ph.hair), facialFeatures: optClean(ph.facialFeatures),
      skinTone: optClean(ph.skinTone), distinguishingMarks: cleanList(ph.distinguishingMarks),
    },
    disappearance: {
      lastSeenAt: new Date(d.lastSeenAt).toISOString(),
      location: { lat: d.location.lat, lon: d.location.lon, address: clean(d.location.address) },
      clothing: clean(d.clothing), circumstances: optClean(d.circumstances),
    },
    medical: {
      needsUrgentMedication: !!m.needsUrgentMedication, medicationDetails: optClean(m.medicationDetails),
      physicalDisabilities: optClean(m.physicalDisabilities), cognitiveConditions: optClean(m.cognitiveConditions),
      notes: optClean(m.notes),
    },
    legal: {
      policeReportStatus: l.policeReportStatus || 'NO_REPORTADO', officialCaseNumber: optClean(l.officialCaseNumber),
      complainantWhatsappVerified: false, // set only by the handler from the Case_Token, never from the payload
    },
    complainant: { fullName: clean(c.fullName), phone: c.phone, email: clean(c.email).toLowerCase() },
  };
  // Only present when valid; never defaulted (legacy cases have no country).
  if (isCountryCode(body.country)) result.country = body.country;
  return result;
}

function optClean(v) { return isStr(v) && v.trim() ? v.trim() : undefined; }

function validateSighting(b, userSub) {
  const e = [];
  const body = obj(b);
  const r = obj(body.reporter);
  validateLocation(body.location, e, 'location', 300);
  if (!str(body.description, 5, 3000)) e.push('description requerida (5-3000)');
  if (!validEmail(r.email)) e.push('reporter.email inválido (máximo 254 caracteres)');
  if (!validPhone(r.phone)) e.push('reporter.phone inválido (formato E.164)');
  checkOpt(r.name, 'reporter.name', 100, e);
  if (!absent(body.seenAt)) {
    if (!validDate(body.seenAt)) e.push('seenAt inválida');
    else if (Date.parse(body.seenAt) > Date.now()) e.push('seenAt no puede ser futura');
  }
  const keys = Array.isArray(body.mediaKeys) ? body.mediaKeys : [];
  if (keys.length < 1 || keys.length > 10) e.push('mediaKeys debe tener entre 1 y 10 elementos');
  const prefix = `sightings/pending/${userSub}/`;
  keys.forEach((k, i) => {
    if (!isStr(k) || !k.startsWith(prefix) || k.includes('..')) e.push(`mediaKeys[${i}] no permitida`);
  });
  if (e.length) throw new HttpError(400, 'Validación fallida', e);
  const loc = body.location;
  return {
    location: { lat: loc.lat, lon: loc.lon, address: optClean(loc.address) },
    description: clean(body.description), seenAt: body.seenAt ? new Date(body.seenAt).toISOString() : new Date().toISOString(),
    reporter: { email: clean(r.email).toLowerCase(), phone: r.phone, name: optClean(r.name) }, mediaKeys: keys,
  };
}

function validateStatusChange(b) {
  const body = obj(b);
  const e = [];
  if (!STATUSES.includes(body.status)) e.push(`status debe ser uno de ${STATUSES.join(', ')}`);
  if (!absent(body.note) && (!isStr(body.note) || body.note.length > 1000)) e.push('note demasiado larga (máximo 1000)');
  if (e.length) throw new HttpError(400, 'Validación fallida', e);
  return { status: body.status, note: optClean(body.note) };
}

module.exports = {
  STATUSES, POLICE_REPORT_STATES, PHONE_RE, validateCase, validateSighting, validateStatusChange, str, EMAIL_RE, isCountryCode,
};
