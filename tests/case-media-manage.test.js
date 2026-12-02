'use strict';
// GET /cases/{caseId}/media lists the registered photos with signed URLs.
// DELETE /cases/{caseId}/media?key=... removes one photo: record, S3 object and, for the main photo, its face.
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const Module = require('node:module');
const { createPlatformDynamo } = require('./helpers/fakes');

process.env.TABLE_CASES = 'cases';
process.env.TABLE_HISTORY = 'history';
process.env.TABLE_SIGHTINGS = 'sightings';
process.env.TABLE_USERS = 'users';
process.env.TABLE_VERIFICATIONS = 'verifications';
process.env.TABLE_ACTIVITY = 'activity';
process.env.MEDIA_BUCKET = 'bucket';
process.env.REKOGNITION_COLLECTION = 'faces';

const origLoad = Module._load;
const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
const LAMBDAS = path.join(__dirname, '..', 'lambdas');
const SHARED_DIR = path.join(LAMBDAS, 'shared');
const CASES_DIR = path.join(LAMBDAS, 'cases');
Module._load = function load(request, parent, ...rest) {
  if (request.startsWith('./shared/') && parent && parent.filename && path.dirname(parent.filename) === CASES_DIR) {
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
  if (request === '@aws-sdk/client-s3') {
    return {
      S3Client: class {}, PutObjectCommand: cmd('PutObjectCommand'), GetObjectCommand: cmd('GetObjectCommand'),
      HeadObjectCommand: cmd('HeadObjectCommand'), DeleteObjectCommand: cmd('DeleteObjectCommand'),
    };
  }
  if (request === '@aws-sdk/client-rekognition') {
    return {
      RekognitionClient: class { send(c) { return globalThis.__rekSend(c); } },
      IndexFacesCommand: cmd('IndexFacesCommand'), DeleteFacesCommand: cmd('DeleteFacesCommand'),
    };
  }
  if (request === '@aws-sdk/s3-request-presigner') {
    return { getSignedUrl: async (_c, command) => `https://signed/${command.input.Key}` };
  }
  if (request === '@aws-sdk/client-lambda') return { LambdaClient: class { send() { return {}; } }, InvokeCommand: cmd('InvokeCommand') };
  return origLoad.call(this, request, parent, ...rest);
};

const db = require('../lambdas/shared/db');
const media = require('../lambdas/shared/media');
const cases = require('../lambdas/cases/index');

const CASE_ID = '3f2a9c1e-aaaa-4bbb-8ccc-000000000009';
const OWNER = 'owner';
const MAIN = `cases/${CASE_ID}/main/m1.jpg`;
const S1 = `cases/${CASE_ID}/secondary/s1.jpg`;
const S2 = `cases/${CASE_ID}/secondary/s2.png`;

let fake; let s3Calls; let rekCalls;
const seedUser = (sub, group) => fake.seed('users', { userSub: sub, status: 'ENABLED', whatsappVerified: true, phone: '+50255511111', group });
beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  s3Calls = [];
  rekCalls = [];
  media.s3.send = async (c) => { s3Calls.push({ op: c.constructor.name, ...c.input }); return {}; };
  globalThis.__rekSend = async (c) => { rekCalls.push({ op: c.constructor.name, ...c.input }); return {}; };
  seedUser(OWNER);
  seedUser('stranger');
  fake.seed('cases', {
    caseId: CASE_ID, ownerSub: OWNER, status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z',
    media: { mainPhotoKey: MAIN, faceId: 'face-1', secondaryKeys: [S1, S2] },
  });
});

const ev = (method, sub, query) => ({
  httpMethod: method, resource: '/cases/{caseId}/media',
  requestContext: { authorizer: { claims: { sub, 'cognito:groups': 'Denunciante' } } },
  pathParameters: { caseId: CASE_ID },
  ...(query ? { queryStringParameters: query } : {}),
});
const stored = () => fake.dump('cases').find((c) => c.caseId === CASE_ID).media;
const body = (r) => JSON.parse(r.body);

test('GET media lists main and secondary photos with signed URLs', async () => {
  const r = await cases.handler(ev('GET', OWNER));
  assert.equal(r.statusCode, 200);
  assert.deepEqual(body(r), {
    caseId: CASE_ID,
    main: { key: MAIN, url: `https://signed/${MAIN}` },
    secondary: [{ key: S1, url: `https://signed/${S1}` }, { key: S2, url: `https://signed/${S2}` }],
  });
});

test('GET media without photos returns main null and an empty list', async () => {
  fake.seed('cases', { caseId: CASE_ID, ownerSub: OWNER, status: 'ACTIVO', createdAt: '2026-11-10T00:00:00.000Z' });
  const r = await cases.handler(ev('GET', OWNER));
  assert.equal(r.statusCode, 200);
  assert.deepEqual(body(r), { caseId: CASE_ID, main: null, secondary: [] });
});

test('GET and DELETE media from a non-owner without staff role return 403', async () => {
  assert.equal((await cases.handler(ev('GET', 'stranger'))).statusCode, 403);
  assert.equal((await cases.handler(ev('DELETE', 'stranger', { key: S1 }))).statusCode, 403);
  assert.deepEqual(stored().secondaryKeys, [S1, S2]);
  assert.equal(s3Calls.length, 0);
});

test('DELETE a secondary photo removes only that key and its S3 object', async () => {
  const r = await cases.handler(ev('DELETE', OWNER, { key: S1 }));
  assert.equal(r.statusCode, 200);
  assert.deepEqual(body(r), { caseId: CASE_ID, kind: 'secondary', key: S1 });
  assert.deepEqual(stored().secondaryKeys, [S2]);
  assert.equal(stored().mainPhotoKey, MAIN);
  assert.deepEqual(s3Calls, [{ op: 'DeleteObjectCommand', Bucket: 'bucket', Key: S1 }]);
  assert.equal(rekCalls.length, 0);
  assert.ok(fake.dump('history').some((h) => h.type === 'MEDIA_REMOVED' && h.note === `secondary: ${S1}`));
});

test('DELETE the main photo clears the key, removes the face and the S3 object', async () => {
  const r = await cases.handler(ev('DELETE', OWNER, { key: MAIN }));
  assert.equal(r.statusCode, 200);
  assert.equal(body(r).kind, 'main');
  assert.equal(stored().mainPhotoKey, null);
  assert.equal(stored().faceId, undefined);
  assert.deepEqual(stored().secondaryKeys, [S1, S2]);
  assert.deepEqual(rekCalls, [{ op: 'DeleteFacesCommand', CollectionId: 'faces', FaceIds: ['face-1'] }]);
  assert.deepEqual(s3Calls, [{ op: 'DeleteObjectCommand', Bucket: 'bucket', Key: MAIN }]);
});

test('DELETE without key returns 400 and an unknown key returns 404, without writes', async () => {
  assert.equal((await cases.handler(ev('DELETE', OWNER))).statusCode, 400);
  assert.equal((await cases.handler(ev('DELETE', OWNER, { key: `cases/${CASE_ID}/secondary/other.jpg` }))).statusCode, 404);
  assert.deepEqual(stored().secondaryKeys, [S1, S2]);
  assert.equal(s3Calls.length, 0);
});

test('DELETE still succeeds when the S3 object delete fails', async () => {
  media.s3.send = async () => { throw Object.assign(new Error('boom'), { name: 'AccessDenied' }); };
  const r = await cases.handler(ev('DELETE', OWNER, { key: S2 }));
  assert.equal(r.statusCode, 200);
  assert.deepEqual(stored().secondaryKeys, [S1]);
});
