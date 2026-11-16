'use strict';
const { randomUUID } = require('crypto');
const { PutCommand, GetCommand, QueryCommand } = require('@aws-sdk/lib-dynamodb');
const { HeadObjectCommand } = require('@aws-sdk/client-s3');
const { RekognitionClient, CompareFacesCommand } = require('@aws-sdk/client-rekognition');
const { doc, T } = require('./shared/db');
const { res, parseBody, wrap, HttpError } = require('./shared/http');
const { needUser, isStaff } = require('./shared/auth');
const { validateSighting } = require('./shared/validate');
const { s3, BUCKET, presignUpload, presignGet, isVideoKey, UPLOAD_SIGHTINGS_SECONDS, GET_PUBLIC_SECONDS } = require('./shared/media');
const { computeMatch, resolveThreshold } = require('./shared/match');
const { buildEvent, recordActivity } = require('./shared/activity');
const { invokeAsync } = require('./shared/invoke');

const rek = new RekognitionClient({});
const THRESHOLD = resolveThreshold(process.env);

async function loadCase(caseId) {
  const { Item } = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  if (!Item) throw new HttpError(404, 'Caso no encontrado');
  return Item;
}

// Compara cada imagen del avistamiento con la foto principal del caso (Rekognition) y calcula el puntaje con computeMatch.
async function scoreMedia(caseItem, keys, threshold) {
  const source = caseItem.media && caseItem.media.mainPhotoKey;
  const items = [];
  for (const key of keys) {
    const type = isVideoKey(key) ? 'video' : 'image';
    if (!source) { items.push({ mediaId: key, type, noMainPhoto: true }); continue; }
    if (type === 'video') { items.push({ mediaId: key, type }); continue; }
    try {
      const r = await rek.send(new CompareFacesCommand({
        SourceImage: { S3Object: { Bucket: BUCKET, Name: source } },
        TargetImage: { S3Object: { Bucket: BUCKET, Name: key } },
        SimilarityThreshold: 0, QualityFilter: 'AUTO',
      }));
      const sims = (r.FaceMatches || []).map((m) => m.Similarity);
      items.push(sims.length ? { mediaId: key, type, similarity: Math.max(...sims) } : { mediaId: key, type, noFace: true });
    } catch (err) {
      if (err.name === 'InvalidParameterException') items.push({ mediaId: key, type, noFace: true });
      else { console.error('Rekognition', err.name); items.push({ mediaId: key, type, error: true }); }
    }
  }
  return computeMatch(items, threshold);
}
const routes = {
  'POST /sightings/media-upload-url': async (e) => {
    const user = needUser(e);
    const b = parseBody(e);
    return res(200, await presignUpload(`sightings/pending/${user.sub}`, b.contentType, true, UPLOAD_SIGHTINGS_SECONDS));
  },

  'POST /cases/{caseId}/sightings': async (e) => {
    const user = needUser(e);
    const caseItem = await loadCase(e.pathParameters.caseId);
    const data = validateSighting(parseBody(e), user.sub);
    for (const key of data.mediaKeys) {
      try { await s3.send(new HeadObjectCommand({ Bucket: BUCKET, Key: key })); }
      catch { throw new HttpError(400, 'Validación fallida', [`El archivo no existe en S3: ${key}`]); }
    }
    const match = await scoreMedia(caseItem, data.mediaKeys, THRESHOLD);
    const item = {
      sightingId: randomUUID(), caseId: caseItem.caseId, reporterSub: user.sub, createdAt: new Date().toISOString(),
      ...data, matchScore: match.matchScore, matchDetails: match.analysis, matchThreshold: match.threshold,
      likelyMatch: match.likelyMatch,
    };
    await doc.send(new PutCommand({ TableName: T.sightings, Item: item }));
    await invokeAsync(process.env.FN_NOTIFIER, { type: 'SIGHTING_REPORTED', caseId: caseItem.caseId, sightingId: item.sightingId });
    await recordActivity(buildEvent('SIGHTING_REPORTED', user.sub, { caseId: caseItem.caseId, sightingId: item.sightingId }, Date.now(), randomUUID()));
    return res(201, item);
  },

  'GET /cases/{caseId}/sightings': async (e) => {
    const user = needUser(e);
    const caseItem = await loadCase(e.pathParameters.caseId);
    if (!isStaff(user) && caseItem.ownerSub !== user.sub) throw new HttpError(403, 'No tiene acceso a este caso');
    const out = await doc.send(new QueryCommand({
      TableName: T.sightings, IndexName: 'caseId-createdAt-index', KeyConditionExpression: 'caseId = :c',
      ExpressionAttributeValues: { ':c': caseItem.caseId }, ScanIndexForward: false, Limit: 100,
    }));
    const items = await Promise.all(out.Items.map(async (s) => ({ ...s, mediaUrls: await Promise.all(s.mediaKeys.map((k) => presignGet(k, GET_PUBLIC_SECONDS))) })));
    return res(200, { caseId: caseItem.caseId, items, count: items.length });
  },
};

exports.handler = wrap(async (event) => {
  const route = routes[`${event.httpMethod} ${event.resource}`];
  if (!route) throw new HttpError(404, 'Ruta no encontrada');
  return route(event);
});
