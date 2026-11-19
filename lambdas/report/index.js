'use strict';
// Genera el PDF con la ficha del caso y el detalle de avistamientos (JasperReports en la Lambda Java jasper-renderer).
// API: GET /cases/{caseId}/report (Staff o Case_Owner). Cada llamada genera un PDF nuevo en reports/{caseId}.pdf.
// Errores de generación: { error, step, message } con step report_generation_failed o report_store_failed.
const { randomUUID } = require('crypto');
const { GetCommand, QueryCommand } = require('@aws-sdk/lib-dynamodb');
const { doc, T } = require('../shared/db');
const { res, wrap, HttpError } = require('../shared/http');
const { needUser, can, ACTIONS } = require('../shared/auth');
const { presignGet, GET_REPORT_SECONDS } = require('../shared/media');
const { invokeSync } = require('../shared/invoke');
const { buildEvent, recordActivity } = require('../shared/activity');
const { subsToResolve, buildReportPayload } = require('../shared/reportData');
const { safeLog } = require('../shared/log');

const MAX_SIGHTINGS = 100;
const TZ = () => process.env.TZ_NAME || 'America/Guatemala';

// Dependencias externas reemplazables en pruebas.
const deps = { invokeSync, presignGet };

class ReportError extends Error {
  constructor(statusCode, step, message) {
    super(message);
    this.statusCode = statusCode;
    this.step = step;
  }
}

// Avistamientos del caso, más recientes primero, con paginación y tope MAX_SIGHTINGS.
async function loadSightings(caseId) {
  const items = [];
  let key;
  do {
    const out = await doc.send(new QueryCommand({
      TableName: T.sightings, IndexName: 'caseId-createdAt-index', KeyConditionExpression: 'caseId = :c',
      ExpressionAttributeValues: { ':c': caseId }, ScanIndexForward: false, ExclusiveStartKey: key,
    }));
    items.push(...(out.Items || []));
    key = out.LastEvaluatedKey;
  } while (key && items.length < MAX_SIGHTINGS);
  return items.slice(0, MAX_SIGHTINGS);
}

// Perfiles de los reportantes a los que les falta algún dato. Un fallo de lectura no impide el reporte.
async function loadProfiles(sightings) {
  const profiles = {};
  await Promise.all(subsToResolve(sightings).map(async (sub) => {
    try {
      const out = await doc.send(new GetCommand({ TableName: T.users, Key: { userSub: sub } }));
      if (out && out.Item) profiles[sub] = out.Item;
    } catch (err) {
      safeLog('report_profile_read_failed', { name: err && err.name });
    }
  }));
  return profiles;
}

const RENDER_STATUS = { report_store_failed: 502 };

async function generate(c) {
  let sightings;
  let profiles;
  let payload;
  try {
    sightings = await loadSightings(c.caseId);
    profiles = await loadProfiles(sightings);
    payload = buildReportPayload({
      caseItem: c, sightings, profiles, tz: TZ(),
      portalUrl: process.env.PORTAL_URL, publicContact: process.env.PUBLIC_CONTACT,
    });
  } catch {
    throw new ReportError(500, 'report_generation_failed', 'No se pudieron reunir los datos del reporte');
  }
  const fn = process.env.FN_REPORT_RENDERER;
  if (!fn) throw new ReportError(500, 'report_generation_failed', 'Generador de reportes no configurado');
  let out;
  try {
    out = await deps.invokeSync(fn, payload);
  } catch {
    throw new ReportError(500, 'report_generation_failed', 'No se pudo generar el PDF del reporte');
  }
  if (!out || out.error || out.reportKey !== payload.outputKey) {
    const step = out && out.step;
    throw new ReportError(RENDER_STATUS[step] || 500, step === 'report_store_failed' ? step : 'report_generation_failed',
      step === 'report_store_failed' ? 'No se pudo guardar el reporte' : 'No se pudo generar el PDF del reporte');
  }
  let reportUrl;
  try {
    reportUrl = await deps.presignGet(out.reportKey, GET_REPORT_SECONDS);
  } catch {
    throw new ReportError(500, 'report_generation_failed', 'No se pudo firmar la URL del reporte');
  }
  return {
    reportKey: out.reportKey, reportUrl, expiresInSeconds: GET_REPORT_SECONDS,
    sightingsCount: sightings.length, pages: out.pages, warnings: out.warnings || 0,
  };
}

// Orden: 404, 403 (ni Staff ni dueño), luego generación. Devuelve { ok, body } o { ok: false, statusCode, body }.
async function run(user, caseId) {
  const out = await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }));
  const c = out && out.Item;
  if (!c) throw new HttpError(404, 'Caso no encontrado');
  if (!can(user, ACTIONS.REPORT, c)) throw new HttpError(403, 'No tiene acceso a este caso');
  const event = (result) => recordActivity(buildEvent('REPORT_GENERATED', user.sub, { caseId, result }, Date.now(), randomUUID()));
  try {
    const body = await generate(c);
    await event('success');
    return { ok: true, body };
  } catch (err) {
    await event('failed');
    const known = err instanceof ReportError;
    const step = (known && err.step) || 'report_generation_failed';
    const message = (known && err.message) || 'No se pudo generar el reporte';
    return { ok: false, statusCode: (known && err.statusCode) || 500, body: { error: message, step, message } };
  }
}

exports.handler = wrap(async (event) => {
  if (event.httpMethod !== 'GET') throw new HttpError(405, 'Método no permitido');
  const user = needUser(event);
  const r = await run(user, event.pathParameters && event.pathParameters.caseId);
  return res(r.ok ? 200 : r.statusCode, r.body);
});
exports._internal = { run, generate, loadSightings, deps, MAX_SIGHTINGS };
