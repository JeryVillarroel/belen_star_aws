'use strict';
// Pure helpers for publishing and retrying publications (Requirement 6). No AWS access.

const CHANNELS = ['facebook', 'whatsapp', 'tiktok'];
const CLOSED = ['ENCONTRADO', 'CERRADO'];
const RESULT_STATUSES = ['success', 'failed', 'not_configured'];
const POSTER_STEP = 'poster_generation_failed';

// Maps Facebook/WhatsApp/TikTok (any case) to the stored key; returns null when not a channel.
function normalizeChannel(channel) {
  if (typeof channel !== 'string') return null;
  const key = channel.trim().toLowerCase();
  return CHANNELS.includes(key) ? key : null;
}

// Shared order: 404, 403 (owner only), 409 (closed case). Returns null when those pass.
function baseDecision(user, caseItem) {
  if (!caseItem) return { code: 404, error: 'Caso no encontrado' };
  if (!user || !user.sub || user.sub !== caseItem.ownerSub) {
    return { code: 403, error: 'Solo el propietario del caso puede publicar' };
  }
  if (CLOSED.includes(caseItem.status)) {
    return { code: 409, error: 'No se publican casos en estado ENCONTRADO o CERRADO' };
  }
  return null;
}

function decidePublish(user, caseItem, channels) {
  const base = baseDecision(user, caseItem);
  if (base) return base;
  if (!Array.isArray(channels) || channels.length === 0) {
    return { code: 400, error: 'channels debe ser una lista no vacía', details: ['channels'] };
  }
  const invalid = channels.filter((c) => normalizeChannel(c) === null);
  if (invalid.length) {
    return { code: 400, error: 'Canal no válido; use Facebook, WhatsApp o TikTok', details: invalid.map((c) => `channels: ${String(c)}`) };
  }
  return { ok: true };
}

function decideRetry(user, caseItem, channel) {
  const base = baseDecision(user, caseItem);
  if (base) return base;
  const key = normalizeChannel(channel);
  if (key === null) {
    return { code: 400, error: `Canal no válido: ${String(channel)}`, channel: String(channel), state: 'invalid' };
  }
  const current = caseItem.publishResults && caseItem.publishResults[key];
  const state = current && current.status ? current.status : 'none';
  if (state !== 'failed') {
    return { code: 400, error: `El canal ${key} no se puede reintentar (estado actual: ${state})`, channel: key, state };
  }
  return { ok: true };
}

// Replaces only the processed channels; every other stored result stays untouched.
function mergeResults(prev, outcomes) {
  const merged = { ...(prev || {}) };
  const list = Array.isArray(outcomes) ? outcomes : Object.values(outcomes || {});
  for (const o of list) {
    const key = o && normalizeChannel(o.channel);
    if (key) merged[key] = { ...o, channel: key };
  }
  return merged;
}

// Builds { channel, status, reason?, step?, message?, attemptedAt } from a channel outcome.
function toPublishResult(outcome, now) {
  const o = outcome || {};
  const channel = normalizeChannel(o.channel) || o.channel;
  const status = RESULT_STATUSES.includes(o.status) ? o.status : 'failed';
  const result = { channel, status, attemptedAt: now };
  if (status === 'success') return result;
  result.reason = o.reason || (status === 'not_configured' ? 'Canal no configurado' : 'Error al publicar');
  if (status === 'failed') {
    result.step = o.step || `${channel}_publish_failed`;
    result.message = o.message || result.reason;
  } else if (o.message) {
    result.message = o.message;
  }
  return result;
}

function posterFailureResult(channel, message, now) {
  const msg = message || 'No se pudo generar el cartel';
  return {
    channel: normalizeChannel(channel) || channel,
    status: 'failed',
    reason: msg,
    step: POSTER_STEP,
    message: msg,
    attemptedAt: now,
  };
}

module.exports = {
  CHANNELS, POSTER_STEP, normalizeChannel, decidePublish, decideRetry,
  mergeResults, toPublishResult, posterFailureResult,
};
