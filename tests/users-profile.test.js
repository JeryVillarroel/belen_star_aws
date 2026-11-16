'use strict';
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { createPlatformDynamo } = require('./helpers/fakes');

process.env.TABLE_USERS = 'users';
process.env.TABLE_VERIFICATIONS = 'verifications';
process.env.TABLE_PHONE_CLAIMS = 'phone-claims';

// The AWS SDK is provided by the Lambda runtime and is not installed here: shim only the
// command classes (the DynamoDB behaviour itself comes from the in-memory fake).
const Module = require('node:module');
const origLoad = Module._load;
Module._load = function load(request, ...rest) {
  if (request === '@aws-sdk/client-dynamodb') return { DynamoDBClient: class {} };
  if (request === '@aws-sdk/lib-dynamodb') {
    const cmd = (n) => ({ [n]: class { constructor(input) { this.input = input; } } })[n];
    return {
      DynamoDBDocumentClient: { from: () => ({ send: async () => ({}) }) },
      GetCommand: cmd('GetCommand'), PutCommand: cmd('PutCommand'), UpdateCommand: cmd('UpdateCommand'),
      DeleteCommand: cmd('DeleteCommand'), QueryCommand: cmd('QueryCommand'), ScanCommand: cmd('ScanCommand'),
      TransactWriteCommand: cmd('TransactWriteCommand'),
    };
  }
  return origLoad.call(this, request, ...rest);
};

const db = require('../lambdas/shared/db');
const { handler } = require('../lambdas/users/index');

let fake;
beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (cmd) => fake.send(cmd);
});

const claims = (extra) => ({
  sub: 'u1', email: 'Ana@Example.com', name: 'Ana Perez', phone_number: '+51987654321',
  'custom:country': 'PE', 'cognito:groups': 'Denunciante', ...extra,
});
const ev = (method, claimsObj, body) => ({
  httpMethod: method, resource: '/users/me', path: '/users/me',
  requestContext: { authorizer: { claims: claimsObj } },
  body: body === undefined ? undefined : JSON.stringify(body),
});
const stored = (extra) => ({
  userSub: 'u1', fullName: 'Ana Perez', email: 'ana@example.com', phone: '+51987654321', country: 'PE',
  profile: 'Denunciante', status: 'ENABLED', whatsappVerified: true, whatsappVerifiedAt: 't', createdAt: 'c', updatedAt: 'c', ...extra,
});

test('GET returns the stored profile with whatsappVerified', async () => {
  fake.seed('users', stored());
  const r = await handler(ev('GET', claims()));
  assert.equal(r.statusCode, 200);
  const b = JSON.parse(r.body);
  assert.equal(b.whatsappVerified, true);
  assert.equal(b.userSub, 'u1');
});

test('GET creates a missing profile from claims', async () => {
  const r = await handler(ev('GET', claims()));
  assert.equal(r.statusCode, 200);
  const b = JSON.parse(r.body);
  assert.equal(b.whatsappVerified, false);
  assert.equal(b.profile, 'Denunciante');
  assert.equal(fake.peek('users', { userSub: 'u1' }).email, 'ana@example.com');
});

test('GET with invalid claims returns 404 PROFILE_NOT_FOUND', async () => {
  const r = await handler(ev('GET', claims({ phone_number: 'abc' })));
  assert.equal(r.statusCode, 404);
  assert.equal(JSON.parse(r.body).code, 'PROFILE_NOT_FOUND');
  assert.equal(fake.dump('users').length, 0);
});

test('GET with a phone claimed by another user returns 409 and creates nothing', async () => {
  fake.seed('phone-claims', { phone: '+51987654321', userSub: 'other' });
  const r = await handler(ev('GET', claims()));
  assert.equal(r.statusCode, 409);
  assert.equal(JSON.parse(r.body).code, 'PHONE_ALREADY_VERIFIED');
  assert.equal(fake.dump('users').length, 0);
});

test('PUT lists every invalid field and leaves the profile unchanged', async () => {
  fake.seed('users', stored());
  const r = await handler(ev('PUT', claims(), { fullName: '', country: 'pe', phone: '123' }));
  assert.equal(r.statusCode, 400);
  assert.equal(JSON.parse(r.body).details.length, 3);
  assert.equal(fake.peek('users', { userSub: 'u1' }).fullName, 'Ana Perez');
});

test('PUT updates only allowed fields and ignores protected ones', async () => {
  fake.seed('users', stored());
  const r = await handler(ev('PUT', claims(), { fullName: 'Ana M', status: 'DISABLED', profile: 'Administrador', whatsappVerified: false }));
  assert.equal(r.statusCode, 200);
  const p = fake.peek('users', { userSub: 'u1' });
  assert.equal(p.fullName, 'Ana M');
  assert.equal(p.status, 'ENABLED');
  assert.equal(p.profile, 'Denunciante');
  assert.equal(p.whatsappVerified, true);
});

test('PUT with a new phone resets verification and moves only own claim', async () => {
  fake.seed('users', stored());
  fake.seed('phone-claims', { phone: '+51987654321', userSub: 'u1' });
  fake.seed('verifications', { userSub: 'u1', purpose: 'CASE_CREATION' });
  const r = await handler(ev('PUT', claims(), { phone: '+51911111111', country: 'CL' }));
  assert.equal(r.statusCode, 200);
  const p = fake.peek('users', { userSub: 'u1' });
  assert.equal(p.phone, '+51911111111');
  assert.equal(p.country, 'CL');
  assert.equal(p.whatsappVerified, false);
  assert.equal(p.whatsappVerifiedAt, undefined);
  assert.equal(fake.peek('phone-claims', { phone: '+51987654321' }), undefined);
  assert.equal(fake.peek('verifications', { userSub: 'u1', purpose: 'CASE_CREATION' }), undefined);
});

test('PUT does not release a claim owned by another user', async () => {
  fake.seed('users', stored());
  fake.seed('phone-claims', { phone: '+51987654321', userSub: 'other' });
  const r = await handler(ev('PUT', claims(), { phone: '+51911111111' }));
  assert.equal(r.statusCode, 409);
  // old claim belongs to someone else: the transaction is cancelled, nothing changes
  assert.equal(fake.peek('phone-claims', { phone: '+51987654321' }).userSub, 'other');
});

test('PUT to a phone claimed by another user returns 409 and changes nothing', async () => {
  fake.seed('users', stored());
  fake.seed('phone-claims', [{ phone: '+51987654321', userSub: 'u1' }, { phone: '+51911111111', userSub: 'other' }]);
  const r = await handler(ev('PUT', claims(), { phone: '+51911111111' }));
  assert.equal(r.statusCode, 409);
  assert.equal(JSON.parse(r.body).code, 'PHONE_ALREADY_VERIFIED');
  assert.equal(fake.peek('users', { userSub: 'u1' }).phone, '+51987654321');
  assert.equal(fake.peek('phone-claims', { phone: '+51987654321' }).userSub, 'u1');
});

test('onboarding routes pass the guard for an unverified user', async () => {
  fake.seed('users', stored({ whatsappVerified: false }));
  const r = await handler(ev('GET', claims()));
  assert.equal(r.statusCode, 200);
});
