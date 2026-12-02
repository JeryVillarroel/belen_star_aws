'use strict';
const { randomUUID } = require('crypto');
const { PutCommand, GetCommand, UpdateCommand, QueryCommand } = require('@aws-sdk/lib-dynamodb');
const { HeadObjectCommand, DeleteObjectCommand } = require('@aws-sdk/client-s3');
const { RekognitionClient, IndexFacesCommand, DeleteFacesCommand } = require('@aws-sdk/client-rekognition');
const { doc, T, transactWrite } = require('./shared/db');
const { res, parseBody, wrap, HttpError } = require('./shared/http');
const { GROUPS, ACTIONS, needUser, needGroup, isStaff, can } = require('./shared/auth');
const { decideCaseToken } = require('./shared/verification');
const { buildEvent, recordActivity } = require('./shared/activity');
const { decideUpdate, mergeCaseUpdate, changedFields } = require('./shared/caseUpdate');
const { safeLog } = require('./shared/log');
const { validateCase, validateStatusChange, STATUSES, isCountryCode } = require('./shared/validate');
const { orderPublic, PUBLIC_STATUSES } = require('./shared/geo');
const { s3, BUCKET, presignUpload, presignGet, GET_PUBLIC_SECONDS, UPLOAD_CASES_SECONDS } = require('./shared/media');
const { invokeAsync } = require('./shared/invoke');
const { resolveLang } = require('./shared/i18n');
const { SIGHTING_SCAN_BOUND, listScope, attachPhotoUrls, attachSightingSummaries } = require('./shared/caseList');

const rek = new RekognitionClient({});
const COLLECTION = process.env.REKOGNITION_COLLECTION;
const now = () => new Date().toISOString();
const MAX_UPLOAD_BYTES = 10485760;
const MAX_SECONDARY = 10;
const INDEX_TIMEOUT_MS = 10000;

async function loadCase(caseId) {
  const { Item } = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  if (!Item) throw new HttpError(404, 'Caso no encontrado');
  return Item;
}

function assertAccess(user, item) {
  if (!isStaff(user) && item.ownerSub !== user.sub) throw new HttpError(403, 'No tiene acceso a este caso');
}

function assertRead(user, item) {
  if (!can(user, ACTIONS.READ_CASE, item)) throw new HttpError(403, 'No tiene acceso a este caso');
}

const byCreatedDesc = (a, b) => (a.createdAt < b.createdAt ? 1 : a.createdAt > b.createdAt ? -1 : 0);

async function queryAll(params) {
  const items = [];
  let key;
  do {
    const out = await doc.send(new QueryCommand({ ...params, ExclusiveStartKey: key }));
    items.push(...(out.Items || []));
    key = out.LastEvaluatedKey;
  } while (key);
  return items;
}

// Los `limit` más recientes de un índice (orden descendente), paginando hasta reunirlos.
async function queryTop(params, limit, status) {
  const items = [];
  let key;
  do {
    const p = { TableName: T.cases, ScanIndexForward: false, ExclusiveStartKey: key, ...params };
    if (status) { p.FilterExpression = '#st = :st'; p.ExpressionAttributeNames = { ...(p.ExpressionAttributeNames || {}), '#st': 'status' }; p.ExpressionAttributeValues = { ...p.ExpressionAttributeValues, ':st': status }; }
    const out = await doc.send(new QueryCommand(p));
    items.push(...(out.Items || []));
    key = out.LastEvaluatedKey;
  } while (key && items.length < limit);
  return items.slice(0, limit);
}

// Avistamientos recientes de un caso (solo likelyMatch), acotados a SIGHTING_SCAN_BOUND.
async function fetchRecentSightings(caseId) {
  const out = await doc.send(new QueryCommand({
    TableName: T.sightings, IndexName: 'caseId-createdAt-index',
    KeyConditionExpression: 'caseId = :c', ExpressionAttributeValues: { ':c': caseId },
    ProjectionExpression: 'likelyMatch', ScanIndexForward: false, Limit: SIGHTING_SCAN_BOUND,
  }));
  return out.Items || [];
}

