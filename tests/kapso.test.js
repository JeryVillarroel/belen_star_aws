'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const kapso = require('../lambdas/shared/kapso');

test('getMode usa sandbox por defecto y ante valores desconocidos', () => {
  assert.equal(kapso.getMode({}), 'sandbox');
  assert.equal(kapso.getMode({ KAPSO_MODE: '' }), 'sandbox');
  assert.equal(kapso.getMode({ KAPSO_MODE: 'otro' }), 'sandbox');
  assert.equal(kapso.getMode({ KAPSO_MODE: ' Production ' }), 'production');
});

test('el mensaje de verificacion lleva marca solo en sandbox y no usa plantillas', () => {
  const sb = kapso.buildVerificationMessage('123456', 'sandbox', 'es');
  const pr = kapso.buildVerificationMessage('123456', 'production', 'es');
  assert.match(sb, /^\[SANDBOX\] /);
  assert.doesNotMatch(pr, /SANDBOX/);
  assert.ok(sb.includes('123456') && pr.includes('123456'));
  assert.match(kapso.buildVerificationMessage('1', 'production', 'en'), /verification code/);
});

test('sendVerificationCode envia type=text y clasifica errores', async () => {
  const env = { ...process.env };
  const realFetch = global.fetch;
  process.env.KAPSO_API_KEY = 'k'; process.env.KAPSO_PHONE_NUMBER_ID = '999'; process.env.KAPSO_MODE = 'sandbox';
  try {
    let sent;
    global.fetch = async (url, init) => { sent = { url, body: JSON.parse(init.body) }; return { ok: true, text: async () => '{}' }; };
    assert.deepEqual(await kapso.sendVerificationCode('+502 5550-0001', '654321'), { ok: true });
    assert.equal(sent.body.type, 'text');
    assert.equal(sent.body.template, undefined);
    assert.equal(sent.body.to, '50255500001');
    assert.match(sent.body.text.body, /\[SANDBOX\].*654321/);
    assert.match(sent.url, /\/999\/messages$/);

    global.fetch = async () => ({ ok: false, status: 400, text: async () => JSON.stringify({ error: { code: 131030, message: 'x' } }) });
    assert.deepEqual(await kapso.sendVerificationCode('+1', '1'), { invalidNumber: true });
    global.fetch = async () => ({ ok: false, status: 500, text: async () => '{}' });
    assert.deepEqual(await kapso.sendVerificationCode('+1', '1'), { error: true });
  } finally {
    global.fetch = realFetch;
    for (const k of ['KAPSO_API_KEY', 'KAPSO_PHONE_NUMBER_ID', 'KAPSO_MODE']) { if (env[k] === undefined) delete process.env[k]; else process.env[k] = env[k]; }
  }
});