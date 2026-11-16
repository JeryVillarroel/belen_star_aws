const test = require('node:test');
const assert = require('node:assert');
const fc = require('fast-check');

test('harness runs fast-check', () => {
  fc.assert(fc.property(fc.integer(), fc.integer(), (a, b) => a + b === b + a));
});

test('required directories exist', () => {
  const fs = require('node:fs');
  for (const d of ['lambdas/users','lambdas/admin','lambdas/shared','database','api_gateway','cognito','install','design/chat_messages/spanish','design/chat_messages/english','aux_files']) assert.ok(fs.existsSync(d), d);
});
