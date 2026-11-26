'use strict';

const { safeLog } = require('./log');

// The origin comes only from configuration; with no configured origin the
// header is omitted instead of opening the API to every origin.
const baseHeaders = () => {
  const h = {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
    'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
  };
  if (process.env.CORS_ORIGIN) h['Access-Control-Allow-Origin'] = process.env.CORS_ORIGIN;
  return h;
};

class HttpError extends Error {
  // options: { code, extra } (for example retryAfterSeconds, attemptsRemaining)
  constructor(statusCode, message, details, options) {
    super(message);
    this.statusCode = statusCode;
    this.details = details;
    this.code = options && options.code;
    this.extra = options && options.extra;
  }
}

const res = (statusCode, body, extraHeaders) => ({
  statusCode,
  headers: { ...baseHeaders(), ...(extraHeaders || {}) },
  body: JSON.stringify(body === undefined ? {} : body),
});

function errorResponse(err) {
  const body = { ...(err.extra && typeof err.extra === 'object' ? err.extra : {}) };
  body.error = err.message;
  body.details = Array.isArray(err.details) ? err.details : [];
  if (err.code) body.code = err.code;
  const headers = {};
  if (err.statusCode === 429) {
    const s = err.extra && Number(err.extra.retryAfterSeconds);
    if (Number.isFinite(s) && s >= 0) headers['Retry-After'] = String(Math.ceil(s));
  }
  return res(err.statusCode, body, headers);
}

function parseBody(event) {
  if (!event.body) throw new HttpError(400, 'Se requiere un cuerpo JSON');
  try {
    const raw = event.isBase64Encoded ? Buffer.from(event.body, 'base64').toString('utf8') : event.body;
    const parsed = JSON.parse(raw);
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('not object');
    return parsed;
  } catch {
    throw new HttpError(400, 'JSON inválido');
  }
}

// Routes served without authentication; they are never guarded.
const UNGUARDED_ROUTES = Object.freeze(['GET /public/cases', 'GET /public/info-content']);

// Runs the request guard before the handler. Handlers receive `{ user, profile }` as the
// third argument (and as `event.guard`). Internal invocations without an HTTP event skip it.
const wrap = (fn) => async (event, context) => {
  try {
    let auth = { user: null, profile: null };
    if (event && event.httpMethod) {
      // Lazy require: guard.js depends on this module.
      const { guardRequest, routeKeyOf } = require('./guard');
      if (!UNGUARDED_ROUTES.includes(routeKeyOf(event))) {
        auth = await guardRequest(event);
        event.guard = auth;
      }
    }
    return await fn(event, context, auth);
  } catch (err) {
    if (err instanceof HttpError) return errorResponse(err);
    // Unexpected (or 5xx) errors: log only the error name, never expose message or stack.
    safeLog('unexpected_error', { name: err && err.name });
    return res(500, { error: 'Error interno' });
  }
};

module.exports = { HttpError, res, parseBody, wrap };
