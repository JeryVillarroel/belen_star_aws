'use strict';
// Publica el cartel del caso en Facebook, WhatsApp (vía Kapso) y TikTok.
// API: POST /cases/{caseId}/publish {channels?: ["Facebook","WhatsApp","TikTok"]}  (solo Case_Owner)
// Interno (alta del caso): { caseId, internal: true, ownerSub, actingSub, channels }
const { randomUUID } = require('crypto');
const { GetCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const { doc, T } = require('./shared/db');
const { res, parseBody, wrap, HttpError } = require('./shared/http');
const { needUser } = require('./shared/auth');
const { invokeSync } = require('./shared/invoke');
const kapso = require('./shared/kapso');
const { buildEvent, recordActivity } = require('./shared/activity');
const { safeLog } = require('./shared/log');
const P = require('./shared/publish');
const { resolveLang, messages, langFromEvent } = require('./shared/i18n');

const CHANNEL_TIMEOUT_MS = 30000;
const list = (v) => (v || '').split(',').map((s) => s.trim()).filter(Boolean);

class NotConfigured extends Error {}

const caption = (c, lang) => {
  const m = messages(lang);
  const addr = c.disappearance.location && c.disappearance.location.address;
  return `${m.captionWanted}: ${m.captionBody(c.person.fullName, c.person.age, c.disappearance.lastSeenAt.slice(0, 10), addr)}. ` +
    `${m.captionMore}: ${process.env.PORTAL_URL || ''}/case/${c.caseId} ${m.captionHashtags}`;
};
async function facebook(c, posterUrl, signal, lang) {
  const { FB_PAGE_ID, FB_PAGE_TOKEN } = process.env;
  if (!FB_PAGE_ID || !FB_PAGE_TOKEN) throw new NotConfigured('Facebook no configurado');
  const r = await fetch(`https://graph.facebook.com/v21.0/${FB_PAGE_ID}/photos`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, signal,
    body: JSON.stringify({ url: posterUrl, caption: caption(c, lang), access_token: FB_PAGE_TOKEN }),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`Facebook ${r.status}: ${JSON.stringify(j.error || j).slice(0, 300)}`);
  return { postId: j.post_id || j.id };
}

async function whatsapp(c, posterUrl, signal, lang) {
  // Destinos (grupos/canales/contactos de difusión) configurados en WHATSAPP_BROADCAST_TO.
  const targets = list(process.env.WHATSAPP_BROADCAST_TO);
  if (!targets.length) throw new NotConfigured('WhatsApp sin destinos configurados');
  const out = [];
  for (const t of targets) {
    try { await kapso.sendImage(t, posterUrl, caption(c, lang)); out.push({ ok: true }); }
    catch (e) { out.push({ ok: false, error: e.message }); }
  }
  if (out.every((o) => !o.ok)) throw new Error(`Kapso falló: ${out[0].error}`);
  return { sent: out.filter((o) => o.ok).length, total: out.length };
}

async function tiktok(c, posterUrl, signal, lang) {
  // Content Posting API (foto). TikTok exige que la URL pertenezca a un dominio/prefijo verificado en su portal.
  if (!process.env.TIKTOK_ACCESS_TOKEN) throw new NotConfigured('TikTok no configurado');
  const r = await fetch('https://open.tiktokapis.com/v2/post/publish/content/init/', {
    method: 'POST', signal,
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${process.env.TIKTOK_ACCESS_TOKEN}` },
    body: JSON.stringify({
      media_type: 'PHOTO', post_mode: process.env.TIKTOK_POST_MODE || 'MEDIA_UPLOAD',
      post_info: { title: `${messages(lang).captionWanted}: ${c.person.fullName}`.slice(0, 90), description: caption(c, lang).slice(0, 4000), privacy_level: 'PUBLIC_TO_EVERYONE' },
      source_info: { source: 'PULL_FROM_URL', photo_cover_index: 0, photo_images: [posterUrl] },
    }),
  });
  const j = await r.json();
  if (!r.ok || (j.error && j.error.code && j.error.code !== 'ok')) throw new Error(`TikTok ${r.status}: ${JSON.stringify(j.error || j).slice(0, 300)}`);
  return { publishId: j.data && j.data.publish_id };
}

const SENDERS = { facebook, whatsapp, tiktok };

// Un canal con límite de 30 s. Devuelve siempre un resultado { channel, status, ... } (nunca lanza).
async function attemptChannel(ch, c, posterUrl, lang) {
  const ac = new AbortController();
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => { ac.abort(); reject(Object.assign(new Error('Tiempo de espera agotado (30 s)'), { timedOut: true })); }, CHANNEL_TIMEOUT_MS);
  });
  try {
    await Promise.race([SENDERS[ch](c, posterUrl, ac.signal, lang), timeout]);
    return { channel: ch, status: 'success' };
  } catch (e) {
    if (e instanceof NotConfigured) return { channel: ch, status: 'not_configured', reason: e.message };
    if (e && e.timedOut) return { channel: ch, status: 'failed', reason: e.message, step: 'channel_timeout', message: e.message };
    safeLog('publish_channel_failed', { channel: ch, name: e && e.name });
    return { channel: ch, status: 'failed', reason: e.message, step: `${ch}_publish_failed`, message: e.message };
  } finally {
    clearTimeout(timer);
  }
}

// Escritura con ruta acotada: solo publishResults.<canal>.
async function storeResult(caseId, result) {
  const base = { TableName: T.cases, Key: { caseId }, ExpressionAttributeNames: { '#ch': result.channel } };
  try {
    await doc.send(new UpdateCommand({
      ...base, UpdateExpression: 'SET publishResults.#ch = :r',
      ConditionExpression: 'attribute_exists(caseId) AND attribute_exists(publishResults)',
      ExpressionAttributeValues: { ':r': result },
    }));
  } catch (e) {
    if (e.name !== 'ConditionalCheckFailedException') throw e;
    // Caso sin mapa publishResults: crearlo solo si no existe.
    await doc.send(new UpdateCommand({
      ...base, UpdateExpression: 'SET publishResults = if_not_exists(publishResults, :empty)',
      ConditionExpression: 'attribute_exists(caseId)',
      ExpressionAttributeValues: { ':empty': {} },
    }));
    await doc.send(new UpdateCommand({
      ...base, UpdateExpression: 'SET publishResults.#ch = :r',
      ConditionExpression: 'attribute_exists(caseId)', ExpressionAttributeValues: { ':r': result },
    }));
  }
}

// Almacena resultados y escribe eventos PUBLISH_ATTEMPT; los fallos de escritura se registran sin afectar la respuesta.
async function persist(caseId, results, actorSub) {
  await Promise.all(results.map(async (r) => {
    try { await storeResult(caseId, r); } catch (e) { safeLog('publish_result_store_failed', { name: e && e.name, channel: r.channel }); }
    await recordActivity(buildEvent('PUBLISH_ATTEMPT', actorSub, { caseId, channel: r.channel, result: r.status }, Date.now(), randomUUID()));
  }));
}

const view = (r) => (r.status === 'success' ? { channel: r.channel, status: r.status }
  : { channel: r.channel, status: r.status, reason: r.reason, ...(r.step ? { step: r.step } : {}) });

async function loadCase(caseId) {
  const { Item } = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  return Item;
}

// Genera el cartel pasando la identidad del Case_Owner. Devuelve { posterUrl } o { error }.
async function generatePoster(caseId, actor, lang) {
  try {
    const out = await invokeSync(process.env.FN_POSTER, { caseId, internal: true, actor, lang });
    if (out && out.posterUrl && !out.statusCode) return { posterUrl: out.posterUrl };
    return { error: (out && (out.message || out.error)) || 'No se pudo generar el cartel' };
  } catch (e) {
    return { error: 'No se pudo generar el cartel' };
  }
}

// Publica los canales indicados (ya validados). Devuelve la lista de resultados almacenados.
async function runPublish(c, channels, actor, actorSub, lang) {
  const now = () => new Date().toISOString();
  const poster = await generatePoster(c.caseId, actor, lang);
  let results;
  if (poster.error) {
    results = channels.map((ch) => P.posterFailureResult(ch, poster.error, now()));
  } else {
    const outcomes = await Promise.all(channels.map((ch) => attemptChannel(ch, c, poster.posterUrl, lang)));
    results = outcomes.map((o) => P.toPublishResult(o, now()));
  }
  await persist(c.caseId, results, actorSub);
  return results;
}

// POST /cases/{caseId}/publish/{channel}/retry: reintenta un solo canal fallido (solo Case_Owner).
async function retryHandler(event, user) {
  const lang = langFromEvent(event);
  const { caseId, channel } = event.pathParameters || {};
  const c = await loadCase(caseId);
  const d = P.decideRetry(user, c, channel);
  if (!d.ok) {
    const extra = d.channel ? { channel: d.channel, state: d.state } : undefined;
    throw new HttpError(d.code, d.error, undefined, extra ? { extra } : undefined);
  }
  const key = P.normalizeChannel(channel);
  const [result] = await runPublish(c, [key], { sub: user.sub, groups: user.groups || [], email: user.email }, user.sub, lang);
  return res(200, { caseId, result });
}

const apiHandler = wrap(async (event) => {
  const user = needUser(event);
  const lang = langFromEvent(event);
  if (event.pathParameters && event.pathParameters.channel) return retryHandler(event, user);
  const caseId = event.pathParameters && event.pathParameters.caseId;
  const b = event.body ? parseBody(event) : {};
  const requested = b.channels === undefined ? P.CHANNELS : b.channels;
  const c = await loadCase(caseId);
  const d = P.decidePublish(user, c, requested);
  if (!d.ok) throw new HttpError(d.code, d.error, d.details);
  const channels = [...new Set(requested.map(P.normalizeChannel))];
  const results = await runPublish(c, channels, { sub: user.sub, groups: user.groups || [], email: user.email }, user.sub, lang);
  return res(200, { caseId, results: results.map(view) });
});

// Invocación interna asíncrona (publicación automática en nombre del dueño).
// El dueño del caso es la identidad que actúa; siempre los tres canales. Nunca lanza ni reintenta.
async function internalHandler(event) {
  if (event.internal !== true || typeof event.caseId !== 'string' || !event.caseId) {
    safeLog('auto_publish_skipped', { code: 400 });
    return { skipped: 400 };
  }
  const c = await loadCase(event.caseId);
  // El actor declarado debe coincidir con el propietario registrado del caso (404/403/409 vía decidePublish).
  const d = P.decidePublish({ sub: event.actingSub || event.ownerSub }, c, P.CHANNELS);
  if (!d.ok) { safeLog('auto_publish_skipped', { code: d.code }); return { skipped: d.code }; }
  const results = await runPublish(c, [...P.CHANNELS], { sub: c.ownerSub, groups: ['Denunciante'] }, c.ownerSub, resolveLang(event.lang));
  return { caseId: c.caseId, results: results.map(view) };
}

exports.handler = async (event, ctx) => {
  if (event && event.httpMethod) return apiHandler(event, ctx);
  // Invocación asíncrona: se devuelve siempre normalmente para que Lambda no la reintente.
  try { return await internalHandler(event || {}); } catch (e) { safeLog('auto_publish_failed', { name: e && e.name }); return { error: true }; }
};
exports._internal = { attemptChannel, storeResult, runPublish, internalHandler };
