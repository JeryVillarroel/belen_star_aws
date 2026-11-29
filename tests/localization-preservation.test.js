'use strict';
// Preservation (poster-pdf-localization-fix, Property 2): behavior for lang = es, missing or unsupported ('fr')
// must equal the pre-fix behavior. Observed on UNFIXED code; these tests PASS before and after the fix.
// Validates: Requirements 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fc = require('fast-check');
const { createPlatformDynamo } = require('./helpers/fakes');

process.env.TABLE_CASES = 'cases';
process.env.TABLE_SIGHTINGS = 'sightings';
process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.MEDIA_BUCKET = 'bucket';
process.env.PUBLIC_CONTACT = '911';
process.env.FN_REPORT_RENDERER = 'pfx-jasper-renderer';

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const POSTER_DIR = path.join(__dirname, '..', 'lambdas', 'poster');
const SHARED_DIR = path.join(__dirname, '..', 'lambdas', 'shared');
Module._load = function load(request, parent, ...rest) {
  if (request.startsWith('./shared/') && parent && parent.filename && path.dirname(parent.filename) === POSTER_DIR) {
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
  if (request === '@aws-sdk/client-s3') return { S3Client: class {}, PutObjectCommand: cmd('PutObjectCommand'), GetObjectCommand: cmd('GetObjectCommand') };
  if (request === '@aws-sdk/s3-request-presigner') return { getSignedUrl: async () => 'https://signed' };
  if (request === '@aws-sdk/client-lambda') return { LambdaClient: class {}, InvokeCommand: cmd('InvokeCommand') };
  return origLoad.call(this, request, parent, ...rest);
};

const db = require('../lambdas/shared/db');
const media = require('../lambdas/shared/media');
const poster = require('../lambdas/poster/index');
const report = require('../lambdas/report/index');
const { buildReportPayload } = require('../lambdas/shared/reportData');
const { buildQrPayload } = require('../lambdas/shared/qr');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000001';
const TZ = 'America/Guatemala';
const QR = 'data:image/png;base64,AAAA';
// isBugCondition is false for these: missing, es, unsupported.
const nonEnLang = fc.constantFrom(undefined, 'es', 'fr', '', 'de', 'ES');

const textOf = (svg) => [...svg.matchAll(/>([^<>]+)</g)].map((m) => m[1]).join('\n');
const userText = fc.stringOf(fc.constantFrom(...'bcdfghjklmnpqrtvwxz '.split('')), { minLength: 1, maxLength: 20 }).map((s) => `${s.trim() || 'q'}Q`);
const caseArb = fc.record({
  fullName: userText,
  age: fc.integer({ min: 0, max: 99 }),
  address: userText,
  clothing: userText,
  mark: userText,
  urgent: fc.boolean(),
  lastSeen: fc.date({ min: new Date('2025-01-01T12:00:00Z'), max: new Date('2027-12-31T12:00:00Z'), noInvalidDate: true }),
});
const toPosterCase = (g) => ({
  caseId: CASE_ID, ownerSub: 'owner', status: 'ACTIVO',
  person: { fullName: g.fullName, age: g.age, gender: 'M' },
  physical: { heightCm: 170, distinguishingMarks: [g.mark] },
  disappearance: { lastSeenAt: g.lastSeen.toISOString(), location: { lat: 14.6, lon: -90.5, address: g.address }, clothing: g.clothing },
  medical: { needsUrgentMedication: g.urgent },
});

// Spanish reference text of the poster, written from the pre-fix literals (independent of the implementation).
const norm = (raw) => raw.trim().split(/\s+/).join(' ');
const spanishLines = (g) => [
  'SE BUSCA', norm(g.fullName), `Edad: ${g.age} años`, 'Género: M', 'Estatura: 170 cm', `Señas: ${norm(g.mark)}`,
  'Visto por última vez', g.lastSeen.toLocaleString('es-GT', { timeZone: TZ }), norm(g.address), 'Vestimenta', norm(g.clothing),
  'Escanee el QR con los datos del caso', 'Si tiene información llame al 911', 'Caso 3f2a9c1e · Compártalo', 'Sin fotografía',
  ...(g.urgent ? ['REQUIERE MEDICACIÓN URGENTE'] : []),
];

test('Property 2: el SVG del afiche con lang es/ausente/fr conserva el texto en español observado', () => {
  fc.assert(fc.property(caseArb, nonEnLang, (g, lang) => {
    const c = toPosterCase(g);
    const base = poster._internal.buildSvg(c, null, QR); // firma de 3 argumentos
    const withLang = poster._internal.buildSvg(c, null, QR, lang);
    assert.equal(withLang, base);
    const out = textOf(base).split('\n');
    for (const line of spanishLines(g)) assert.ok(out.includes(line), `falta "${line}" en:\n${out.join('\n')}`);
    assert.equal(out.includes('REQUIERE MEDICACIÓN URGENTE'), g.urgent);
  }), { numRuns: 40 });
});

test('Property 2: afiche con fotografía y sin señas conserva "N/D" y el marcador de imagen', () => {
  const g = { fullName: 'Qq', age: 5, address: 'Aq', clothing: 'Cq', mark: 'Mq', urgent: false, lastSeen: new Date('2026-03-15T20:30:00Z') };
  const c = toPosterCase(g);
  c.physical = {};
  const svg = poster._internal.buildSvg(c, 'data:image/jpeg;base64,BBBB', QR);
  const out = textOf(svg);
  assert.match(out, /Estatura: N\/D/);
  assert.match(out, /Señas: N\/D/);
  assert.doesNotMatch(out, /Sin fotografía/);
  assert.match(svg, /<image href="data:image\/jpeg;base64,BBBB"/);
  assert.match(svg, /1080/);
});

// Observed on unfixed code for the case below (ICU es-GT, America/Guatemala).
const GOLDEN_CASE = {
  caseId: CASE_ID, status: 'EN_INVESTIGACION',
  person: { fullName: 'Ana', age: 1, gender: 'F' },
  legal: { policeReportStatus: 'EN_TRAMITE' },
  disappearance: { lastSeenAt: '2026-11-12T18:30:00.000Z', location: { lat: 1, lon: 2 } },
  medical: { needsUrgentMedication: true },
};
const GOLDEN_SIGHTINGS = [{ sightingId: 's', createdAt: '2026-11-13T10:00:00Z', mediaKeys: ['a.jpg', 'b.mp4'], reporter: {} }];
const GOLDEN_RECORD = {
  caseId: CASE_ID, caseShort: '3f2a9c1e', statusText: 'En investigación', fullName: 'Ana', nicknames: '', ageText: '1 años',
  gender: 'F', heightText: 'No disponible', physicalText: '', marks: 'No disponible',
  lastSeenText: new Date('2026-11-12T18:30:00.000Z').toLocaleString('es-GT', { dateStyle: 'long', timeStyle: 'short', timeZone: TZ }),
  address: '1.0000, 2.0000', clothing: 'No disponible', circumstances: '', urgentMedication: 'true', medicalText: '',
  legalText: 'En trámite', complainantText: 'No disponible', contact: '911', photoKey: '', sightingsCount: '1',
  generatedAtText: new Date('2026-11-19T16:00:00Z').toLocaleString('es-GT', { dateStyle: 'short', timeStyle: 'short', timeZone: TZ }),
  sightings: [{
    number: '1', seenAtText: 'No disponible',
    reportedAtText: new Date('2026-11-13T10:00:00Z').toLocaleString('es-GT', { dateStyle: 'short', timeStyle: 'short', timeZone: TZ }),
    address: '', coordsText: 'No disponible', description: '', matchText: 'N/D', likelyMatch: 'false',
    reporterName: 'No disponible', reporterEmail: 'No disponible', reporterPhone: 'No disponible',
    mediaNote: '1 video adjunto (no incluido en el PDF)', thumb1: 'a.jpg', thumb2: '', thumb3: '', thumb4: '',
  }],
};
const payloadFor = (lang) => buildReportPayload({
  caseItem: GOLDEN_CASE, sightings: GOLDEN_SIGHTINGS, profiles: {}, tz: TZ, portalUrl: 'https://p', publicContact: '911',
  now: Date.parse('2026-11-19T16:00:00Z'), ...(lang === undefined ? {} : { lang }),
});

test('Property 2: buildReportPayload con lang es/ausente/fr coincide con la salida observada', () => {
  fc.assert(fc.property(nonEnLang, (lang) => {
    const p = payloadFor(lang);
    assert.deepEqual(p.record, GOLDEN_RECORD);
    assert.equal(p.caseId, CASE_ID);
    assert.equal(p.outputKey, `reports/${CASE_ID}.pdf`);
    assert.deepEqual(p.record, payloadFor(undefined).record);
    assert.equal(p.qr, payloadFor(undefined).qr);
  }), { numRuns: 20 });
});

test('Property 2: textos de caso generados (estados, edad, plurales de medios) idénticos con lang es/ausente/fr', () => {
  const statuses = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];
  const police = ['NO_REPORTADO', 'EN_TRAMITE', 'REGISTRADO'];
  const expectedStatus = { ACTIVO: 'Activo', EN_INVESTIGACION: 'En investigación', ENCONTRADO: 'Encontrado', CERRADO: 'Cerrado' };
  const expectedPolice = { NO_REPORTADO: 'No reportada', EN_TRAMITE: 'En trámite', REGISTRADO: 'Registrada' };
  fc.assert(fc.property(fc.constantFrom(...statuses), fc.constantFrom(...police), fc.integer({ min: 0, max: 99 }), nonEnLang, (st, po, age, lang) => {
    const c = { ...GOLDEN_CASE, status: st, person: { fullName: 'Ana', age, gender: 'F' }, legal: { policeReportStatus: po } };
    const rec = buildReportPayload({ caseItem: c, sightings: [], profiles: {}, tz: TZ, now: 0, ...(lang === undefined ? {} : { lang }) }).record;
    assert.equal(rec.statusText, expectedStatus[st]);
    assert.equal(rec.legalText, expectedPolice[po]);
    assert.equal(rec.ageText, `${age} años`);
  }), { numRuns: 40 });
});

