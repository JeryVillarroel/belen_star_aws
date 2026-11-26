'use strict';
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { createPlatformDynamo } = require('./helpers/fakes');

process.env.TABLE_CASES = 'cases';
process.env.TABLE_SIGHTINGS = 'sightings';
process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.MEDIA_BUCKET = 'bucket';
process.env.FN_REPORT_RENDERER = 'pfx-jasper-renderer';
process.env.PUBLIC_CONTACT = '911';

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
Module._load = function load(request, ...rest) {
  if (request === '@aws-sdk/client-dynamodb') return { DynamoDBClient: class {} };
  if (request === '@aws-sdk/lib-dynamodb') {
    return {
      DynamoDBDocumentClient: { from: () => ({ send: async () => ({}) }) },
      GetCommand: cmd('GetCommand'), PutCommand: cmd('PutCommand'), UpdateCommand: cmd('UpdateCommand'),
      DeleteCommand: cmd('DeleteCommand'), QueryCommand: cmd('QueryCommand'), ScanCommand: cmd('ScanCommand'),
      TransactWriteCommand: cmd('TransactWriteCommand'),
    };
  }
  if (request === '@aws-sdk/client-s3') return { S3Client: class {}, PutObjectCommand: cmd('PutObjectCommand'), GetObjectCommand: cmd('GetObjectCommand') };
  if (request === '@aws-sdk/s3-request-presigner') return { getSignedUrl: async () => 'https://signed' };
  if (request === '@aws-sdk/client-lambda') return { LambdaClient: class {}, InvokeCommand: cmd('InvokeCommand') };
  return origLoad.call(this, request, ...rest);
};

const db = require('../lambdas/shared/db');
const report = require('../lambdas/report/index');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000001';
let fake; let renders; let renderResult; let renderError; let presigned;

const caseItem = (extra) => ({
  caseId: CASE_ID, ownerSub: 'owner', status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z',
  person: { fullName: 'Ñandú Álvarez', age: 34, gender: 'M' },
  disappearance: { lastSeenAt: '2026-11-12T18:30:00.000Z', location: { lat: 14.6, lon: -90.5, address: 'Zona 1' }, clothing: 'Camisa' },
  media: { mainPhotoKey: 'cases/main.jpg' }, ...extra,
});
const sighting = (n, extra) => ({
  sightingId: `s${n}`, caseId: CASE_ID, reporterSub: `rep${n}`, createdAt: `2026-11-1${n}T10:00:00.000Z`,
  location: { lat: 14.1, lon: -90.2 }, description: 'Visto cerca', mediaKeys: [`k${n}.jpg`], matchScore: 50 + n, likelyMatch: false,
  reporter: { name: `Rep ${n}`, email: `r${n}@x.co`, phone: '+50255500000' }, ...extra,
});
const profile = (sub, extra) => ({ userSub: sub, fullName: 'N', email: 'n@x.co', phone: '+50255511111', status: 'ENABLED', whatsappVerified: true, ...extra });

beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  renders = [];
  renderError = null;
  renderResult = null;
  presigned = [];
  report._internal.deps.invokeSync = async (fn, payload) => {
    renders.push({ fn, payload });
    if (renderError) throw renderError;
    return renderResult || { reportKey: payload.outputKey, pages: 3, warnings: 0 };
  };
  report._internal.deps.presignGet = async (key, secs) => { presigned.push({ key, secs }); return `https://signed/${key}`; };
  fake.seed('users', profile('owner'));
  fake.seed('users', profile('police'));
  fake.seed('users', profile('other'));
});

const ev = ({ sub = 'owner', groups = 'Denunciante', method = 'GET', caseId = CASE_ID } = {}) => ({
  httpMethod: method, resource: '/cases/{caseId}/report', path: `/cases/${caseId}/report`,
  pathParameters: { caseId },
  requestContext: { authorizer: { claims: { sub, 'cognito:groups': groups } } },
});
const body = (r) => JSON.parse(r.body);

