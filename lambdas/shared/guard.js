'use strict';
const { HttpError } = require('./http');
const { getUser } = require('./auth');
const { safeLog } = require('./log');

// Fixed here (not in routes.json) so route metadata cannot bypass the gate.
const ONBOARDING_ROUTES = Object.freeze([
  'GET /users/me',
  'PUT /users/me',
  'POST /users/me/whatsapp/code',
  'POST /users/me/whatsapp/verify',
]);

const isOnboarding = (routeKey) => ONBOARDING_ROUTES.includes(routeKey);

// Pure. First failure wins: 401, 403 USER_DISABLED, 403 WHATSAPP_NOT_VERIFIED, else allowed.
// A missing profile counts as enabled for the disabled check and as unverified for the gate.
// The `profile` value (group) is never consulted, so no profile is exempt.
function decideGuard(user, profile, routeKey) {
  if (!user || !user.sub) return { allowed: false, status: 401, error: 'No autenticado' };
  if (profile && profile.status === 'DISABLED') {
    return { allowed: false, status: 403, code: 'USER_DISABLED', error: 'Usuario deshabilitado' };
  }
  if (!isOnboarding(routeKey) && !(profile && profile.whatsappVerified === true)) {
    return { allowed: false, status: 403, code: 'WHATSAPP_NOT_VERIFIED', error: 'WhatsApp no verificado' };
  }
  return { allowed: true };
}

function routeKeyOf(event) {
  const method = String((event && event.httpMethod) || '').toUpperCase();
  const path = (event && (event.resource || event.path)) || '';
  return `${method} ${path}`;
}

// Reads the profile once (no cache) and applies decideGuard. Fails closed on read errors.
// Internal invocations without an HTTP event are not guarded and return { user: null, profile: null }.
async function guardRequest(event) {
  if (!event || !event.httpMethod) return { user: null, profile: null };
  const user = getUser(event);
  if (!user) throw new HttpError(401, 'No autenticado');
  let profile;
  try {
    const { doc } = require('./db');
    const { GetCommand } = require('@aws-sdk/lib-dynamodb');
    const out = await doc.send(new GetCommand({ TableName: process.env.TABLE_USERS, Key: { userSub: user.sub } }));
    profile = out.Item || null;
  } catch (err) {
    safeLog('guard_profile_read_failed', { name: err && err.name });
    throw new HttpError(500, 'Error interno');
  }
  const d = decideGuard(user, profile, routeKeyOf(event));
  if (!d.allowed) throw new HttpError(d.status, d.error, [], d.code ? { code: d.code } : undefined);
  return { user, profile };
}

module.exports = { ONBOARDING_ROUTES, decideGuard, guardRequest, routeKeyOf };