test('Property 2: el QR no depende de lang (ni en la ficha ni en el afiche)', () => {
  fc.assert(fc.property(caseArb, fc.constantFrom(undefined, 'es', 'en', 'fr', 'EN'), (g, lang) => {
    const c = toPosterCase(g);
    const expected = JSON.stringify(buildQrPayload(c, '', '911'));
    const p = buildReportPayload({
      caseItem: c, sightings: [], profiles: {}, tz: TZ, portalUrl: 'https://p', publicContact: '911', now: 0, ...(lang === undefined ? {} : { lang }),
    });
    const base = buildReportPayload({ caseItem: c, sightings: [], profiles: {}, tz: TZ, portalUrl: 'https://p', publicContact: '911', now: 0 });
    assert.equal(p.qr, base.qr);
    assert.equal(p.qr, JSON.stringify(buildQrPayload(c, `https://p/case/${CASE_ID}`, '911')));
    assert.ok(expected.length > 0);
  }), { numRuns: 30 });
});

// ---- Handlers: authorization, response keys, storage keys, activity events ----
let fake; let puts; let renders;
const user = (sub, extra) => ({ userSub: sub, fullName: 'N', email: 'n@x.co', phone: '+50255511111', status: 'ENABLED', whatsappVerified: true, ...extra });
const caseItem = () => ({
  caseId: CASE_ID, ownerSub: 'owner', status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z',
  person: { fullName: 'Ana Q', age: 34, gender: 'M' },
  disappearance: { lastSeenAt: '2026-11-12T18:30:00.000Z', location: { lat: 14.6, lon: -90.5, address: 'Zona 1' }, clothing: 'Camisa' },
});
beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  puts = [];
  renders = [];
  media.s3.send = async (c) => { puts.push(c.input); return {}; };
  report._internal.deps.invokeSync = async (fn, payload) => { renders.push({ fn, payload }); return { reportKey: payload.outputKey, pages: 2, warnings: 0 }; };
  report._internal.deps.presignGet = async (key) => `https://signed/${key}`;
  for (const s of ['owner', 'police', 'other']) fake.seed('users', user(s));
});
const ev = (resource, { sub = 'owner', groups = 'Denunciante', caseId = CASE_ID, lang } = {}) => ({
  httpMethod: 'GET', resource, path: `/cases/${caseId}/x`, pathParameters: { caseId },
  ...(lang === undefined ? {} : { queryStringParameters: { lang } }),
  requestContext: { authorizer: { claims: { sub, 'cognito:groups': groups } } },
});
const P = '/cases/{caseId}/poster';
const R = '/cases/{caseId}/report';
const body = (r) => JSON.parse(r.body);

