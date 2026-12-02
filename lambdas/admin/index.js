'use strict';
// admin Lambda. Routes: GET /admin/users (task 15.1).
// PUT /admin/users/{userSub}/status and the statistics routes are added by tasks 15.2 and 15.3.
const crypto = require('node:crypto');
const { QueryCommand, ScanCommand, GetCommand, PutCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const { wrap, res, parseBody, HttpError } = require('../shared/http');
const { safeLog } = require('../shared/log');
const { buildEvent, recordActivity } = require('../shared/activity');
const { needGroup } = require('../shared/auth');
const { routeKeyOf } = require('../shared/guard');
const { doc } = require('../shared/db');
const { sqlSyncStatus, sqlSyncCases, sqlSyncErrors } = require('../shared/oracleSync/sql');
const { resolveRange, eventKeyBounds, emptyStats, aggregate, mergeStats } = require('../shared/stats');
const { publicProfile, buildProfile, profileFromGroups } = require('../shared/userProfile');
const {
  contactToItem, itemToContact, validateContact, validateSiteConfig, publicContactsFor,
} = require('../shared/siteContent');

const table = (n) => process.env[n];
const STATUSES = ['ENABLED', 'DISABLED'];
const INDEX = 'status-createdAt-index';
const INDEX_KEYS = ['createdAt', 'status', 'userSub'];
const TABLE_KEYS = ['userSub'];

function parseLimit(raw) {
  if (raw === undefined || raw === null || raw === '') return 50;
  if (!/^\d+$/.test(String(raw))) throw new HttpError(400, 'Datos inválidos', ['limit']);
  const n = Number(raw);
  if (n < 1 || n > 100) throw new HttpError(400, 'Datos inválidos', ['limit']);
  return n;
}

function encodeToken(key) {
  return Buffer.from(JSON.stringify(key), 'utf8').toString('base64url');
}

// Decodes a nextToken and checks it has exactly the key attributes of what is being read.
function decodeToken(raw, keys, status) {
  const bad = () => new HttpError(400, 'Datos inválidos', ['nextToken']);
  if (typeof raw !== 'string' || !/^[A-Za-z0-9_-]+$/.test(raw)) throw bad();
  let key;
  try {
    key = JSON.parse(Buffer.from(raw, 'base64url').toString('utf8'));
  } catch {
    throw bad();
  }
  if (!key || typeof key !== 'object' || Array.isArray(key)) throw bad();
  const names = Object.keys(key).sort();
  if (names.length !== keys.length || names.some((k, i) => k !== keys[i])) throw bad();
  if (names.some((k) => typeof key[k] !== 'string' || key[k] === '')) throw bad();
  if (status && key.status !== status) throw bad();
  return key;
}

async function listUsers(event) {
  needGroup(event, 'Administrador');
  const qs = event.queryStringParameters || {};
  const limit = parseLimit(qs.limit);
  const status = qs.status;
  if (status !== undefined && !STATUSES.includes(status)) throw new HttpError(400, 'Datos inválidos', ['status']);
  const keys = status ? INDEX_KEYS : TABLE_KEYS;
  let start;
  if (qs.nextToken !== undefined) start = decodeToken(qs.nextToken, keys, status);

  // Read limit + 1 items so nextToken is returned exactly when more items exist.
  const items = [];
  let lek = start;
  do {
    const params = { TableName: table('TABLE_USERS'), Limit: limit + 1 - items.length };
    if (lek) params.ExclusiveStartKey = lek;
    let out;
    if (status) {
      out = await doc.send(new QueryCommand({
        ...params,
        IndexName: INDEX,
        KeyConditionExpression: '#s = :s',
        ExpressionAttributeNames: { '#s': 'status' },
        ExpressionAttributeValues: { ':s': status },
        ScanIndexForward: false,
      }));
    } else {
      out = await doc.send(new ScanCommand(params));
    }
    items.push(...(out.Items || []));
    lek = out.LastEvaluatedKey;
  } while (items.length < limit + 1 && lek);

  const page = items.slice(0, limit);
  const body = { items: page.map((p) => publicProfile(p, { includeDocument: false })) };
  if (items.length > limit) {
    const last = page[page.length - 1];
    const key = {};
    for (const k of keys) key[k] = last[k];
    body.nextToken = encodeToken(key);
  }
  return res(200, body);
}

// ---- PUT /admin/users/{userSub}/status (task 15.2) ----
const cognito = { client: null };
function cognitoSend(Cmd, input) {
  const sdk = require('@aws-sdk/client-cognito-identity-provider');
  if (!cognito.client) cognito.client = new sdk.CognitoIdentityProviderClient({});
  return cognito.client.send(new sdk[Cmd]({ UserPoolId: process.env.USER_POOL_ID, ...input }));
}
const isNotFound = (e) => e && (e.name === 'UserNotFoundException' || e.name === 'InvalidParameterException');
const bad = (fields) => new HttpError(400, 'Datos inválidos', fields);

function fail502(step, err) {
  safeLog('admin_status_step_failed', { step, name: err && err.name });
  return new HttpError(502, 'Falló un paso del cambio de estado', [], { code: 'STEP_FAILED', extra: { step } });
}

async function listGroupMembers(group) {
  const users = [];
  let token;
  do {
    const out = await cognitoSend('ListUsersInGroupCommand', { GroupName: group, NextToken: token });
    users.push(...(out.Users || []));
    token = out.NextToken;
  } while (token);
  return users;
}

async function putStatus(event, auth) {
  const caller = needGroup(event, 'Administrador');
  const userSub = event.pathParameters && event.pathParameters.userSub;
  if (typeof userSub !== 'string' || userSub === '' || userSub.length > 128) throw bad(['userSub']);
  const body = parseBody(event);
  const fields = [];
  if (!STATUSES.includes(body.status)) fields.push('status');
  if (body.reason !== undefined && (typeof body.reason !== 'string' || body.reason.length > 500)) fields.push('reason');
  if (fields.length) throw bad(fields);
  const target = body.status;

  // 404: the user must exist in the User_Pool.
  let cu;
  try {
    cu = await cognitoSend('AdminGetUserCommand', { Username: userSub });
  } catch (err) {
    if (isNotFound(err)) throw new HttpError(404, 'Usuario no encontrado');
    throw fail502('AdminGetUser', err);
  }
  const attrs = { userSub };
  for (const a of cu.UserAttributes || []) attrs[a.Name] = a.Value;
  const sub = attrs.sub || userSub;

  const read = () => doc.send(new GetCommand({ TableName: table('TABLE_USERS'), Key: { userSub } }));
  let profile = (await read()).Item;
  if (!profile) {
    let groups;
    try {
      const g = await cognitoSend('AdminListGroupsForUserCommand', { Username: userSub });
      groups = (g.Groups || []).map((x) => x.GroupName);
    } catch (err) {
      throw fail502('AdminListGroupsForUser', err);
    }
    profile = buildProfile({ ...attrs, userSub: sub }, profileFromGroups(groups) || 'Denunciante', Date.now());
    if (!profile) throw fail502('profile_create', new Error('invalid attributes'));
    if (cu.Enabled === false) profile.status = 'DISABLED';
    try {
      await doc.send(new PutCommand({
        TableName: table('TABLE_USERS'), Item: profile, ConditionExpression: 'attribute_not_exists(userSub)',
      }));
    } catch (err) {
      if (!err || err.name !== 'ConditionalCheckFailedException') throw fail502('profile_create', err);
      profile = (await read()).Item || profile;
    }
  }

  const previous = profile.status === 'DISABLED' ? 'DISABLED' : 'ENABLED';
  if (previous === target) return res(200, publicProfile(profile, { includeDocument: false }));

  if (target === 'DISABLED') {
    if (userSub === caller.sub) throw new HttpError(409, 'No puede deshabilitarse a sí mismo', [], { code: 'CANNOT_DISABLE_SELF' });
    let members;
    try {
      members = await listGroupMembers('Administrador');
    } catch (err) {
      throw fail502('ListUsersInGroup', err);
    }
    const enabled = members.filter((m) => m.Enabled !== false);
    if (enabled.some((m) => m.Username === userSub || m.Username === sub) && enabled.length === 1) {
      throw new HttpError(409, 'Es el único administrador habilitado', [], { code: 'LAST_ADMIN' });
    }
  }

  const disabling = target === 'DISABLED';
  const undo = []; // reverts of completed steps, applied in reverse order
  const revert = async () => {
    for (const fn of undo.reverse()) {
      try { await fn(); } catch (e) { safeLog('admin_status_revert_failed', { name: e && e.name }); }
    }
  };
  const step = async (name, fn, revertFn) => {
    try {
      await fn();
    } catch (err) {
      await revert();
      throw fail502(name, err);
    }
    if (revertFn) undo.push(revertFn);
  };

  const now = new Date().toISOString();
  const updated = { ...profile, status: target, updatedAt: now };
  if (disabling) {
    await step('AdminDisableUser', () => cognitoSend('AdminDisableUserCommand', { Username: userSub }),
      () => cognitoSend('AdminEnableUserCommand', { Username: userSub }));
    await step('AdminUserGlobalSignOut', () => cognitoSend('AdminUserGlobalSignOutCommand', { Username: userSub }));
  } else {
    await step('AdminEnableUser', () => cognitoSend('AdminEnableUserCommand', { Username: userSub }),
      () => cognitoSend('AdminDisableUserCommand', { Username: userSub }));
  }
  await step('UsersTableUpdate', () => doc.send(new UpdateCommand({
    TableName: table('TABLE_USERS'),
    Key: { userSub },
    UpdateExpression: 'SET #s = :s, updatedAt = :u',
    ExpressionAttributeNames: { '#s': 'status' },
    ExpressionAttributeValues: { ':s': target, ':u': now },
  })));

  const attr = { actorSub: caller.sub, targetSub: userSub, previousStatus: previous, newStatus: target };
  if (body.reason !== undefined && body.reason !== '') attr.reason = body.reason;
  await recordActivity(
    buildEvent('ADMIN_USER_STATUS_CHANGED', caller.sub, attr, now, crypto.randomUUID()),
  );
  return res(200, publicProfile(updated, { includeDocument: false }));
}

// ---- GET /admin/stats and GET /admin/users/{userSub}/stats (task 15.3) ----
function rangeFrom(event) {
  const qs = event.queryStringParameters || {};
  const r = resolveRange(qs.from, qs.to, Date.now());
  if (!r.ok) throw new HttpError(400, r.message, [r.parameter]);
  return r;
}

async function queryAll(params) {
  const items = [];
  let lek;
  do {
    const out = await doc.send(new QueryCommand(lek ? { ...params, ExclusiveStartKey: lek } : params));
    items.push(...(out.Items || []));
    lek = out.LastEvaluatedKey;
  } while (lek);
  return items;
}

function daysOf(from, to) {
  const days = [];
  for (let t = Date.parse(`${from}T00:00:00.000Z`); t <= Date.parse(`${to}T00:00:00.000Z`); t += 86400000) {
    days.push(new Date(t).toISOString().slice(0, 10));
  }
  return days;
}

async function globalStats(event) {
  needGroup(event, 'Administrador');
  const { from, to } = rangeFrom(event);
  const parts = [];
  for (const day of daysOf(from, to)) {
    const items = await queryAll({
      TableName: table('TABLE_ACTIVITY'),
      IndexName: 'day-eventKey-index',
      KeyConditionExpression: '#d = :d',
      ExpressionAttributeNames: { '#d': 'day' },
      ExpressionAttributeValues: { ':d': day },
    });
    parts.push(aggregate(items, day, day));
  }
  const merged = mergeStats([emptyStats(from, to), ...parts]);
  return res(200, { ...merged, from, to });
}

async function userStats(event) {
  needGroup(event, 'Administrador');
  const userSub = event.pathParameters && event.pathParameters.userSub;
  if (typeof userSub !== 'string' || userSub === '' || userSub.length > 128) throw bad(['userSub']);
  const { from, to } = rangeFrom(event);
  const u = await doc.send(new GetCommand({ TableName: table('TABLE_USERS'), Key: { userSub } }));
  if (!u.Item) throw new HttpError(404, 'Usuario no encontrado');
  const b = eventKeyBounds(from, to);
  const items = await queryAll({
    TableName: table('TABLE_ACTIVITY'),
    KeyConditionExpression: 'userSub = :u AND eventKey BETWEEN :a AND :b',
    ExpressionAttributeValues: { ':u': userSub, ':a': b.start, ':b': b.end },
  });
  return res(200, aggregate(items, from, to));
}

// ---- Content_Admin_API: /admin/info-content (public-info-pages task 3.1) ----
const CONFIG_KEY = { pk: 'SITE', sk: 'CONFIG' };

async function scanAll(params) {
  const items = [];
  let lek;
  do {
    const out = await doc.send(new ScanCommand(lek ? { ...params, ExclusiveStartKey: lek } : params));
    items.push(...(out.Items || []));
    lek = out.LastEvaluatedKey;
  } while (lek);
  return items;
}

async function getInfoContentAdmin(event) {
  needGroup(event, 'Administrador');
  const items = await scanAll({ TableName: table('TABLE_SITE_CONTENT') });
  const contacts = [];
  const sources = [];
  let config = null;
  for (const it of items) {
    if (typeof it.pk !== 'string') continue;
    if (it.pk.startsWith('CONTACTS#')) contacts.push(itemToContact(it)); // includes inactive, with `active`
    else if (it.pk === CONFIG_KEY.pk && it.sk === CONFIG_KEY.sk) config = it;
    else if (it.pk.startsWith('SOURCES')) sources.push(it);
  }
  const projected = publicContactsFor([], undefined, config, sources);
  return res(200, { contacts, config: projected.config, sources: projected.sources });
}

async function putContact(event) {
  const caller = needGroup(event, 'Administrador');
  const pp = event.pathParameters || {};
  const body = parseBody(event);
  const invalid = [];
  if (body.countryCode !== undefined && body.countryCode !== pp.countryCode) invalid.push('countryCode');
  if (body.contactId !== undefined && body.contactId !== pp.contactId) invalid.push('contactId');
  const now = new Date().toISOString();
  const candidate = { ...body, countryCode: pp.countryCode, contactId: pp.contactId };
  for (const f of validateContact(candidate, now)) if (!invalid.includes(f)) invalid.push(f);
  if (invalid.length) throw bad(invalid);

  const item = contactToItem({ ...candidate, updatedAt: now });
  await doc.send(new PutCommand({ TableName: table('TABLE_SITE_CONTENT'), Item: item }));
  await recordActivity(buildEvent('ADMIN_INFO_CONTACT_UPDATED', caller.sub,
    { actorSub: caller.sub, itemKey: { pk: item.pk, sk: item.sk } }, now, crypto.randomUUID()));
  return res(200, item);
}

async function deleteContact(event) {
  const caller = needGroup(event, 'Administrador');
  const pp = event.pathParameters || {};
  const invalid = [];
  if (typeof pp.countryCode !== 'string' || !validateContact({ countryCode: pp.countryCode }).every((f) => f !== 'countryCode')) {
    invalid.push('countryCode');
  }
  if (typeof pp.contactId !== 'string' || pp.contactId.trim() === '') invalid.push('contactId');
  if (invalid.length) throw bad(invalid);

  // The path has no category, so find the item (its sort key is `<category>#<contactId>`).
  const found = await queryAll({
    TableName: table('TABLE_SITE_CONTENT'),
    KeyConditionExpression: 'pk = :p',
    FilterExpression: 'contactId = :c',
    ExpressionAttributeValues: { ':p': `CONTACTS#${pp.countryCode}`, ':c': pp.contactId },
  });
  if (!found.length) throw new HttpError(404, 'Contacto no encontrado');

  const now = new Date().toISOString();
  let stored;
  for (const it of found) {
    const out = await doc.send(new UpdateCommand({
      TableName: table('TABLE_SITE_CONTENT'),
      Key: { pk: it.pk, sk: it.sk },
      UpdateExpression: 'SET active = :f, updatedAt = :u',
      ExpressionAttributeValues: { ':f': false, ':u': now },
      ReturnValues: 'ALL_NEW',
    }));
    stored = (out && out.Attributes) || { ...it, active: false, updatedAt: now };
    await recordActivity(buildEvent('ADMIN_INFO_CONTACT_UPDATED', caller.sub,
      { actorSub: caller.sub, itemKey: { pk: it.pk, sk: it.sk }, deleted: true }, now, crypto.randomUUID()));
  }
  return res(200, stored);
}

async function putConfig(event) {
  const caller = needGroup(event, 'Administrador');
  const body = parseBody(event);
  const invalid = validateSiteConfig(body);
  if (invalid.length) throw bad(invalid);
  const now = new Date().toISOString();
  const item = { ...CONFIG_KEY, responseTimeText: body.responseTimeText, updatedAt: now };
  if (body.contactEmail !== undefined && body.contactEmail !== null) item.contactEmail = body.contactEmail;
  await doc.send(new PutCommand({ TableName: table('TABLE_SITE_CONTENT'), Item: item }));
  await recordActivity(buildEvent('ADMIN_INFO_CONTACT_UPDATED', caller.sub,
    { actorSub: caller.sub, itemKey: { ...CONFIG_KEY } }, now, crypto.randomUUID()));
  return res(200, item);
}

// ---- Oracle sync monitor plumbing (admin-oracle-sync-monitor task 1.2) ----
const CASE_STATUSES = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];
const ERROR_STATES = ['PENDIENTE', 'REPROCESADO', 'DESCARTADO'];
const MONITOR_TIMEOUT_MS = 20000;
const OUT_FORMAT_OBJECT = 4002; // oracledb.OUT_FORMAT_OBJECT

