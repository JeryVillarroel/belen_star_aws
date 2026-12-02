'use strict';
// admin-oracle-sync-monitor task 1.9: unit tests for GET /admin/sync/{status,cases,errors}.
const { test, beforeEach, afterEach, mock } = require('node:test');
const assert = require('node:assert/strict');
const { createPlatformDynamo } = require('./helpers/fakes');
const { FakeOracle } = require('./helpers/fakeOracle');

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
const connection = require('../lambdas/shared/oracleSync/connection');

const origGet = connection.getConnection;
const origClose = connection.closeIfNeeded;

let fake; let ora; let closeCalls; let connectError;

beforeEach(() => {
  fake = createPlatformDynamo();
  db.doc.send = (c) => fake.send(c);
  fake.seed('users', {
    userSub: 'adm', fullName: 'Admin', email: 'a@example.com', phone: '+51987654321', country: 'PE',
    profile: 'Administrador', status: 'ENABLED', whatsappVerified: true, createdAt: 'c', updatedAt: 'c',
  });
  ora = new FakeOracle();
  closeCalls = 0;
  connectError = null;
  connection.getConnection = async () => { if (connectError) throw connectError; return ora; };
  connection.closeIfNeeded = async () => { closeCalls += 1; };
  process.env.ORACLE_SYNC_ENABLED = 'true';
});
afterEach(() => {
  connection.getConnection = origGet;
  connection.closeIfNeeded = origClose;
  delete process.env.ORACLE_SYNC_ENABLED;
  mock.timers.reset();
});

const ev = (path, qs, { groups = 'Administrador' } = {}) => ({
  httpMethod: 'GET', resource: path, path,
  queryStringParameters: qs || null,
  requestContext: { authorizer: { claims: { sub: 'adm', 'cognito:groups': groups } } },
});
const run = async (path, qs, opts) => {
  const r = await admin.handler(ev(path, qs, opts));
  return { status: r.statusCode, body: JSON.parse(r.body) };
};
const ROUTES = ['/admin/sync/status', '/admin/sync/cases', '/admin/sync/errors'];

const D = (n) => new Date(Date.UTC(2025, 0, 1, 0, 0, n));
const seedCases = (n, statusOf = () => 'ACTIVO') => ora.seedMonitor('V_CASE_SUMMARY', Array.from({ length: n }, (_, i) => ({
  CASE_ID: `case-${String(i + 1).padStart(3, '0')}`, STATUS: statusOf(i), PERSON_FULL_NAME: `P${i}`, CREATED_AT: D(i),
  SIGHTINGS_COUNT: i, LIKELY_MATCH_COUNT: 0, LAST_SIGHTING_AT: null,
})));
const seedErrors = (n, stateOf = () => 'PENDIENTE') => ora.seedMonitor('SYNC_ERROR_LOG', Array.from({ length: n }, (_, i) => ({
  ERROR_ID: i + 1, SOURCE_TABLE: 'CASES', ITEM_KEY: `k${i}`, ERROR_CODE: 'E', ERROR_MESSAGE: 'm', ATTEMPTS: 1,
  CREATED_AT: D(i), STATE: stateOf(i),
})));

// ---- status ----
test('status happy path returns mapped rows, queriedAt and one activity event', async () => {
  ora.seedMonitor('V_SYNC_STATUS', [
    { ENTITY: 'sightings', LAST_SEQ: 5, LAST_SYNC_AT: D(1), ROWS_APPLIED: 4, ROWS_ERRORED: 1, LAST_RECONCILE_AT: null, LAST_RECONCILE_SUMMARY: null, PENDING_ERRORS: 2 },
    { ENTITY: 'cases', LAST_SEQ: 9, LAST_SYNC_AT: D(2), ROWS_APPLIED: 9, ROWS_ERRORED: 0, LAST_RECONCILE_AT: D(3), LAST_RECONCILE_SUMMARY: 'ok', PENDING_ERRORS: 0 },
  ]);
  const t0 = Date.now();
  const { status, body } = await run('/admin/sync/status');
  assert.equal(status, 200);
  assert.deepEqual(body.items.map((i) => i.entity), ['cases', 'sightings']);
  assert.equal(body.items[0].lastSyncAt, D(2).toISOString());
  assert.equal(body.items[0].lastReconcileSummary, 'ok');
  assert.equal(body.items[1].pendingErrors, 2);
  assert.equal(body.items[1].lastReconcileAt, null);
  assert.ok(Date.parse(body.queriedAt) >= t0 && Date.parse(body.queriedAt) <= Date.now());
  assert.equal(closeCalls, 1);
  assert.equal(ora.monitorLog[0].options.outFormat, 4002);
});

