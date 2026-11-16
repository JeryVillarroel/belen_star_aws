'use strict';
// Pure helpers for Verification_Codes and Case_Tokens, shared by the purposes WHATSAPP_VERIFY and
// CASE_CREATION (Requirements 17.10 to 17.12, 20.x, 22.x). No I/O: the callers read and write DynamoDB.
const crypto = require('crypto');

const CODE_DIGITS = 6;
const CODE_RE = /^[0-9]{6}$/;
const CASE_TOKEN_RE = /^[A-Za-z0-9_-]{43}$/;
const MIN_RESEND_MS = 60 * 1000;
const WINDOW_MS = 60 * 60 * 1000;
const MAX_REQUESTS = 5;
const MAX_ATTEMPTS = 5;
const EXPIRY_MS = 10 * 60 * 1000;
const TTL_SECONDS = 60 * 60;

// Accepts a Date, epoch milliseconds or an ISO string; NaN when unusable.
const ms = (v) => (v instanceof Date ? v.getTime() : typeof v === 'number' ? v : typeof v === 'string' ? Date.parse(v) : NaN);
const iso = (t) => new Date(t).toISOString();

// 6 digits from random bytes. Rejection sampling over 3-byte values (16,000,000 is a multiple of
// 10^6) keeps every code equally likely. Short input that yields no accepted value falls back to
// the first value taken modulo 10^6 so the result is always 6 digits.
function codeFromBytes(bytes) {
  const b = Buffer.from(bytes || []);
  let first;
  for (let i = 0; i + 3 <= b.length; i += 3) {
    const v = (b[i] << 16) | (b[i + 1] << 8) | b[i + 2];
    if (first === undefined) first = v;
    if (v < 16000000) return String(v % 1000000).padStart(CODE_DIGITS, '0');
  }
  let v = first;
  if (v === undefined) v = b.length ? b.reduce((a, x) => ((a * 256) + x) % 1000000, 0) : 0;
  return String(v % 1000000).padStart(CODE_DIGITS, '0');
}

const hmac = (secret, data) => crypto.createHmac('sha256', secret).update(data).digest('hex');

// Keyed hash over purpose:userSub:phone:code, so a code of one purpose never verifies the other.
const hashCode = (secret, purpose, userSub, phone, code) => hmac(secret, `${purpose}:${userSub}:${phone}:${code}`);

// 32 random bytes as 43 base64url characters without padding.
function generateCaseToken(bytes32) {
  const b = Buffer.from(bytes32 || []);
  if (b.length !== 32) throw new Error('generateCaseToken requires 32 bytes');
  return b.toString('base64url');
}

const isCaseTokenFormat = (s) => typeof s === 'string' && CASE_TOKEN_RE.test(s);

const hashToken = (secret, userSub, token) => hmac(secret, `case-token:${userSub}:${token}`);

// Constant-time comparison: both values are digested to equal length first.
function codesEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const da = crypto.createHash('sha256').update(a).digest();
  const db = crypto.createHash('sha256').update(b).digest();
  return crypto.timingSafeEqual(da, db);
}

const tokenDenied = (code) => ({ allowed: false, status: 403, code });

// record: the (userSub, CASE_CREATION) item or undefined. profile: the caller's User_Profile.
function decideCaseToken(record, profile, token, now, secret) {
  if (token === undefined || token === null || token === '') return tokenDenied('CASE_TOKEN_REQUIRED');
  if (!isCaseTokenFormat(token)) return tokenDenied('CASE_TOKEN_INVALID');
  const r = record || {};
  const p = profile || {};
  // Hash the token even when the record has no hash so the work done does not depend on it.
  const hash = hashToken(secret, p.userSub || r.userSub || '', token);
  const hashOk = typeof r.tokenHash === 'string' && codesEqual(hash, r.tokenHash);
  const t = ms(now);
  const exp = ms(r.tokenExpiresAt);
  const ok = hashOk && Number.isFinite(exp) && exp > t && !r.tokenUsedAt
    && typeof r.tokenPhone === 'string' && r.tokenPhone === p.phone && p.whatsappVerified === true;
  return ok ? { allowed: true } : tokenDenied('CASE_TOKEN_INVALID');
}

