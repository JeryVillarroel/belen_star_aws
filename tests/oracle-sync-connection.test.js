'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createConnectionManager, backoffDelay } = require('../lambdas/shared/oracleSync/connection');

const ENV = {
  SECRET_WALLET_PASSWORD: 'w', SECRET_APP_CREDENTIALS: 'c', WALLET_BUCKET: 'b', WALLET_KEY: 'k',
  ORACLE_SERVICE_NAME: 'svc_low', ORACLE_KEEP_CONNECTION: 'true',
};

function build({ failures = [], env = {} } = {}) {
  const log = { pools: [], sleeps: [], invalidated: 0, secretCalls: 0, closed: 0 };
  const queue = [...failures];
  const oracledb = {
    async createPool(opts) {
      log.pools.push(opts);
      return {
        async getConnection() {
          const f = queue.shift();
          if (f) throw f;
          return { async close() { log.closed++; }, async ping() {} };
        },
        async close() {},
      };
    },
  };
  const secrets = {
    async send(cmd) {
      log.secretCalls++;
      return { SecretString: cmd.input.SecretId === 'c' ? JSON.stringify({ user: 'BELENSTAR', password: 'p' }) : 'wpw' };
    },
  };
  const mgr = createConnectionManager({
    oracledb, secrets, s3: {}, GetSecretValueCommand: class { constructor(i) { this.input = i; } },
    sleep: async (ms) => { log.sleeps.push(ms); }, random: () => 0.5,
    wallet: { ensureWallet: async () => ({ dir: '/tmp/wallet' }), invalidateWallet() { log.invalidated++; } },
    env: { ...ENV, ...env },
  });
  return { mgr, log };
}

test('crea el pool con poolMax 1, wallet y alias', async () => {
  const { mgr, log } = build();
  await mgr.getConnection();
  const o = log.pools[0];
  assert.equal(o.poolMax, 1);
  assert.equal(o.configDir, '/tmp/wallet');
  assert.equal(o.walletLocation, '/tmp/wallet');
  assert.equal(o.walletPassword, 'wpw');
  assert.equal(o.connectString, 'svc_low');
  assert.equal(o.user, 'BELENSTAR');
});

test('reintenta 3 veces los errores transitorios con espera', async () => {
  const e = Object.assign(new Error('ORA-12541: no listener'), {});
  const { mgr, log } = build({ failures: [e, e, e] });
  await mgr.getConnection();
  assert.equal(log.sleeps.length, 3);
  assert.ok(log.sleeps.every((s) => s <= 2000));
});

test('falla tras 3 reintentos transitorios', async () => {
  const e = new Error('ORA-12541: no listener');
  const { mgr } = build({ failures: [e, e, e, e] });
  await assert.rejects(mgr.getConnection(), /ORA-12541/);
});

test('AUTH reintenta una vez invalidando wallet y secretos', async () => {
  const e = new Error('ORA-01017: invalid credential');
  const { mgr, log } = build({ failures: [e] });
  await mgr.getConnection();
  assert.equal(log.invalidated, 1);
  assert.equal(log.secretCalls, 4);
});

test('AUTH persistente falla tras un solo reintento', async () => {
  const e = new Error('ORA-01017: invalid credential');
  const { mgr, log } = build({ failures: [e, e] });
  await assert.rejects(mgr.getConnection(), /ORA-01017/);
  assert.equal(log.pools.length, 2);
});

test('closeIfNeeded cierra solo con ORACLE_KEEP_CONNECTION=false', async () => {
  const a = build();
  await a.mgr.getConnection(); await a.mgr.closeIfNeeded();
  assert.equal(a.log.closed, 0);
  const b = build({ env: { ORACLE_KEEP_CONNECTION: 'false' } });
  await b.mgr.getConnection(); await b.mgr.closeIfNeeded();
  assert.equal(b.log.closed, 1);
});

test('backoffDelay respeta el tope', () => {
  assert.ok(backoffDelay(10, () => 0.999) < 2000);
});
