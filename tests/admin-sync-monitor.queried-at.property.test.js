'use strict';
// Feature: admin-oracle-sync-monitor, Property 8: every monitor response carries a fresh queriedAt
// **Validates: Requirements 5.5**
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fc = require('fast-check');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';
process.env.ORACLE_SYNC_ENABLED = 'true';

let currentRows = [];
const fakeConnection = {
  getConnection: async () => ({
    execute: async (sql, binds) => {
      const idKey = /SYNC_ERROR_LOG/.test(sql) ? 'ERROR_ID' : 'CASE_ID';
      if (/V_SYNC_STATUS/.test(sql)) return { rows: currentRows };
      const rows = currentRows.slice().sort((a, b) => (a[idKey] < b[idKey] ? 1 : -1));
      return { rows: rows.slice(0, binds.limit) };
    },
  }),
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

const statusRows = (n) => Array.from({ length: n }, (_, i) => ({
  ENTITY: `e${i}`, LAST_SEQ: i, LAST_SYNC_AT: null, ROWS_APPLIED: 0, ROWS_ERRORED: 0,
  LAST_RECONCILE_AT: null, LAST_RECONCILE_SUMMARY: null, PENDING_ERRORS: 0,
}));
const caseRows = (n) => Array.from({ length: n }, (_, i) => ({
  CASE_ID: `C${String(i + 1).padStart(5, '0')}`, STATUS: 'ACTIVO', PERSON_FULL_NAME: `P${i}`,
  CREATED_AT: new Date(0), SIGHTINGS_COUNT: 0, LIKELY_MATCH_COUNT: 0, LAST_SIGHTING_AT: null,
}));
const errorRows = (n) => Array.from({ length: n }, (_, i) => ({
  ERROR_ID: i + 1, SOURCE_TABLE: 'CASES', ITEM_KEY: `k${i}`, ERROR_CODE: 'E', ERROR_MESSAGE: 'm',
  ATTEMPTS: 1, CREATED_AT: new Date(0), STATE: 'PENDIENTE',
}));

const targets = [
  { name: 'status', handler: admin.syncStatus, make: statusRows },
  { name: 'cases', handler: admin.syncCases, make: caseRows },
  { name: 'errors', handler: admin.syncErrors, make: errorRows },
];

for (const t of targets) {
  test(`Property 8: ${t.name} response carries fresh queriedAt`, async () => {
    await fc.assert(
      fc.asyncProperty(fc.integer({ min: 1, max: 100 }), fc.integer({ min: 0, max: 50 }), async (limit, n) => {
        currentRows = t.make(n);
        const qs = t.name === 'status' ? {} : { limit: String(limit) };
        const before = Date.now();
        const r = await t.handler(event(qs));
        const after = Date.now();
        assert.equal(r.statusCode, 200);
        const { queriedAt } = JSON.parse(r.body);
        assert.equal(typeof queriedAt, 'string');
        const ms = Date.parse(queriedAt);
        assert.ok(!Number.isNaN(ms));
        assert.equal(new Date(ms).toISOString(), queriedAt);
        assert.ok(ms >= before && ms <= after);
      }),
      { numRuns: 100 },
    );
  });
}