test('dueño: 200 con URL prefirmada de 900 s, payload completo y evento de actividad', async () => {
  fake.seed('cases', caseItem());
  fake.seed('sightings', [sighting(1), sighting(2, { reporter: {} })]);
  fake.seed('users', profile('rep2', { fullName: 'Del Perfil' }));
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 200);
  const b = body(r);
  assert.equal(b.reportKey, `reports/${CASE_ID}.pdf`);
  assert.equal(b.reportUrl, `https://signed/reports/${CASE_ID}.pdf`);
  assert.equal(b.expiresInSeconds, 900);
  assert.equal(b.sightingsCount, 2);
  assert.deepEqual(presigned, [{ key: `reports/${CASE_ID}.pdf`, secs: 900 }]);
  assert.equal(renders.length, 1);
  assert.equal(renders[0].fn, 'pfx-jasper-renderer');
  const rec = renders[0].payload.record;
  assert.equal(rec.fullName, 'Ñandú Álvarez');
  assert.equal(rec.sightings.length, 2);
  assert.equal(rec.sightings[0].reporterName, 'Del Perfil', 'el más reciente va primero y usa el perfil');
  assert.equal(rec.sightings[1].reporterName, 'Rep 1');
  const events = fake.dump('activity');
  assert.equal(events.length, 1);
  assert.equal(events[0].eventType, 'REPORT_GENERATED');
  assert.equal(events[0].result, 'success');
  assert.equal(events[0].userSub, 'owner');
});

test('Staff (Policia y Administrador) puede generar el reporte de cualquier caso', async () => {
  fake.seed('cases', caseItem());
  for (const [sub, groups] of [['police', 'Policia'], ['adm', 'Administrador']]) {
    fake.seed('users', profile(sub));
    assert.equal((await report.handler(ev({ sub, groups }))).statusCode, 200, groups);
  }
});

test('404 si el caso no existe, sin invocar la lambda Java ni escribir actividad', async () => {
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 404);
  assert.equal(renders.length, 0);
  assert.equal(fake.dump('activity').length, 0);
});

test('403 para otro Denunciante y para Reportador; no genera nada', async () => {
  fake.seed('cases', caseItem());
  assert.equal((await report.handler(ev({ sub: 'other' }))).statusCode, 403);
  assert.equal((await report.handler(ev({ sub: 'other', groups: 'Reportador' }))).statusCode, 403);
  assert.equal(renders.length, 0);
  assert.equal(fake.dump('activity').length, 0);
});

test('405 con método distinto de GET y 401 sin identidad', async () => {
  fake.seed('cases', caseItem());
  assert.equal((await report.handler(ev({ method: 'POST' }))).statusCode, 405);
  const noAuth = { ...ev(), requestContext: {} };
  assert.equal((await report.handler(noAuth)).statusCode, 401);
});

test('perfiles faltantes: el reporte se genera con "No disponible"', async () => {
  fake.seed('cases', caseItem());
  fake.seed('sightings', sighting(1, { reporter: {}, reporterSub: 'sin-perfil' }));
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 200);
  const s = renders[0].payload.record.sightings[0];
  assert.deepEqual([s.reporterName, s.reporterEmail, s.reporterPhone], ['No disponible', 'No disponible', 'No disponible']);
});

test('fallo al leer un perfil no impide el reporte', async () => {
  fake.seed('cases', caseItem());
  fake.seed('sightings', sighting(1, { reporter: {} }));
  let n = 0; // falla solo la lectura del perfil del reportante; la del guard (usuario actor) sigue funcionando
  const orig = db.doc.send;
  db.doc.send = (c) => {
    if (c.constructor.name === 'GetCommand' && c.input.TableName === 'users' && c.input.Key.userSub === 'rep1') { n++; throw new Error('boom'); }
    return orig(c);
  };
  const r = await report.handler(ev());
  assert.equal(n, 1);
  assert.equal(r.statusCode, 200);
  assert.equal(renders[0].payload.record.sightings[0].reporterName, 'No disponible');
});

