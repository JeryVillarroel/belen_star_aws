'use strict';
// Pure ownership check for the BELENSTAR schema objects (Requirements 17.14, 5.15).
// verifyOwnership(rows, expected) -> { ok, problems: [{ name, owner|null }] }
// rows: ALL_OBJECTS results, either objects ({ OBJECT_NAME, OBJECT_TYPE, OWNER } in any case)
//       or arrays [object_name, object_type, owner].
// expected: object names (strings) that must exist and be owned by BELENSTAR.

const OWNER = 'BELENSTAR';

function normalizeRow(row) {
  if (Array.isArray(row)) return { name: row[0], owner: row[2] };
  const r = row || {};
  const pick = (k) => (r[k] !== undefined ? r[k] : r[k.toUpperCase()] !== undefined ? r[k.toUpperCase()] : r[k.toLowerCase()]);
  return { name: pick('OBJECT_NAME'), owner: pick('OWNER') };
}

function verifyOwnership(rows, expected, owner = OWNER) {
  const byName = new Map();
  for (const row of Array.isArray(rows) ? rows : []) {
    const { name, owner: o } = normalizeRow(row);
    if (typeof name !== 'string') continue;
    const key = name.toUpperCase();
    if (!byName.has(key)) byName.set(key, []);
    byName.get(key).push(typeof o === 'string' ? o.toUpperCase() : null);
  }
  const problems = [];
  for (const name of Array.isArray(expected) ? expected : []) {
    const owners = byName.get(String(name).toUpperCase());
    if (!owners || owners.length === 0) {
      problems.push({ name, owner: null });
      continue;
    }
    const wrong = owners.find((o) => o !== owner);
    if (wrong !== undefined) problems.push({ name, owner: wrong });
  }
  return { ok: problems.length === 0, problems };
}

module.exports = { verifyOwnership, OWNER };
