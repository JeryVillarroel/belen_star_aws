'use strict';
// Pure helpers for owner-only Case_Data updates (Requirement 18). No AWS access.
// 401 is decided before the case is loaded and 400 (validation) after decideUpdate.

const CLOSED = ['ENCONTRADO', 'CERRADO'];

function decideUpdate(user, caseItem) {
  if (!caseItem) return { code: 404, error: 'Caso no encontrado' };
  if (!user || !user.sub || user.sub !== caseItem.ownerSub) {
    return { code: 403, error: 'Solo el propietario del caso puede modificar sus datos' };
  }
  if (CLOSED.includes(caseItem.status)) {
    return { code: 409, error: 'No se modifican casos en estado ENCONTRADO o CERRADO' };
  }
  return { ok: true };
}

// Replaces Case_Data with the validated values and keeps protected fields as stored.
function mergeCaseUpdate(stored, validated) {
  const s = stored || {};
  const v = validated || {};
  const merged = { ...v };
  for (const k of ['caseId', 'ownerSub', 'status', 'createdAt', 'media', 'publishResults', 'updatedAt']) {
    if (s[k] !== undefined) merged[k] = s[k];
    else delete merged[k];
  }
  merged.legal = { ...(v.legal || {}) };
  if (s.legal && s.legal.complainantWhatsappVerified !== undefined) {
    merged.legal.complainantWhatsappVerified = s.legal.complainantWhatsappVerified;
  } else {
    delete merged.legal.complainantWhatsappVerified;
  }
  return merged;
}

const isPlain = (x) => x !== null && typeof x === 'object' && !Array.isArray(x);

function collect(a, b, prefix, out) {
  const keys = new Set([...Object.keys(isPlain(a) ? a : {}), ...Object.keys(isPlain(b) ? b : {})]);
  for (const k of keys) {
    const path = prefix ? `${prefix}.${k}` : k;
    const x = isPlain(a) ? a[k] : undefined;
    const y = isPlain(b) ? b[k] : undefined;
    if (JSON.stringify(x) === JSON.stringify(y)) continue;
    out.add(path);
    if (isPlain(x) || isPlain(y)) collect(x, y, path, out);
  }
}

// Sorted top-level and nested (dotted) names of the fields whose value changed. updatedAt is ignored.
function changedFields(stored, merged) {
  const out = new Set();
  collect(stored || {}, merged || {}, '', out);
  out.delete('updatedAt');
  return [...out].sort();
}

module.exports = { decideUpdate, mergeCaseUpdate, changedFields };
