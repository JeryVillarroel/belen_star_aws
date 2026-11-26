'use strict';
// Genera la imagen resumen (PNG 1080x1350) con código QR.
// API: GET /cases/{caseId}/poster (Staff o Case_Owner). Cada llamada genera un afiche nuevo.
// Invocación interna del publisher: { caseId, internal: true, actor: { sub, groups, email } }.
// En la invocación interna los errores se devuelven como { error, step, message, statusCode } (sin URL).
const fs = require('fs');
const path = require('path');
const { randomUUID } = require('crypto');
const QRCode = require('qrcode');
const { Resvg } = require('@resvg/resvg-js');
const { GetCommand } = require('@aws-sdk/lib-dynamodb');
const { GetObjectCommand, PutObjectCommand } = require('@aws-sdk/client-s3');
const { doc, T } = require('./shared/db');
const { res, wrap, HttpError } = require('./shared/http');
const { needUser, can, ACTIONS } = require('./shared/auth');
const { s3, BUCKET, presignGet, GET_POSTER_SECONDS } = require('./shared/media');
const { buildQrPayload } = require('./shared/qr');
const { buildEvent, recordActivity } = require('./shared/activity');
const { resolveLang, messages, dateLocale } = require('./shared/i18n');

const RENDER_TIMEOUT_MS = 10000;
const FONT_DIR = path.join(__dirname, 'fonts');
const FONT_FILES = fs.existsSync(FONT_DIR) ? fs.readdirSync(FONT_DIR).filter((f) => f.endsWith('.ttf')).map((f) => path.join(FONT_DIR, f)) : [];
const esc = (s) => String(s ?? '').replace(/[<>&"']/g, (c) => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;', "'": '&apos;' }[c]));

// Error con paso nombrado para el cuerpo { error, step, message }.
class PosterError extends Error {
  constructor(statusCode, step, message) {
    super(message);
    this.statusCode = statusCode;
    this.step = step;
  }
}

function wrapText(text, max) {
  const lines = []; let cur = '';
  for (const w of String(text || '').split(/\s+/)) {
    if ((cur + ' ' + w).trim().length > max) { lines.push(cur); cur = w; } else cur = (cur + ' ' + w).trim();
  }
  if (cur) lines.push(cur);
  return lines.filter((l) => l !== '');
}
const tspans = (lines, x, dy) => lines.map((l, i) => `<tspan x="${x}" dy="${i ? dy : 0}">${esc(l)}</tspan>`).join('');

async function photoDataUri(key, lang) {
  if (!key) return null;
  try {
    const o = await s3.send(new GetObjectCommand({ Bucket: BUCKET, Key: key }));
    const buf = Buffer.from(await o.Body.transformToByteArray());
    return `data:${o.ContentType || 'image/jpeg'};base64,${buf.toString('base64')}`;
  } catch {
    throw new PosterError(502, 'photo_fetch_failed', messages(lang).errPosterPhoto);
  }
}

function buildSvg(c, photo, qr, lang = 'es') {
  const m = messages(lang);
  const d = c.disappearance || {};
  const loc = d.location || {};
  const person = c.person || {};
  const physical = c.physical || {};
  const marks = (physical.distinguishingMarks || []).join(', ');
  const seen = new Date(d.lastSeenAt).toLocaleString(dateLocale(lang), { timeZone: process.env.TZ_NAME || 'America/Guatemala' });
  const urgent = !!(c.medical && c.medical.needsUrgentMedication);
  const family = esc(process.env.FONT_FAMILY || 'Noto Sans');
  // Bloque de medicación urgente (fuente de 32 px, mayor que 24 px) justo encima del QR.
  const medBlock = urgent
    ? `<rect x="60" y="1060" width="960" height="70" fill="#c62828"/>
  <text x="540" y="1107" font-size="32" font-weight="700" fill="#ffffff" text-anchor="middle">${esc(m.posterUrgentMed)}</text>`
    : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="1350" viewBox="0 0 1080 1350" font-family="${family}">
  <rect width="1080" height="1350" fill="#ffffff"/>
  <rect width="1080" height="150" fill="#c62828"/>
  <text x="540" y="100" font-size="76" font-weight="700" fill="#fff" text-anchor="middle">${esc(m.posterWanted)}</text>
  <rect x="60" y="180" width="460" height="540" fill="#eeeeee"/>
  ${photo ? `<image href="${photo}" x="60" y="180" width="460" height="540" preserveAspectRatio="xMidYMid slice"/>` : `<text x="290" y="460" font-size="30" fill="#777" text-anchor="middle">${esc(m.posterNoPhoto)}</text>`}
  <text x="560" y="230" font-size="46" font-weight="700" fill="#111">${tspans(wrapText(person.fullName, 20), 560, 54)}</text>
  <text x="560" y="360" font-size="30" fill="#333">${esc(m.posterAge(person.age))}</text>
  <text x="560" y="405" font-size="30" fill="#333">${esc(m.posterGender(person.gender))}</text>
  <text x="560" y="450" font-size="30" fill="#333">${esc(m.posterHeight(physical.heightCm ? m.heightText(physical.heightCm) : m.posterNA))}</text>
  <text x="560" y="495" font-size="26" fill="#333">${tspans(wrapText(m.posterMarks(marks || m.posterNA), 28).slice(0, 5), 560, 34)}</text>
  <text x="60" y="790" font-size="32" font-weight="700" fill="#111">${esc(m.posterLastSeen)}</text>
  <text x="60" y="835" font-size="30" fill="#333">${esc(seen)}</text>
  <text x="60" y="880" font-size="28" fill="#333">${tspans(wrapText(loc.address || `${loc.lat}, ${loc.lon}`, 62).slice(0, 2), 60, 36)}</text>
  <text x="60" y="960" font-size="32" font-weight="700" fill="#111">${esc(m.posterClothing)}</text>
  <text x="60" y="1005" font-size="28" fill="#333">${tspans(wrapText(d.clothing, 62).slice(0, 2), 60, 36)}</text>
  ${medBlock}
  <rect x="60" y="1145" width="960" height="2" fill="#c62828"/>
  <image href="${qr}" x="60" y="1165" width="170" height="170"/>
  <text x="260" y="1220" font-size="30" font-weight="700" fill="#111">${esc(m.posterScanQr)}</text>
  <text x="260" y="1265" font-size="26" fill="#333">${esc(m.posterContact(process.env.PUBLIC_CONTACT || '911'))}</text>
  <text x="260" y="1310" font-size="22" fill="#777">${esc(m.posterCaseShare(String(c.caseId).slice(0, 8)))}</text>
</svg>`;
}

async function render(c, lang) {
  const m = messages(lang);
  let qr;
  let png;
  const payload = buildQrPayload(c, process.env.PORTAL_URL ? `${process.env.PORTAL_URL}/case/${c.caseId}` : '', process.env.PUBLIC_CONTACT || '');
  try {
    qr = await QRCode.toDataURL(JSON.stringify(payload), { errorCorrectionLevel: 'M', margin: 1, width: 360 });
  } catch {
    throw new PosterError(500, 'poster_generation_failed', m.errPosterQr);
  }
  const photo = await photoDataUri(c.media && c.media.mainPhotoKey, lang);
  try {
    png = new Resvg(buildSvg(c, photo, qr, lang), {
      font: { fontFiles: FONT_FILES, loadSystemFonts: false, defaultFontFamily: process.env.FONT_FAMILY || 'Noto Sans' },
    }).render().asPng();
  } catch {
    throw new PosterError(500, 'poster_generation_failed', m.errPosterImage);
  }
  return { png, payload };
}

async function generate(c, lang) {
  const m = messages(lang);
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new PosterError(500, 'poster_generation_failed', m.errPosterTimeout)), RENDER_TIMEOUT_MS);
  });
  try {
    const { png, payload } = await Promise.race([render(c, lang), timeout]);
    const key = `posters/${c.caseId}.png`;
    try {
      await s3.send(new PutObjectCommand({ Bucket: BUCKET, Key: key, Body: png, ContentType: 'image/png' }));
    } catch {
      throw new PosterError(502, 'poster_store_failed', m.errPosterStore);
    }
    let posterUrl;
    try {
      posterUrl = await presignGet(key, GET_POSTER_SECONDS);
    } catch {
      throw new PosterError(500, 'poster_generation_failed', m.errPosterSign);
    }
    return { posterKey: key, posterUrl, qrPayload: payload, expiresInSeconds: GET_POSTER_SECONDS };
  } finally {
    clearTimeout(timer);
  }
}

// Orden: 404 (sin escritura en S3), 403 (ni Staff ni dueño), luego generación.
// Devuelve { ok: true, body } o { ok: false, statusCode, body: { error, step, message } }.
async function run(user, caseId, lang) {
  const m = messages(lang);
  const out = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  const c = out && out.Item;
  if (!c) throw new HttpError(404, m.errNotFound);
  if (!can(user, ACTIONS.POSTER, c)) throw new HttpError(403, m.errForbidden);
  const event = (result) => recordActivity(buildEvent('POSTER_GENERATED', user.sub, { caseId, result }, Date.now(), randomUUID()));
  try {
    const body = await generate(c, lang);
    await event('success');
    return { ok: true, body };
  } catch (err) {
    await event('failed');
    const step = (err instanceof PosterError && err.step) || 'poster_generation_failed';
    const statusCode = (err instanceof PosterError && err.statusCode) || 500;
    const message = (err instanceof PosterError && err.message) || m.errPosterGeneric;
    return { ok: false, statusCode, body: { error: message, step, message } };
  }
}

// Idioma: ?lang, primer tag de Accept-Language, campo lang (invocación directa), es.
function langFromEvent(event) {
  const q = event && event.queryStringParameters && event.queryStringParameters.lang;
  if (q) return resolveLang(q);
  const h = (event && event.headers) || {};
  const key = Object.keys(h).find((k) => k.toLowerCase() === 'accept-language');
  const first = key && typeof h[key] === 'string' ? h[key].split(',')[0].split(';')[0].trim() : '';
  if (first) return resolveLang(first);
  return resolveLang(event && event.lang);
}

const apiHandler = wrap(async (event) => {
  const lang = langFromEvent(event);
  if (event.httpMethod !== 'GET') throw new HttpError(405, messages(lang).errMethodNotAllowed);
  const user = needUser(event);
  const r = await run(user, event.pathParameters && event.pathParameters.caseId, lang);
  return res(r.ok ? 200 : r.statusCode, r.body);
});

// Invocación interna del publisher: misma autorización con la identidad pasada (Case_Owner).
async function internalHandler(event) {
  const lang = langFromEvent(event);
  const m = messages(lang);
  const a = event.actor;
  const user = a && a.sub ? { sub: a.sub, email: a.email, groups: Array.isArray(a.groups) ? a.groups : [] } : null;
  const fail = (statusCode, step, message) => ({ error: message, step, message, statusCode });
  if (!user) return fail(401, 'poster_generation_failed', m.errUnauthenticated);
  try {
    const r = await run(user, event.caseId, lang);
    return r.ok ? r.body : { ...r.body, statusCode: r.statusCode };
  } catch (err) {
    if (err instanceof HttpError) return fail(err.statusCode, 'poster_generation_failed', err.message);
    return fail(500, 'poster_generation_failed', m.errPosterGeneric);
  }
}

exports.handler = async (event, ctx) => (event && event.httpMethod ? apiHandler(event, ctx) : internalHandler(event || {}));
exports._internal = { buildSvg, wrapText, run, langFromEvent };
