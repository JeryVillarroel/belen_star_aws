'use strict';
// Pure item <-> domain mapping and validation for the Content_Table (Req 19-21).
// No AWS SDK calls here: everything is a pure function so it can be property-tested.

const CATEGORIES = ['POLICE', 'EMERGENCY', 'CHILD_HELPLINE', 'EMOTIONAL_SUPPORT'];
const LANGS = ['es', 'en'];

// ISO 3166-1 alpha-2 officially assigned codes.
const ISO_COUNTRY_CODES = new Set((
  'AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ ' +
  'CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR ' +
  'GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP ' +
  'KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT ' +
  'MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW ' +
  'SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG ' +
  'UM US UY UZ VA VC VE VG VI VN VU WF WS YE YT ZA ZM ZW'
).split(' '));

const PHONE_RE = /^[0-9 +\-()]{3,20}$/;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const DATE_ONLY_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const DATE_TIME_RE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;

const isStr = (v) => typeof v === 'string';
const absent = (v) => v === undefined || v === null;
const nonEmpty = (v) => isStr(v) && v.trim().length > 0;
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

const isCountryCode = (v) => v === 'INTL' || (isStr(v) && ISO_COUNTRY_CODES.has(v));
const validPhone = (v) => isStr(v) && PHONE_RE.test(v);
const validEmail = (v) => isStr(v) && v.length <= 254 && EMAIL_RE.test(v);

function validHttpsUrl(v) {
  if (!isStr(v) || /\s/.test(v)) return false;
  try {
    const u = new URL(v);
    return u.protocol === 'https:' && u.hostname !== '';
  } catch {
    return false;
  }
}

// Valid ISO 8601 date (YYYY-MM-DD) or date-time with offset, not later than `now`.
function validPastIsoDate(v, now) {
  if (!isStr(v)) return false;
  const today = new Date(now);
  if (Number.isNaN(today.getTime())) return false;
  const m = DATE_ONLY_RE.exec(v);
  if (m) {
    const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
    if (d.getUTCFullYear() !== +m[1] || d.getUTCMonth() !== +m[2] - 1 || d.getUTCDate() !== +m[3]) return false;
    return v <= today.toISOString().slice(0, 10);
  }
  if (!DATE_TIME_RE.test(v)) return false;
  const t = Date.parse(v);
  return !Number.isNaN(t) && t <= today.getTime();
}

function contactKey(countryCode, category, contactId) {
  return { pk: `CONTACTS#${countryCode}`, sk: `${category}#${contactId}` };
}

const copyLangs = (o) => {
  const out = {};
  if (isObj(o)) for (const l of LANGS) if (isStr(o[l])) out[l] = o[l];
  return out;
};

// Domain contact -> DynamoDB item. `active` defaults to true.
function contactToItem(contact) {
  const c = contact || {};
  const item = {
    ...contactKey(c.countryCode, c.category, c.contactId),
    contactId: c.contactId,
    countryCode: c.countryCode,
    category: c.category,
    name: copyLangs(c.name),
    notes: copyLangs(c.notes),
    languages: Array.isArray(c.languages) ? [...c.languages] : [],
    tags: Array.isArray(c.tags) ? [...c.tags] : [],
    isExample: c.isExample === true,
    active: c.active === undefined ? true : c.active === true,
  };
  for (const k of ['phone', 'url', 'sourceName', 'sourceUrl', 'verifiedAt', 'updatedAt']) {
    if (!absent(c[k])) item[k] = c[k];
  }
  return item;
}

// DynamoDB item -> domain contact (drops pk/sk, keeps `active`).
function itemToContact(item) {
  const it = item || {};
  const out = {
    contactId: it.contactId,
    countryCode: it.countryCode,
    category: it.category,
    name: copyLangs(it.name),
    notes: copyLangs(it.notes),
    languages: Array.isArray(it.languages) ? [...it.languages] : [],
    tags: Array.isArray(it.tags) ? [...it.tags] : [],
    isExample: it.isExample === true,
    active: it.active !== false,
  };
  for (const k of ['phone', 'url', 'sourceName', 'sourceUrl', 'verifiedAt', 'updatedAt']) {
    if (!absent(it[k])) out[k] = it[k];
  }
  return out;
}

