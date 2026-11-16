'use strict';
// Cliente WhatsApp vÃ­a Kapso (proxy compatible con la WhatsApp Cloud API de Meta).
// Variables: KAPSO_API_KEY, KAPSO_PHONE_NUMBER_ID, KAPSO_BASE_URL (opcional).
const BASE = process.env.KAPSO_BASE_URL || 'https://api.kapso.ai/meta/whatsapp/v24.0';

async function send(payload) {
  if (!process.env.KAPSO_API_KEY || !process.env.KAPSO_PHONE_NUMBER_ID) throw new Error('Kapso no configurado');
  const r = await fetch(`${BASE}/${process.env.KAPSO_PHONE_NUMBER_ID}/messages`, {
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

const INVALID_CODES = new Set([131026, 131021, 1013, 133010]);
const TEMPLATE_TIMEOUT_MS = 10000;

// Envía una plantilla de WhatsApp. Devuelve { ok: true }, { invalidNumber: true } o { error: true }.
// Los parámetros (p. ej. el código) solo viajan en el cuerpo de la petición y nunca se registran.
async function sendTemplate(phone, templateId, params) {
  if (!process.env.KAPSO_API_KEY || !process.env.KAPSO_PHONE_NUMBER_ID || !templateId) return { error: true };
  const values = (params || []).map((v) => ({ type: 'text', text: String(v) }));
  const template = { name: templateId, language: { code: process.env.KAPSO_TEMPLATE_LANGUAGE || 'es' } };
  if (values.length) template.components = [{ type: 'body', parameters: values }];
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TEMPLATE_TIMEOUT_MS);
  try {
    const r = await fetch(`${BASE}/${process.env.KAPSO_PHONE_NUMBER_ID}/messages`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-API-Key': process.env.KAPSO_API_KEY },
      body: JSON.stringify({ messaging_product: 'whatsapp', to: digits(phone), type: 'template', template }),
      signal: ctrl.signal,
    });
    if (r.ok) return { ok: true };
    let body = {};
    try { body = JSON.parse(await r.text()); } catch (_) { /* cuerpo no JSON */ }
    const err = body.error || {};
    const msg = String(err.message || err.error_data?.details || '').toLowerCase();
    if (INVALID_CODES.has(Number(err.code)) || /not a valid whatsapp|not.*whatsapp (user|account|number)|invalid (phone|recipient|number)/.test(msg)) {
      return { invalidNumber: true };
    }
    console.error(`Kapso template error status=${r.status} code=${err.code ?? 'n/a'}`);
    return { error: true };
  } catch (e) {
    console.error(`Kapso template failure: ${e && e.name === 'AbortError' ? 'timeout' : 'network'}`);
    return { error: true };
  } finally {
    clearTimeout(timer);
  }
}
module.exports = { sendText, sendImage, sendTemplate };
