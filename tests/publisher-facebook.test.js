'use strict';
// Preservation (facebook-publish-not-configured-fix, Property 2): comportamiento de lambdas/publisher/index.js que no cambia
// con la corrección (el defecto está en install/deploy.ps1). Observado sobre el código SIN corregir; estas pruebas PASAN antes y después.
// Validates: Requirements 3.1, 3.2, 3.6, 3.7
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fc = require('fast-check');
const { createPlatformDynamo, captureLogs } = require('./helpers/fakes');

process.env.TABLE_CASES = 'cases';
process.env.TABLE_HISTORY = 'history';
process.env.TABLE_SIGHTINGS = 'sightings';
process.env.TABLE_USERS = 'users';
process.env.TABLE_VERIFICATIONS = 'verifications';
process.env.TABLE_ACTIVITY = 'activity';
process.env.MEDIA_BUCKET = 'bucket';
process.env.PORTAL_URL = 'https://portal.example';
process.env.FN_POSTER = 'pfx-poster';

const SENTINEL = 'FBTOKEN-SENTINEL-9f3a1c7e';
const OTHER_ENV = { KAPSO_API_KEY: 'kkey', KAPSO_PHONE_NUMBER_ID: 'kphone', WHATSAPP_BROADCAST_TO: '+50255599999', TIKTOK_ACCESS_TOKEN: 'tttoken' };
const FB_ENV = { FB_PAGE_ID: 'page-777', FB_PAGE_TOKEN: SENTINEL };

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const LAMBDAS = path.join(__dirname, '..', 'lambdas');
const SHARED_DIR = path.join(LAMBDAS, 'shared');
const PUBLISHER_DIR = path.join(LAMBDAS, 'publisher');
Module._load = function load(request, parent, ...rest) {
  if (request.startsWith('./shared/') && parent && parent.filename && path.dirname(parent.filename) === PUBLISHER_DIR) {
    return origLoad.call(this, path.join(SHARED_DIR, request.slice('./shared/'.length)), parent, ...rest);
  }
  if (request === '@aws-sdk/client-dynamodb') return { DynamoDBClient: class {} };
  if (request === '@aws-sdk/lib-dynamodb') {
    return {
      DynamoDBDocumentClient: { from: () => ({ send: async () => ({}) }) },
      GetCommand: cmd('GetCommand'), PutCommand: cmd('PutCommand'), UpdateCommand: cmd('UpdateCommand'),
      DeleteCommand: cmd('DeleteCommand'), QueryCommand: cmd('QueryCommand'), ScanCommand: cmd('ScanCommand'),
      TransactWriteCommand: cmd('TransactWriteCommand'),
    };
  }
  if (request === '@aws-sdk/client-lambda') {
    return { LambdaClient: class { send(c) { return globalThis.__lambdaSend(c); } }, InvokeCommand: cmd('InvokeCommand') };
  }
  return origLoad.call(this, request, parent, ...rest);
};

const db = require('../lambdas/shared/db');
const publisher = require('../lambdas/publisher/index');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000001';
const OWNER = 'owner';
const claims = { sub: OWNER, 'cognito:groups': 'Denunciante' };
const CHANNELS = ['Facebook', 'WhatsApp', 'TikTok'];
const subsetArb = fc.subarray(CHANNELS, { minLength: 1 });

let fake; let fetchCalls; let logs; let fbMode;

const jsonRes = (obj, ok = true, status = 200) => ({ ok, status, json: async () => obj, text: async () => JSON.stringify(obj) });
const setFb = (on) => {
  for (const k of Object.keys(FB_ENV)) { if (on) process.env[k] = FB_ENV[k]; else delete process.env[k]; }
};
const reset = () => {
  fake.clear();
  fake.seed('users', { userSub: OWNER, fullName: 'N', email: 'n@x.co', phone: '+50255511111', status: 'ENABLED', whatsappVerified: true });
  fake.seed('cases', {
    caseId: CASE_ID, ownerSub: OWNER, status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z', publishResults: {},
    person: { fullName: 'AnaQ', age: 34, gender: 'M' },
    disappearance: { lastSeenAt: '2026-11-12T18:30:00.000Z', location: { lat: 14.6, lon: -90.5, address: 'ZonaQ' }, clothing: 'Cq' },
  });
  fetchCalls.length = 0;
  logs.clear();
};
const publishEvent = (channels) => ({
  httpMethod: 'POST', requestContext: { authorizer: { claims } }, pathParameters: { caseId: CASE_ID },
  resource: '/cases/{caseId}/publish', body: JSON.stringify({ channels }),
});
const byChannel = (r) => Object.fromEntries(JSON.parse(r.body).results.map((x) => [x.channel, x]));
const graph = () => fetchCalls.filter((f) => f.url.includes('graph.facebook'));

