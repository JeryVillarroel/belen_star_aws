'use strict';
// Bug condition exploration (poster-pdf-localization-fix, Property 1) for the poster SVG.
// isBugCondition: lang = 'en'. Encodes EXPECTED behavior; FAILS on unfixed code.
// Assumption for the fix: buildSvg(c, photo, qr, lang) takes the language as 4th argument.
const { test } = require('node:test');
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

const Module = require('node:module');
const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const POSTER_DIR = path.join(__dirname, '..', 'lambdas', 'poster');
const SHARED_DIR = path.join(__dirname, '..', 'lambdas', 'shared');
Module._load = function load(request, parent, ...rest) {
  // The poster package gets ./shared copied at build time; in the repo it lives in lambdas/shared.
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
  return origLoad.call(this, request, parent, ...rest);
};

const db = require('../lambdas/shared/db');
const poster = require('../lambdas/poster/index');

const TZ_TEST = 'America/Guatemala';
const SPANISH_FIXED = ['SE BUSCA', 'Visto por última vez', 'En investigación', 'No disponible', 'años', 'Sin avistamientos reportados', 'imagen más no incluida',
  'Edad', 'Género', 'Estatura', 'Señas', 'Vestimenta', 'REQUIERE MEDICACIÓN URGENTE', 'Escanee el QR', 'Sin fotografía', 'Compártalo', 'Si tiene información llame'];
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
const toCase = (g) => ({
  caseId: '3f2a9c1e-aaaa-4bbb-8ccc-000000000001', ownerSub: 'owner',
  person: { fullName: g.fullName, age: g.age, gender: 'M' },
  physical: { heightCm: 170, distinguishingMarks: [g.mark] },
  disappearance: { lastSeenAt: g.lastSeen.toISOString(), location: { lat: 14.6, lon: -90.5, address: g.address }, clothing: g.clothing },
  medical: { needsUrgentMedication: g.urgent },
});
const textOf = (svg) => [...svg.matchAll(/>([^<>]+)</g)].map((m) => m[1]).join('\n');
const QR = 'data:image/png;base64,AAAA';

test('Property 1 (bug condition): el SVG del afiche con lang=en no contiene texto fijo en español', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const svg = poster._internal.buildSvg(toCase(g), null, QR, 'en');
    const out = textOf(svg);
    for (const sp of SPANISH_FIXED) assert.ok(!out.includes(sp), `texto en español "${sp}" en el afiche:\n${out}`);
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): la fecha del afiche usa la configuración regional inglesa y la zona horaria', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const svg = poster._internal.buildSvg(toCase(g), null, QR, 'en');
    const expected = g.lastSeen.toLocaleString('en-US', { timeZone: TZ_TEST });
    assert.ok(textOf(svg).includes(expected), `fecha esperada "${expected}"`);
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): el texto escrito por el usuario no cambia en el afiche con lang=en', () => {
  fc.assert(fc.property(caseArb, (g) => {
    const out = textOf(poster._internal.buildSvg(toCase(g), null, QR, 'en'));
    // wrapText del afiche divide por /\s+/ (comportamiento previo): se compara con espacios normalizados
    for (const raw of [g.fullName, g.address, g.clothing, g.mark]) {
      const v = raw.trim().split(/\s+/).join(' ');
      assert.ok(out.includes(v), `falta el texto del usuario "${v}"`);
    }
  }), { numRuns: 30 });
});

test('Property 1 (bug condition): afiche con lang=en incluye los rótulos en inglés', () => {
  const svg = poster._internal.buildSvg(toCase({ fullName: 'Qq', age: 34, address: 'Aq', clothing: 'Cq', mark: 'Mq', urgent: false, lastSeen: new Date('2026-03-15T20:30:00Z') }), null, QR, 'en');
  assert.match(svg, /MISSING/);
  assert.match(svg, /Age: 34/);
});

test('Property 1 (bug condition): 404 del afiche con lang=en devuelve mensaje en inglés', async () => {
  const fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  fake.seed('users', { userSub: 'owner', fullName: 'N', email: 'n@x.co', phone: '+50255511111', status: 'ENABLED', whatsappVerified: true });
  const r = await poster.handler({
    httpMethod: 'GET', resource: '/cases/{caseId}/poster', path: '/cases/x/poster',
    pathParameters: { caseId: 'nope' }, queryStringParameters: { lang: 'en' },
    requestContext: { authorizer: { claims: { sub: 'owner', 'cognito:groups': 'Denunciante' } } },
  });
  assert.equal(r.statusCode, 404);
  const b = JSON.parse(r.body);
  assert.notEqual(b.error, 'Caso no encontrado');
  assert.match(b.error, /not found/i);
});