test('fallo de la lambda Java (excepción): 500 report_generation_failed, sin URL y evento failed', async () => {
  fake.seed('cases', caseItem());
  renderError = new Error('Lambda pfx: {"errorType":"Runtime.ExitError"}');
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 500);
  const b = body(r);
  assert.equal(b.step, 'report_generation_failed');
  assert.equal(b.reportUrl, undefined);
  assert.doesNotMatch(r.body, /Runtime|ExitError/);
  assert.equal(presigned.length, 0);
  assert.equal(fake.dump('activity')[0].result, 'failed');
});

test('error devuelto por la lambda Java: report_store_failed => 502; otros => 500', async () => {
  fake.seed('cases', caseItem());
  renderResult = { error: 'x', step: 'report_store_failed', message: 'x' };
  let r = await report.handler(ev());
  assert.equal(r.statusCode, 502);
  assert.equal(body(r).step, 'report_store_failed');
  renderResult = { error: 'x', step: 'report_payload_invalid', message: 'x' };
  r = await report.handler(ev());
  assert.equal(r.statusCode, 500);
  assert.equal(body(r).step, 'report_generation_failed');
  renderResult = { reportKey: 'reports/otro.pdf' };
  r = await report.handler(ev());
  assert.equal(r.statusCode, 500);
  assert.equal(presigned.length, 0);
});

test('sin FN_REPORT_RENDERER configurada: 500 sin invocar', async () => {
  fake.seed('cases', caseItem());
  const saved = process.env.FN_REPORT_RENDERER;
  delete process.env.FN_REPORT_RENDERER;
  try {
    const r = await report.handler(ev());
    assert.equal(r.statusCode, 500);
    assert.equal(renders.length, 0);
  } finally { process.env.FN_REPORT_RENDERER = saved; }
});

test('fallo al firmar la URL: 500 y sin URL', async () => {
  fake.seed('cases', caseItem());
  report._internal.deps.presignGet = async () => { throw new Error('sign'); };
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 500);
  assert.equal(body(r).reportUrl, undefined);
});

test('caso sin avistamientos: 200 y registro con lista vacía', async () => {
  fake.seed('cases', caseItem());
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 200);
  assert.equal(body(r).sightingsCount, 0);
  assert.deepEqual(renders[0].payload.record.sightings, []);
});

test('el reporte incluye como máximo MAX_SIGHTINGS avistamientos', async () => {
  fake.seed('cases', caseItem());
  const many = [];
  for (let i = 0; i < report._internal.MAX_SIGHTINGS + 5; i++) {
    many.push({ ...sighting(1), sightingId: `m${i}`, createdAt: new Date(Date.UTC(2026, 10, 1, 0, i)).toISOString(), reporterSub: 'rep1' });
  }
  fake.seed('sightings', many);
  const r = await report.handler(ev());
  assert.equal(r.statusCode, 200);
  assert.equal(body(r).sightingsCount, report._internal.MAX_SIGHTINGS);
});

// ---------------------------------------------------------------------------
// Bug condition exploration (poster-pdf-localization-fix, Property 1).
// isBugCondition: lang = 'en'. These tests encode the EXPECTED behavior and FAIL on unfixed code.
// ---------------------------------------------------------------------------
const fc = require('fast-check');
const { buildReportPayload } = require('../lambdas/shared/reportData');

const TZ_TEST = 'America/Guatemala';
const SPANISH_FIXED = ['SE BUSCA', 'Visto por última vez', 'En investigación', 'No disponible', 'años', 'Sin avistamientos reportados', 'imagen más no incluida'];
// User text uses an alphabet that cannot form any Spanish fixed text, so any hit comes from the code.
const userText = fc.stringOf(fc.constantFrom(...'bcdfghjklmnpqrtvwxz '.split('')), { minLength: 1, maxLength: 20 }).map((s) => `${s.trim() || 'q'}Q`);

const caseArb = fc.record({
  status: fc.constantFrom('ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'),
  fullName: userText,
  age: fc.integer({ min: 0, max: 99 }),
  address: userText,
  clothing: userText,
  mark: userText,
  lastSeen: fc.date({ min: new Date('2025-01-01T12:00:00Z'), max: new Date('2027-12-31T12:00:00Z'), noInvalidDate: true }),
  extraImages: fc.integer({ min: 0, max: 3 }),
  videos: fc.integer({ min: 0, max: 2 }),
  noScore: fc.boolean(),
});

