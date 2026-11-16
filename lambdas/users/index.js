'use strict';
// users Lambda. Routes: GET /users/me, PUT /users/me (task 9.1).
// POST /users/me/whatsapp/code and /verify (task 9.2). Case verification routes (task 9.3).
// The profile is identified only by the caller's `sub`; Cognito is never called.
const crypto = require('crypto');
const { GetCommand, PutCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const { wrap, res, parseBody, HttpError } = require('../shared/http');
const { sendTemplate } = require('../shared/kapso');
const V = require('../shared/verification');
const { needUser, can, ACTIONS } = require('../shared/auth');
const { routeKeyOf } = require('../shared/guard');
const { doc, transactWrite } = require('../shared/db');
const { safeLog } = require('../shared/log');
const {
  validateProfileUpdate, applyProfileUpdate, profileFromClaims, publicProfile,
} = require('../shared/userProfile');
const {
  phoneChangeTransaction, verifyTransaction, claimConflict, PHONE_CHANGE_CLAIM_INDEX, VERIFY_CLAIM_INDEX, CODE_PHONE_CLAIMED,
} = require('../shared/claims');

const table = (n) => process.env[n];
const isCondFail = (e) => e && e.name === 'ConditionalCheckFailedException';
const phoneClaimed = () => new HttpError(409, 'El teléfono ya está verificado por otro usuario', [], { code: CODE_PHONE_CLAIMED });
const own = (profile) => res(200, publicProfile(profile, { includeDocument: true }));

function claimsOf(event) {
  const a = event.requestContext && event.requestContext.authorizer;
  return (a && a.claims) || {};
}

async function getProfile(sub) {
  const out = await doc.send(new GetCommand({ TableName: table('TABLE_USERS'), Key: { userSub: sub } }));
  return out.Item || null;
}

async function getUserMe(event, auth) {
  const user = (auth && auth.user) || needUser(event);
  const existing = (auth && auth.profile) || (await getProfile(user.sub));
  if (existing) return own(existing);

  const profile = profileFromClaims(claimsOf(event), user.groups, Date.now());
  if (!profile) throw new HttpError(404, 'Perfil no encontrado', [], { code: 'PROFILE_NOT_FOUND' });

  const claim = await doc.send(new GetCommand({ TableName: table('TABLE_PHONE_CLAIMS'), Key: { phone: profile.phone } }));
  if (claim.Item && claim.Item.userSub !== user.sub) throw phoneClaimed();

  try {
    await doc.send(new PutCommand({
      TableName: table('TABLE_USERS'), Item: profile, ConditionExpression: 'attribute_not_exists(userSub)',
    }));
  } catch (err) {
    if (!isCondFail(err)) throw err;
    // Created concurrently: return what is stored.
    const stored = await getProfile(user.sub);
    if (stored) return own(stored);
    throw err;
  }
  return own(profile);
}

async function putUserMe(event, auth) {
  const user = (auth && auth.user) || needUser(event);
  const body = parseBody(event);
  const v = validateProfileUpdate(body);
  if (!v.ok) throw new HttpError(400, 'Datos inválidos', v.errors);

  const stored = (auth && auth.profile) || (await getProfile(user.sub));
  if (!stored) throw new HttpError(404, 'Perfil no encontrado', [], { code: 'PROFILE_NOT_FOUND' });

  const next = applyProfileUpdate(stored, v.value, Date.now());

  if (next.phone !== stored.phone) {
    const { phone, ...others } = v.value;
    const clearDocument = others.document === '';
    if (clearDocument) delete others.document;
    const tx = phoneChangeTransaction(stored, next.phone, Date.now(), undefined, others);
    // Clear the document in the same atomic write (the builder only sets fields).
    if (clearDocument) tx.TransactItems[1].Update.UpdateExpression += ', document';
    try {
      await transactWrite(tx.TransactItems);
    } catch (err) {
      if (claimConflict(err, PHONE_CHANGE_CLAIM_INDEX)) throw phoneClaimed();
      if (err && err.name === 'TransactionCanceledException') {
        throw new HttpError(409, 'El perfil cambió, reintente', [], { code: 'PROFILE_CONFLICT' });
      }
      throw err;
    }
    return own(next);
  }

  const names = {};
  const values = { ':ts': next.updatedAt, ':phone': stored.phone };
  const sets = ['updatedAt = :ts'];
  const removes = [];
  let i = 0;
  for (const k of Object.keys(v.value)) {
    i += 1;
    names[`#f${i}`] = k;
    if (k === 'document' && v.value[k] === '') { removes.push(`#f${i}`); continue; }
    values[`:v${i}`] = v.value[k];
    sets.push(`#f${i} = :v${i}`);
  }
  const params = {
    TableName: table('TABLE_USERS'),
    Key: { userSub: stored.userSub },
    UpdateExpression: `SET ${sets.join(', ')}${removes.length ? ` REMOVE ${removes.join(', ')}` : ''}`,
    ConditionExpression: 'attribute_exists(userSub) AND phone = :phone',
    ExpressionAttributeValues: values,
  };
  if (i > 0) params.ExpressionAttributeNames = names;
  try {
    await doc.send(new UpdateCommand(params));
  } catch (err) {
    if (isCondFail(err)) throw new HttpError(409, 'El perfil cambió, reintente', [], { code: 'PROFILE_CONFLICT' });
    throw err;
  }
  return own(next);
}

const WHATSAPP = 'WHATSAPP_VERIFY';
const CASE = 'CASE_CREATION';
const CASE_TOKEN_EXPIRY_MS = 10 * 60 * 1000;
const vKey = (sub, purpose) => ({ userSub: sub, purpose });

async function getRecord(sub, purpose) {
  const out = await doc.send(new GetCommand({ TableName: table('TABLE_VERIFICATIONS'), Key: vKey(sub, purpose) }));
  return out.Item || null;
}

async function loadProfile(event, auth) {
  const user = (auth && auth.user) || needUser(event);
  const profile = (auth && auth.profile) || (await getProfile(user.sub));
  if (!profile) throw new HttpError(404, 'Perfil no encontrado', [], { code: 'PROFILE_NOT_FOUND' });
  return profile;
}

async function requestCode(event, auth, purpose) {
  const profile = await loadProfile(event, auth);
  if (purpose === CASE && profile.whatsappVerified !== true) throw new HttpError(403, 'WhatsApp sin verificar', [], { code: 'WHATSAPP_NOT_VERIFIED' });
  if (purpose === WHATSAPP && profile.whatsappVerified === true) throw new HttpError(409, 'El WhatsApp ya está verificado', [], { code: 'ALREADY_VERIFIED' });

  const now = Date.now();
  const prev = await getRecord(profile.userSub, purpose);
  const d = V.decideRequest(prev, now);
  if (!d.allowed) {
    throw new HttpError(429, d.code === 'RESEND_TOO_SOON' ? 'Espere antes de pedir otro código' : 'Límite de solicitudes de código superado',
      [], { code: d.code, extra: { retryAfterSeconds: d.retryAfterSeconds } });
  }

  const secret = process.env.VERIFICATION_HMAC_SECRET;
  if (!secret) throw new Error('VERIFICATION_HMAC_SECRET no configurado');
  const code = V.codeFromBytes(crypto.randomBytes(24));
  const hash = V.hashCode(secret, purpose, profile.userSub, profile.phone, code);

  const sent = await sendTemplate(profile.phone, process.env.KAPSO_VERIFY_TEMPLATE_ID, [code]);
  if (sent.invalidNumber) throw new HttpError(422, 'El número no es un WhatsApp válido', [], { code: 'WHATSAPP_NUMBER_INVALID' });
  if (!sent.ok) throw new HttpError(502, 'No se pudo enviar el código por WhatsApp', [], { code: 'WHATSAPP_PROVIDER_ERROR' });

  const rec = V.nextRecord(vKey(profile.userSub, purpose), hash, profile.phone, now);
  const params = { TableName: table('TABLE_VERIFICATIONS'), Item: rec };
  if (prev && prev.lastSentAt) {
    params.ConditionExpression = 'attribute_not_exists(userSub) OR lastSentAt = :last';
    params.ExpressionAttributeValues = { ':last': prev.lastSentAt };
  } else if (!prev) {
    params.ConditionExpression = 'attribute_not_exists(userSub)';
  }
  try {
    await doc.send(new PutCommand(params));
  } catch (err) {
    // A concurrent request stored a code first: this one is too soon.
    if (isCondFail(err)) throw new HttpError(429, 'Espere antes de pedir otro código', [], { code: 'RESEND_TOO_SOON', extra: { retryAfterSeconds: 60 } });
    throw err;
  }
  return res(200, { expiresAt: rec.expiresAt, resendAvailableAt: new Date(now + 60 * 1000).toISOString() });
}

async function dropHash(sub, purpose, codeHash) {
  try {
    await doc.send(new UpdateCommand({
      TableName: table('TABLE_VERIFICATIONS'), Key: vKey(sub, purpose), UpdateExpression: 'REMOVE codeHash',
      ConditionExpression: 'codeHash = :h', ExpressionAttributeValues: { ':h': codeHash },
    }));
  } catch (err) {
    if (!isCondFail(err)) throw err;
  }
}

const notFound = () => new HttpError(400, 'No hay un código activo', [], { code: 'CODE_NOT_FOUND' });
const exceeded = () => new HttpError(429, 'Demasiados intentos, pida un código nuevo', [], { code: 'CODE_ATTEMPTS_EXCEEDED' });

async function checkCode(event, auth, purpose) {
  const profile = await loadProfile(event, auth);
  const body = parseBody(event);
  const secret = process.env.VERIFICATION_HMAC_SECRET;
  if (!secret) throw new Error('VERIFICATION_HMAC_SECRET no configurado');
  const code = body.code;

  const record = await getRecord(profile.userSub, purpose);
  const now = Date.now();
  const d = V.decideVerify(record, profile, code, now, secret);
  if (d.outcome === 'INVALID_FORMAT') throw new HttpError(400, 'Datos inválidos', [{ field: 'code', message: 'El código debe tener 6 dígitos' }]);
  if (d.outcome === 'CODE_NOT_FOUND') throw notFound();
  if (d.outcome === 'CODE_EXPIRED') throw new HttpError(400, 'El código expiró', [], { code: 'CODE_EXPIRED' });
  if (d.outcome === 'CODE_ATTEMPTS_EXCEEDED' && d.invalidate && !(record.attempts < V.MAX_ATTEMPTS)) {
    await dropHash(profile.userSub, purpose, record.codeHash);
    throw exceeded();
  }

  // Count the attempt first (conditional), so concurrent guesses cannot exceed the limit.
  let attempts;
  try {
    const out = await doc.send(new UpdateCommand({
      TableName: table('TABLE_VERIFICATIONS'), Key: vKey(profile.userSub, purpose),
      UpdateExpression: 'ADD attempts :one',
      ConditionExpression: 'codeHash = :h AND (attribute_not_exists(attempts) OR attempts < :max)',
      ExpressionAttributeValues: { ':one': 1, ':h': record.codeHash, ':max': V.MAX_ATTEMPTS },
      ReturnValues: 'UPDATED_NEW',
    }));
    attempts = out.Attributes.attempts;
  } catch (err) {
    if (!isCondFail(err)) throw err;
    const cur = await getRecord(profile.userSub, purpose);
    if (!cur || cur.codeHash !== record.codeHash) throw notFound();
    throw exceeded();
  }

  if (!d.ok) {
    if (attempts >= V.MAX_ATTEMPTS) {
      await dropHash(profile.userSub, purpose, record.codeHash);
      throw exceeded();
    }
    throw new HttpError(400, 'Código incorrecto', [], {
      code: 'CODE_INCORRECT', extra: { attemptsRemaining: V.MAX_ATTEMPTS - attempts },
    });
  }

  return { profile, record, now, secret };
}

async function postWhatsappCode(event, auth) { return requestCode(event, auth, WHATSAPP); }
async function postCaseCode(event, auth) {
  const user = (auth && auth.user) || needUser(event);
  if (!can(user, ACTIONS.CASE_VERIFICATION)) throw new HttpError(403, 'Solo un Denunciante puede verificar un caso');
  return requestCode(event, auth, CASE);
}

async function postWhatsappVerify(event, auth) {
  const { profile, record, now } = await checkCode(event, auth, WHATSAPP);
  const tx = verifyTransaction(profile, record, now);
  try {
    await transactWrite(tx.TransactItems);
  } catch (err) {
    if (claimConflict(err, VERIFY_CLAIM_INDEX)) throw phoneClaimed();
    if (err && err.name === 'TransactionCanceledException') {
      throw new HttpError(409, 'El perfil cambió, reintente', [], { code: 'PROFILE_CONFLICT' });
    }
    throw err;
  }
  const ts = new Date(now).toISOString();
  return own({ ...profile, whatsappVerified: true, whatsappVerifiedAt: ts, updatedAt: ts });
}

async function postCaseConfirm(event, auth) {
  const user = (auth && auth.user) || needUser(event);
  if (!can(user, ACTIONS.CASE_VERIFICATION)) throw new HttpError(403, 'Solo un Denunciante puede verificar un caso');
  const { profile, record, now, secret } = await checkCode(event, auth, CASE);
  const token = V.generateCaseToken(crypto.randomBytes(32));
  const expiresAt = new Date(now + CASE_TOKEN_EXPIRY_MS).toISOString();
  try {
    await doc.send(new UpdateCommand({
      TableName: table('TABLE_VERIFICATIONS'), Key: vKey(profile.userSub, CASE),
      UpdateExpression: 'SET tokenHash = :th, tokenPhone = :ph, tokenExpiresAt = :ex REMOVE codeHash, tokenUsedAt',
      ConditionExpression: 'codeHash = :h',
      ExpressionAttributeValues: { ':th': V.hashToken(secret, profile.userSub, token), ':ph': profile.phone, ':ex': expiresAt, ':h': record.codeHash },
    }));
  } catch (err) {
    // Another confirmation consumed the code first.
    if (isCondFail(err)) throw notFound();
    throw err;
  }
  return res(200, { caseToken: token, expiresAt });
}

const ROUTES = {
  'GET /users/me': getUserMe,
  'PUT /users/me': putUserMe,
  'POST /users/me/whatsapp/code': postWhatsappCode,
  'POST /users/me/whatsapp/verify': postWhatsappVerify,
  'POST /cases/verification/request': postCaseCode,
  'POST /cases/verification/confirm': postCaseConfirm,
};

const handler = wrap(async (event, context, auth) => {
  const route = ROUTES[routeKeyOf(event)];
  if (!route) {
    safeLog('users_route_not_found', {});
    throw new HttpError(404, 'Ruta no encontrada');
  }
  return route(event, auth);
});

module.exports = { handler, ROUTES };