test('Property 2: afiche lang es/ausente/fr: 200, claves de respuesta, clave S3 y evento de actividad', async () => {
  fake.seed('cases', caseItem());
  for (const lang of [undefined, 'es', 'fr']) {
    puts.length = 0;
    const r = await poster.handler(ev(P, { lang }));
    assert.equal(r.statusCode, 200, String(lang));
    const b = body(r);
    assert.deepEqual(Object.keys(b).sort(), ['expiresInSeconds', 'posterKey', 'posterUrl', 'qrPayload']);
    assert.equal(b.posterKey, `posters/${CASE_ID}.png`);
    assert.equal(b.expiresInSeconds, 3600);
    assert.equal(b.qrPayload.caseId, CASE_ID);
    assert.equal(puts.length, 1);
    assert.equal(puts[0].Key, `posters/${CASE_ID}.png`);
    assert.equal(puts[0].ContentType, 'image/png');
  }
  const ev3 = fake.dump('activity');
  assert.equal(ev3.length, 3);
  assert.ok(ev3.every((e) => e.eventType === 'POSTER_GENERATED' && e.result === 'success' && e.userSub === 'owner' && e.caseId === CASE_ID));
});

test('afiche lang en: posterKey y clave S3 llevan sufijo .en y las claves de respuesta no cambian', async () => {
  fake.seed('cases', caseItem());
  const r = await poster.handler(ev(P, { lang: 'en' }));
  assert.equal(r.statusCode, 200);
  const b = body(r);
  assert.deepEqual(Object.keys(b).sort(), ['expiresInSeconds', 'posterKey', 'posterUrl', 'qrPayload']);
  assert.equal(b.posterKey, `posters/${CASE_ID}.en.png`);
  assert.equal(puts.length, 1);
  assert.equal(puts[0].Key, `posters/${CASE_ID}.en.png`);
});