test('status with no rows returns empty items', async () => {
  const { status, body } = await run('/admin/sync/status');
  assert.equal(status, 200);
  assert.deepEqual(body.items, []);
  assert.equal(body.nextToken, undefined);
});

// ---- cases ----
test('cases without filter: default page, newest id first, no nextToken', async () => {
  seedCases(3);
  const { status, body } = await run('/admin/sync/cases');
  assert.equal(status, 200);
  assert.deepEqual(body.items.map((i) => i.caseId), ['case-003', 'case-002', 'case-001']);
  assert.equal(body.nextToken, undefined);
  assert.deepEqual(Object.keys(body.items[0]).sort(),
    ['caseId', 'createdAt', 'lastSightingAt', 'likelyMatchCount', 'personFullName', 'sightingsCount', 'status']);
  assert.equal('limit' in ora.monitorLog[0].binds, true);
  assert.equal(ora.monitorLog[0].binds.limit, 51);
});

test('cases status filter binds the value and returns the exact subset', async () => {
  seedCases(4, (i) => (i % 2 ? 'CERRADO' : 'ACTIVO'));
  const { body } = await run('/admin/sync/cases', { status: 'CERRADO' });
  assert.deepEqual(body.items.map((i) => i.caseId), ['case-004', 'case-002']);
  assert.equal(ora.monitorLog[0].binds.status, 'CERRADO');
  assert.ok(!ora.monitorLog[0].text.includes('CERRADO'));
});

test('cases paginate with nextToken cursor and the last page has no token', async () => {
  seedCases(5);
  const p1 = (await run('/admin/sync/cases', { limit: '2' })).body;
  assert.deepEqual(p1.items.map((i) => i.caseId), ['case-005', 'case-004']);
  assert.ok(p1.nextToken);
  const p2 = (await run('/admin/sync/cases', { limit: '2', nextToken: p1.nextToken })).body;
  assert.deepEqual(p2.items.map((i) => i.caseId), ['case-003', 'case-002']);
  assert.ok(p2.nextToken);
  assert.equal(ora.monitorLog[1].binds.cursor, 'case-004');
  const p3 = (await run('/admin/sync/cases', { limit: '2', nextToken: p2.nextToken })).body;
  assert.deepEqual(p3.items.map((i) => i.caseId), ['case-001']);
  assert.equal(p3.nextToken, undefined);
});

test('cases with exactly limit rows has no nextToken', async () => {
  seedCases(2);
  const { body } = await run('/admin/sync/cases', { limit: '2' });
  assert.equal(body.items.length, 2);
  assert.equal(body.nextToken, undefined);
});

// ---- errors ----
test('errors without filter orders by CREATED_AT desc', async () => {
  seedErrors(3);
  const { status, body } = await run('/admin/sync/errors');
  assert.equal(status, 200);
  assert.deepEqual(body.items.map((i) => i.errorId), [3, 2, 1]);
  assert.deepEqual(Object.keys(body.items[0]).sort(),
    ['attempts', 'createdAt', 'errorCode', 'errorId', 'errorMessage', 'itemKey', 'sourceTable', 'state']);
});

test('errors state filter binds the value', async () => {
  seedErrors(4, (i) => (i < 2 ? 'DESCARTADO' : 'PENDIENTE'));
  const { body } = await run('/admin/sync/errors', { state: 'DESCARTADO' });
  assert.deepEqual(body.items.map((i) => i.errorId), [2, 1]);
  assert.equal(ora.monitorLog[0].binds.state, 'DESCARTADO');
});

