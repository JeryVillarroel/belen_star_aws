'use strict';
// Preservation (publish-locale-english-fix, Property 2): for lang = es, missing, fr, '' or non-string the publish,
// retry and create-case behavior must equal the pre-fix behavior. Observed on UNFIXED code; these tests PASS before and after the fix.
// Validates: Requirements 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fc = require('fast-check');
const { createPlatformDynamo } = require('./helpers/fakes');
const { hashToken } = require('../lambdas/shared/verification');

process.env.TABLE_CASES = 'cases';
process.env.TABLE_HISTORY = 'history';
process.env.TABLE_SIGHTINGS = 'sightings';
process.env.TABLE_USERS = 'users';
process.env.TABLE_VERIFICATIONS = 'verifications';
process.env.TABLE_ACTIVITY = 'activity';
process.env.MEDIA_BUCKET = 'bucket';
process.env.PUBLIC_CONTACT = '911';
process.env.PORTAL_URL = 'https://portal.example';
process.env.FN_POSTER = 'pfx-poster';
process.env.FN_PUBLISHER = 'pfx-publisher';
process.env.FN_NOTIFIER = 'pfx-notifier';
process.env.FN_REPORT_RENDERER = 'pfx-jasper-renderer';
process.env.AUTO_PUBLISH = 'true';
process.env.VERIFICATION_HMAC_SECRET = 'test-secret';
const CHANNEL_ENV = {
  FB_PAGE_ID: 'page1', FB_PAGE_TOKEN: 'fbtoken', KAPSO_API_KEY: 'kkey', KAPSO_PHONE_NUMBER_ID: 'kphone',
  WHATSAPP_BROADCAST_TO: '+50255599999', TIKTOK_ACCESS_TOKEN: 'tttoken',
};
Object.assign(process.env, CHANNEL_ENV);

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const LAMBDAS = path.join(__dirname, '..', 'lambdas');
const SHARED_DIR = path.join(LAMBDAS, 'shared');
const LAMBDA_DIRS = ['poster', 'publisher', 'cases', 'report'].map((d) => path.join(LAMBDAS, d));
Module._load = function load(request, parent, ...rest) {
  if (request.startsWith('./shared/') && parent && parent.filename && LAMBDA_DIRS.includes(path.dirname(parent.filename))) {
    return origLoad.call(this, path.join(SHARED_DIR, request.slice('./shared/'.length)), parent, ...rest);
  }
  if (request === '@resvg/resvg-js') return { Resvg: class { render() { return { asPng: () => Buffer.alloc(0) }; } } };
  if (request === '@aws-sdk/client-dynamodb') return { DynamoDBClient: class {} };
  if (request === '@aws-sdk/lib-dynamodb') {
    return {
      DynamoDBDocumentClient: { from: () => ({ send: async () => ({}) }) },
      GetCommand: cmd('GetCommand'), PutCommand: cmd('PutCommand'), UpdateCommand: cmd('UpdateCommand'),
      DeleteCommand: cmd('DeleteCommand'), QueryCommand: cmd('QueryCommand'), ScanCommand: cmd('ScanCommand'),
      TransactWriteCommand: cmd('TransactWriteCommand'),
    };
  }
  if (request === '@aws-sdk/client-s3') {
    return { S3Client: class {}, PutObjectCommand: cmd('PutObjectCommand'), GetObjectCommand: cmd('GetObjectCommand'), HeadObjectCommand: cmd('HeadObjectCommand') };
  }
  if (request === '@aws-sdk/client-rekognition') {
    return { RekognitionClient: class {}, IndexFacesCommand: cmd('IndexFacesCommand'), DeleteFacesCommand: cmd('DeleteFacesCommand') };
  }
  if (request === '@aws-sdk/s3-request-presigner') return { getSignedUrl: async () => 'https://signed' };
  if (request === '@aws-sdk/client-lambda') {
    return { LambdaClient: class { send(c) { return globalThis.__lambdaSend(c); } }, InvokeCommand: cmd('InvokeCommand') };
  }
  return origLoad.call(this, request, parent, ...rest);
};

