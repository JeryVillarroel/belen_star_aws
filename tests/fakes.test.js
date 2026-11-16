'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const f = require('./helpers/fakes');

test('dynamo: conditional put, update and query', async () => {
  const db = f.createPlatformDynamo();
  await db.put({ TableName: 'cases', Item: { caseId: 'a', status: 'ACTIVO', createdAt: '1' }, ConditionExpression: 'attribute_not_exists(caseId)' });
  await assert.rejects(
    db.put({ TableName: 'cases', Item: { caseId: 'a' }, ConditionExpression: 'attribute_not_exists(caseId)' }),
    { name: 'ConditionalCheckFailedException' },
  );
  await db.put({ TableName: 'cases', Item: { caseId: 'b', status: 'ACTIVO', createdAt: '2' } });
  await db.update({
    TableName: 'cases', Key: { caseId: 'a' },
    UpdateExpression: 'SET #s = :s, n = if_not_exists(n, :z) + :one REMOVE createdAt',
    ExpressionAttributeNames: { '#s': 'status' }, ExpressionAttributeValues: { ':s': 'CERRADO', ':z': 0, ':one': 1 },
  });
  assert.deepEqual(db.peek('cases', { caseId: 'a' }), { caseId: 'a', status: 'CERRADO', n: 1 });
  const q = await db.query({
    TableName: 'cases', IndexName: 'status-createdAt-index',
    KeyConditionExpression: 'status = :s', ExpressionAttributeValues: { ':s': 'ACTIVO' }, ScanIndexForward: false,
  });
  assert.deepEqual(q.Items.map((i) => i.caseId), ['b']);
});

test('dynamo: transaction is all-or-nothing with per-item reasons', async () => {
  const db = f.createPlatformDynamo();
  db.seed('phone-claims', { phone: '+1', userSub: 'u1' });
  const tx = {
    TransactItems: [
      { Put: { TableName: 'cases', Item: { caseId: 'c1' }, ConditionExpression: 'attribute_not_exists(caseId)' } },
      { Put: { TableName: 'phone-claims', Item: { phone: '+1', userSub: 'u2' }, ConditionExpression: 'attribute_not_exists(phone) OR userSub = :sub', ExpressionAttributeValues: { ':sub': 'u2' } } },
    ],
  };
  await assert.rejects(db.transactWrite(tx), (e) => {
    assert.equal(e.name, 'TransactionCanceledException');
    assert.deepEqual(e.CancellationReasons.map((r) => r.Code), ['None', 'ConditionalCheckFailed']);
    return true;
  });
  assert.equal(db.peek('cases', { caseId: 'c1' }), undefined);
});

test('dynamo: interleaved transactions commit in the chosen order', async () => {
  const db = f.createPlatformDynamo();
  const mk = (sub) => ({ TransactItems: [{ Put: { TableName: 'phone-claims', Item: { phone: '+2', userSub: sub }, ConditionExpression: 'attribute_not_exists(phone) OR userSub = :s', ExpressionAttributeValues: { ':s': sub } } }] });
  db.holdTransactions();
  const a = db.transactWrite(mk('A'));
  const b = db.transactWrite(mk('B'));
  assert.equal(db.pendingTransactions(), 2);
  await db.releaseTransactions([1, 0]);
  const [ra, rb] = await Promise.allSettled([a, b]);
  assert.equal(rb.status, 'fulfilled');
  assert.equal(ra.status, 'rejected');
  assert.equal(db.peek('phone-claims', { phone: '+2' }).userSub, 'B');
});

test('kapso, cognito, lambda, clock and log capture', async () => {
  const k = f.createKapso('timeout');
  assert.deepEqual(await k.sendTemplate({ to: '+1', code: '123456' }), { error: 'timeout' });
  k.setMode('invalid');
  assert.deepEqual(await k.sendTemplate({}), { invalidNumber: true });

  const c = f.createCognito();
  c.failAt('adminDisableUser');
  await c.adminUpdateUserAttributes({});
  await assert.rejects(c.adminDisableUser({}));
  assert.deepEqual(c.stepsCalled(), ['adminUpdateUserAttributes', 'adminDisableUser']);

  const l = f.createLambda();
  await l.invokeAsync('notifier', { a: 1 });
  assert.equal(l.callsTo('notifier')[0].type, 'async');

  const clock = f.createClock('2025-01-01T00:00:00.000Z');
  clock.advance(60000);
  assert.equal(clock.nowIso(), '2025-01-01T00:01:00.000Z');

  const logs = f.captureLogs();
  try {
    console.log('code ******1234');
    assert.deepEqual(logs.leaks(['123456', '+5491100001234']), []);
    console.log('oops 123456');
    assert.throws(() => logs.assertNoLeak('123456'));
  } finally { logs.restore(); }
});