// Validates limit as a field-collecting step; returns undefined and records the field when invalid.
function collectLimit(raw, fields) {
  try {
    return parseLimit(raw);
  } catch {
    fields.push('limit');
    return undefined;
  }
}

// Decodes a single-field cursor ({ [field]: value }); returns undefined and records 'nextToken' when invalid.
function collectCursor(raw, field, kind, fields) {
  if (raw === undefined) return undefined;
  const fail = () => { fields.push('nextToken'); return undefined; };
  if (typeof raw !== 'string' || !/^[A-Za-z0-9_-]+$/.test(raw)) return fail();
  let key;
  try {
    key = JSON.parse(Buffer.from(raw, 'base64url').toString('utf8'));
  } catch {
    return fail();
  }
  if (!key || typeof key !== 'object' || Array.isArray(key)) return fail();
  const names = Object.keys(key);
  if (names.length !== 1 || names[0] !== field) return fail();
  const v = key[field];
  if (kind === 'number') {
    if (typeof v !== 'number' || !Number.isSafeInteger(v)) return fail();
  } else if (typeof v !== 'string' || v === '' || v.length > 64) {
    return fail();
  }
  return v;
}

function parseCasesQuery(event) {
  const qs = event.queryStringParameters || {};
  const fields = [];
  const limit = collectLimit(qs.limit, fields);
  const status = qs.status;
  if (status !== undefined && !CASE_STATUSES.includes(status)) fields.push('status');
  const caseId = collectCursor(qs.nextToken, 'caseId', 'string', fields);
  if (fields.length) throw bad(fields);
  return { limit, status, nextToken: caseId === undefined ? undefined : { caseId } };
}