const db = require('../lambdas/shared/db');
const media = require('../lambdas/shared/media');
const poster = require('../lambdas/poster/index');
const report = require('../lambdas/report/index');
const publisher = require('../lambdas/publisher/index');
const cases = require('../lambdas/cases/index');
const { buildQrPayload } = require('../lambdas/shared/qr');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000001';
const OWNER = 'owner';
const PHONE = '+50255511111';
const claims = { sub: OWNER, 'cognito:groups': 'Denunciante' };

// Values for which the resolved language is Spanish. Strings travel in the query; non-strings only via internal invocation.
const stringLang = fc.constantFrom(undefined, 'es', 'fr', '', 'de', 'ES', 'es-GT');
const nonStringLang = fc.constantFrom(null, 42, true, {}, ['en']);
const userText = fc.stringOf(fc.constantFrom(...'bcdfghjklmnpqrtvwxz'.split('')), { minLength: 2, maxLength: 12 }).map((s) => `${s}Q`);
const caseArb = fc.record({
  fullName: userText, address: fc.option(userText, { nil: undefined }),
  age: fc.integer({ min: 1, max: 99 }), day: fc.integer({ min: 10, max: 28 }),
});

let fake; let posterCalls; let fetchCalls; let asyncInvokes; let puts; let renders;

const caseItem = (g, extra) => ({
  caseId: CASE_ID, ownerSub: OWNER, status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z', publishResults: {},
  person: { fullName: g.fullName, age: g.age, gender: 'M' },
  disappearance: {
    lastSeenAt: `2026-11-${g.day}T18:30:00.000Z`,
    location: { lat: 14.6, lon: -90.5, ...(g.address ? { address: g.address } : {}) }, clothing: 'Cq',
  },
  ...extra,
});
// Pre-fix caption, written from the original literals (independent of the implementation).
const spanishCaption = (g) =>
  `SE BUSCA: ${g.fullName}, ${g.age} años. Visto por última vez el 2026-11-${g.day}${g.address ? ' en ' + g.address : ''}. ` +
  `Más información: https://portal.example/case/${CASE_ID} #PersonaDesaparecida #AyudaACompartir`;

const jsonRes = (obj) => ({ ok: true, status: 200, json: async () => obj, text: async () => JSON.stringify(obj) });

beforeEach(() => {
  Object.assign(process.env, CHANNEL_ENV);
  process.env.AUTO_PUBLISH = 'true';
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  posterCalls = []; fetchCalls = []; asyncInvokes = []; puts = []; renders = [];
  for (const s of [OWNER, 'other']) fake.seed('users', { userSub: s, fullName: 'N', email: 'n@x.co', phone: PHONE, status: 'ENABLED', whatsappVerified: true });
  media.s3.send = async (c) => { puts.push(c.input); return {}; };
  report._internal.deps.invokeSync = async (fn, payload) => { renders.push({ fn, payload }); return { reportKey: payload.outputKey, pages: 2, warnings: 0 }; };
  report._internal.deps.presignGet = async (key) => `https://signed/${key}`;
  globalThis.__lambdaSend = async (c) => {
    const { FunctionName, InvocationType, Payload } = c.input;
    const payload = JSON.parse(Buffer.from(Payload).toString('utf8'));
    if (InvocationType === 'Event') { asyncInvokes.push({ fn: FunctionName, payload }); return { StatusCode: 202 }; }
    if (FunctionName === process.env.FN_POSTER) {
      posterCalls.push(payload);
      return { Payload: Buffer.from(JSON.stringify({ posterKey: `posters/${CASE_ID}.png`, posterUrl: 'https://signed/poster.png', expiresInSeconds: 3600 })) };
    }
    throw new Error(`unexpected invoke ${FunctionName}`);
  };
  globalThis.fetch = async (url, init) => {
    const body = init && init.body ? JSON.parse(init.body) : {};
    fetchCalls.push({ url: String(url), body });
    if (String(url).includes('tiktokapis')) return jsonRes({ data: { publish_id: 'p1' } });
    if (String(url).includes('graph.facebook')) return jsonRes({ id: 'post1' });
    return jsonRes({ messages: [{ id: 'm1' }] });
  };
});