async function addHistory(caseId, entry) {
  await doc.send(new PutCommand({ TableName: T.history, Item: { caseId, ts: now(), ...entry } }));
}

const routes = {
  // ---- Crear caso (solo Denunciante con Case_Token de WhatsApp de un solo uso)
  // Orden: guard (401, USER_DISABLED, WHATSAPP_NOT_VERIFIED) -> 403 grupo -> 403 CASE_TOKEN_REQUIRED
  // -> 403 CASE_TOKEN_INVALID -> 400 payload (token sin consumir).
  'POST /cases': async (e, _ctx, auth) => {
    const user = needUser(e);
    if (!can(user, ACTIONS.CREATE_CASE)) throw new HttpError(403, 'Perfil sin permisos para esta acción');
    const profile = { ...((auth && auth.profile) || (e.guard && e.guard.profile) || {}), userSub: user.sub };

    const body = e.body ? parseBody(e) : {};
    // caseToken y lang nunca se almacenan, devuelven ni registran; lang solo viaja a la publicación automática.
    const { caseToken, lang, ...payload } = body;
    if (caseToken === undefined || caseToken === null || caseToken === '') {
      throw new HttpError(403, 'Se requiere un Case_Token', [], { code: 'CASE_TOKEN_REQUIRED' });
    }
    const secret = process.env.VERIFICATION_HMAC_SECRET;
    if (!secret) { safeLog('cases_missing_hmac_secret', {}); throw new HttpError(500, 'Error interno'); }
    const { Item: record } = await doc.send(new GetCommand({
      TableName: T.verifications, Key: { userSub: user.sub, purpose: 'CASE_CREATION' },
    }));
    const decision = decideCaseToken(record, profile, caseToken, Date.now(), secret);
    if (!decision.allowed) throw new HttpError(403, 'Case_Token inválido', [], { code: decision.code });

    const data = validateCase(payload);
    const ts = now();
    const item = {
      caseId: randomUUID(), status: 'ACTIVO', ownerSub: user.sub, createdAt: ts, updatedAt: ts,
      ...data, media: { mainPhotoKey: null, secondaryKeys: [] }, publishResults: {},
    };
    // Flag derivado solo del token, el perfil y el teléfono del denunciante.
    item.legal = {
      ...item.legal,
      complainantWhatsappVerified: record.tokenPhone === profile.phone && profile.whatsappVerified === true
        && data.complainant.phone === profile.phone,
    };

    try {
      await transactWrite([
        { Put: { TableName: T.cases, Item: item, ConditionExpression: 'attribute_not_exists(caseId)' } },
        {
          Update: {
            TableName: T.verifications, Key: { userSub: user.sub, purpose: 'CASE_CREATION' },
            UpdateExpression: 'SET tokenUsedAt = :now',
            ConditionExpression: 'tokenHash = :hash AND attribute_not_exists(tokenUsedAt) AND tokenExpiresAt > :now',
            ExpressionAttributeValues: { ':now': ts, ':hash': record.tokenHash },
          },
        },
      ]);
    } catch (err) {
      if (err && err.name === 'TransactionCanceledException') {
        const reasons = err.CancellationReasons || [];
        if (reasons[1] && reasons[1].Code === 'ConditionalCheckFailed') {
          throw new HttpError(403, 'Case_Token inválido', [], { code: 'CASE_TOKEN_INVALID' });
        }
        if (reasons[0] && reasons[0].Code === 'ConditionalCheckFailed') {
          throw new HttpError(409, 'El identificador del caso ya existe');
        }
      }
      throw err;
    }

    // Efectos posteriores: los fallos se registran y no cambian el 201.
    const after = async (name, fn) => { try { await fn(); } catch (err) { safeLog(name, { name: err && err.name }); } };
    await after('case_history_failed', () => addHistory(item.caseId, { type: 'CREATED', toStatus: 'ACTIVO', by: user.sub }));
    await after('case_notifier_failed', () => invokeAsync(process.env.FN_NOTIFIER, { type: 'CASE_CREATED', caseId: item.caseId }));
    if (process.env.AUTO_PUBLISH === 'true') {
      await after('case_autopublish_failed', () => invokeAsync(process.env.FN_PUBLISHER, {
        caseId: item.caseId, internal: true, ownerSub: user.sub, actingSub: user.sub,
        channels: ['facebook', 'whatsapp', 'tiktok'], lang: resolveLang(lang),
      }));
    }
    await after('case_activity_failed', () => recordActivity(buildEvent('CASE_CREATED', user.sub, { caseId: item.caseId }, Date.now(), randomUUID())));
    return res(201, item);
  },

  // ---- Listar casos: Staff y Reportador ven todos, Denunciante solo los suyos; más recientes primero
  'GET /cases': async (e) => {
    const user = needUser(e);
    if (!can(user, ACTIONS.READ_CASE)) throw new HttpError(403, 'Perfil sin permisos para esta acción');
    const q = e.queryStringParameters || {};
    let limit = 50;
    if (q.limit !== undefined) {
      if (!/^\d+$/.test(String(q.limit)) || Number(q.limit) < 1 || Number(q.limit) > 100) throw new HttpError(400, 'limit inválido', ['limit debe ser un entero de 1 a 100']);
      limit = Number(q.limit);
    }
    if (q.status !== undefined && !STATUSES.includes(q.status)) throw new HttpError(400, 'status inválido', [`status debe ser uno de ${STATUSES.join(', ')}`]);
    const ownOnly = listScope(user) === 'own';
    let items;
    if (ownOnly) {
      items = await queryTop({ IndexName: 'ownerSub-createdAt-index', KeyConditionExpression: 'ownerSub = :o', ExpressionAttributeValues: { ':o': user.sub } }, limit, q.status);
    } else {
      const statuses = q.status ? [q.status] : STATUSES;
      const lists = await Promise.all(statuses.map((s) => queryTop({
        IndexName: 'status-createdAt-index', KeyConditionExpression: '#s = :s',
        ExpressionAttributeNames: { '#s': 'status' }, ExpressionAttributeValues: { ':s': s },
      }, limit)));
      items = lists.flat();
    }
    items.sort(byCreatedDesc);
    items = items.slice(0, limit);
    items = await attachPhotoUrls(items, (k) => presignGet(k));
    if (isStaff(user)) items = await attachSightingSummaries(items, fetchRecentSightings);
    return res(200, { items, count: items.length });
  },

  // ---- Detalle del caso
  'GET /cases/{caseId}': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertRead(user, item);
    const media = item.media || {};
    return res(200, { ...item, mainPhotoUrl: media.mainPhotoKey ? await presignGet(media.mainPhotoKey) : null });
  },
  // ---- Actualizar datos del caso (solo el propietario). Orden: 401, 404, 403, 409, 400.
  'PUT /cases/{caseId}': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    const decision = decideUpdate(user, item);
    if (!decision.ok) throw new HttpError(decision.code, decision.error);
    const data = validateCase(parseBody(e));
    // Keep the stored country when the update does not send a valid one.
    if (data.country === undefined && item.country !== undefined) data.country = item.country;
    const merged = { ...mergeCaseUpdate(item, data), updatedAt: now() };
    try {
      await doc.send(new PutCommand({
        TableName: T.cases, Item: merged,
        ConditionExpression: 'ownerSub = :o AND #s <> :f AND #s <> :c',
        ExpressionAttributeNames: { '#s': 'status' },
        ExpressionAttributeValues: { ':o': user.sub, ':f': 'ENCONTRADO', ':c': 'CERRADO' },
      }));
    } catch (err) {
      if (err && err.name === 'ConditionalCheckFailedException') throw new HttpError(409, 'El caso cambió de estado; no se puede modificar');
      throw err;
    }
    try {
      await addHistory(item.caseId, { type: 'CASE_UPDATED', by: user.sub, changedFields: changedFields(item, merged) });
    } catch (err) { safeLog('case_update_history_failed', { name: err && err.name }); }
    return res(200, merged);
  },

  // ---- Cambiar estado (Administrador, Policia o Denunciante dueño del caso)
  'PUT /cases/{caseId}/status': async (e) => {
    const user = needUser(e);
    const isOwnerComplainant = (item) => user.groups.includes(GROUPS.COMPLAINANT) && !!item.ownerSub && item.ownerSub === user.sub;
    // Reportador (u otros perfiles sin grupo habilitado) quedan fuera antes de leer el caso.
    if (!isStaff(user) && !user.groups.includes(GROUPS.COMPLAINANT)) throw new HttpError(403, 'Perfil sin permisos para esta acción');
    const item = await loadCase(e.pathParameters.caseId);
    if (!isStaff(user) && !isOwnerComplainant(item)) throw new HttpError(403, 'No tiene acceso a este caso');
    const { status, note } = validateStatusChange(parseBody(e));
    // Mismo estado: 200 sin cambios, sin historial ni notificación.
    if (item.status === status) return res(200, item);

    const ts = now();
    let updated;
    try {
      const out = await doc.send(new UpdateCommand({
        TableName: T.cases, Key: { caseId: item.caseId },
        UpdateExpression: 'SET #s = :s, updatedAt = :u', ExpressionAttributeNames: { '#s': 'status' },
        ConditionExpression: '#s = :prev', ExpressionAttributeValues: { ':s': status, ':u': ts, ':prev': item.status },
        ReturnValues: 'ALL_NEW',
      }));
      updated = out.Attributes;
    } catch (err) {
      if (err && err.name === 'ConditionalCheckFailedException') throw new HttpError(409, 'El estado del caso cambió; reintente');
      throw err;
    }

    // Efectos posteriores: los fallos se registran y no cambian el 200.
    const after = async (name, fn) => { try { await fn(); } catch (err) { safeLog(name, { name: err && err.name }); } };
    await after('status_history_failed', () => addHistory(item.caseId, {
      type: 'STATUS_CHANGED', fromStatus: item.status, toStatus: status, note: note || '', by: user.sub,
    }));
    await after('status_notifier_failed', () => invokeAsync(process.env.FN_NOTIFIER, { type: 'STATUS_CHANGED', caseId: item.caseId, note: note || '' }));
    await after('status_activity_failed', () => recordActivity(buildEvent('STATUS_CHANGED', user.sub, {
      caseId: item.caseId, fromStatus: item.status, toStatus: status,
    }, Date.now(), randomUUID())));
    return res(200, updated);
  },

  // ---- Historial (ascendente por ts)
  'GET /cases/{caseId}/history': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertRead(user, item);
    const history = await queryAll({ TableName: T.history, KeyConditionExpression: 'caseId = :c', ExpressionAttributeValues: { ':c': item.caseId }, ScanIndexForward: true });
    history.sort((x, y) => (x.ts < y.ts ? -1 : x.ts > y.ts ? 1 : 0));
    return res(200, { caseId: item.caseId, currentStatus: item.status, history });
  },

  // ---- URL prefirmada para subir multimedia del caso (JPEG/PNG, 1 a 10 MB, 300 s)
  'POST /cases/{caseId}/media-upload-url': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertAccess(user, item);
    const b = parseBody(e);
    if (!['main', 'secondary'].includes(b.kind)) throw new HttpError(400, 'Validación fallida', ['kind debe ser main o secondary']);
    const errors = [];
    if (!['image/jpeg', 'image/png'].includes(b.contentType)) errors.push('contentType debe ser image/jpeg o image/png');
    if (!Number.isInteger(b.size) || b.size < 1 || b.size > MAX_UPLOAD_BYTES) errors.push(`size debe ser un entero de 1 a ${MAX_UPLOAD_BYTES} bytes`);
    if (errors.length) throw new HttpError(400, 'Validación fallida', errors);
    return res(200, await presignUpload(`cases/${item.caseId}/${b.kind}`, b.contentType, false, UPLOAD_CASES_SECONDS, b.size));
  },

  // ---- Confirmar multimedia subida (indexa el rostro si es la foto principal)
  'POST /cases/{caseId}/media': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertAccess(user, item);
    const b = parseBody(e);
    const kind = b.kind;
    if (!['main', 'secondary'].includes(kind)) throw new HttpError(400, 'Validación fallida', ['kind debe ser main o secondary']);
    // main: una `key`; secondary: `keys` (1 a 10) o una `key`.
    let keys = kind === 'secondary' && Array.isArray(b.keys) ? b.keys : [b.key];
    if (keys.length < 1 || keys.length > MAX_SECONDARY) throw new HttpError(400, 'Validación fallida', [`keys debe tener de 1 a ${MAX_SECONDARY} elementos`]);
    const prefix = `cases/${item.caseId}/${kind}/`;
    if (!keys.every((k) => typeof k === 'string' && k.startsWith(prefix) && k.length > prefix.length && !k.includes('..'))) {
      throw new HttpError(400, 'key inválida', [`las keys deben comenzar con ${prefix}`]);
    }
    keys = [...new Set(keys)];
    for (const k of keys) {
      try { await s3.send(new HeadObjectCommand({ Bucket: BUCKET, Key: k })); } catch (err) {
        if (err && (err.name === 'NotFound' || err.name === 'NoSuchKey' || (err.$metadata && err.$metadata.httpStatusCode === 404))) {
          throw new HttpError(404, 'El archivo no existe; suba primero con la URL prefirmada');
        }
        throw err;
      }
    }

    const ts = now();
    let recorded;
    if (kind === 'main') {
      const key = keys[0];
      const faceId = await indexFace(item.caseId, key);
      const previousFaceId = item.media && item.media.faceId;
      try {
        // Clave y faceId se registran juntos en una sola escritura.
        await doc.send(new UpdateCommand({
          TableName: T.cases, Key: { caseId: item.caseId },
          UpdateExpression: 'SET media.mainPhotoKey = :k, media.faceId = :f, updatedAt = :u',
          ExpressionAttributeValues: { ':k': key, ':f': faceId, ':u': ts },
        }));
      } catch (err) { await deleteFaces([faceId]); throw err; }
      if (previousFaceId && previousFaceId !== faceId) await deleteFaces([previousFaceId]);
      recorded = { key, mainPhotoKey: key, faceIndexed: true };
    } else {
      let out;
      try {
        out = await doc.send(new UpdateCommand({
          TableName: T.cases, Key: { caseId: item.caseId },
          UpdateExpression: 'SET media.secondaryKeys = list_append(if_not_exists(media.secondaryKeys, :e), :k), updatedAt = :u',
          ConditionExpression: 'attribute_not_exists(media.secondaryKeys) OR size(media.secondaryKeys) <= :max',
          ExpressionAttributeValues: { ':e': [], ':k': keys, ':u': ts, ':max': MAX_SECONDARY - keys.length },
          ReturnValues: 'ALL_NEW',
        }));
      } catch (err) {
        if (err && err.name === 'ConditionalCheckFailedException') throw new HttpError(400, 'Validación fallida', [`el caso admite como máximo ${MAX_SECONDARY} archivos secundarios`]);
        throw err;
      }
      recorded = { keys, secondaryKeys: out.Attributes.media.secondaryKeys };
    }
    try {
      await addHistory(item.caseId, { type: 'MEDIA_ADDED', note: `${kind}: ${keys.join(', ')}`, by: user.sub });
    } catch (err) { safeLog('media_history_failed', { name: err && err.name }); }
    return res(200, { caseId: item.caseId, kind, ...recorded });
  },

  // ---- Multimedia registrada del caso con URLs firmadas (Staff o propietario)
  'GET /cases/{caseId}/media': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertAccess(user, item);
    const media = item.media || {};
    const signed = async (key) => ({ key, url: await presignGet(key) });
    return res(200, {
      caseId: item.caseId,
      main: media.mainPhotoKey ? await signed(media.mainPhotoKey) : null,
      secondary: await Promise.all((media.secondaryKeys || []).map(signed)),
    });
  },

  // ---- Eliminar una foto registrada: DELETE /cases/{caseId}/media?key=... (Staff o propietario)
  // La foto principal también se quita de la colección de Rekognition.
  'DELETE /cases/{caseId}/media': async (e) => {
    const user = needUser(e);
    const item = await loadCase(e.pathParameters.caseId);
    assertAccess(user, item);
    const key = e.queryStringParameters && e.queryStringParameters.key;
    if (typeof key !== 'string' || !key) throw new HttpError(400, 'Validación fallida', ['key es obligatoria']);
    const media = item.media || {};
    const secondary = media.secondaryKeys || [];
    const isMain = media.mainPhotoKey === key;
    if (!isMain && !secondary.includes(key)) throw new HttpError(404, 'El archivo no pertenece al caso');

    const ts = now();
    try {
      if (isMain) {
        await doc.send(new UpdateCommand({
          TableName: T.cases, Key: { caseId: item.caseId },
          UpdateExpression: 'SET media.mainPhotoKey = :n, updatedAt = :u REMOVE media.faceId',
          ConditionExpression: 'media.mainPhotoKey = :k',
          ExpressionAttributeValues: { ':n': null, ':u': ts, ':k': key },
        }));
      } else {
        // La lista completa como condición evita perder cambios concurrentes.
        await doc.send(new UpdateCommand({
          TableName: T.cases, Key: { caseId: item.caseId },
          UpdateExpression: 'SET media.secondaryKeys = :l, updatedAt = :u',
          ConditionExpression: 'media.secondaryKeys = :prev',
          ExpressionAttributeValues: { ':l': secondary.filter((k) => k !== key), ':u': ts, ':prev': secondary },
        }));
      }
    } catch (err) {
      if (err && err.name === 'ConditionalCheckFailedException') throw new HttpError(409, 'La multimedia del caso cambió; recargue e intente de nuevo');
      throw err;
    }
    if (isMain && media.faceId) await deleteFaces([media.faceId]);
    try { await s3.send(new DeleteObjectCommand({ Bucket: BUCKET, Key: key })); } catch (err) { safeLog('media_delete_object_failed', { name: err && err.name }); }
    try {
      await addHistory(item.caseId, { type: 'MEDIA_REMOVED', note: `${isMain ? 'main' : 'secondary'}: ${key}`, by: user.sub });
    } catch (err) { safeLog('media_history_failed', { name: err && err.name }); }
    return res(200, { caseId: item.caseId, kind: isMain ? 'main' : 'secondary', key });
  },

  // ---- Portal público (sin autenticación): ACTIVO y EN_INVESTIGACION por cercanía
  'GET /public/cases': async (e) => {
    const q = e.queryStringParameters || {};
    const has = (v) => v !== undefined && v !== null;
    if (has(q.lat) !== has(q.lon)) throw new HttpError(400, 'lat y lon deben enviarse juntos', ['lat y lon son requeridos juntos']);
    const num = (v) => (typeof v === 'number' ? v : (/^\s*[-+]?(\d+\.?\d*|\.\d+)\s*$/.test(String(v)) ? Number(v) : NaN));
    let ref = null;
    if (has(q.lat)) {
      const lat = num(q.lat), lon = num(q.lon);
      if (!(lat >= -90 && lat <= 90)) throw new HttpError(400, 'lat inválido', ['lat debe estar entre -90 y 90']);
      if (!(lon >= -180 && lon <= 180)) throw new HttpError(400, 'lon inválido', ['lon debe estar entre -180 y 180']);
      ref = { lat, lon };
    }
    let limit = 20;
    if (has(q.limit)) {
      if (!/^\d+$/.test(String(q.limit)) || Number(q.limit) < 1 || Number(q.limit) > 50) throw new HttpError(400, 'limit inválido', ['limit debe ser un entero de 1 a 50']);
      limit = Number(q.limit);
    }
    let country;
    if (has(q.country)) {
      country = String(q.country).toUpperCase();
      if (!isCountryCode(country)) throw new HttpError(400, 'country inválido', ['country debe ser un código de país de 2 letras (ISO 3166-1 alpha-2)']);
    }
    const lists = await Promise.all(PUBLIC_STATUSES.map((s) => queryAll({
      TableName: T.cases, IndexName: 'status-createdAt-index', KeyConditionExpression: '#s = :s',
      ExpressionAttributeNames: { '#s': 'status' }, ExpressionAttributeValues: { ':s': s }, ScanIndexForward: false,
    })));
    const top = orderPublic(lists.flat(), ref, limit, country);
    const items = await Promise.all(top.map(async ({ photoKey, createdAt, ...item }) => ({
      ...item, photoUrl: photoKey ? await presignGet(photoKey, GET_PUBLIC_SECONDS) : null,
    })));
    return res(200, { items, count: items.length });
  },
};
async function deleteFaces(faceIds) {
  try { await rek.send(new DeleteFacesCommand({ CollectionId: COLLECTION, FaceIds: faceIds })); } catch (err) { safeLog('face_cleanup_failed', { name: err && err.name }); }
}