function parseErrorsQuery(event) {
  const qs = event.queryStringParameters || {};
  const fields = [];
  const limit = collectLimit(qs.limit, fields);
  const state = qs.state;
  if (state !== undefined && !ERROR_STATES.includes(state)) fields.push('state');
  const errorId = collectCursor(qs.nextToken, 'errorId', 'number', fields);
  if (fields.length) throw bad(fields);
  return { limit, state, nextToken: errorId === undefined ? undefined : { errorId } };
}

// rows were fetched with limit + 1; nextToken only when the extra row exists.
function pageOf(rows, limit, tokenField, mapRow) {
  const mapped = rows.map(mapRow);
  const items = mapped.slice(0, limit);
  const body = { items };
  if (mapped.length > limit && items.length) {
    body.nextToken = encodeToken({ [tokenField]: items[items.length - 1][tokenField] });
  }
  return body;
}

const pick = (row, name) => {
  if (!row) return undefined;
  if (Array.isArray(row)) return undefined;
  return row[name] !== undefined ? row[name] : row[name.toLowerCase()];
};
const isoOf = (v) => {
  if (v === null || v === undefined) return null;
  if (v instanceof Date) return Number.isNaN(v.getTime()) ? null : v.toISOString();
  return String(v);
};
const numOf = (v) => (v === null || v === undefined ? 0 : Number(v));
const strOf = (v) => (v === null || v === undefined ? null : String(v));