const buildEn = (g) => {
  const c = caseItem({
    status: g.status,
    person: { fullName: g.fullName, age: g.age },
    physical: { distinguishingMarks: [g.mark] },
    disappearance: { lastSeenAt: g.lastSeen.toISOString(), location: { lat: 14.6, lon: -90.5, address: g.address }, clothing: g.clothing },
    legal: { policeReportStatus: 'EN_TRAMITE' },
  });
  const mediaKeys = [...Array.from({ length: 4 + g.extraImages }, (_, i) => `i${i}.jpg`), ...Array.from({ length: g.videos }, (_, i) => `v${i}.mp4`)];
  const s = sighting(1, { mediaKeys, reporter: {}, ...(g.noScore ? { matchScore: undefined } : {}) });
  return { c, payload: buildReportPayload({ caseItem: c, sightings: [s], profiles: {}, tz: TZ_TEST, publicContact: '911', now: Date.UTC(2026, 2, 5, 18, 0), lang: 'en' }) };
};

const flatten = (o) => JSON.stringify(o);

test('Property 1 (bug condition): buildReportPayload con lang=en no contiene texto fijo en español', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const { payload } = buildEn(g);
    const out = flatten(payload.record);
    for (const sp of SPANISH_FIXED) assert.ok(!out.includes(sp), `texto en español "${sp}" en el registro: ${out.slice(0, 400)}`);
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): lastSeenText usa el formato inglés en la zona horaria configurada', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const { payload } = buildEn(g);
    const expected = g.lastSeen.toLocaleString('en-US', { dateStyle: 'long', timeStyle: 'short', timeZone: TZ_TEST });
    assert.equal(payload.record.lastSeenText, expected);
    const month = g.lastSeen.toLocaleString('en-US', { month: 'long', timeZone: TZ_TEST });
    assert.ok(payload.record.lastSeenText.includes(month));
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): el texto escrito por el usuario no cambia con lang=en', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const { payload } = buildEn(g);
    const r = payload.record;
    assert.equal(r.fullName, g.fullName);
    assert.equal(r.address, g.address);
    assert.equal(r.clothing, g.clothing);
    assert.equal(r.marks, g.mark);
    assert.equal(r.sightings[0].description, 'Visto cerca');
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): ejemplos concretos en inglés (estado, edad, género, avistamiento)', () => {
  const c = caseItem({ status: 'EN_INVESTIGACION', person: { fullName: 'Ñandú Álvarez', age: 34 } });
  const s = sighting(1, { mediaKeys: ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg'], reporter: {} });
  const r = buildReportPayload({ caseItem: c, sightings: [s], profiles: {}, tz: TZ_TEST, lang: 'en' }).record;
  assert.equal(r.statusText, 'Under investigation');
  assert.equal(r.ageText, '34 years');
  assert.equal(r.gender, 'Not available');
  assert.equal(r.sightings[0].mediaNote, '1 more image not included');
});

test('Property 1 (bug condition): 404 con lang=en devuelve mensaje en inglés', async () => {
  const r = await report.handler({ ...ev(), queryStringParameters: { lang: 'en' } });
  assert.equal(r.statusCode, 404);
  assert.notEqual(body(r).error, 'Caso no encontrado');
  assert.match(body(r).error, /not found/i);
});

test('Property 1 (bug condition): fallo de generación con lang=en: mensaje en inglés y step sin cambios', async () => {
  fake.seed('cases', caseItem());
  renderError = new Error('boom');
  const r = await report.handler({ ...ev(), queryStringParameters: { lang: 'en' } });
  assert.equal(r.statusCode, 500);
  const b = body(r);
  assert.equal(b.step, 'report_generation_failed');
  assert.doesNotMatch(b.message, /No se pudo/);
  assert.equal(b.error, b.message);
});
