'use strict';
// Feature: admin-oracle-sync-monitor, Property 4: pagination size and continuation-token invariant
// **Validates: Requirements 3.3, 3.4, 4.4**
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fc = require('fast-check');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';
process.env.ORACLE_SYNC_ENABLED = 'true';

// Local fake Oracle connection manager, injected in place of shared/oracleSync/connection.
let currentRows = [];
const fakeConnection = {
  getConnection: async () => ({
    // Emulates the cases/errors SELECTs: ORDER BY id DESC, id < :cursor, FETCH NEXT :limit ROWS ONLY.
    execute: async (sql, binds) => {
      const idKey = /SYNC_ERROR_LOG/.test(sql) ? 'ERROR_ID' : 'CASE_ID';
      let rows = currentRows.slice().sort((a, b) => (a[idKey] < b[idKey] ? 1 : -1));
      if (binds.cursor !== undefined) rows = rows.filter((r) => r[idKey] < binds.cursor);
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

const caseRows = (n) => Array.from({ length: n }, (_, i) => ({
  CASE_ID: `C${String(i + 1).padStart(5, '0')}`, STATUS: 'ACTIVO', PERSON_FULL_NAME: `P${i}`,
  CREATED_AT: new Date(0), SIGHTINGS_COUNT: 0, LIKELY_MATCH_COUNT: 0, LAST_SIGHTING_AT: null,
}));
const errorRows = (n) => Array.from({ length: n }, (_, i) => ({
  ERROR_ID: i + 1, SOURCE_TABLE: 'CASES', ITEM_KEY: `k${i}`, ERROR_CODE: 'E', ERROR_MESSAGE: 'm',
  ATTEMPTS: 1, CREATED_AT: new Date(0), STATE: 'PENDIENTE',
}));

const targets = [
  { name: 'cases', handler: admin.syncCases, make: caseRows },
  { name: 'errors', handler: admin.syncErrors, make: errorRows },
];

for (const t of targets) {
  test(`Property 4: ${t.name} pagination size and nextToken invariant`, async () => {
    await fc.assert(
      fc.asyncProperty(fc.integer({ min: 1, max: 100 }), fc.integer({ min: 0, max: 300 }), async (limit, n) => {
        currentRows = t.make(n);
        const r = await t.handler(event({ limit: String(limit) }));
        assert.equal(r.statusCode, 200);
        const body = JSON.parse(r.body);
        assert.equal(body.items.length, Math.min(limit, n));
        assert.equal(body.nextToken !== undefined, n > limit);

        // Following nextToken yields the remaining rows, with no overlap and no loss.
        const seen = new Set(body.items.map((i) => i.caseId || i.errorId));
        let token = body.nextToken;
        let guard = 0;
        while (token && guard++ < 400) {
          const pr = JSON.parse((await t.handler(event({ limit: String(limit), nextToken: token }))).body);
          assert.ok(pr.items.length <= limit);
          for (const i of pr.items) {
            const k = i.caseId || i.errorId;
            assert.ok(!seen.has(k));
            seen.add(k);
          }
          token = pr.nextToken;
        }
        assert.equal(seen.size, n);
      }),
      { numRuns: 100 },
    );
  });
}
