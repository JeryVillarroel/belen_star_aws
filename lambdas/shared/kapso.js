'use strict';
// Cliente WhatsApp vía Kapso (proxy compatible con la WhatsApp Cloud API de Meta).
// Solo envía mensajes de texto e imagen (sin plantillas).
// Variables: KAPSO_MODE ('sandbox' por defecto | 'production'), KAPSO_API_KEY, KAPSO_PHONE_NUMBER_ID,
//            KAPSO_BASE_URL (opcional), KAPSO_MESSAGE_LANG (opcional: 'es' por defecto | 'en').
// deploy.ps1 entrega en KAPSO_API_KEY y KAPSO_PHONE_NUMBER_ID las credenciales del modo elegido.
//  - sandbox: numero sandbox de Kapso. El destinatario debe haberse unido al sandbox y escribir
//    al numero (ventana de 24 h de Meta) para recibir texto libre.
//  - production: cuenta de WhatsApp Business de Meta conectada en Kapso.
const DEFAULT_BASE = 'https://api.kapso.ai/meta/whatsapp/v24.0';
const MODES = ['sandbox', 'production'];
const SEND_TIMEOUT_MS = 10000;

// Modo efectivo. Cualquier valor desconocido o vacío cae en 'sandbox' (valor seguro por defecto).
function getMode(env = process.env) {
  const m = String(env.KAPSO_MODE || '').trim().toLowerCase();
  return MODES.includes(m) ? m : 'sandbox';
}

const baseUrl = () => process.env.KAPSO_BASE_URL || DEFAULT_BASE;

async function send(payload) {
  if (!process.env.KAPSO_API_KEY || !process.env.KAPSO_PHONE_NUMBER_ID) throw new Error('Kapso no configurado');
  const r = await fetch(`${baseUrl()}/${process.env.KAPSO_PHONE_NUMBER_ID}/messages`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-API-Key': process.env.KAPSO_API_KEY },
    body: JSON.stringify({ messaging_product: 'whatsapp', ...payload }),
  });
  const text = await r.text();
  if (!r.ok) throw new Error(`Kapso ${r.status}: ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : {};
}

const digits = (p) => String(p).replace(/\D/g, '');

const sendText = (to, body) => send({ to: digits(to), type: 'text', text: { body, preview_url: true } });
const sendImage = (to, link, caption) => send({ to: digits(to), type: 'image', image: { link, caption } });

// Mensaje del código de verificación. En sandbox lleva una marca para distinguirlo del real.
// El código solo viaja en el cuerpo de la petición y nunca se registra.
function buildVerificationMessage(code, mode = getMode(), lang = process.env.KAPSO_MESSAGE_LANG) {
  const en = String(lang || '').toLowerCase() === 'en';
  const base = en
    ? `Your Belen Star verification code is ${code}. It expires in 10 minutes. Do not share it.`
    : `Su código de verificación de Belen Star es ${code}. Vence en 10 minutos. No lo comparta.`;
  return mode === 'sandbox' ? `[SANDBOX] ${base}` : base;
}

// 131026/131021/1013/133010: número inválido o sin WhatsApp. 131030: destinatario fuera de la lista
// permitida (en sandbox, el número aún no se unió al sandbox).
const INVALID_CODES = new Set([131026, 131021, 1013, 133010, 131030]);

// Envía el código por texto. Devuelve { ok: true }, { invalidNumber: true } o { error: true }.
async function sendVerificationCode(phone, code) {
  if (!process.env.KAPSO_API_KEY || !process.env.KAPSO_PHONE_NUMBER_ID) return { error: true };
  const body = buildVerificationMessage(code);
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), SEND_TIMEOUT_MS);
  try {
    const r = await fetch(`${baseUrl()}/${process.env.KAPSO_PHONE_NUMBER_ID}/messages`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-API-Key': process.env.KAPSO_API_KEY },
      body: JSON.stringify({ messaging_product: 'whatsapp', to: digits(phone), type: 'text', text: { body, preview_url: false } }),
      signal: ctrl.signal,
    });
    if (r.ok) return { ok: true };
    let parsed = {};
    try { parsed = JSON.parse(await r.text()); } catch (_) { /* cuerpo no JSON */ }
    const err = parsed.error || {};
    const msg = String(err.message || err.error_data?.details || '').toLowerCase();
    if (INVALID_CODES.has(Number(err.code)) || /not a valid whatsapp|not.*whatsapp (user|account|number)|invalid (phone|recipient|number)|not in allowed list/.test(msg)) {
      return { invalidNumber: true };
    }
    console.error(`Kapso send error mode=${getMode()} status=${r.status} code=${err.code ?? 'n/a'}`);
    return { error: true };
  } catch (e) {
    console.error(`Kapso send failure: ${e && e.name === 'AbortError' ? 'timeout' : 'network'}`);
    return { error: true };
  } finally {
    clearTimeout(timer);
  }
}

module.exports = { sendText, sendImage, sendVerificationCode, buildVerificationMessage, getMode, MODES };