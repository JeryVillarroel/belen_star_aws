'use strict';
/**
 * In-memory fakes for tests: DynamoDB document client, S3, Rekognition,
 * Lambda invoke, Cognito admin, Kapso, SES, clock and log capture.
 * No network access and no AWS SDK needed.
 */

const clone = (v) => (v === undefined ? undefined : structuredClone(v));

/* ------------------------------------------------------------------ */
/* Clock                                                               */
/* ------------------------------------------------------------------ */

function createClock(start = '2025-01-01T00:00:00.000Z') {
  let t = typeof start === 'number' ? start : Date.parse(start);
  return {
    now: () => t,
    nowIso: () => new Date(t).toISOString(),
    nowSeconds: () => Math.floor(t / 1000),
    set(v) { t = typeof v === 'number' ? v : Date.parse(v); return t; },
    advance(ms) { t += ms; return t; },
  };
}

/* ------------------------------------------------------------------ */
/* DynamoDB expression engine                                          */
/* ------------------------------------------------------------------ */

function tokenize(src) {
  const re = /\s*(<>|<=|>=|=|<|>|\(|\)|,|\+|-|:[A-Za-z0-9_]+|#[A-Za-z0-9_]+|[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_#][A-Za-z0-9_]*)*)/y;
  const out = [];
  let i = 0;
  while (i < src.length) {
    if (/^\s*$/.test(src.slice(i))) break;
    re.lastIndex = i;
    const m = re.exec(src);
    if (!m) throw new Error(`Fake DynamoDB: cannot parse expression near "${src.slice(i)}" in "${src}"`);
    out.push(m[1]);
    i = re.lastIndex;
  }
  return out;
}

function getPath(item, path, names) {
  let cur = item;
  for (const raw of path.split('.')) {
    const part = raw.startsWith('#') ? (names && names[raw]) : raw;
    if (part === undefined) throw new Error(`Fake DynamoDB: unresolved name ${raw}`);
    if (cur === null || typeof cur !== 'object' || !(part in cur)) return undefined;
    cur = cur[part];
  }
  return cur;
}

function setPath(item, path, value, names) {
  const parts = path.split('.').map((p) => (p.startsWith('#') ? names[p] : p));
  let cur = item;
  for (let i = 0; i < parts.length - 1; i++) {
    if (cur[parts[i]] === undefined || cur[parts[i]] === null) cur[parts[i]] = {};
    cur = cur[parts[i]];
  }
  if (value === undefined) delete cur[parts[parts.length - 1]];
  else cur[parts[parts.length - 1]] = value;
}

const isPathTok = (t) => /^[A-Za-z_#]/.test(t);

function cmp(op, a, b) {
  switch (op) {
    case '=': return a !== undefined && JSON.stringify(a) === JSON.stringify(b);
    case '<>': return a === undefined || JSON.stringify(a) !== JSON.stringify(b);
    case '<': return a !== undefined && b !== undefined && a < b;
    case '<=': return a !== undefined && b !== undefined && a <= b;
    case '>': return a !== undefined && b !== undefined && a > b;
    case '>=': return a !== undefined && b !== undefined && a >= b;
    default: throw new Error(`Fake DynamoDB: operator ${op}`);
  }
}

/** Evaluates a ConditionExpression / FilterExpression against an item (or undefined). */
function evalCondition(expr, item, names = {}, values = {}) {
  if (!expr) return true;
  const toks = tokenize(expr);
  let p = 0;
  const peek = () => toks[p];
  const next = () => toks[p++];
  const upper = (t) => (t === undefined ? t : t.toUpperCase());
  const target = item || {};

  function operand() {
    const t = next();
    if (t === undefined) throw new Error(`Fake DynamoDB: unexpected end in "${expr}"`);
    if (t.startsWith(':')) {
      if (!(t in values)) throw new Error(`Fake DynamoDB: missing value ${t}`);
      return values[t];
    }
    if (t.toLowerCase() === 'size' && peek() === '(') {
      next();
      const v = operand();
      next();
      if (typeof v === 'string' || Array.isArray(v)) return v.length;
      if (v && typeof v === 'object') return Object.keys(v).length;
      return undefined;
    }
    return getPath(target, t, names);
  }

  function primary() {
    const t = peek();
    if (t === '(') {
      next();
      const v = or();
      next();
      return v;
    }
    const lower = t && t.toLowerCase();
    if (['attribute_exists', 'attribute_not_exists', 'begins_with', 'contains'].includes(lower) && toks[p + 1] === '(') {
      next(); next();
      let result;
      if (lower === 'attribute_exists' || lower === 'attribute_not_exists') {
        const v = getPath(target, next(), names);
        next();
        result = lower === 'attribute_exists' ? v !== undefined : v === undefined;
      } else {
        const a = operand();
        next(); // ,
        const b = operand();
        next();
        if (lower === 'begins_with') result = typeof a === 'string' && typeof b === 'string' && a.startsWith(b);
        else if (Array.isArray(a)) result = a.some((x) => JSON.stringify(x) === JSON.stringify(b));
        else result = typeof a === 'string' && a.includes(b);
      }
      return result;
    }
    const left = operand();
    const op = next();
    if (upper(op) === 'BETWEEN') {
      const lo = operand();
      next(); // AND
      const hi = operand();
      return left !== undefined && left >= lo && left <= hi;
    }
    return cmp(op, left, operand());
  }

  function not() {
    if (upper(peek()) === 'NOT') { next(); return !not(); }
    return primary();
  }
  function and() {
    let v = not();
    while (upper(peek()) === 'AND') { next(); const r = not(); v = v && r; }
    return v;
  }
  function or() {
    let v = and();
    while (upper(peek()) === 'OR') { next(); const r = and(); v = v || r; }
    return v;
  }
  const result = or();
  if (p < toks.length) throw new Error(`Fake DynamoDB: trailing tokens in "${expr}"`);
  return result;
}

/** Applies an UpdateExpression (SET, REMOVE, ADD) to a copy of the item. */
function applyUpdate(item, expr, names = {}, values = {}) {
  const out = clone(item);
  if (!expr) return out;
  const parts = expr.split(/\b(SET|REMOVE|ADD|DELETE)\b/i).map((s) => s.trim()).filter(Boolean);
  for (let i = 0; i < parts.length; i += 2) {
    const kind = parts[i].toUpperCase();
    const body = parts[i + 1] || '';
    const actions = splitTop(body);
    for (const a of actions) {
      if (kind === 'SET') {
        const eq = a.indexOf('=');
        const path = a.slice(0, eq).trim();
        setPath(out, path, evalValue(a.slice(eq + 1).trim(), out, names, values), names);
      } else if (kind === 'REMOVE') {
        setPath(out, a.trim(), undefined, names);
      } else if (kind === 'ADD') {
        const [path, val] = a.trim().split(/\s+/);
        const cur = getPath(out, path, names);
        const add = values[val];
        setPath(out, path, typeof add === 'number' ? (cur || 0) + add : [...(cur || []), ...add], names);
      } else {
        throw new Error('Fake DynamoDB: DELETE clause not supported');
      }
    }
  }
  return out;
}

function splitTop(body) {
  const res = [];
  let depth = 0;
  let cur = '';
  for (const ch of body) {
    if (ch === '(') depth++;
    if (ch === ')') depth--;
    if (ch === ',' && depth === 0) { res.push(cur); cur = ''; } else cur += ch;
  }
  if (cur.trim()) res.push(cur);
  return res;
}

function evalValue(src, item, names, values) {
  const toks = tokenize(src);
  let p = 0;
  function operand() {
    const t = toks[p++];
    if (t.startsWith(':')) return values[t];
    const lower = t.toLowerCase();
    if (lower === 'if_not_exists' && toks[p] === '(') {
      p++;
      const path = toks[p++];
      p++; // ,
      const dflt = operand();
      p++; // )
      const cur = getPath(item, path, names);
      return cur === undefined ? dflt : cur;
    }
    if (lower === 'list_append' && toks[p] === '(') {
      p++;
      const a = operand();
      p++;
      const b = operand();
      p++;
      return [...(a || []), ...(b || [])];
    }
    return getPath(item, t, names);
  }
  let v = operand();
  while (toks[p] === '+' || toks[p] === '-') {
    const op = toks[p++];
    const r = operand();
    v = op === '+' ? v + r : v - r;
  }
  return v;
}

/* ------------------------------------------------------------------ */
/* DynamoDB document client                                            */
/* ------------------------------------------------------------------ */

class ConditionalCheckFailedException extends Error {
  constructor(message = 'The conditional request failed') {
    super(message);
    this.name = 'ConditionalCheckFailedException';
    this.code = 'ConditionalCheckFailedException';
  }
}

class TransactionCanceledException extends Error {
  constructor(reasons) {
    super('Transaction cancelled, please refer cancellation reasons for specific reasons ['
      + reasons.map((r) => r.Code).join(', ') + ']');
    this.name = 'TransactionCanceledException';
    this.code = 'TransactionCanceledException';
    this.CancellationReasons = reasons;
  }
}

/**
 * @param {Object} schema  { tableName: { pk: 'caseId', sk?: 'x', indexes?: { idxName: { pk, sk? } } } }
 */
function createDynamo(schema = {}, opts = {}) {
  const tables = new Map();
  const calls = [];
  let hold = null;
  const failures = [];

  const def = (name) => {
    const d = schema[name];
    if (!d) throw new Error(`Fake DynamoDB: unknown table "${name}"`);
    return d;
  };
  const store = (name) => {
    def(name);
    if (!tables.has(name)) tables.set(name, new Map());
    return tables.get(name);
  };
  const keyOf = (name, obj) => {
    const d = def(name);
    if (obj[d.pk] === undefined) throw new Error(`Fake DynamoDB: missing key "${d.pk}" for ${name}`);
    return d.sk ? `${JSON.stringify(obj[d.pk])}|${JSON.stringify(obj[d.sk])}` : JSON.stringify(obj[d.pk]);
  };
  const getRaw = (name, key) => store(name).get(keyOf(name, key));

  function maybeFail(op, params) {
    const i = failures.findIndex((f) => f.op === op && (!f.table || f.table === params.TableName));
    if (i >= 0) {
      const f = failures[i];
      if (f.times !== undefined) { f.times -= 1; if (f.times <= 0) failures.splice(i, 1); }
      throw f.error || new Error(`Injected ${op} failure`);
    }
  }

  function applyPut(params) {
    const cur = getRaw(params.TableName, params.Item);
    if (!evalCondition(params.ConditionExpression, cur, params.ExpressionAttributeNames, params.ExpressionAttributeValues)) {
      throw new ConditionalCheckFailedException();
    }
    store(params.TableName).set(keyOf(params.TableName, params.Item), clone(params.Item));
    return cur;
  }
  function applyUpdateOp(params) {
    const cur = getRaw(params.TableName, params.Key);
    if (!evalCondition(params.ConditionExpression, cur, params.ExpressionAttributeNames, params.ExpressionAttributeValues)) {
      throw new ConditionalCheckFailedException();
    }
    const base = cur || clone(params.Key);
    const next = applyUpdate(base, params.UpdateExpression, params.ExpressionAttributeNames, params.ExpressionAttributeValues);
    store(params.TableName).set(keyOf(params.TableName, params.Key), next);
    return { before: cur, after: next };
  }
  function applyDelete(params) {
    const cur = getRaw(params.TableName, params.Key);
    if (!evalCondition(params.ConditionExpression, cur, params.ExpressionAttributeNames, params.ExpressionAttributeValues)) {
      throw new ConditionalCheckFailedException();
    }
    store(params.TableName).delete(keyOf(params.TableName, params.Key));
    return cur;
  }

  const api = {
    calls,
    schema,

    /** Direct seeding and inspection helpers (not recorded as calls). */
    seed(table, items) { for (const it of [].concat(items)) store(table).set(keyOf(table, it), clone(it)); },
    peek(table, key) { return clone(getRaw(table, key)); },
    dump(table) { return [...store(table).values()].map(clone); },
    clear() { tables.clear(); calls.length = 0; failures.length = 0; },

    /** Make the next `times` calls of `op` ('get','put','update','delete','query','scan','transactWrite') throw. */
    failNext(op, { table, error, times = 1 } = {}) { failures.push({ op, table, error, times }); },

    async get(params) {
      calls.push({ op: 'get', params: clone(params) });
      maybeFail('get', params);
      const item = getRaw(params.TableName, params.Key);
      return item ? { Item: clone(item) } : {};
    },
    async put(params) {
      calls.push({ op: 'put', params: clone(params) });
      maybeFail('put', params);
      const old = applyPut(params);
      return params.ReturnValues === 'ALL_OLD' && old ? { Attributes: clone(old) } : {};
    },
    async update(params) {
      calls.push({ op: 'update', params: clone(params) });
      maybeFail('update', params);
      const { before, after } = applyUpdateOp(params);
      if (params.ReturnValues === 'ALL_NEW' || params.ReturnValues === 'UPDATED_NEW') return { Attributes: clone(after) };
      if (params.ReturnValues === 'ALL_OLD' || params.ReturnValues === 'UPDATED_OLD') return before ? { Attributes: clone(before) } : {};
      return {};
    },
    async delete(params) {
      calls.push({ op: 'delete', params: clone(params) });
      maybeFail('delete', params);
      const old = applyDelete(params);
      return params.ReturnValues === 'ALL_OLD' && old ? { Attributes: clone(old) } : {};
    },

    async query(params) {
      calls.push({ op: 'query', params: clone(params) });
      maybeFail('query', params);
      const d = def(params.TableName);
      const ix = params.IndexName ? (d.indexes || {})[params.IndexName] : { pk: d.pk, sk: d.sk };
      if (!ix) throw new Error(`Fake DynamoDB: unknown index "${params.IndexName}"`);
      const names = params.ExpressionAttributeNames || {};
      const values = params.ExpressionAttributeValues || {};
      let items = [...store(params.TableName).values()].filter((it) => {
        if (it[ix.pk] === undefined) return false;
        if (ix.sk && params.IndexName && it[ix.sk] === undefined) return false;
        return evalCondition(params.KeyConditionExpression, it, names, values);
      });
      if (ix.sk) {
        items.sort((a, b) => (a[ix.sk] < b[ix.sk] ? -1 : a[ix.sk] > b[ix.sk] ? 1 : 0));
        if (params.ScanIndexForward === false) items.reverse();
      }
      return finishList(items, params, names, values);
    },
    async scan(params) {
      calls.push({ op: 'scan', params: clone(params) });
      maybeFail('scan', params);
      const items = [...store(params.TableName).values()];
      return finishList(items, params, params.ExpressionAttributeNames || {}, params.ExpressionAttributeValues || {});
    },

    /**
     * All-or-nothing transaction. Members: { Put | Update | Delete | ConditionCheck }.
     * Rejects with TransactionCanceledException carrying CancellationReasons in request order.
     * While held (see holdTransactions) the call waits and commits in the order chosen by release().
     */
    transactWrite(params) {
      calls.push({ op: 'transactWrite', params: clone(params) });
      if (hold) {
        return new Promise((resolve, reject) => hold.push({ params, resolve, reject }));
      }
      return Promise.resolve().then(() => commitTransaction(params));
    },

    /** Start queueing transactions so two of them can be interleaved deterministically. */
    holdTransactions() { hold = []; },
    pendingTransactions() { return hold ? hold.length : 0; },
    /**
     * Commit queued transactions in the given order (array of queue indexes; default arrival order).
     * Returns after all have settled. Later ones see the state left by earlier ones.
     */
    async releaseTransactions(order) {
      const queue = hold || [];
      hold = null;
      const seq = order || queue.map((_, i) => i);
      for (const i of seq) {
        const q = queue[i];
        try { q.resolve(commitTransaction(q.params)); } catch (e) { q.reject(e); }
      }
    },

    /** Dispatch for SDK-style commands: send({ constructor: { name: 'GetCommand' }, input }). */
    async send(cmd) {
      const name = cmd && cmd.constructor && cmd.constructor.name;
      const input = cmd.input;
      const map = {
        GetCommand: 'get', PutCommand: 'put', UpdateCommand: 'update', DeleteCommand: 'delete',
        QueryCommand: 'query', ScanCommand: 'scan', TransactWriteCommand: 'transactWrite',
      };
      if (!map[name]) throw new Error(`Fake DynamoDB: unsupported command ${name}`);
      return api[map[name]](input);
    },
  };

  function commitTransaction(params) {
    maybeFail('transactWrite', params);
    const items = params.TransactItems || [];
    const reasons = [];
    let failed = false;
    for (const m of items) {
      const op = m.Put || m.Update || m.Delete || m.ConditionCheck;
      const key = m.Put ? m.Put.Item : op.Key;
      const cur = getRaw(op.TableName, key);
      const ok = evalCondition(op.ConditionExpression, cur, op.ExpressionAttributeNames, op.ExpressionAttributeValues);
      if (!ok) failed = true;
      reasons.push(ok ? { Code: 'None' } : { Code: 'ConditionalCheckFailed', Message: 'The conditional request failed' });
    }
    if (failed) throw new TransactionCanceledException(reasons);
    for (const m of items) {
      if (m.Put) applyPut({ ...m.Put, ConditionExpression: undefined });
      else if (m.Update) applyUpdateOp({ ...m.Update, ConditionExpression: undefined });
      else if (m.Delete) applyDelete({ ...m.Delete, ConditionExpression: undefined });
    }
    return {};
  }

  function finishList(items, params, names, values) {
    if (params.FilterExpression) items = items.filter((it) => evalCondition(params.FilterExpression, it, names, values));
    const scanned = items.length;
    if (params.Limit !== undefined) items = items.slice(0, params.Limit);
    return { Items: items.map(clone), Count: items.length, ScannedCount: scanned };
  }

  return api;
}

/* ------------------------------------------------------------------ */
/* S3                                                                  */
/* ------------------------------------------------------------------ */

function createS3() {
  const objects = new Map(); // `${bucket}/${key}` -> { body, contentType }
  const calls = [];
  const fail = new Set();
  const k = (b, key) => `${b}/${key}`;
  return {
    calls,
    objects,
    seed(bucket, key, body = Buffer.from('x'), contentType = 'image/jpeg') { objects.set(k(bucket, key), { body, contentType }); },
    has(bucket, key) { return objects.has(k(bucket, key)); },
    failNext(op) { fail.add(op); },
    async putObject({ Bucket, Key, Body, ContentType }) {
      calls.push({ op: 'putObject', Bucket, Key, ContentType });
      if (fail.delete('putObject')) throw new Error('S3 putObject failed');
      objects.set(k(Bucket, Key), { body: Buffer.from(Body), contentType: ContentType });
      return {};
    },
    async getObject({ Bucket, Key }) {
      calls.push({ op: 'getObject', Bucket, Key });
      if (fail.delete('getObject')) throw new Error('S3 getObject failed');
      const o = objects.get(k(Bucket, Key));
      if (!o) { const e = new Error('NoSuchKey'); e.name = 'NoSuchKey'; throw e; }
      return { Body: o.body, ContentType: o.contentType, ContentLength: o.body.length };
    },
    async headObject({ Bucket, Key }) {
      calls.push({ op: 'headObject', Bucket, Key });
      const o = objects.get(k(Bucket, Key));
      if (!o) { const e = new Error('NotFound'); e.name = 'NotFound'; e.$metadata = { httpStatusCode: 404 }; throw e; }
      return { ContentType: o.contentType, ContentLength: o.body.length };
    },
    async deleteObject({ Bucket, Key }) {
      calls.push({ op: 'deleteObject', Bucket, Key });
      objects.delete(k(Bucket, Key));
      return {};
    },
    /** Fake presigner: records the expiry so tests can check 300/900/3600 s. */
    async presign(op, { Bucket, Key, ContentType }, expiresIn) {
      calls.push({ op: 'presign', method: op, Bucket, Key, ContentType, expiresIn });
      return `https://s3.fake/${Bucket}/${Key}?op=${op}&expires=${expiresIn}`;
    },
  };
}

/* ------------------------------------------------------------------ */
/* Rekognition                                                         */
/* ------------------------------------------------------------------ */

function createRekognition() {
  const calls = [];
  const collections = new Map(); // id -> Map(faceId -> key)
  let seq = 0;
  const behavior = { indexFaces: 'ok', search: 'ok', noFace: new Set(), similarity: new Map(), errorKeys: new Set() };
  return {
    calls,
    behavior,
    /** Keys (S3 keys) for which no face is detected. */
    setNoFace(...keys) { keys.forEach((k) => behavior.noFace.add(k)); },
    /** Keys that raise a service error. */
    setError(...keys) { keys.forEach((k) => behavior.errorKeys.add(k)); },
    /** Similarity returned when searching with the image at `key`. */
    setSimilarity(key, faceId, similarity) { behavior.similarity.set(key, { faceId, similarity }); },
    async createCollection({ CollectionId }) {
      calls.push({ op: 'createCollection', CollectionId });
      if (!collections.has(CollectionId)) collections.set(CollectionId, new Map());
      return {};
    },
    async indexFaces({ CollectionId, Image, ExternalImageId }) {
      const key = Image && Image.S3Object && Image.S3Object.Name;
      calls.push({ op: 'indexFaces', CollectionId, key, ExternalImageId });
      if (behavior.errorKeys.has(key)) throw new Error('Rekognition indexFaces failed');
      if (behavior.noFace.has(key)) return { FaceRecords: [] };
      const faceId = `face-${++seq}`;
      if (!collections.has(CollectionId)) collections.set(CollectionId, new Map());
      collections.get(CollectionId).set(faceId, key);
      return { FaceRecords: [{ Face: { FaceId: faceId, ExternalImageId } }] };
    },
    async searchFacesByImage({ CollectionId, Image, FaceMatchThreshold = 0 }) {
      const key = Image && Image.S3Object && Image.S3Object.Name;
      calls.push({ op: 'searchFacesByImage', CollectionId, key, FaceMatchThreshold });
      if (behavior.errorKeys.has(key)) throw new Error('Rekognition search failed');
      if (behavior.noFace.has(key)) { const e = new Error('There are no faces in the image'); e.name = 'InvalidParameterException'; throw e; }
      const m = behavior.similarity.get(key);
      if (!m || m.similarity < FaceMatchThreshold) return { FaceMatches: [] };
      return { FaceMatches: [{ Similarity: m.similarity, Face: { FaceId: m.faceId } }] };
    },
    async compareFaces({ SourceImage, TargetImage, SimilarityThreshold = 0 }) {
      const key = TargetImage && TargetImage.S3Object && TargetImage.S3Object.Name;
      calls.push({ op: 'compareFaces', key, SimilarityThreshold });
      if (behavior.errorKeys.has(key)) throw new Error('Rekognition compare failed');
      const m = behavior.similarity.get(key);
      if (!m || m.similarity < SimilarityThreshold) return { FaceMatches: [] };
      return { FaceMatches: [{ Similarity: m.similarity }] };
    },
    async deleteFaces({ CollectionId, FaceIds }) {
      calls.push({ op: 'deleteFaces', CollectionId, FaceIds });
      return {};
    },
  };
}

/* ------------------------------------------------------------------ */
/* Lambda invoke                                                       */
/* ------------------------------------------------------------------ */

function createLambda() {
  const calls = [];
  const handlers = new Map();
  const failures = new Map(); // name -> error
  return {
    calls,
    /** Register a handler for a function name: (payload) => result. */
    register(name, fn) { handlers.set(name, fn); },
    failOn(name, error = new Error(`Invoke of ${name} failed`)) { failures.set(name, error); },
    clearFailures() { failures.clear(); },
    callsTo(name) { return calls.filter((c) => c.name === name); },
    /** Synchronous (RequestResponse) invoke. Returns the handler result. */
    async invokeSync(name, payload) {
      calls.push({ name, type: 'sync', payload: clone(payload) });
      if (failures.has(name)) throw failures.get(name);
      const h = handlers.get(name);
      return h ? clone(await h(clone(payload))) : undefined;
    },
    /** Asynchronous (Event) invoke. Failures reject so callers can test swallowing. */
    async invokeAsync(name, payload) {
      calls.push({ name, type: 'async', payload: clone(payload) });
      if (failures.has(name)) throw failures.get(name);
      return { StatusCode: 202 };
    },
  };
}

/* ------------------------------------------------------------------ */
/* Cognito admin client                                                */
/* ------------------------------------------------------------------ */

function createCognito() {
  const calls = [];
  const groups = new Map(); // username -> Set
  let failAtStep = null;
  return {
    calls,
    groups,
    /** Fail the call whose name equals `step` (for example 'adminAddUserToGroup'). */
    failAt(step, error = new Error(`Cognito ${step} failed`)) { failAtStep = { step, error }; },
    clearFailure() { failAtStep = null; },
    async call(step, params) {
      calls.push({ step, params: clone(params) });
      if (failAtStep && failAtStep.step === step) throw failAtStep.error;
      return {};
    },
    adminAddUserToGroup(p) {
      return this.call('adminAddUserToGroup', p).then(() => {
        if (!groups.has(p.Username)) groups.set(p.Username, new Set());
        groups.get(p.Username).add(p.GroupName);
        return {};
      });
    },
    adminRemoveUserFromGroup(p) {
      return this.call('adminRemoveUserFromGroup', p).then(() => {
        if (groups.has(p.Username)) groups.get(p.Username).delete(p.GroupName);
        return {};
      });
    },
    adminUpdateUserAttributes(p) { return this.call('adminUpdateUserAttributes', p); },
    adminDisableUser(p) { return this.call('adminDisableUser', p); },
    adminEnableUser(p) { return this.call('adminEnableUser', p); },
    adminUserGlobalSignOut(p) { return this.call('adminUserGlobalSignOut', p); },
    stepsCalled() { return calls.map((c) => c.step); },
  };
}

/* ------------------------------------------------------------------ */
/* Kapso (WhatsApp)                                                    */
/* ------------------------------------------------------------------ */

/** Outcomes: 'accepted' -> { ok: true }, 'invalid' -> { invalidNumber: true }, 'error' / 'timeout' -> { error }. */
function createKapso(mode = 'accepted') {
  const calls = [];
  const state = { mode };
  return {
    calls,
    setMode(m) { state.mode = m; },
    async sendVerificationCode(phone, code) { return this.sendTemplate({ to: phone, code }); },
    async sendTemplate(args) {
      calls.push(clone(args));
      switch (state.mode) {
        case 'accepted': return { ok: true };
        case 'invalid': return { invalidNumber: true };
        case 'timeout': return { error: 'timeout' };
        case 'error': return { error: 'kapso_error' };
        default: throw new Error(`Unknown Kapso mode ${state.mode}`);
      }
    },
    async sendText(args) {
      calls.push(clone(args));
      return state.mode === 'accepted' ? { ok: true } : { error: state.mode };
    },
  };
}

/* ------------------------------------------------------------------ */
/* SES                                                                 */
/* ------------------------------------------------------------------ */

function createSes() {
  const sent = [];
  let failing = false;
  return {
    sent,
    setFailing(v = true) { failing = v; },
    async sendEmail(params) {
      if (failing) throw new Error('SES sendEmail failed');
      sent.push(clone(params));
      return { MessageId: `ses-${sent.length}` };
    },
  };
}

/* ------------------------------------------------------------------ */
/* Log capture                                                         */
/* ------------------------------------------------------------------ */

/**
 * Captures console.log/info/warn/error/debug output. Call `restore()` when done.
 * `assertNoLeak(forbidden)` throws when any forbidden string (or RegExp) appears.
 */
function captureLogs() {
  const lines = [];
  const methods = ['log', 'info', 'warn', 'error', 'debug'];
  const originals = {};
  const fmt = (a) => (typeof a === 'string' ? a : a instanceof Error ? `${a.name}: ${a.message}\n${a.stack}` : safeJson(a));
  for (const m of methods) {
    originals[m] = console[m];
    console[m] = (...args) => { lines.push(args.map(fmt).join(' ')); };
  }
  return {
    lines,
    text: () => lines.join('\n'),
    clear() { lines.length = 0; },
    restore() { for (const m of methods) console[m] = originals[m]; },
    /** Returns the forbidden values found in the captured output. */
    leaks(forbidden) {
      const text = lines.join('\n');
      return [].concat(forbidden).filter((f) => (f instanceof RegExp ? f.test(text) : f !== '' && text.includes(f)));
    },
    assertNoLeak(forbidden) {
      const found = this.leaks(forbidden);
      if (found.length) throw new Error(`Log output leaked: ${found.map(String).join(', ')}`);
    },
  };
}

function safeJson(v) {
  try { return JSON.stringify(v); } catch { return String(v); }
}

/* ------------------------------------------------------------------ */
/* Default table schema for the platform                               */
/* ------------------------------------------------------------------ */

const PLATFORM_SCHEMA = {
  cases: { pk: 'caseId', indexes: {
    'status-createdAt-index': { pk: 'status', sk: 'createdAt' },
    'ownerSub-createdAt-index': { pk: 'ownerSub', sk: 'createdAt' },
  } },
  history: { pk: 'caseId', sk: 'ts' },
  sightings: { pk: 'sightingId', indexes: { 'caseId-createdAt-index': { pk: 'caseId', sk: 'createdAt' } } },
  users: { pk: 'userSub', indexes: {
    'email-index': { pk: 'email' },
    'phone-index': { pk: 'phone' },
    'status-createdAt-index': { pk: 'status', sk: 'createdAt' },
  } },
  verifications: { pk: 'userSub', sk: 'purpose' },
  activity: { pk: 'userSub', sk: 'eventKey', indexes: { 'day-eventKey-index': { pk: 'day', sk: 'eventKey' } } },
  'phone-claims': { pk: 'phone' },
};

/** Convenience: a dynamo fake with the seven platform tables. */
function createPlatformDynamo() { return createDynamo(PLATFORM_SCHEMA); }

module.exports = {
  createClock,
  createDynamo,
  createPlatformDynamo,
  PLATFORM_SCHEMA,
  createS3,
  createRekognition,
  createLambda,
  createCognito,
  createKapso,
  createSes,
  captureLogs,
  evalCondition,
  applyUpdate,
  ConditionalCheckFailedException,
  TransactionCanceledException,
};
