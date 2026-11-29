'use strict';
// Bug condition exploration (publish-locale-english-fix, Property 1).
// For an English app language, publish / retry / create-case auto publication must produce an English
// poster request, caption and TikTok title. On UNFIXED code these tests FAIL (that confirms the bug).
// Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6 (expected behavior 2.1 to 2.6, 3.5)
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
process.env.AUTO_PUBLISH = 'true';
process.env.VERIFICATION_HMAC_SECRET = 'test-secret';
process.env.FB_PAGE_ID = 'page1';
process.env.FB_PAGE_TOKEN = 'fbtoken';
process.env.KAPSO_API_KEY = 'kkey';
process.env.KAPSO_PHONE_NUMBER_ID = 'kphone';
process.env.WHATSAPP_BROADCAST_TO = '+50255599999';
process.env.TIKTOK_ACCESS_TOKEN = 'tttoken';

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const LAMBDAS = path.join(__dirname, '..', 'lambdas');
const SHARED_DIR = path.join(LAMBDAS, 'shared');
const LAMBDA_DIRS = ['poster', 'publisher', 'cases'].map((d) => path.join(LAMBDAS, d));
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
const publisher = require('../lambdas/publisher/index');
const cases = require('../lambdas/cases/index');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000001';
const OWNER = 'owner';
const PHONE = '+50255511111';
const SPANISH_FIXED = /SE BUSCA|años|Visto por última vez|Más información|#PersonaDesaparecida|#AyudaACompartir/;

// Alphabet without vowels cannot form Spanish words (as in tests/poster.test.js).
const userText = fc.stringOf(fc.constantFrom(...'bcdfghjklmnpqrtvwxz'.split('')), { minLength: 2, maxLength: 12 }).map((s) => `${s}Q`);
const caseArb = fc.record({ fullName: userText, address: userText, age: fc.integer({ min: 1, max: 99 }), day: fc.integer({ min: 10, max: 28 }) });

let fake; let posterCalls; let fetchCalls; let asyncInvokes;

const caseItem = (g) => ({
  caseId: CASE_ID, ownerSub: OWNER, status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z', publishResults: {},
  person: { fullName: g.fullName, age: g.age, gender: 'M' },
  disappearance: { lastSeenAt: `2026-11-${g.day}T18:30:00.000Z`, location: { lat: 14.6, lon: -90.5, address: g.address }, clothing: 'Cq' },
});
const jsonRes = (obj) => ({ ok: true, status: 200, json: async () => obj, text: async () => JSON.stringify(obj) });

beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  posterCalls = [];
  fetchCalls = [];
  asyncInvokes = [];
  fake.seed('users', { userSub: OWNER, fullName: 'N', email: 'n@x.co', phone: PHONE, status: 'ENABLED', whatsappVerified: true });
  media.s3.send = async () => ({});
  globalThis.__lambdaSend = async (c) => {
    const { FunctionName, InvocationType, Payload } = c.input;
    const payload = JSON.parse(Buffer.from(Payload).toString('utf8'));
    if (InvocationType === 'Event') { asyncInvokes.push({ fn: FunctionName, payload }); return { StatusCode: 202 }; }
    if (FunctionName === process.env.FN_POSTER) {
      posterCalls.push(payload);
      return { Payload: Buffer.from(JSON.stringify({ posterKey: 'posters/x.png', posterUrl: 'https://signed/poster.png', expiresInSeconds: 3600 })) };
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

const claims = { sub: OWNER, 'cognito:groups': 'Denunciante' };
const apiEvent = (extra) => ({
  httpMethod: 'POST', requestContext: { authorizer: { claims } }, pathParameters: { caseId: CASE_ID }, ...extra,
});
const publishEvent = (lang) => apiEvent({
  resource: '/cases/{caseId}/publish', body: JSON.stringify({ channels: ['Facebook', 'WhatsApp', 'TikTok'] }),
  ...(lang === undefined ? {} : { queryStringParameters: { lang } }),
});
const retryEvent = (channel, lang) => apiEvent({
  resource: '/cases/{caseId}/publish/{channel}/retry', pathParameters: { caseId: CASE_ID, channel },
  ...(lang === undefined ? {} : { queryStringParameters: { lang } }),
});

const fb = () => fetchCalls.find((f) => f.url.includes('graph.facebook'));
const wa = () => fetchCalls.find((f) => f.url.includes('kapso') && f.body.type === 'image');
const tt = () => fetchCalls.find((f) => f.url.includes('tiktokapis'));
const englishCaption = (g) => `MISSING: ${g.fullName}, ${g.age} years old. Last seen on 2026-11-${g.day}`;

function assertEnglishCaption(text, g, where) {
  assert.ok(typeof text === 'string' && text.length > 0, `${where}: caption missing`);
  assert.doesNotMatch(text, SPANISH_FIXED, `${where}: Spanish fixed text in caption: ${text}`);
  assert.ok(text.startsWith(englishCaption(g)), `${where}: expected English caption, got: ${text}`);
  assert.ok(text.includes(`More info: https://portal.example/case/${CASE_ID}`), `${where}: missing English link text: ${text}`);
  assert.ok(text.endsWith('#MissingPerson #HelpShare'), `${where}: missing English hashtags: ${text}`);
  assert.ok(text.includes(g.fullName) && text.includes(g.address), `${where}: user text must stay as entered`);
}

test('Property 1: publish ?lang=en en Facebook, WhatsApp y TikTok: afiche lang en y leyenda en inglés', async () => {
  await fc.assert(fc.asyncProperty(caseArb, async (g) => {
    fake.clear(); fake.seed('users', { userSub: OWNER, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    fake.seed('cases', caseItem(g));
    posterCalls.length = 0; fetchCalls.length = 0;
    const r = await publisher.handler(publishEvent('en'));
    assert.equal(r.statusCode, 200, r.body);
    assert.equal(posterCalls.length, 1);
    assert.equal(posterCalls[0].lang, 'en', `FN_POSTER payload without lang: ${JSON.stringify(posterCalls[0])}`);
    assertEnglishCaption(fb().body.caption, g, 'facebook');
    assertEnglishCaption(wa().body.image.caption, g, 'whatsapp');
    assertEnglishCaption(tt().body.post_info.description, g, 'tiktok description');
  }), { numRuns: 10 });
});

test('Property 1: publish ?lang=en en TikTok: título "MISSING: " + nombre', async () => {
  await fc.assert(fc.asyncProperty(caseArb, async (g) => {
    fake.clear(); fake.seed('users', { userSub: OWNER, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    fake.seed('cases', caseItem(g));
    fetchCalls.length = 0;
    const r = await publisher.handler(publishEvent('en'));
    assert.equal(r.statusCode, 200, r.body);
    const { title } = tt().body.post_info;
    assert.ok(title.startsWith('MISSING: '), `TikTok title: ${title}`);
    assert.equal(title, `MISSING: ${g.fullName}`.slice(0, 90));
  }), { numRuns: 10 });
});

test('Property 1: retry ?lang=en de un canal fallido regenera afiche y leyenda en inglés', async () => {
  await fc.assert(fc.asyncProperty(caseArb, fc.constantFrom('facebook', 'whatsapp', 'tiktok'), async (g, channel) => {
    fake.clear(); fake.seed('users', { userSub: OWNER, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    fake.seed('cases', { ...caseItem(g), publishResults: { [channel]: { channel, status: 'failed', reason: 'x' } } });
    posterCalls.length = 0; fetchCalls.length = 0;
    const r = await publisher.handler(retryEvent(channel, 'en'));
    assert.equal(r.statusCode, 200, r.body);
    assert.equal(posterCalls.length, 1);
    assert.equal(posterCalls[0].lang, 'en', `FN_POSTER payload without lang: ${JSON.stringify(posterCalls[0])}`);
    const text = channel === 'facebook' ? fb().body.caption : channel === 'whatsapp' ? wa().body.image.caption : tt().body.post_info.description;
    assertEnglishCaption(text, g, `retry ${channel}`);
    if (channel === 'tiktok') assert.ok(tt().body.post_info.title.startsWith('MISSING: '), tt().body.post_info.title);
  }), { numRuns: 10 });
});

test('Property 1: POST /cases con lang "en" y AUTO_PUBLISH=true: el payload de FN_PUBLISHER lleva lang "en"', async () => {
  const secret = process.env.VERIFICATION_HMAC_SECRET;
  const token = Buffer.alloc(32, 7).toString('base64url');
  fake.seed('verifications', {
    userSub: OWNER, purpose: 'CASE_CREATION', tokenHash: hashToken(secret, OWNER, token),
    tokenExpiresAt: new Date(Date.now() + 600000).toISOString(), tokenPhone: PHONE,
  });
  const body = {
    caseToken: token, lang: 'en',
    person: { fullName: 'bcdQ', age: 30, gender: 'M' },
    disappearance: { lastSeenAt: '2026-01-10T10:00:00.000Z', location: { lat: 14.6, lon: -90.5, address: 'fgQ' }, clothing: 'hjQ' },
    complainant: { fullName: 'klQ', phone: PHONE, email: 'a@b.co' },
  };
  const r = await cases.handler({
    httpMethod: 'POST', resource: '/cases', body: JSON.stringify(body), requestContext: { authorizer: { claims } },
  });
  assert.equal(r.statusCode, 201, r.body);
  const stored = JSON.parse(r.body);
  assert.equal('lang' in stored, false, 'lang must not be stored');
  const pub = asyncInvokes.find((i) => i.fn === process.env.FN_PUBLISHER);
  assert.ok(pub, 'FN_PUBLISHER was not invoked');
  assert.equal(pub.payload.lang, 'en', `FN_PUBLISHER payload without lang: ${JSON.stringify(pub.payload)}`);
});

test('Property 1: publicación automática (internalHandler) con lang "en" genera afiche y leyenda en inglés', async () => {
  await fc.assert(fc.asyncProperty(caseArb, async (g) => {
    fake.clear(); fake.seed('users', { userSub: OWNER, phone: PHONE, status: 'ENABLED', whatsappVerified: true });
    fake.seed('cases', caseItem(g));
    posterCalls.length = 0; fetchCalls.length = 0;
    const out = await publisher.handler({
      caseId: CASE_ID, internal: true, ownerSub: OWNER, actingSub: OWNER, channels: ['facebook', 'whatsapp', 'tiktok'], lang: 'en',
    });
    assert.equal(out.error, undefined);
    assert.equal(posterCalls.length, 1);
    assert.equal(posterCalls[0].lang, 'en', `FN_POSTER payload without lang: ${JSON.stringify(posterCalls[0])}`);
    assertEnglishCaption(fb().body.caption, g, 'facebook');
    assertEnglishCaption(wa().body.image.caption, g, 'whatsapp');
    assertEnglishCaption(tt().body.post_info.description, g, 'tiktok');
    assert.ok(tt().body.post_info.title.startsWith('MISSING: '), tt().body.post_info.title);
  }), { numRuns: 10 });
});

test('Property 1: Lambda del afiche con lang "en" guarda posters/{caseId}.en.png y devuelve posterKey con sufijo .en', async () => {
  await fc.assert(fc.asyncProperty(caseArb, async (g) => {
    fake.clear(); fake.seed('cases', caseItem(g));
    const puts = [];
    media.s3.send = async (c) => { puts.push(c.input); return {}; };
    const r = await poster.handler({ caseId: CASE_ID, internal: true, actor: { sub: OWNER, groups: ['Denunciante'] }, lang: 'en' });
    assert.equal(r.error, undefined, JSON.stringify(r));
    assert.equal(puts.length, 1);
    assert.equal(puts[0].Key, `posters/${CASE_ID}.en.png`);
    assert.equal(r.posterKey, `posters/${CASE_ID}.en.png`);
  }), { numRuns: 10 });
});