test('afiche es y en del mismo caso escriben claves distintas sin sobrescribirse', async () => {
  fake.seed('cases', caseItem());
  const es = await poster.handler(ev(P, { lang: 'es' }));
  const en = await poster.handler(ev(P, { lang: 'en' }));
  assert.equal(puts.length, 2);
  assert.notEqual(puts[0].Key, puts[1].Key);
  assert.equal(puts[0].Key, `posters/${CASE_ID}.png`);
  assert.equal(puts[1].Key, `posters/${CASE_ID}.en.png`);
  assert.equal(body(es).posterKey, puts[0].Key);
  assert.equal(body(en).posterKey, puts[1].Key);
});

test('Property 2: el qrPayload del afiche no depende de lang', async () => {
  fake.seed('cases', caseItem());
  const qrs = [];
  for (const lang of [undefined, 'es', 'fr', 'en']) qrs.push(JSON.stringify(body(await poster.handler(ev(P, { lang }))).qrPayload));
  assert.ok(qrs.every((q) => q === qrs[0]));
});

test('Property 2: afiche: 404 caso inexistente sin escritura ni evento; 403 no dueño; Staff permitido', async () => {
  for (const lang of [undefined, 'es', 'fr']) {
    const r = await poster.handler(ev(P, { lang }));
    assert.equal(r.statusCode, 404);
    assert.equal(body(r).error, 'Caso no encontrado');
  }
  assert.equal(puts.length, 0);
  assert.equal(fake.dump('activity').length, 0);
  fake.seed('cases', caseItem());
  for (const lang of [undefined, 'es', 'fr']) {
    const r = await poster.handler(ev(P, { sub: 'other', lang }));
    assert.equal(r.statusCode, 403);
    assert.equal(body(r).error, 'No tiene acceso a este caso');
  }
  assert.equal(puts.length, 0);
  assert.equal((await poster.handler(ev(P, { sub: 'police', groups: 'Policia' }))).statusCode, 200);
});