// Indexa el rostro dentro de INDEX_TIMEOUT_MS. La colección se crea en el despliegue.
// Sin rostro, o con tiempo agotado, lanza error; un faceId tardío se elimina de la colección.
async function indexFace(caseId, key) {
  if (!COLLECTION) { safeLog('cases_missing_collection', {}); throw new HttpError(500, 'Error interno'); }
  const ac = new AbortController();
  const call = rek.send(new IndexFacesCommand({
    CollectionId: COLLECTION, ExternalImageId: caseId, MaxFaces: 1, QualityFilter: 'AUTO',
    Image: { S3Object: { Bucket: BUCKET, Name: key } },
  }), { abortSignal: ac.signal });
  let timer;
  const TIMEOUT = Symbol('timeout');
  const timeout = new Promise((resolve) => { timer = setTimeout(() => resolve(TIMEOUT), INDEX_TIMEOUT_MS); });
  let r;
  try {
    r = await Promise.race([call, timeout]);
  } catch (err) {
    if (err && err.name === 'InvalidParameterException') throw new HttpError(422, 'No se detectó un rostro utilizable en la foto principal');
    throw err;
  } finally { clearTimeout(timer); }
  if (r === TIMEOUT) {
    ac.abort();
    call.then((late) => {
      const ids = ((late && late.FaceRecords) || []).map((f) => f.Face.FaceId);
      return ids.length ? deleteFaces(ids) : undefined;
    }).catch(() => {});
    throw new HttpError(504, 'No se completó la indexación del rostro a tiempo', [], { code: 'FACE_INDEXING_TIMEOUT' });
  }
  const faceId = r.FaceRecords && r.FaceRecords[0] && r.FaceRecords[0].Face.FaceId;
  if (!faceId) throw new HttpError(422, 'No se detectó un rostro utilizable en la foto principal');
  return faceId;
}

exports.handler = wrap(async (event, context, auth) => {
  const route = routes[`${event.httpMethod} ${event.resource}`];
  if (!route) throw new HttpError(404, 'Ruta no encontrada');
  return route(event, context, auth);
});