const apiEvent = (extra) => ({
  httpMethod: 'POST', requestContext: { authorizer: { claims } }, pathParameters: { caseId: CASE_ID }, ...extra,
});
const withLang = (lang) => (lang === undefined ? {} : { queryStringParameters: { lang } });
const publishEvent = (lang, channels = ['Facebook', 'WhatsApp', 'TikTok'], extra = {}) => apiEvent({
  resource: '/cases/{caseId}/publish', body: JSON.stringify({ channels }), ...withLang(lang), ...extra,
});
const retryEvent = (channel, lang, extra = {}) => apiEvent({
  resource: '/cases/{caseId}/publish/{channel}/retry', pathParameters: { caseId: CASE_ID, channel }, ...withLang(lang), ...extra,
});
const asUser = (sub) => ({ requestContext: { authorizer: { claims: { sub, 'cognito:groups': 'Denunciante' } } } });
const body = (r) => JSON.parse(r.body);

const fb = () => fetchCalls.find((f) => f.url.includes('graph.facebook'));
const wa = () => fetchCalls.find((f) => f.url.includes('kapso') && f.body.type === 'image');
const tt = () => fetchCalls.find((f) => f.url.includes('tiktokapis'));
const reset = (g, extra) => {
  fake.clear();
  for (const s of [OWNER, 'other']) fake.seed('users', { userSub: s, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
  fake.seed('cases', caseItem(g, extra));
  posterCalls.length = 0; fetchCalls.length = 0;
};
const G0 = { fullName: 'AnaQ', address: 'ZonaQ', age: 34, day: 12 };

test('Property 2: publish con lang es/ausente/fr/\'\' conserva leyenda, título TikTok y payload del afiche en español', async () => {
  await fc.assert(fc.asyncProperty(caseArb, stringLang, async (g, lang) => {
    reset(g);
    const r = await publisher.handler(publishEvent(lang));
    assert.equal(r.statusCode, 200, r.body);
    const expected = spanishCaption(g);
    assert.equal(fb().body.caption, expected);
    assert.equal(wa().body.image.caption, expected);
    assert.equal(tt().body.post_info.description, expected);
    assert.equal(tt().body.post_info.title, `SE BUSCA: ${g.fullName}`.slice(0, 90));
    assert.equal(posterCalls.length, 1);
    assert.ok([undefined, 'es'].includes(posterCalls[0].lang), `poster lang: ${posterCalls[0].lang}`);
    assert.equal(posterCalls[0].caseId, CASE_ID);
    assert.equal(posterCalls[0].internal, true);
    for (const f of [fb(), wa(), tt()]) assert.ok(JSON.stringify(f.body).includes('https://signed/poster.png'));
  }), { numRuns: 25 });
});

test('Property 2: retry con lang es/ausente/fr conserva leyenda y título en español', async () => {
  await fc.assert(fc.asyncProperty(caseArb, fc.constantFrom('facebook', 'whatsapp', 'tiktok'), stringLang, async (g, channel, lang) => {
    reset(g, { publishResults: { [channel]: { channel, status: 'failed', reason: 'x' } } });
    const r = await publisher.handler(retryEvent(channel, lang));
    assert.equal(r.statusCode, 200, r.body);
    const text = channel === 'facebook' ? fb().body.caption : channel === 'whatsapp' ? wa().body.image.caption : tt().body.post_info.description;
    assert.equal(text, spanishCaption(g));
    if (channel === 'tiktok') assert.equal(tt().body.post_info.title, `SE BUSCA: ${g.fullName}`.slice(0, 90));
    assert.ok([undefined, 'es'].includes(posterCalls[0].lang));
    assert.deepEqual(Object.keys(body(r)).sort(), ['caseId', 'result']);
    assert.equal(body(r).result.channel, channel);
    assert.equal(body(r).result.status, 'success');
  }), { numRuns: 20 });
});

test('Property 2: publicación interna con lang ausente/es/fr/no-string conserva el español y no falla', async () => {
  await fc.assert(fc.asyncProperty(caseArb, fc.oneof(stringLang, nonStringLang), async (g, lang) => {
    reset(g);
    const ev = {
      caseId: CASE_ID, internal: true, ownerSub: OWNER, actingSub: OWNER, channels: ['facebook', 'whatsapp', 'tiktok'],
      ...(lang === undefined ? {} : { lang }),
    };
    const out = await publisher.handler(ev);
    assert.equal(out.error, undefined);
    assert.equal(out.caseId, CASE_ID);
    assert.deepEqual(out.results.map((x) => x.status), ['success', 'success', 'success']);
    assert.equal(fb().body.caption, spanishCaption(g));
    assert.equal(tt().body.post_info.title, `SE BUSCA: ${g.fullName}`.slice(0, 90));
    assert.ok([undefined, 'es'].includes(posterCalls[0].lang));
  }), { numRuns: 25 });
});

test('Property 2: publish y retry: 404, 403, 409 y 400 con la misma forma para cualquier lang', async () => {
  await fc.assert(fc.asyncProperty(stringLang, async (lang) => {
    // 404
    fake.clear(); fake.seed('users', { userSub: OWNER, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    let r = await publisher.handler(publishEvent(lang));
    assert.equal(r.statusCode, 404); assert.equal(body(r).error, 'Caso no encontrado');
    r = await publisher.handler(retryEvent('facebook', lang));
    assert.equal(r.statusCode, 404);
    // 403
    reset(G0);
    r = await publisher.handler(publishEvent(lang, undefined, asUser('other')));
    assert.equal(r.statusCode, 403); assert.equal(body(r).error, 'Solo el propietario del caso puede publicar');
    r = await publisher.handler(retryEvent('facebook', lang, asUser('other')));
    assert.equal(r.statusCode, 403);
    // 409
    for (const status of ['ENCONTRADO', 'CERRADO']) {
      reset(G0, { status, publishResults: { facebook: { channel: 'facebook', status: 'failed' } } });
      r = await publisher.handler(publishEvent(lang));
      assert.equal(r.statusCode, 409); assert.equal(body(r).error, 'No se publican casos en estado ENCONTRADO o CERRADO');
      r = await publisher.handler(retryEvent('facebook', lang));
      assert.equal(r.statusCode, 409);
    }
    // 400
    reset(G0);
    r = await publisher.handler(publishEvent(lang, ['Instagram']));
    assert.equal(r.statusCode, 400); assert.equal(body(r).error, 'Canal no válido; use Facebook, WhatsApp o TikTok');
    r = await publisher.handler(publishEvent(lang, []));
    assert.equal(r.statusCode, 400); assert.equal(body(r).error, 'channels debe ser una lista no vacía');
    r = await publisher.handler(retryEvent('facebook', lang)); // canal sin fallo previo
    assert.equal(r.statusCode, 400);
    assert.equal(body(r).state, 'none');
    r = await publisher.handler(retryEvent('instagram', lang));
    assert.equal(r.statusCode, 400); assert.equal(body(r).state, 'invalid');
    assert.equal(posterCalls.length, 0);
    assert.equal(fetchCalls.length, 0);
  }), { numRuns: 7 });
});

test('Property 2: forma de respuesta, publishResults.<canal> y eventos PUBLISH_ATTEMPT', async () => {
  await fc.assert(fc.asyncProperty(caseArb, stringLang, async (g, lang) => {
    reset(g);
    const r = await publisher.handler(publishEvent(lang));
    const b = body(r);
    assert.deepEqual(Object.keys(b).sort(), ['caseId', 'results']);
    assert.deepEqual(b.results, [
      { channel: 'facebook', status: 'success' }, { channel: 'whatsapp', status: 'success' }, { channel: 'tiktok', status: 'success' },
    ]);
    const stored = fake.dump('cases')[0].publishResults;
    assert.deepEqual(Object.keys(stored).sort(), ['facebook', 'tiktok', 'whatsapp']);
    for (const ch of Object.keys(stored)) {
      assert.equal(stored[ch].channel, ch); assert.equal(stored[ch].status, 'success');
      assert.equal(typeof stored[ch].attemptedAt, 'string');
    }
    const evs = fake.dump('activity');
    assert.equal(evs.length, 3);
    assert.ok(evs.every((e) => e.eventType === 'PUBLISH_ATTEMPT' && e.result === 'success' && e.userSub === OWNER && e.caseId === CASE_ID));
    assert.deepEqual(evs.map((e) => e.channel).sort(), ['facebook', 'tiktok', 'whatsapp']);
  }), { numRuns: 15 });
});

test('Property 2: canales sin configurar devuelven not_configured y se almacenan', async () => {
  for (const k of Object.keys(CHANNEL_ENV)) delete process.env[k];
  for (const lang of [undefined, 'es', 'fr']) {
    reset(G0);
    const r = await publisher.handler(publishEvent(lang));
    assert.equal(r.statusCode, 200, r.body);
    const results = body(r).results;
    assert.deepEqual(results.map((x) => x.status), ['not_configured', 'not_configured', 'not_configured']);
    assert.deepEqual(results.map((x) => x.reason), ['Facebook no configurado', 'WhatsApp sin destinos configurados', 'TikTok no configurado']);
    const stored = fake.dump('cases')[0].publishResults;
    assert.equal(stored.facebook.status, 'not_configured');
    assert.equal(fake.dump('activity').filter((e) => e.result === 'not_configured').length, 3);
  }
});

test('Property 2: fallo del afiche marca los canales como failed con step poster_generation_failed', async () => {
  reset(G0);
  globalThis.__lambdaSend = async () => { throw new Error('boom'); };
  const r = await publisher.handler(publishEvent('fr'));
  assert.equal(r.statusCode, 200);
  assert.ok(body(r).results.every((x) => x.status === 'failed' && x.step === 'poster_generation_failed' && x.reason === 'No se pudo generar el cartel'));
  assert.equal(fetchCalls.length, 0);
});

test('Property 2: límite de 30 s por canal: TikTok colgado falla con channel_timeout', async () => {
  reset(G0);
  const delays = [];
  const realSet = global.setTimeout;
  global.setTimeout = (fn, ms, ...a) => { delays.push(ms); return realSet(fn, ms === 30000 ? 5 : ms, ...a); };
  const realFetch = globalThis.fetch;
  globalThis.fetch = (url, init) => (String(url).includes('tiktokapis') ? new Promise(() => {}) : realFetch(url, init));
  try {
    const r = await publisher.handler(publishEvent('es'));
    assert.equal(r.statusCode, 200, r.body);
    const t = body(r).results.find((x) => x.channel === 'tiktok');
    assert.equal(t.status, 'failed');
    assert.equal(t.step, 'channel_timeout');
    assert.equal(t.reason, 'Tiempo de espera agotado (30 s)');
    assert.ok(body(r).results.filter((x) => x.channel !== 'tiktok').every((x) => x.status === 'success'));
    assert.ok(delays.includes(30000), `delays: ${delays}`);
  } finally {
    global.setTimeout = realSet;
  }
});

test('Property 2: el afiche se guarda en posters/{caseId}.png con lang es/ausente/fr/\'\'/no-string', async () => {
  await fc.assert(fc.asyncProperty(caseArb, fc.oneof(stringLang, nonStringLang), async (g, lang) => {
    reset(g);
    puts.length = 0;
    const r = await poster.handler({
      caseId: CASE_ID, internal: true, actor: { sub: OWNER, groups: ['Denunciante'] }, ...(lang === undefined ? {} : { lang }),
    });
    assert.equal(r.error, undefined, JSON.stringify(r));
    assert.equal(r.posterKey, `posters/${CASE_ID}.png`);
    assert.equal(puts.length, 1);
    assert.equal(puts[0].Key, `posters/${CASE_ID}.png`);
  }), { numRuns: 20 });
});

test('Property 2: el QR es idéntico para es, ausente, fr y en', async () => {
  await fc.assert(fc.asyncProperty(caseArb, async (g) => {
    reset(g);
    const qrs = [];
    for (const lang of [undefined, 'es', 'fr', 'en']) {
      const r = await poster.handler({
        caseId: CASE_ID, internal: true, actor: { sub: OWNER, groups: ['Denunciante'] }, ...(lang === undefined ? {} : { lang }),
      });
      assert.equal(r.error, undefined);
      qrs.push(JSON.stringify(r.qrPayload));
    }
    assert.ok(qrs.every((q) => q === qrs[0]));
    assert.equal(qrs[0], JSON.stringify(buildQrPayload(caseItem(g), `https://portal.example/case/${CASE_ID}`, '911')));
  }), { numRuns: 15 });
});

const getEv = (resource, lang) => ({
  httpMethod: 'GET', resource, path: `/cases/${CASE_ID}/x`, pathParameters: { caseId: CASE_ID }, ...withLang(lang),
  requestContext: { authorizer: { claims } },
});

test('Property 2: GET /poster y /report sin lang y con lang=es se comportan como antes', async () => {
  reset(G0);
  for (const lang of [undefined, 'es']) {
    puts.length = 0;
    const p = await poster.handler(getEv('/cases/{caseId}/poster', lang));
    assert.equal(p.statusCode, 200);
    assert.deepEqual(Object.keys(body(p)).sort(), ['expiresInSeconds', 'posterKey', 'posterUrl', 'qrPayload']);
    assert.equal(body(p).posterKey, `posters/${CASE_ID}.png`);
    assert.equal(puts[0].Key, `posters/${CASE_ID}.png`);
    const r = await report.handler(getEv('/cases/{caseId}/report', lang));
    assert.equal(r.statusCode, 200);
    assert.deepEqual(Object.keys(body(r)).sort(), ['expiresInSeconds', 'pages', 'reportKey', 'reportUrl', 'sightingsCount', 'warnings']);
    assert.equal(body(r).reportKey, `reports/${CASE_ID}.pdf`);
    assert.equal(renders.at(-1).payload.record.statusText, 'Activo');
    assert.equal(renders.at(-1).payload.record.ageText, '34 años');
  }
});

// ---- POST /cases ----
const createBody = (extra) => ({
  person: { fullName: 'bcdQ', age: 30, gender: 'M' },
  disappearance: { lastSeenAt: '2026-01-10T10:00:00.000Z', location: { lat: 14.6, lon: -90.5, address: 'fgQ' }, clothing: 'hjQ' },
  complainant: { fullName: 'klQ', phone: PHONE, email: 'a@b.co' },
  ...extra,
});
const seedToken = () => {
  const token = Buffer.alloc(32, 7).toString('base64url');
  fake.seed('verifications', {
    userSub: OWNER, purpose: 'CASE_CREATION', tokenHash: hashToken(process.env.VERIFICATION_HMAC_SECRET, OWNER, token),
    tokenExpiresAt: new Date(Date.now() + 600000).toISOString(), tokenPhone: PHONE,
  });
  return token;
};
const createCase = (b) => cases.handler({ httpMethod: 'POST', resource: '/cases', body: JSON.stringify(b), requestContext: { authorizer: { claims } } });

test('Property 2: POST /cases con lang es/ausente/fr/no-string: 201, sin campo lang almacenado ni devuelto', async () => {
  await fc.assert(fc.asyncProperty(fc.oneof(stringLang, nonStringLang), async (lang) => {
    fake.clear(); asyncInvokes.length = 0;
    fake.seed('users', { userSub: OWNER, fullName: 'N', email: 'n@x.co', phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    const token = seedToken();
    const r = await createCase(createBody({ caseToken: token, ...(lang === undefined ? {} : { lang }) }));
    assert.equal(r.statusCode, 201, r.body);
    const stored = fake.dump('cases');
    assert.equal(stored.length, 1);
    assert.equal('lang' in stored[0], false);
    assert.equal('lang' in body(r), false);
    assert.equal('caseToken' in stored[0], false);
    assert.equal(stored[0].person.fullName, 'bcdQ');
    assert.equal(stored[0].ownerSub, OWNER);
    const pub = asyncInvokes.find((i) => i.fn === process.env.FN_PUBLISHER);
    assert.ok(pub, 'FN_PUBLISHER invoked');
    assert.equal(pub.payload.caseId, stored[0].caseId);
    assert.equal(pub.payload.internal, true);
    assert.deepEqual(pub.payload.channels, ['facebook', 'whatsapp', 'tiktok']);
    assert.ok([undefined, 'es'].includes(pub.payload.lang), `publisher lang: ${pub.payload.lang}`);
  }), { numRuns: 15 });
});

test('Property 2: POST /cases devuelve 201 aunque falle la invocación del publicador', async () => {
  for (const lang of [undefined, 'es', 'fr']) {
    fake.clear();
    fake.seed('users', { userSub: OWNER, fullName: 'N', email: 'n@x.co', phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    const token = seedToken();
    globalThis.__lambdaSend = async (c) => {
      if (c.input.FunctionName === process.env.FN_PUBLISHER) throw new Error('invoke failed');
      return { StatusCode: 202 };
    };
    const r = await createCase(createBody({ caseToken: token, ...(lang === undefined ? {} : { lang }) }));
    assert.equal(r.statusCode, 201, r.body);
    assert.equal(fake.dump('cases').length, 1);
    assert.equal('lang' in fake.dump('cases')[0], false);
  }
});
