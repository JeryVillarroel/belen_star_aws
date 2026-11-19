'use strict';
// Funciones puras para ordenar eventos por SequenceNumber de DynamoDB Streams.
// El SequenceNumber es un decimal de hasta 40 dígitos: se compara siempre con BigInt.

function toBig(v) {
  if (typeof v === 'bigint') return v;
  if (v === null || v === undefined || v === '') {
    throw new TypeError('SequenceNumber vacío');
  }
  const s = String(v).trim();
  if (!/^\d+$/.test(s)) throw new TypeError('SequenceNumber inválido');
  return BigInt(s);
}

/** Devuelve -1, 0 o 1 según a < b, a == b, a > b. */
function compareSeq(a, b) {
  const x = toBig(a);
  const y = toBig(b);
  return x < y ? -1 : x > y ? 1 : 0;
}

/** Modelo en JS de `t.LAST_SEQ < s.LAST_SEQ`. Una secuencia almacenada nula siempre se reemplaza. */
function shouldApply(storedSeq, incomingSeq) {
  if (storedSeq === null || storedSeq === undefined) return true;
  return toBig(storedSeq) < toBig(incomingSeq);
}

/**
 * Modelo de referencia: devuelve el evento con mayor `seq` (o null si no hay eventos).
 * Ante secuencias iguales conserva el primero visto (idempotencia).
 */
function foldFinalState(events) {
  let best = null;
  for (const ev of events || []) {
    if (best === null || shouldApply(best.seq, ev.seq)) best = ev;
  }
  return best;
}

module.exports = { compareSeq, shouldApply, foldFinalState };
