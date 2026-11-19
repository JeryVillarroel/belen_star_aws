'use strict';
// Métricas en Embedded Metric Format (una línea JSON por console.log). Espacio de nombres <prefijo>/OracleSync.
// Dimensión: Table. Sin PII.

const UNITS = {
  RecordsApplied: 'Count',
  RecordsSkippedStale: 'Count',
  RecordsFailed: 'Count',
  BatchDurationMs: 'Milliseconds',
  ReplicationLagSeconds: 'Seconds',
  AuthFailures: 'Count',
  ReconcileMissing: 'Count',
  ReconcileDifferent: 'Count',
  ReconcileOrphans: 'Count',
};

function namespace(prefix) {
  const p = prefix || process.env.SYNC_PREFIX || process.env.PREFIX || 'belen-star';
  return `${p}/OracleSync`;
}

/**
 * Construye el objeto EMF (puro). Ignora métricas desconocidas o no numéricas.
 * @param {Object<string, number>} values
 */
function buildEmf(values, { table = 'all', prefix, now = Date.now() } = {}) {
  const defs = [];
  const doc = {};
  for (const [name, v] of Object.entries(values || {})) {
    if (!UNITS[name] || typeof v !== 'number' || !Number.isFinite(v)) continue;
    defs.push({ Name: name, Unit: UNITS[name] });
    doc[name] = v;
  }
  if (!defs.length) return null;
  return {
    _aws: {
      Timestamp: now,
      CloudWatchMetrics: [{ Namespace: namespace(prefix), Dimensions: [['Table']], Metrics: defs }],
    },
    Table: String(table),
    ...doc,
  };
}

function emitMetrics(values, opts = {}) {
  const emf = buildEmf(values, opts);
  if (!emf) return null;
  (opts.write || console.log)(JSON.stringify(emf));
  return emf;
}

module.exports = { buildEmf, emitMetrics, namespace, UNITS };
