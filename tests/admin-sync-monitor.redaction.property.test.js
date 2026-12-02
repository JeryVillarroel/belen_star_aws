'use strict';
// Feature: admin-oracle-sync-monitor, Property 7: every monitor response and log entry withholds secrets
// **Validates: Requirements 6.4**
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fc = require('fast-check');

process.env.TABLE_USERS = 'users';
process.env.TABLE_ACTIVITY = 'activity';
process.env.TABLE_SITE_CONTENT = 'site-content';
process.env.USER_POOL_ID = 'pool';
process.env.ORACLE_SYNC_ENABLED = 'true';

// Behavior of the injected Oracle connection manager, set per run.
let mode = 'ok';
let secrets = [];
const planted = () => secrets.join(' | ');
const secretError = (name) => {
  const e = new Error(`ORA-01017 failed for ${planted()}`);
  e.name = name;
  e.stack = `Error: ${planted()}\n    at connect (/var/task/wallet/${secrets[0]}.js:1:1)`;
  e.code = `ORA-${planted()}`;
  e.cause = { password: secrets[0], connectString: secrets[1] };
  return e;
};
const fakeConnection = {
  getConnection: async () => {
    if (mode === 'connect') throw secretError('OracleConnectError');
    return {
      execute: async () => {
        if (mode === 'query') throw secretError('OracleQueryError');
        if (mode === 'timeout') return new Promise(() => {});
        return { rows: [] };
      },
      break: () => { throw secretError('OracleBreakError'); },
    };
  },
  closeIfNeeded: async () => { if (mode !== 'ok') throw secretError('OracleCloseError'); },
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

const handlers = [admin.syncStatus, admin.syncCases, admin.syncErrors];
const secretArb = fc.stringMatching(/^[A-Za-z0-9]{8,24}$/).map((s) => `SECRET_${s}`);
const modeArb = fc.constantFrom('connect', 'query', 'timeout', 'validation', 'ok');

// Captures everything written through console during one call.
async function capture(fn) {
  const logged = [];
  const orig = {};
  for (const k of ['log', 'error', 'warn', 'info', 'debug']) {
    orig[k] = console[k];
    console[k] = (...args) => logged.push(args.map((a) => (typeof a === 'string' ? a : JSON.stringify(a))).join(' '));
  }
  // Make the 20 s monitor timeout fire immediately.
  const origSetTimeout = global.setTimeout;
  global.setTimeout = (f, ms, ...a) => origSetTimeout(f, ms === 20000 ? 0 : ms, ...a);
  try {
    return { result: await fn(), logged };
  } finally {
    global.setTimeout = origSetTimeout;
    for (const k of Object.keys(orig)) console[k] = orig[k];
  }
}

test('Property 7: monitor responses and logs never contain planted secrets', async () => {
  await fc.assert(
    fc.asyncProperty(
      fc.uniqueArray(secretArb, { minLength: 3, maxLength: 3 }),
      modeArb,
      fc.integer({ min: 0, max: 2 }),
      async (s, m, hIdx) => {
        secrets = s;
        mode = m === 'validation' ? 'ok' : m;
        // For validation, plant a secret in the (invalid) filter value itself.
        const qs = m === 'validation'
          ? (hIdx === 2 ? { state: s[0], limit: s[1], nextToken: s[2] } : { status: s[0], limit: s[1], nextToken: s[2] })
          : undefined;
        const handler = m === 'validation' ? (hIdx === 2 ? admin.syncErrors : admin.syncCases) : handlers[hIdx];
        const { result, logged } = await capture(async () => {
          try { return await handler(event(qs)); } catch (e) { return { thrown: e }; }
        });
        const out = result.thrown
          ? JSON.stringify({ status: result.thrown.status, message: result.thrown.message, details: result.thrown.details, extra: result.thrown.extra })
          : String(result.body);
        const haystack = `${out}\n${logged.join('\n')}`;
        for (const secret of s) assert.ok(!haystack.includes(secret), `secret leaked (${m}): ${secret}`);
        assert.ok(!/\n\s+at /.test(haystack) && !/\/var\/task/.test(haystack), 'stack trace leaked');
        if (!result.thrown) {
          const body = JSON.parse(result.body);
          if (m === 'ok') assert.equal(result.statusCode, 200);
          else if (m === 'connect') assert.equal(body.code, 'ORACLE_UNAVAILABLE');
          else if (m === 'query') assert.equal(body.code, 'ORACLE_QUERY_FAILED');
          else if (m === 'timeout') assert.equal(body.code, 'ORACLE_TIMEOUT');
          else assert.equal(result.statusCode, 400);
        }
      },
    ),
    { numRuns: 100 },
  );
});
