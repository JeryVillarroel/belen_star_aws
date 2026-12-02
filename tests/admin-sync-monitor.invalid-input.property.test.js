'use strict';
// Feature: admin-oracle-sync-monitor, Property 6: invalid paging or filter input is rejected with the exact offending field names
// **Validates: Requirements 6.3**
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fc = require('fast-check');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';
process.env.ORACLE_SYNC_ENABLED = 'true';

// Local fake Oracle connection manager that counts every execute call.
let executeCalls = 0;
let connectionCalls = 0;
const fakeConnection = {
  getConnection: async () => {
    connectionCalls += 1;
    return { execute: async () => { executeCalls += 1; return { rows: [] }; } };
  },
  closeIfNeeded: async () => {},
  reset: async () => {},
};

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
  if (/oracleSync[\\/]connection$/.test(request)) return fakeConnection;
  return origLoad.call(this, request, ...rest);
};

const db = require('../lambdas/shared/db');
const admin = require('../lambdas/admin/index');
db.doc.send = async () => ({});

const event = (qs) => ({
  httpMethod: 'GET',
  queryStringParameters: qs,
  requestContext: { authorizer: { claims: { sub: 'adm', 'cognito:groups': 'Administrador' } } },
});

const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v), 'utf8').toString('base64url');

const CASE_STATUSES = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];
const ERROR_STATES = ['PENDIENTE', 'REPROCESADO', 'DESCARTADO'];

// ---- Valid generators (a field that is valid or absent must never be reported) ----
const validLimit = fc.integer({ min: 1, max: 100 }).map(String);
const validCaseCursor = fc.stringMatching(/^[A-Z0-9]{1,20}$/).map((id) => b64({ caseId: id }));
const validErrorCursor = fc.integer({ min: 0, max: 1e9 }).map((id) => b64({ errorId: id }));

// ---- Invalid generators ----
const invalidLimit = fc.oneof(
  fc.stringMatching(/^[a-zA-Z]{1,8}$/), // non-numeric
  fc.integer({ min: 1, max: 1e6 }).map((n) => `-${n}`), // negative
  fc.constant('0'),
  fc.integer({ min: 101, max: 1e6 }).map(String), // above range
  fc.tuple(fc.integer({ min: 0, max: 1000 }), fc.integer({ min: 0, max: 99 })).map(([a, b]) => `${a}.${b}`), // decimal
);
const randomBytesToken = fc.uint8Array({ minLength: 1, maxLength: 24 }).map((u) => Buffer.from(u).toString('base64url'));
const notBase64urlToken = fc.stringMatching(/^[A-Za-z0-9]{0,6}[!@#$%^&*. +=][A-Za-z0-9]{0,6}$/);
const wrongShapes = fc.oneof(
  fc.constant([]), fc.constant(null), fc.constant(42), fc.constant('str'), fc.constant({}),
  fc.constant({ caseId: 'A', errorId: 1 }),
  fc.stringMatching(/^[a-z]{1,8}$/).filter((k) => k !== 'caseId' && k !== 'errorId').map((k) => ({ [k]: 'x' })),
).map(b64);
const notJsonToken = fc.stringMatching(/^[a-z]{1,12}$/).filter((s) => { try { JSON.parse(s); return false; } catch { return true; } }).map(b64);

// Random tokens that are never valid: wrong shape for the endpoint under test.
const invalidToken = (wrongKeyed) => fc.oneof(
  randomBytesToken, notBase64urlToken, wrongShapes, notJsonToken, fc.constant(''), fc.constant(b64(wrongKeyed)),
);
const outOfEnum = (values) => fc.string({ maxLength: 20 }).filter((s) => !values.includes(s));

const targets = [
  {
    name: 'cases', handler: admin.syncCases, filter: 'status',
    validFilter: fc.constantFrom(...CASE_STATUSES), invalidFilter: outOfEnum(CASE_STATUSES),
    validCursor: validCaseCursor, invalidCursor: invalidToken({ errorId: 5 }),
  },
  {
    name: 'errors', handler: admin.syncErrors, filter: 'state',
    validFilter: fc.constantFrom(...ERROR_STATES), invalidFilter: outOfEnum(ERROR_STATES),
    validCursor: validErrorCursor, invalidCursor: invalidToken({ caseId: 'A' }),
  },
];

// Per field: absent, valid, or invalid. At least one field is invalid.
const mode = fc.constantFrom('absent', 'valid', 'invalid');

for (const t of targets) {
  test(`Property 6: ${t.name} rejects invalid input with exact field names and no Oracle call`, async () => {
    await fc.assert(
      fc.asyncProperty(
        fc.tuple(mode, mode, mode).filter((m) => m.includes('invalid')),
        validLimit, invalidLimit, t.validFilter, t.invalidFilter, t.validCursor, t.invalidCursor,
        async ([mLimit, mFilter, mCursor], vLimit, iLimit, vFilter, iFilter, vCursor, iCursor) => {
          const pick = (m, valid, invalid) => (m === 'valid' ? valid : m === 'invalid' ? invalid : undefined);
          const qs = {};
          const expected = [];
          const set = (key, m, valid, invalid) => {
            const v = pick(m, valid, invalid);
            if (v !== undefined) qs[key] = v;
            if (m === 'invalid') expected.push(key);
          };
          set('limit', mLimit, vLimit, iLimit);
          set(t.filter, mFilter, vFilter, iFilter);
          set('nextToken', mCursor, vCursor, iCursor);

          executeCalls = 0;
          connectionCalls = 0;
          let thrown;
          try {
            await t.handler(event(qs));
          } catch (err) {
            thrown = err;
          }
          assert.ok(thrown, `expected rejection for ${JSON.stringify(qs)}`);
          assert.equal(thrown.statusCode, 400);
          assert.deepEqual([...thrown.details].sort(), expected.slice().sort());
          assert.equal(executeCalls, 0);
          assert.equal(connectionCalls, 0);
        },
      ),
      { numRuns: 200 },
    );
  });
}
