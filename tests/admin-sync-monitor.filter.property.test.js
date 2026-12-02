'use strict';
// Feature: admin-oracle-sync-monitor, Property 5: exact-match filtering binds the value and never widens the result
// **Validates: Requirements 3.6, 4.3, 5.2**
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fc = require('fast-check');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';
process.env.ORACLE_SYNC_ENABLED = 'true';

// Local fake Oracle connection: applies the bound status/state filter and records SQL + binds.
let currentRows = [];
let calls = [];
const fakeConnection = {
  getConnection: async () => ({
    execute: async (sql, binds) => {
      calls.push({ sql, binds });
      const isErrors = /SYNC_ERROR_LOG/.test(sql);
      const idKey = isErrors ? 'ERROR_ID' : 'CASE_ID';
      const filterKey = isErrors ? 'STATE' : 'STATUS';
      const bindName = isErrors ? 'state' : 'status';
      let rows = currentRows.slice().sort((a, b) => (a[idKey] < b[idKey] ? 1 : -1));
      if (binds[bindName] !== undefined) rows = rows.filter((r) => r[filterKey] === binds[bindName]);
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

const STATUSES = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];
const STATES = ['PENDIENTE', 'REPROCESADO', 'DESCARTADO'];

const caseRows = (vals) => vals.map((s, i) => ({
  CASE_ID: `C${String(i + 1).padStart(5, '0')}`, STATUS: s, PERSON_FULL_NAME: `P${i}`,
  CREATED_AT: new Date(0), SIGHTINGS_COUNT: 0, LIKELY_MATCH_COUNT: 0, LAST_SIGHTING_AT: null,
}));
const errorRows = (vals) => vals.map((s, i) => ({
  ERROR_ID: i + 1, SOURCE_TABLE: 'CASES', ITEM_KEY: `k${i}`, ERROR_CODE: 'E', ERROR_MESSAGE: 'm',
  ATTEMPTS: 1, CREATED_AT: new Date(0), STATE: s,
}));

const targets = [
  { name: 'cases', handler: admin.syncCases, make: caseRows, domain: STATUSES, param: 'status', field: 'status', idField: 'caseId', idKey: 'CASE_ID' },
  { name: 'errors', handler: admin.syncErrors, make: errorRows, domain: STATES, param: 'state', field: 'state', idField: 'errorId', idKey: 'ERROR_ID' },
];

for (const t of targets) {
  test(`Property 5: ${t.name} exact-match filter binds value and returns exact subset`, async () => {
    await fc.assert(
      fc.asyncProperty(
        fc.array(fc.constantFrom(...t.domain), { maxLength: 60 }),
        fc.constantFrom(...t.domain),
        async (values, requested) => {
          currentRows = t.make(values);
          calls = [];
          const r = await t.handler(event({ limit: '100', [t.param]: requested }));
          assert.equal(r.statusCode, 200);
          const body = JSON.parse(r.body);

          const expectedIds = currentRows.filter((x) => x[t.field.toUpperCase()] === requested)
            .map((x) => x[t.idKey]).sort((a, b) => (a < b ? 1 : -1));
          assert.deepEqual(body.items.map((i) => i[t.idField]), expectedIds);
          for (const i of body.items) assert.equal(i[t.field], requested);

          // The value is bound, never interpolated into the SQL text.
          assert.equal(calls.length, 1);
          const { sql, binds } = calls[0];
          assert.equal(binds[t.param], requested);
          assert.ok(sql.includes(`:${t.param}`));
          assert.ok(!sql.includes(requested));
        },
      ),
      { numRuns: 100 },
    );
  });
}
