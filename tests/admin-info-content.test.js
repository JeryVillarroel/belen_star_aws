'use strict';
const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');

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
  return origLoad.call(this, request, ...rest);
};

const db = require('../lambdas/shared/db');
const admin = require('../lambdas/admin/index');

let sent;
let queryItems;
beforeEach(() => {
  sent = [];
  queryItems = [];
  db.doc.send = async (c) => {
    if (c.input.TableName === 'users') return { Item: { userSub: 'adm', status: 'ENABLED', whatsappVerified: true } };
    sent.push({ name: c.constructor.name, input: c.input });
    if (c.constructor.name === 'QueryCommand') return { Items: queryItems };
    if (c.constructor.name === 'ScanCommand') return { Items: [] };
    return {};
  };
});

const ev = (method, resource, pathParameters, body, groups = 'Administrador') => ({
  httpMethod: method, resource, path: resource, pathParameters,
  requestContext: { authorizer: { claims: { sub: 'adm', 'cognito:groups': groups } } },
  body: body === undefined ? undefined : JSON.stringify(body),
});
const CONTACT = '/admin/info-content/contacts/{countryCode}/{contactId}';
const contactBody = (extra) => ({
  category: 'POLICE', name: { es: 'Policía', en: 'Police' }, phone: '911', isExample: false, ...extra,
});
const writes = (n) => sent.filter((s) => s.name === n && s.input.TableName === 'site-content');

test('non-admin gets 403 and no table access', async () => {
  const r = await admin.handler(ev('GET', '/admin/info-content', {}, undefined, 'Denunciante'));
  assert.equal(r.statusCode, 403);
  assert.equal(sent.length, 0);
});

test('putContact stores item with isExample false, updatedAt and activity', async () => {
  const r = await admin.handler(ev('PUT', CONTACT, { countryCode: 'PE', contactId: 'c1' }, contactBody()));
  assert.equal(r.statusCode, 200);
  const item = JSON.parse(r.body);
  assert.equal(item.isExample, false);
  assert.equal(item.pk, 'CONTACTS#PE');
  assert.ok(item.updatedAt);
  assert.equal(writes('PutCommand')[0].input.Item.sk, 'POLICE#c1');
  const act = sent.find((s) => s.input.TableName === 'activity');
  assert.equal(act.input.Item.eventType, 'ADMIN_INFO_CONTACT_UPDATED');
  assert.equal(act.input.Item.actorSub, 'adm');
});

test('putContact with invalid data returns 400 before any write', async () => {
  const r = await admin.handler(ev('PUT', CONTACT, { countryCode: 'PE', contactId: 'c1' }, contactBody({ phone: 'abc' })));
  assert.equal(r.statusCode, 400);
  assert.equal(sent.length, 0);
});

test('deleteContact soft-deletes with UpdateCommand and never DeleteCommand', async () => {
  queryItems = [{ pk: 'CONTACTS#PE', sk: 'POLICE#c1', contactId: 'c1' }];
  const r = await admin.handler(ev('DELETE', CONTACT, { countryCode: 'PE', contactId: 'c1' }));
  assert.equal(r.statusCode, 200);
  const u = writes('UpdateCommand')[0];
  assert.equal(u.input.ExpressionAttributeValues[':f'], false);
  assert.equal(sent.filter((s) => s.name === 'DeleteCommand').length, 0);
});

test('putConfig validates then writes SITE#CONFIG', async () => {
  const bad = await admin.handler(ev('PUT', '/admin/info-content/config', {}, { contactEmail: 'x' }));
  assert.equal(bad.statusCode, 400);
  assert.equal(sent.length, 0);
  const ok = await admin.handler(ev('PUT', '/admin/info-content/config', {}, {
    contactEmail: 'a@b.co', responseTimeText: { es: '48 h', en: '48 h' },
  }));
  assert.equal(ok.statusCode, 200);
  assert.equal(JSON.parse(ok.body).contactEmail, 'a@b.co');
});
