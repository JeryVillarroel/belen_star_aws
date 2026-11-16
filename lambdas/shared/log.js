'use strict';

const REDACTED = '[REDACTED]';

// Keys whose values must never be logged.
const SECRET_KEY = /pass(word)?|secret|token|authorization|credential|api[-_]?key|access[-_]?key|code|hash|document|cookie|session/i;
const EMAIL_KEY = /e-?mail/i;
const PHONE_KEY = /phone|whatsapp|msisdn|mobile/i;

const EMAIL_RE = /[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;
const PHONE_RE = /\+?\d[\d\s().-]{6,}\d/g;

function maskEmail(value) {
  if (typeof value !== 'string') return '';
  const at = value.lastIndexOf('@');
  if (at < 1) return '***';
  return `${value[0]}***${value.slice(at)}`;
}

function maskPhone(value) {
  if (value === null || value === undefined) return '';
  const digits = String(value).replace(/\D/g, '');
  if (!digits) return '***';
  return `***${digits.slice(-4)}`;
}

// Masks emails and phone-like digit runs found inside free text.
function maskText(text) {
  return String(text)
    .replace(EMAIL_RE, (m) => maskEmail(m))
    .replace(PHONE_RE, (m) => (m.replace(/\D/g, '').length >= 8 ? maskPhone(m) : m));
}

function sanitize(value, key, depth) {
  if (value === null || value === undefined) return value;
  if (key && SECRET_KEY.test(key)) return REDACTED;
  if (depth > 6) return '[TRUNCATED]';
  if (typeof value === 'string') {
    if (key && EMAIL_KEY.test(key)) return maskEmail(value);
    if (key && PHONE_KEY.test(key)) return maskPhone(value);
    return maskText(value);
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    if (key && PHONE_KEY.test(key)) return maskPhone(value);
    return value;
  }
  if (value instanceof Error) return { name: value.name, message: maskText(value.message) };
  if (Array.isArray(value)) return value.map((v) => sanitize(v, key, depth + 1));
  if (typeof value === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(value)) out[k] = sanitize(v, k, depth + 1);
    return out;
  }
  return String(typeof value);
}

function safeLog(message, data) {
  const line = { msg: maskText(message === undefined ? '' : message) };
  if (data !== undefined) line.data = sanitize(data, null, 0);
  console.log(JSON.stringify(line));
  return line;
}

module.exports = { maskEmail, maskPhone, safeLog };