test('Property 2: afiche: fallo al guardar devuelve 502 poster_store_failed con mensaje en español y evento failed', async () => {
  fake.seed('cases', caseItem());
  media.s3.send = async () => { throw new Error('boom'); };
  const r = await poster.handler(ev(P));
  assert.equal(r.statusCode, 502);
  assert.deepEqual(body(r), { error: 'No se pudo guardar el afiche', step: 'poster_store_failed', message: 'No se pudo guardar el afiche' });
  assert.equal(fake.dump('activity')[0].result, 'failed');
});

test('Property 2: invocación del publisher sin lang tiene éxito en español', async () => {
  fake.seed('cases', caseItem());
  const actor = { sub: 'owner', groups: ['Denunciante'], email: 'n@x.co' };
  const r = await poster.handler({ caseId: CASE_ID, internal: true, actor });
  assert.equal(r.error, undefined);
  assert.equal(r.posterKey, `posters/${CASE_ID}.png`);
  assert.deepEqual(Object.keys(r).sort(), ['expiresInSeconds', 'posterKey', 'posterUrl', 'qrPayload']);
  const denied = await poster.handler({ caseId: CASE_ID, internal: true, actor: { sub: 'other', groups: ['Denunciante'] } });
  assert.equal(denied.statusCode, 403);
  assert.equal(denied.error, 'No tiene acceso a este caso');
  const missing = await poster.handler({ caseId: 'nope', internal: true, actor });
  assert.equal(missing.statusCode, 404);
  assert.equal(missing.error, 'Caso no encontrado');
  const noActor = await poster.handler({ caseId: CASE_ID, internal: true });
  assert.equal(noActor.statusCode, 401);
  assert.equal(noActor.error, 'No autenticado');
  // La invocación sin lang genera el SVG en español (misma salida que la firma de 3 argumentos).
  assert.match(textOf(poster._internal.buildSvg(caseItem(), null, QR)), /SE BUSCA/);
});

test('Property 2: reporte lang es/ausente/fr: 200, claves de respuesta, clave del PDF y evento de actividad', async () => {
  fake.seed('cases', caseItem());
  for (const lang of [undefined, 'es', 'fr']) {
    const r = await report.handler(ev(R, { lang }));
    assert.equal(r.statusCode, 200, String(lang));
    const b = body(r);
    assert.deepEqual(Object.keys(b).sort(), ['expiresInSeconds', 'pages', 'reportKey', 'reportUrl', 'sightingsCount', 'warnings']);
    assert.equal(b.reportKey, `reports/${CASE_ID}.pdf`);
    assert.equal(b.expiresInSeconds, 900);
    assert.equal(renders.at(-1).payload.outputKey, `reports/${CASE_ID}.pdf`);
    assert.equal(renders.at(-1).payload.record.statusText, 'Activo');
    assert.equal(renders.at(-1).payload.record.heightText, 'No disponible');
  }
  const evs = fake.dump('activity');
  assert.equal(evs.length, 3);
  assert.ok(evs.every((e) => e.eventType === 'REPORT_GENERATED' && e.result === 'success' && e.userSub === 'owner'));
  const qrs = renders.map((x) => x.payload.qr);
  assert.ok(qrs.every((q) => q === qrs[0]));
});

test('Property 2: reporte: 404, 403 y mensajes de error en español sin lang / es / fr', async () => {
  for (const lang of [undefined, 'es', 'fr']) {
    const r = await report.handler(ev(R, { lang }));
    assert.equal(r.statusCode, 404);
    assert.equal(body(r).error, 'Caso no encontrado');
  }
  assert.equal(fake.dump('activity').length, 0);
  fake.seed('cases', caseItem());
  for (const lang of [undefined, 'es', 'fr']) {
    const r = await report.handler(ev(R, { sub: 'other', lang }));
    assert.equal(r.statusCode, 403);
    assert.equal(body(r).error, 'No tiene acceso a este caso');
  }
  assert.equal(renders.length, 0);
  report._internal.deps.invokeSync = async () => { throw new Error('x'); };
  const f = await report.handler(ev(R));
  assert.equal(f.statusCode, 500);
  assert.deepEqual(body(f), { error: 'No se pudo generar el PDF del reporte', step: 'report_generation_failed', message: 'No se pudo generar el PDF del reporte' });
  assert.equal(fake.dump('activity').at(-1).result, 'failed');
});