function mapSyncStatusRow(r) {
  return {
    entity: strOf(pick(r, 'ENTITY')),
    lastSeq: numOf(pick(r, 'LAST_SEQ')),
    lastSyncAt: isoOf(pick(r, 'LAST_SYNC_AT')),
    rowsApplied: numOf(pick(r, 'ROWS_APPLIED')),
    rowsErrored: numOf(pick(r, 'ROWS_ERRORED')),
    lastReconcileAt: isoOf(pick(r, 'LAST_RECONCILE_AT')),
    lastReconcileSummary: strOf(pick(r, 'LAST_RECONCILE_SUMMARY')),
    pendingErrors: numOf(pick(r, 'PENDING_ERRORS')),
  };
}

function mapCaseRow(r) {
  return {
    caseId: strOf(pick(r, 'CASE_ID')),
    status: strOf(pick(r, 'STATUS')),
    personFullName: strOf(pick(r, 'PERSON_FULL_NAME')),
    createdAt: isoOf(pick(r, 'CREATED_AT')),
    sightingsCount: numOf(pick(r, 'SIGHTINGS_COUNT')),
    likelyMatchCount: numOf(pick(r, 'LIKELY_MATCH_COUNT')),
    lastSightingAt: isoOf(pick(r, 'LAST_SIGHTING_AT')),
  };
}