// 60 s between requests, 5 requests per 60 minutes. Seconds to wait are rounded up.
function decideRequest(record, now) {
  const t = ms(now);
  const r = record || {};
  const log = (Array.isArray(r.sentLog) ? r.sentLog : []).map(ms).filter(Number.isFinite);
  const inWindow = log.filter((x) => x > t - WINDOW_MS);
  const last = Math.max(ms(r.lastSentAt) || 0, ...log, 0);
  if (last && t - last < MIN_RESEND_MS) {
    return { allowed: false, status: 429, code: 'RESEND_TOO_SOON', retryAfterSeconds: Math.ceil((last + MIN_RESEND_MS - t) / 1000) };
  }
  if (inWindow.length >= MAX_REQUESTS) {
    const oldest = Math.min(...inWindow);
    return { allowed: false, status: 429, code: 'CODE_REQUEST_LIMIT_EXCEEDED', retryAfterSeconds: Math.ceil((oldest + WINDOW_MS - t) / 1000) };
  }
  return { allowed: true, retryAfterSeconds: 0 };
}

// New record written after Kapso accepted the code. It replaces the whole item, which drops the
// old code and any unused token. prev supplies the key and the previous sentLog.
function nextRecord(prev, hash, phone, now) {
  const t = ms(now);
  const p = prev || {};
  const sentLog = (Array.isArray(p.sentLog) ? p.sentLog : [])
    .filter((x) => ms(x) > t - WINDOW_MS)
    .concat(iso(t))
    .slice(-MAX_REQUESTS);
  const rec = {};
  if (p.userSub !== undefined) rec.userSub = p.userSub;
  if (p.purpose !== undefined) rec.purpose = p.purpose;
  return Object.assign(rec, {
    codeHash: hash, phone, expiresAt: iso(t + EXPIRY_MS), attempts: 0, lastSentAt: iso(t), sentLog,
    ttl: Math.floor(t / 1000) + TTL_SECONDS,
  });
}

// Order: 400 format, CODE_NOT_FOUND, CODE_EXPIRED, then match / CODE_INCORRECT / CODE_ATTEMPTS_EXCEEDED.
// record.attempts is the stored counter before this submission; a wrong code makes it attempts + 1.
function decideVerify(record, profile, code, now, secret) {
  if (typeof code !== 'string' || !CODE_RE.test(code)) {
    return { ok: false, outcome: 'INVALID_FORMAT', status: 400, field: 'code', countAttempt: false };
  }
  const r = record || {};
  const p = profile || {};
  if (!record || typeof r.codeHash !== 'string' || r.phone !== p.phone) {
    return { ok: false, outcome: 'CODE_NOT_FOUND', status: 400, code: 'CODE_NOT_FOUND' };
  }
  const attempts = Number.isInteger(r.attempts) ? r.attempts : 0;
  if (!(ms(r.expiresAt) > ms(now))) return { ok: false, outcome: 'CODE_EXPIRED', status: 400, code: 'CODE_EXPIRED' };
  if (attempts >= MAX_ATTEMPTS) {
    return { ok: false, outcome: 'CODE_ATTEMPTS_EXCEEDED', status: 429, code: 'CODE_ATTEMPTS_EXCEEDED', attempts, invalidate: true };
  }
  const submitted = hashCode(secret, r.purpose, r.userSub || p.userSub, r.phone, code);
  if (codesEqual(submitted, r.codeHash)) return { ok: true, outcome: 'MATCH', status: 200 };
  const failed = attempts + 1;
  if (failed >= MAX_ATTEMPTS) {
    return { ok: false, outcome: 'CODE_ATTEMPTS_EXCEEDED', status: 429, code: 'CODE_ATTEMPTS_EXCEEDED', attempts: failed, invalidate: true };
  }
  return { ok: false, outcome: 'CODE_INCORRECT', status: 400, code: 'CODE_INCORRECT', attempts: failed, attemptsRemaining: MAX_ATTEMPTS - failed };
}

module.exports = {
  CODE_RE, CASE_TOKEN_RE, MAX_ATTEMPTS, MAX_REQUESTS, codeFromBytes, hashCode, generateCaseToken, isCaseTokenFormat,
  hashToken, codesEqual, decideCaseToken, decideRequest, nextRecord, decideVerify,
};
