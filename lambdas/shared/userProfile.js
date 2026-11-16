'use strict';
// Pure helpers for the User_Profile (Requirements 19.2, 19.3, 19.10 to 19.15, 19.21, 21.9).
const { PHONE_RE, EMAIL_RE } = require('./validate');

const GROUP_ORDER = ['Administrador', 'Policia', 'Denunciante', 'Reportador'];
const DEFAULT_GROUP = 'Denunciante';
const COUNTRY_RE = /^[A-Z]{2}$/;
const UPDATABLE = ['fullName', 'phone', 'country', 'document'];

// Names reported to the caller: Cognito attribute names at sign-up, API field names on update.
const SIGNUP_NAMES = { fullName: 'name', email: 'email', phone: 'phone_number', country: 'custom:country', document: 'custom:document' };
const API_NAMES = { fullName: 'fullName', email: 'email', phone: 'phone', country: 'country', document: 'document' };

const isStr = (v) => typeof v === 'string';
const absent = (v) => v === undefined || v === null;
const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});

// Reads a canonical field from Cognito attribute names or from canonical names.
function pick(src, key) {
  const cognito = SIGNUP_NAMES[key];
  if (!absent(src[cognito])) return src[cognito];
  return src[key];
}

const RULES = {
  fullName: (v) => isStr(v) && v.trim().length >= 1 && v.trim().length <= 200,
  email: (v) => isStr(v) && v.length <= 254 && EMAIL_RE.test(v.trim()),
  phone: (v) => isStr(v) && PHONE_RE.test(v),
  country: (v) => isStr(v) && COUNTRY_RE.test(v),
  document: (v) => absent(v) || (isStr(v) && v.trim().length <= 50),
};
const MESSAGES = {
  fullName: 'debe tener entre 1 y 200 caracteres',
  email: 'debe ser un correo válido de máximo 254 caracteres',
  phone: 'debe estar en formato E.164 (+ y 8 a 15 dígitos, el primero de 1 a 9)',
  country: 'debe ser un código ISO 3166-1 alpha-2 en mayúsculas',
  document: 'debe tener como máximo 50 caracteres',
};

function normalize(key, v) {
  if (key === 'fullName') return v.trim();
  if (key === 'email') return v.trim().toLowerCase();
  if (key === 'document') return absent(v) || v.trim() === '' ? undefined : v.trim();
  return v;
}

function check(keys, values, names) {
  const errors = [];
  const value = {};
  for (const k of keys) {
    if (!RULES[k](values[k])) errors.push({ field: names[k], message: `${names[k]} ${MESSAGES[k]}` });
    else {
      const n = normalize(k, values[k]);
      if (n !== undefined) value[k] = n;
    }
  }
  return { ok: errors.length === 0, errors, value: errors.length ? undefined : value };
}

// attrs: Cognito attributes (name, email, phone_number, custom:country, custom:document) or the
// canonical names (fullName, email, phone, country, document). Lists every invalid attribute.
function validateSignUp(attrs) {
  const a = obj(attrs);
  const values = {};
  for (const k of ['fullName', 'email', 'phone', 'country', 'document']) values[k] = pick(a, k);
  return check(['fullName', 'email', 'phone', 'country', 'document'], values, SIGNUP_NAMES);
}

// Same rules, applied only to submitted updatable fields. Other keys are ignored.
function validateProfileUpdate(body) {
  const b = obj(body);
  const keys = UPDATABLE.filter((k) => Object.prototype.hasOwnProperty.call(b, k) && b[k] !== undefined);
  const r = check(keys, b, API_NAMES);
  // A submitted null/empty document clears it; a null in any other field is invalid (rule fails above).
  if (r.ok && keys.includes('document') && r.value.document === undefined) r.value.document = '';
  return r;
}

function profileFromGroups(groups) {
  const set = new Set(Array.isArray(groups) ? groups : []);
  return GROUP_ORDER.find((g) => set.has(g));
}

function buildProfile(attrs, group, now) {
  const v = validateSignUp(attrs);
  if (!v.ok) return null;
  const iso = new Date(now).toISOString();
  const p = {
    userSub: obj(attrs).userSub || obj(attrs).sub,
    fullName: v.value.fullName, email: v.value.email, phone: v.value.phone, country: v.value.country,
  };
  if (v.value.document !== undefined) p.document = v.value.document;
  p.profile = group;
  p.status = 'ENABLED';
  p.whatsappVerified = false;
  p.createdAt = iso;
  p.updatedAt = iso;
  return p;
}

// Builds a profile from token claims; null when sub or any required attribute is missing or invalid.
function profileFromClaims(claims, groups, now) {
  const c = obj(claims);
  if (!isStr(c.sub) || c.sub.trim() === '') return null;
  const v = validateSignUp(c);
  if (!v.ok) return null;
  return buildProfile({ ...v.value, userSub: c.sub }, profileFromGroups(groups) || DEFAULT_GROUP, now);
}

// validated: output `value` of validateProfileUpdate. Protected fields come only from `stored`.
function applyProfileUpdate(stored, validated, now) {
  const next = { ...stored };
  const v = obj(validated);
  for (const k of UPDATABLE) {
    if (!Object.prototype.hasOwnProperty.call(v, k) || v[k] === undefined) continue;
    if (k === 'document' && v[k] === '') delete next.document;
    else next[k] = v[k];
  }
  if (next.phone !== stored.phone) {
    next.whatsappVerified = false;
    delete next.whatsappVerifiedAt;
  }
  next.updatedAt = new Date(now).toISOString();
  return next;
}

const PUBLIC_FIELDS = ['userSub', 'fullName', 'email', 'phone', 'country', 'profile', 'status', 'whatsappVerified',
  'whatsappVerifiedAt', 'createdAt', 'updatedAt', 'lastLoginAt'];

function publicProfile(profile, { includeDocument = false } = {}) {
  const out = {};
  for (const k of PUBLIC_FIELDS) if (profile && profile[k] !== undefined) out[k] = profile[k];
  if (includeDocument && profile && profile.document !== undefined) out.document = profile.document;
  return out;
}

module.exports = {
  GROUP_ORDER, validateSignUp, validateProfileUpdate, buildProfile, profileFromGroups, profileFromClaims,
  applyProfileUpdate, publicProfile,
};
