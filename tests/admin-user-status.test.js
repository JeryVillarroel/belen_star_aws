'use strict';
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { createPlatformDynamo } = require('./helpers/fakes');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';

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
  if (request === '@aws-sdk/client-cognito-identity-provider') {
    return new Proxy({ CognitoIdentityProviderClient: class {} }, {
      get: (t, k) => (k in t ? t[k] : cmd(String(k))),
    });
  }
  return origLoad.call(this, request, ...rest);
};

const db = require('../lambdas/shared/db');
const admin = require('../lambdas/admin/index');

let fake; let calls; let idp;
const profile = (extra) => ({
  userSub: 'u2', fullName: 'Bob', email: 'b@example.com', phone: '+51987654321', country: 'PE',
  profile: 'Denunciante', status: 'ENABLED', whatsappVerified: true, createdAt: 'c', updatedAt: 'c', ...extra,
});
beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  calls = [];
  idp = {
    failOn: null, exists: true, enabled: true, admins: [{ Username: 'adm', Enabled: true }, { Username: 'u2', Enabled: true }],
  };
  admin.cognito.client = {
    send: async (c) => {
      const name = c.constructor.name;
      calls.push(name);
      if (idp.failOn === name && !idp.failed) { idp.failed = true; throw new Error('boom'); }
      if (name === 'AdminGetUserCommand') {
        if (!idp.exists) { const e = new Error('x'); e.name = 'UserNotFoundException'; throw e; }
        return {
          Enabled: idp.enabled,
          UserAttributes: [{ Name: 'sub', Value: 'u2' }, { Name: 'name', Value: 'Bob' }, { Name: 'email', Value: 'b@example.com' },
            { Name: 'phone_number', Value: '+51987654321' }, { Name: 'custom:country', Value: 'PE' }],
        };
      }
      if (name === 'AdminListGroupsForUserCommand') return { Groups: [{ GroupName: 'Reportador' }] };
      if (name === 'ListUsersInGroupCommand') return { Users: idp.admins };
      return {};
    },
  };
});

const ev = (body, { groups = 'Administrador', sub = 'adm', userSub = 'u2' } = {}) => ({
  httpMethod: 'PUT', resource: '/admin/users/{userSub}/status', path: `/admin/users/${userSub}/status`,
  pathParameters: { userSub },
  requestContext: { authorizer: { claims: { sub, 'cognito:groups': groups } } },
  body: body === undefined ? undefined : JSON.stringify(body),
});
const run = (e) => admin.handler(e);
const seedAdmin = () => fake.seed('users', profile({ userSub: 'adm', profile: 'Administrador' }));

test('disable runs steps in order, updates table, writes event', async () => {
  seedAdmin(); fake.seed('users', profile());
  const r = await run(ev({ status: 'DISABLED', reason: 'abuse' }));
  assert.equal(r.statusCode, 200);
  assert.equal(JSON.parse(r.body).status, 'DISABLED');
  assert.deepEqual(calls.filter((c) => /Disable|SignOut/.test(c)), ['AdminDisableUserCommand', 'AdminUserGlobalSignOutCommand']);
  assert.equal(fake.peek('users', { userSub: 'u2' }).status, 'DISABLED');
  const ev1 = fake.dump('activity');
  assert.equal(ev1.length, 1);
  assert.equal(ev1[0].eventType, 'ADMIN_USER_STATUS_CHANGED');
  assert.equal(ev1[0].actorSub, 'adm');
  assert.equal(ev1[0].reason, 'abuse');
});

test('enable a disabled user', async () => {
  seedAdmin(); fake.seed('users', profile({ status: 'DISABLED' }));
  const r = await run(ev({ status: 'ENABLED' }));
  assert.equal(r.statusCode, 200);
  assert.ok(calls.includes('AdminEnableUserCommand'));
  assert.equal(fake.peek('users', { userSub: 'u2' }).status, 'ENABLED');
});

test('same status: 200 with no Cognito write and no event', async () => {
  seedAdmin(); fake.seed('users', profile());
  const r = await run(ev({ status: 'ENABLED' }));
  assert.equal(r.statusCode, 200);
  assert.ok(!calls.some((c) => /Enable|Disable|SignOut/.test(c)));
  assert.equal(fake.dump('activity').length, 0);
});

test('403 non-admin, 400 invalid, 404 unknown, 409 self and last admin', async () => {
  seedAdmin(); fake.seed('users', profile());
  assert.equal((await run(ev({ status: 'bad' }, { groups: 'Policia' }))).statusCode, 403);
  const r400 = await run(ev({ status: 'disabled' }));
  assert.equal(r400.statusCode, 400);
  assert.deepEqual(JSON.parse(r400.body).details, ['status']);
  assert.equal((await run(ev({ status: 'DISABLED', reason: 'x'.repeat(501) }))).statusCode, 400);
  idp.exists = false;
  assert.equal((await run(ev({ status: 'DISABLED' }))).statusCode, 404);
  idp.exists = true;
  fake.seed('users', profile({ userSub: 'adm', profile: 'Administrador' }));
  const self = await run(ev({ status: 'DISABLED' }, { userSub: 'adm' }));
  assert.equal(self.statusCode, 409);
  assert.equal(JSON.parse(self.body).code, 'CANNOT_DISABLE_SELF');
  idp.admins = [{ Username: 'u2', Enabled: true }, { Username: 'adm', Enabled: false }];
  const last = await run(ev({ status: 'DISABLED' }));
  assert.equal(last.statusCode, 409);
  assert.equal(JSON.parse(last.body).code, 'LAST_ADMIN');
  assert.equal(fake.peek('users', { userSub: 'u2' }).status, 'ENABLED');
});

test('missing profile is created from Cognito attributes', async () => {
  seedAdmin();
  const r = await run(ev({ status: 'DISABLED' }));
  assert.equal(r.statusCode, 200);
  const p = fake.peek('users', { userSub: 'u2' });
  assert.equal(p.profile, 'Reportador');
  assert.equal(p.status, 'DISABLED');
});

test('failed sign-out reverts the disable and returns 502 with the step', async () => {
  seedAdmin(); fake.seed('users', profile());
  idp.failOn = 'AdminUserGlobalSignOutCommand';
  const r = await run(ev({ status: 'DISABLED' }));
  assert.equal(r.statusCode, 502);
  assert.equal(JSON.parse(r.body).step, 'AdminUserGlobalSignOut');
  assert.equal(calls.filter((c) => c === 'AdminEnableUserCommand').length, 1);
  assert.equal(fake.peek('users', { userSub: 'u2' }).status, 'ENABLED');
  assert.equal(fake.dump('activity').length, 0);
});

test('failed table update reverts Cognito', async () => {
  seedAdmin(); fake.seed('users', profile({ status: 'DISABLED' }));
  fake.failNext('update', { table: 'users' });
  const r = await run(ev({ status: 'ENABLED' }));
  assert.equal(r.statusCode, 502);
  assert.equal(JSON.parse(r.body).step, 'UsersTableUpdate');
  assert.deepEqual(calls.filter((c) => /Enable|Disable/.test(c)), ['AdminEnableUserCommand', 'AdminDisableUserCommand']);
});