// Returns [] when valid, otherwise the list of invalid field names (Req 19.7/19.8).
function validateContact(candidate, now = new Date()) {
  const c = isObj(candidate) ? candidate : {};
  const bad = [];
  if (!nonEmpty(c.contactId)) bad.push('contactId');
  if (!isCountryCode(c.countryCode)) bad.push('countryCode');
  if (!CATEGORIES.includes(c.category)) bad.push('category');

  const name = isObj(c.name) ? c.name : {};
  if (!LANGS.every((l) => nonEmpty(name[l]))) bad.push('name');
  if (!absent(c.notes) && !(isObj(c.notes) && LANGS.every((l) => absent(c.notes[l]) || isStr(c.notes[l])))) bad.push('notes');

  const hasPhone = !absent(c.phone);
  const hasUrl = !absent(c.url);
  if (!hasPhone && !hasUrl) bad.push('phone', 'url');
  if (hasPhone && !validPhone(c.phone)) bad.push('phone');
  if (hasUrl && !validHttpsUrl(c.url)) bad.push('url');
  if (!absent(c.sourceUrl) && !validHttpsUrl(c.sourceUrl)) bad.push('sourceUrl');
  if (!absent(c.sourceName) && !isStr(c.sourceName)) bad.push('sourceName');
  if (!absent(c.verifiedAt) && !validPastIsoDate(c.verifiedAt, now)) bad.push('verifiedAt');

  if (!absent(c.languages) && !(Array.isArray(c.languages) && c.languages.every(isStr))) bad.push('languages');
  if (!absent(c.tags) && !(Array.isArray(c.tags) && c.tags.every(isStr))) bad.push('tags');
  if (!absent(c.isExample) && typeof c.isExample !== 'boolean') bad.push('isExample');
  return bad;
}

// Returns [] when valid, otherwise the list of invalid field names.
function validateSiteConfig(candidate) {
  const c = isObj(candidate) ? candidate : {};
  const bad = [];
  if (!absent(c.contactEmail) && !validEmail(c.contactEmail)) bad.push('contactEmail');
  const rt = isObj(c.responseTimeText) ? c.responseTimeText : {};
  if (!LANGS.every((l) => nonEmpty(rt[l]))) bad.push('responseTimeText');
  return bad;
}

const maxStr = (values) => values.filter(isStr).reduce((m, v) => (m === undefined || v > m ? v : m), undefined);
const stripKeys = ({ pk, sk, ...rest }) => rest; // eslint-disable-line no-unused-vars

// Pure projection shared by the public Content_API and the admin GET (Req 20.4/20.5/20.7).
// `config` is the SITE#CONFIG item (or null); `sources` the SOURCES items (sk = sourceKey).
function publicContactsFor(allItems, countryCode, config = null, sources = []) {
  const items = Array.isArray(allItems) ? allItems : [];
  const contributing = items.filter((it) => {
    if (!isObj(it) || it.active !== true) return false;
    if (countryCode === undefined || countryCode === null) return true;
    return it.countryCode === countryCode || it.countryCode === 'INTL';
  });
  const contacts = contributing.map((it) => {
    const { active, ...c } = itemToContact(it); // eslint-disable-line no-unused-vars
    return c;
  });
  const cfg = isObj(config) ? stripKeys(config) : null;
  const srcItems = Array.isArray(sources) ? sources.filter(isObj) : [];
  const srcOut = srcItems.map((s) => {
    const { pk, sk, ...rest } = s; // eslint-disable-line no-unused-vars
    return { sourceKey: rest.sourceKey !== undefined ? rest.sourceKey : sk, ...rest };
  });
  const version = maxStr([
    ...contributing.map((i) => i.updatedAt),
    ...(isObj(config) ? [config.updatedAt] : []),
    ...srcItems.map((s) => s.updatedAt),
  ]);
  return { contacts, config: cfg, sources: srcOut, version: version === undefined ? null : version };
}

module.exports = {
  CATEGORIES, LANGS, ISO_COUNTRY_CODES, contactKey, contactToItem, itemToContact,
  validateContact, validateSiteConfig, publicContactsFor,
};