test('errors cursor uses one repeated :cursor bind via the subquery; last page has no token', async () => {
  seedErrors(5);
  const p1 = (await run('/admin/sync/errors', { limit: '2' })).body;
  assert.deepEqual(p1.items.map((i) => i.errorId), [5, 4]);
  assert.ok(p1.nextToken);
  const p2 = (await run('/admin/sync/errors', { limit: '2', nextToken: p1.nextToken })).body;
  assert.deepEqual(p2.items.map((i) => i.errorId), [3, 2]);
  assert.equal(ora.monitorLog[1].binds.cursor, 4);
  assert.ok((ora.monitorLog[1].text.match(/:cursor/g) || []).length >= 3);
  const p3 = (await run('/admin/sync/errors', { limit: '2', nextToken: p2.nextToken })).body;
  assert.deepEqual(p3.items.map((i) => i.errorId), [1]);
  assert.equal(p3.nextToken, undefined);
});

test('errors cursor combined with state filter', async () => {
  seedErrors(6, (i) => (i % 2 ? 'REPROCESADO' : 'PENDIENTE'));
  const p1 = (await run('/admin/sync/errors', { limit: '2', state: 'PENDIENTE' })).body;
  assert.deepEqual(p1.items.map((i) => i.errorId), [5, 3]);
  const p2 = (await run('/admin/sync/errors', { limit: '2', state: 'PENDIENTE', nextToken: p1.nextToken })).body;
  assert.deepEqual(p2.items.map((i) => i.errorId), [1]);
  assert.equal(p2.nextToken, undefined);
});

// ---- 403 ----
for (const path of ROUTES) {
  test(`403 for non-admin caller on ${path}; Oracle is not touched`, async () => {
    const { status } = await run(path, undefined, { groups: 'Reportador' });
    assert.equal(status, 403);
    assert.equal(closeCalls, 0);
    assert.equal((ora.monitorLog || []).length, 0);
  });
}

// ---- 503 / 502 / 504 ----
for (const path of ROUTES) {
  test(`503 SYNC_DISABLED on ${path} when the flag is off`, async () => {
    process.env.ORACLE_SYNC_ENABLED = 'false';
    const { status, body } = await run(path);
    assert.equal(status, 503);
    assert.equal(body.code, 'SYNC_DISABLED');
    assert.equal((ora.monitorLog || []).length, 0);
  });

  test(`503 ORACLE_UNAVAILABLE on ${path} when connecting fails`, async () => {
    connectError = new Error('ORA-12541 secret-conn-string');
    const { status, body } = await run(path);
    assert.equal(status, 503);
    assert.equal(body.code, 'ORACLE_UNAVAILABLE');
    assert.ok(!JSON.stringify(body).includes('secret-conn-string'));
  });

  test(`502 ORACLE_QUERY_FAILED on ${path} when execute throws; closes once`, async () => {
    ora.failMonitor = new Error('ORA-00942 table or view does not exist');
    const { status, body } = await run(path);
    assert.equal(status, 502);
    assert.equal(body.code, 'ORACLE_QUERY_FAILED');
    assert.ok(!JSON.stringify(body).includes('ORA-00942'));
    assert.equal(closeCalls, 1);
  });
}

test('504 ORACLE_TIMEOUT when the query exceeds 20 s; closes once', async () => {
  mock.timers.enable({ apis: ['setTimeout'] });
  ora.hangMonitor = true;
  const pending = admin.handler(ev('/admin/sync/cases'));
  for (let i = 0; i < 20; i += 1) await new Promise((r) => setImmediate(r));
  mock.timers.tick(20000);
  const r = await pending;
  assert.equal(r.statusCode, 504);
  assert.equal(JSON.parse(r.body).code, 'ORACLE_TIMEOUT');
  assert.equal(closeCalls, 1);
});

// ---- validation ----
test('400 lists exactly the invalid fields and runs no query', async () => {
  const { status, body } = await run('/admin/sync/cases', { limit: 'abc', status: 'NOPE', nextToken: '!!' });
  assert.equal(status, 400);
  assert.deepEqual([...body.details].sort(), ['limit', 'nextToken', 'status']);
  assert.equal((ora.monitorLog || []).length, 0);
  const e = await run('/admin/sync/errors', { state: 'X' });
  assert.deepEqual(e.body.details, ['state']);
});

// ---- closeIfNeeded once per request ----
test('closeIfNeeded is called exactly once per successful request', async () => {
  seedCases(1); seedErrors(1);
  for (const path of ROUTES) {
    closeCalls = 0;
    await run(path);
    assert.equal(closeCalls, 1, path);
  }
});
