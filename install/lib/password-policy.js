'use strict';
// Pure helpers for the BELENSTAR installer (Requirements 17.4, 17.5, 17.6).
// validatePassword(pw) -> { ok: true } | { ok: false, rule }
// redact(text, secrets[]) -> text with every occurrence of each secret replaced by '***'

const MIN_LENGTH = 12;
const MAX_LENGTH = 30;
const SCHEMA_NAME = 'BELENSTAR';

function validatePassword(pw) {
  const fail = (rule) => ({ ok: false, rule });
  if (typeof pw !== 'string' || pw.length < MIN_LENGTH || pw.length > MAX_LENGTH) return fail('LONGITUD');
  if (!/[A-Z]/.test(pw)) return fail('MAYUSCULA');
  if (!/[a-z]/.test(pw)) return fail('MINUSCULA');
  if (!/[0-9]/.test(pw)) return fail('DIGITO');
  if (pw.includes('"')) return fail('COMILLAS');
  if (/\s/.test(pw)) return fail('ESPACIOS');
  if (pw.toUpperCase().includes(SCHEMA_NAME)) return fail('NOMBRE_ESQUEMA');
  return { ok: true };
}

function redact(text, secrets) {
  let out = typeof text === 'string' ? text : String(text === undefined || text === null ? '' : text);
  const list = (Array.isArray(secrets) ? secrets : [])
    .filter((s) => typeof s === 'string' && s.length > 0)
    .sort((a, b) => b.length - a.length);
  for (const secret of list) out = out.split(secret).join('***');
  return out;
}

module.exports = { validatePassword, redact, MIN_LENGTH, MAX_LENGTH };