function mapErrorRow(r) {
  return {
    errorId: numOf(pick(r, 'ERROR_ID')),
    sourceTable: strOf(pick(r, 'SOURCE_TABLE')),
    itemKey: strOf(pick(r, 'ITEM_KEY')),
    errorCode: strOf(pick(r, 'ERROR_CODE')),
    errorMessage: strOf(pick(r, 'ERROR_MESSAGE')),
    attempts: numOf(pick(r, 'ATTEMPTS')),
    createdAt: isoOf(pick(r, 'CREATED_AT')),
    state: strOf(pick(r, 'STATE')),
  };
}

function withTimeout(promise, ms, onTimeout) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => {
      if (onTimeout) { try { onTimeout(); } catch { /* best effort */ } }
      const e = new Error('monitor query timeout');
      e.code = 'ORACLE_MONITOR_TIMEOUT';
      reject(e);
    }, ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

// Shared by the three monitor handlers. `caller` is the object returned by needGroup (has .sub).
async function runMonitorQuery(sql, binds, shapeFn, caller) {
  if (String(process.env.ORACLE_SYNC_ENABLED) !== 'true') {
    throw new HttpError(503, 'La sincronización con Oracle está deshabilitada', [], { code: 'SYNC_DISABLED' });
  }
  const { getConnection, closeIfNeeded } = require('../shared/oracleSync/connection');
  const { classify } = require('../shared/oracleSync/errors');
  let conn;
  try {
    conn = await getConnection();
  } catch (err) {
    safeLog('sync_monitor_connect_failed', { name: err && err.name });
    throw new HttpError(503, 'No se pudo conectar a Oracle', [], { code: 'ORACLE_UNAVAILABLE' });
  }
  let result;
  try {
    result = await withTimeout(
      conn.execute(sql, binds, { outFormat: OUT_FORMAT_OBJECT }),
      MONITOR_TIMEOUT_MS,
      () => { if (typeof conn.break === 'function') conn.break(); },
    );
  } catch (err) {
    try { await closeIfNeeded(); } catch (e) { safeLog('sync_monitor_close_failed', { name: e && e.name }); }
    if (err && err.code === 'ORACLE_MONITOR_TIMEOUT') {
      throw new HttpError(504, 'La consulta a Oracle superó el tiempo límite', [], { code: 'ORACLE_TIMEOUT' });
    }
    let kind;
    try { kind = classify(err); } catch { kind = undefined; }
    safeLog('sync_monitor_query_failed', { name: err && err.name, kind });
    throw new HttpError(502, 'Falló la consulta a Oracle', [], { code: 'ORACLE_QUERY_FAILED' });
  }
  try { await closeIfNeeded(); } catch (e) { safeLog('sync_monitor_close_failed', { name: e && e.name }); }
  const rows = (result && result.rows) || [];
  const body = { ...shapeFn(rows), queriedAt: new Date().toISOString() };
  const sub = caller && caller.sub;
  await recordActivity(
    buildEvent('ADMIN_SYNC_MONITOR_VIEWED', sub, { actorSub: sub, rowCount: rows.length }, body.queriedAt, crypto.randomUUID()),
  );
  return res(200, body);
}

