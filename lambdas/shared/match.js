'use strict';
// Pure face-match computation (Requirement 9).

const DEFAULT_THRESHOLD = 80;

// Item shape: { mediaId, type: 'image'|'video', similarity?: number, noFace?: boolean, error?: boolean,
//               noMainPhoto?: boolean }. `noMainPhoto` on any item means the Case has no main photo.
function classify(item) {
  if (item.noMainPhoto) return { status: 'CASO_SIN_FOTO_PRINCIPAL', similarity: null, scored: false };
  if (item.type === 'video') return { status: 'VIDEO_PENDIENTE_REVISION_MANUAL', similarity: null, scored: false };
  if (item.error) return { status: 'ERROR_ANALISIS', similarity: null, scored: false };
  if (item.noFace) return { status: 'SIN_ROSTRO_DETECTADO', similarity: 0, scored: true };
  const s = Number(item.similarity);
  return { status: 'ANALIZADO', similarity: Number.isFinite(s) ? s : 0, scored: true };
}

function computeMatch(items, threshold) {
  const list = Array.isArray(items) ? items : [];
  const hasNoPhoto = list.some((i) => i && i.noMainPhoto);
  const analysis = list.map((item) => {
    const r = classify(hasNoPhoto ? { ...item, noMainPhoto: true } : item);
    return {
      mediaId: item.mediaId !== undefined ? item.mediaId : item.key,
      status: r.status,
      similarity: r.similarity,
      scored: r.scored,
    };
  });
  const scored = analysis.filter((a) => a.scored).map((a) => a.similarity);
  const matchScore = scored.length ? Math.round(Math.max(...scored) * 100) / 100 : null;
  return {
    matchScore,
    likelyMatch: matchScore !== null && matchScore >= threshold,
    threshold,
    analysis: analysis.map(({ mediaId, status, similarity }) => ({ mediaId, status, similarity })),
  };
}

// Accepts the environment object (reads MATCH_THRESHOLD) or the raw configured value.
// A configured value is returned unchanged (numeric strings become numbers); 80 only when unset or empty.
function resolveThreshold(env) {
  const raw = env !== null && typeof env === 'object' && !Array.isArray(env) ? env.MATCH_THRESHOLD : env;
  if (raw === undefined || raw === null) return DEFAULT_THRESHOLD;
  if (typeof raw === 'string') {
    if (raw.trim() === '') return DEFAULT_THRESHOLD;
    const n = Number(raw);
    return Number.isNaN(n) ? raw : n;
  }
  return raw;
}

module.exports = { DEFAULT_THRESHOLD, computeMatch, resolveThreshold };
