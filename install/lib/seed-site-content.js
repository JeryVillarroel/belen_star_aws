'use strict';
// Validates database/seed/site-content.json and converts it to DynamoDB items (Requirements 21.6-21.8).
// Library: const { buildItems, toDdb } = require('./seed-site-content');
// CLI (seed-site-content.ps1): node install/lib/seed-site-content.js <seedFile> [outputFile]
//   Writes a JSON array of { label, item } (item in DynamoDB attribute-value JSON) to outputFile, or stdout.
//   Exits 1, naming the invalid item and its fields on stderr, BEFORE producing any output.
const fs = require('fs');
const path = require('path');
const {
  contactToItem, validateContact, validateSiteConfig,
} = require('../../lambdas/shared/siteContent');

const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

// Plain JS value -> DynamoDB attribute value.
function toDdb(v) {
  if (v === null || v === undefined) return { NULL: true };
  if (typeof v === 'boolean') return { BOOL: v };
  if (typeof v === 'number') return { N: String(v) };
  if (typeof v === 'string') return { S: v };
  if (Array.isArray(v)) return { L: v.map(toDdb) };
  const m = {};
  for (const [k, val] of Object.entries(v)) if (val !== undefined) m[k] = toDdb(val);
  return { M: m };
}

const toDdbItem = (item) => {
  const out = {};
  for (const [k, v] of Object.entries(item)) if (v !== undefined) out[k] = toDdb(v);
  return out;
};

// Deterministic timestamp so a second run writes identical items (Requirement 21.7).
function stableUpdatedAt(seed) {
  if (typeof seed.updatedAt === 'string') return seed.updatedAt;
  const dates = [
    ...(seed.contacts || []).map((c) => c && c.verifiedAt),
    ...(seed.sources || []).map((s) => s && s.consultedAt),
  ].filter((d) => typeof d === 'string' && /^\d{4}-\d{2}-\d{2}/.test(d)).map((d) => d.slice(0, 10));
  const max = dates.sort().pop() || '2025-01-01';
  return `${max}T00:00:00.000Z`;
}

// Returns { items: [{label, item}], errors: [string] }. `item` is a plain JS item.
function buildItems(seed, now = new Date()) {
  const errors = [];
  const items = [];
  if (!isObj(seed)) return { items, errors: ['seed: expected a JSON object'] };
  const updatedAt = stableUpdatedAt(seed);

  const contacts = Array.isArray(seed.contacts) ? seed.contacts : [];
  contacts.forEach((c, i) => {
    const id = isObj(c) && c.contactId ? `${c.countryCode}/${c.contactId}` : `#${i}`;
    const bad = validateContact(c, now);
    if (bad.length) { errors.push(`contacts[${i}] (${id}): invalid fields: ${bad.join(', ')}`); return; }
    items.push({ label: `contact ${id}`, item: contactToItem({ ...c, updatedAt }) });
  });

  const cfg = seed.config;
  const badCfg = validateSiteConfig(cfg);
  if (badCfg.length) errors.push(`config (SITE/CONFIG): invalid fields: ${badCfg.join(', ')}`);
  else {
    const item = { pk: 'SITE', sk: 'CONFIG', responseTimeText: cfg.responseTimeText, updatedAt };
    if (cfg.contactEmail !== undefined && cfg.contactEmail !== null) item.contactEmail = cfg.contactEmail;
    items.push({ label: 'config SITE/CONFIG', item });
  }

  const sources = Array.isArray(seed.sources) ? seed.sources : [];
  sources.forEach((s, i) => {
    const bad = [];
    if (!isObj(s)) bad.push('sourceKey');
    else {
      if (typeof s.sourceKey !== 'string' || !s.sourceKey.trim()) bad.push('sourceKey');
      if (typeof s.sourceName !== 'string' || !s.sourceName.trim()) bad.push('sourceName');
      if (typeof s.sourceUrl !== 'string' || !/^https:\/\/[^\s/]+/.test(s.sourceUrl) || /\s/.test(s.sourceUrl)) bad.push('sourceUrl');
      if (typeof s.consultedAt !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(s.consultedAt)) bad.push('consultedAt');
    }
    if (bad.length) { errors.push(`sources[${i}] (${isObj(s) && s.sourceKey ? s.sourceKey : `#${i}`}): invalid fields: ${bad.join(', ')}`); return; }
    items.push({
      label: `source ${s.sourceKey}`,
      item: {
        pk: 'SOURCES', sk: s.sourceKey, sourceKey: s.sourceKey,
        sourceName: s.sourceName, sourceUrl: s.sourceUrl, consultedAt: s.consultedAt, updatedAt,
      },
    });
  });
  return { items, errors };
}

function main(argv) {
  const [seedFile, output] = argv;
  try {
    if (!seedFile) throw new Error('Usage: node seed-site-content.js <seedFile> [outputFile]');
    const seed = JSON.parse(fs.readFileSync(path.resolve(seedFile), 'utf8').replace(/^\uFEFF/, ''));
    const { items, errors } = buildItems(seed);
    if (errors.length) {
      process.stderr.write(`Seed inválido, no se escribió nada:\n${errors.map((e) => `  - ${e}`).join('\n')}\n`);
      return 1;
    }
    const text = JSON.stringify(items.map((x) => ({ label: x.label, item: toDdbItem(x.item) })));
    if (output) fs.writeFileSync(output, text);
    else process.stdout.write(text);
    return 0;
  } catch (err) {
    process.stderr.write(`${err.message}\n`);
    return 1;
  }
}

if (require.main === module) process.exitCode = main(process.argv.slice(2));

module.exports = { buildItems, toDdb, toDdbItem, stableUpdatedAt };