async function syncStatus(event) {
  const caller = needGroup(event, 'Administrador');
  return runMonitorQuery(sqlSyncStatus(), {}, (rows) => ({ items: rows.map(mapSyncStatusRow) }), caller);
}

async function syncCases(event) {
  const caller = needGroup(event, 'Administrador');
  const { limit, nextToken, status } = parseCasesQuery(event);
  const binds = { limit: limit + 1, ...(nextToken ? { cursor: nextToken.caseId } : {}), ...(status ? { status } : {}) };
  return runMonitorQuery(
    sqlSyncCases({ hasCursor: !!nextToken, hasStatus: !!status }),
    binds,
    (rows) => pageOf(rows, limit, 'caseId', mapCaseRow),
    caller,
  );
}

async function syncErrors(event) {
  const caller = needGroup(event, 'Administrador');
  const { limit, nextToken, state } = parseErrorsQuery(event);
  const binds = { limit: limit + 1, ...(nextToken ? { cursor: nextToken.errorId } : {}), ...(state ? { state } : {}) };
  return runMonitorQuery(
    sqlSyncErrors({ hasCursor: !!nextToken, hasState: !!state }),
    binds,
    (rows) => pageOf(rows, limit, 'errorId', mapErrorRow),
    caller,
  );
}

const ROUTES = {
  'GET /admin/sync/status': syncStatus,
  'GET /admin/sync/cases': syncCases,
  'GET /admin/sync/errors': syncErrors,
  'GET /admin/users': listUsers,
  'PUT /admin/users/{userSub}/status': putStatus,
  'GET /admin/stats': globalStats,
  'GET /admin/users/{userSub}/stats': userStats,
  'GET /admin/info-content': getInfoContentAdmin,
  'PUT /admin/info-content/contacts/{countryCode}/{contactId}': putContact,
  'DELETE /admin/info-content/contacts/{countryCode}/{contactId}': deleteContact,
  'PUT /admin/info-content/config': putConfig,
};

const handler = wrap(async (event, context, auth) => {
  const fn = ROUTES[routeKeyOf(event)];
  if (!fn) throw new HttpError(404, 'Ruta no encontrada');
  return fn(event, auth);
});

module.exports = {
  handler, listUsers, putStatus, globalStats, userStats, cognito,
  getInfoContentAdmin, putContact, deleteContact, putConfig,
  parseCasesQuery, parseErrorsQuery, pageOf, mapSyncStatusRow, mapCaseRow, mapErrorRow,
  withTimeout, runMonitorQuery, syncStatus, syncCases, syncErrors,
};