beforeEach(() => {
  if (!logs) logs = captureLogs();
  Object.assign(process.env, OTHER_ENV);
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  fetchCalls = []; fbMode = 'ok';
  globalThis.__lambdaSend = async (c) => {
    if (c.input.FunctionName === process.env.FN_POSTER) {
      return { Payload: Buffer.from(JSON.stringify({ posterKey: 'p.png', posterUrl: 'https://signed/poster.png', expiresInSeconds: 3600 })) };
    }
    throw new Error(`unexpected invoke ${c.input.FunctionName}`);
  };
  globalThis.fetch = async (url, init) => {
    const body = init && init.body ? JSON.parse(init.body) : {};
    fetchCalls.push({ url: String(url), body });
    if (String(url).includes('graph.facebook')) return fbMode === 'ok' ? jsonRes({ id: 'post1' }) : jsonRes({ error: { message: 'bad request' } }, false, 400);
    if (String(url).includes('tiktokapis')) return jsonRes({ data: { publish_id: 'p1' } });
    return jsonRes({ messages: [{ id: 'm1' }] });
  };
});

test('sin FB_PAGE_ID/FB_PAGE_TOKEN: facebook responde not_configured "Facebook no configurado", sin lanzar y sin llamar a Graph', async () => {
  const variants = [{}, { FB_PAGE_ID: 'page-777' }, { FB_PAGE_TOKEN: SENTINEL }];
  for (const v of variants) {
    setFb(false); Object.assign(process.env, v); reset();
    const r = await publisher.handler(publishEvent(['Facebook']));
    assert.equal(r.statusCode, 200, r.body);
    const fbr = byChannel(r).facebook;
    assert.equal(fbr.status, 'not_configured');
    assert.equal(fbr.reason, 'Facebook no configurado');
    assert.equal(graph().length, 0);
    assert.ok(!r.body.includes(SENTINEL));
  }
  setFb(false);
});

test('Property: el resultado de facebook no altera los de whatsapp y tiktok (con y sin variables de Facebook)', async () => {
  await fc.assert(fc.asyncProperty(subsetArb, async (channels) => {
    const others = channels.filter((c) => c !== 'Facebook');
    setFb(false); reset();
    const off = await publisher.handler(publishEvent(channels));
    assert.equal(off.statusCode, 200, off.body);
    setFb(true); reset();
    const on = await publisher.handler(publishEvent(channels));
    assert.equal(on.statusCode, 200, on.body);
    const a = byChannel(off); const b = byChannel(on);
    assert.deepEqual(Object.keys(a).sort(), Object.keys(b).sort());
    for (const c of others) assert.deepEqual(b[c.toLowerCase()], a[c.toLowerCase()]);
    if (channels.includes('Facebook')) {
      assert.equal(a.facebook.status, 'not_configured');
      assert.equal(b.facebook.status, 'success');
    }
  }), { numRuns: 20 });
  setFb(false);
});

test('con FB_PAGE_ID y FB_PAGE_TOKEN y fetch falso se intenta Graph API y el resultado se guarda en publishResults', async () => {
  setFb(true); reset();
  const r = await publisher.handler(publishEvent(['Facebook']));
  assert.equal(r.statusCode, 200, r.body);
  assert.equal(byChannel(r).facebook.status, 'success');
  const g = graph();
  assert.equal(g.length, 1);
  assert.ok(g[0].url.includes('/page-777/photos'));
  assert.equal(g[0].body.url, 'https://signed/poster.png');
  assert.equal(g[0].body.access_token, SENTINEL);
  assert.equal(fake.peek('cases', { caseId: CASE_ID }).publishResults.facebook.status, 'success');
  setFb(false);
});

test('Property: el token no aparece en el texto devuelto ni en safeLog (éxito y error de Graph)', async () => {
  await fc.assert(fc.asyncProperty(subsetArb, fc.constantFrom('ok', 'error'), async (channels, mode) => {
    setFb(true); reset(); fbMode = mode;
    const r = await publisher.handler(publishEvent(channels));
    assert.equal(r.statusCode, 200, r.body);
    assert.ok(!r.body.includes(SENTINEL));
    assert.deepEqual(logs.leaks(SENTINEL), []);
    const stored = JSON.stringify(fake.peek('cases', { caseId: CASE_ID }));
    assert.ok(!stored.includes(SENTINEL));
  }), { numRuns: 15 });
  setFb(false);
});
