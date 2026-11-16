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

async function photoDataUri(key) {
  if (!key) return null;
  try {
    const o = await s3.send(new GetObjectCommand({ Bucket: BUCKET, Key: key }));
    const buf = Buffer.from(await o.Body.transformToByteArray());
    return `data:${o.ContentType || 'image/jpeg'};base64,${buf.toString('base64')}`;
  } catch {
    throw new PosterError(502, 'photo_fetch_failed', 'No se pudo obtener la fotografía principal del caso');
  }
}

function buildSvg(c, photo, qr) {
  const d = c.disappearance || {};
  const loc = d.location || {};
  const person = c.person || {};
  const physical = c.physical || {};
  const marks = (physical.distinguishingMarks || []).join(', ');
  const seen = new Date(d.lastSeenAt).toLocaleString('es-GT', { timeZone: process.env.TZ_NAME || 'America/Guatemala' });
  const urgent = !!(c.medical && c.medical.needsUrgentMedication);
  const family = esc(process.env.FONT_FAMILY || 'Noto Sans');
  // Bloque de medicación urgente (fuente de 32 px, mayor que 24 px) justo encima del QR.
  const medBlock = urgent
    ? `<rect x="60" y="1060" width="960" height="70" fill="#c62828"/>
  <text x="540" y="1107" font-size="32" font-weight="700" fill="#ffffff" text-anchor="middle">REQUIERE MEDICACIÓN URGENTE</text>`
    : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="1350" viewBox="0 0 1080 1350" font-family="${family}">
  <rect width="1080" height="1350" fill="#ffffff"/>
  <rect width="1080" height="150" fill="#c62828"/>
  <text x="540" y="100" font-size="76" font-weight="700" fill="#fff" text-anchor="middle">SE BUSCA</text>
  <rect x="60" y="180" width="460" height="540" fill="#eeeeee"/>
  ${photo ? `<image href="${photo}" x="60" y="180" width="460" height="540" preserveAspectRatio="xMidYMid slice"/>` : '<text x="290" y="460" font-size="30" fill="#777" text-anchor="middle">Sin fotografía</text>'}
  <text x="560" y="230" font-size="46" font-weight="700" fill="#111">${tspans(wrapText(person.fullName, 20), 560, 54)}</text>
  <text x="560" y="360" font-size="30" fill="#333">Edad: ${esc(person.age)} años</text>
  <text x="560" y="405" font-size="30" fill="#333">Género: ${esc(person.gender)}</text>
  <text x="560" y="450" font-size="30" fill="#333">Estatura: ${esc(physical.heightCm ? physical.heightCm + ' cm' : 'N/D')}</text>
  <text x="560" y="495" font-size="26" fill="#333">${tspans(wrapText('Señas: ' + (marks || 'N/D'), 28).slice(0, 5), 560, 34)}</text>
  <text x="60" y="790" font-size="32" font-weight="700" fill="#111">Visto por última vez</text>
  <text x="60" y="835" font-size="30" fill="#333">${esc(seen)}</text>
  <text x="60" y="880" font-size="28" fill="#333">${tspans(wrapText(loc.address || `${loc.lat}, ${loc.lon}`, 62).slice(0, 2), 60, 36)}</text>
  <text x="60" y="960" font-size="32" font-weight="700" fill="#111">Vestimenta</text>
  <text x="60" y="1005" font-size="28" fill="#333">${tspans(wrapText(d.clothing, 62).slice(0, 2), 60, 36)}</text>
  ${medBlock}
  <rect x="60" y="1145" width="960" height="2" fill="#c62828"/>
  <image href="${qr}" x="60" y="1165" width="170" height="170"/>
  <text x="260" y="1220" font-size="30" font-weight="700" fill="#111">Escanee el QR con los datos del caso</text>
  <text x="260" y="1265" font-size="26" fill="#333">Si tiene información llame al ${esc(process.env.PUBLIC_CONTACT || '911')}</text>
  <text x="260" y="1310" font-size="22" fill="#777">Caso ${esc(String(c.caseId).slice(0, 8))} · Compártalo</text>
</svg>`;
}

async function render(c) {
  let qr;
  let png;
  const payload = buildQrPayload(c, process.env.PORTAL_URL ? `${process.env.PORTAL_URL}/case/${c.caseId}` : '', process.env.PUBLIC_CONTACT || '');
  try {
    qr = await QRCode.toDataURL(JSON.stringify(payload), { errorCorrectionLevel: 'M', margin: 1, width: 360 });
  } catch {
    throw new PosterError(500, 'poster_generation_failed', 'No se pudo generar el código QR');
  }
  const photo = await photoDataUri(c.media && c.media.mainPhotoKey);
  try {
    png = new Resvg(buildSvg(c, photo, qr), {
      font: { fontFiles: FONT_FILES, loadSystemFonts: false, defaultFontFamily: process.env.FONT_FAMILY || 'Noto Sans' },
    }).render().asPng();
  } catch {
    throw new PosterError(500, 'poster_generation_failed', 'No se pudo generar la imagen del afiche');
  }
  return { png, payload };
}

async function generate(c) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new PosterError(500, 'poster_generation_failed', 'La generación del afiche superó el tiempo límite')), RENDER_TIMEOUT_MS);
  });
  try {
    const { png, payload } = await Promise.race([render(c), timeout]);
    const key = `posters/${c.caseId}.png`;
    try {
      await s3.send(new PutObjectCommand({ Bucket: BUCKET, Key: key, Body: png, ContentType: 'image/png' }));
    } catch {
      throw new PosterError(502, 'poster_store_failed', 'No se pudo guardar el afiche');
    }
    let posterUrl;
    try {
      posterUrl = await presignGet(key, GET_POSTER_SECONDS);
    } catch {
      throw new PosterError(500, 'poster_generation_failed', 'No se pudo firmar la URL del afiche');
    }
    return { posterKey: key, posterUrl, qrPayload: payload, expiresInSeconds: GET_POSTER_SECONDS };
  } finally {
    clearTimeout(timer);
  }
}

// Orden: 404 (sin escritura en S3), 403 (ni Staff ni dueño), luego generación.
// Devuelve { ok: true, body } o { ok: false, statusCode, body: { error, step, message } }.
async function run(user, caseId) {
  const out = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  const c = out && out.Item;
  if (!c) throw new HttpError(404, 'Caso no encontrado');
  if (!can(user, ACTIONS.POSTER, c)) throw new HttpError(403, 'No tiene acceso a este caso');
  const event = (result) => recordActivity(buildEvent('POSTER_GENERATED', user.sub, { caseId, result }, Date.now(), randomUUID()));
  try {
    const body = await generate(c);
    await event('success');
    return { ok: true, body };
  } catch (err) {
    await event('failed');
    const step = (err instanceof PosterError && err.step) || 'poster_generation_failed';
    const statusCode = (err instanceof PosterError && err.statusCode) || 500;
    const message = (err instanceof PosterError && err.message) || 'No se pudo generar el afiche';
    return { ok: false, statusCode, body: { error: message, step, message } };
  }
}

const apiHandler = wrap(async (event) => {
  if (event.httpMethod !== 'GET') throw new HttpError(405, 'Método no permitido');
  const user = needUser(event);
  const r = await run(user, event.pathParameters && event.pathParameters.caseId);
  return res(r.ok ? 200 : r.statusCode, r.body);
});

// Invocación interna del publisher: misma autorización con la identidad pasada (Case_Owner).
async function internalHandler(event) {
  const a = event.actor;
  const user = a && a.sub ? { sub: a.sub, email: a.email, groups: Array.isArray(a.groups) ? a.groups : [] } : null;
  const fail = (statusCode, step, message) => ({ error: message, step, message, statusCode });
  if (!user) return fail(401, 'poster_generation_failed', 'No autenticado');
  try {
    const r = await run(user, event.caseId);
    return r.ok ? r.body : { ...r.body, statusCode: r.statusCode };
  } catch (err) {
    if (err instanceof HttpError) return fail(err.statusCode, 'poster_generation_failed', err.message);
    return fail(500, 'poster_generation_failed', 'No se pudo generar el afiche');
  }
}

exports.handler = async (event, ctx) => (event && event.httpMethod ? apiHandler(event, ctx) : internalHandler(event || {}));
exports._internal = { buildSvg, wrapText, run };
