'use strict';

const DAY_MS = 86400000;
const MAX_DAYS = 92;
const DEFAULT_DAYS = 30;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

const PUBLISH_CHANNELS = ['facebook', 'whatsapp', 'tiktok'];
const PUBLISH_RESULTS = ['success', 'failed', 'not_configured'];
const NOTIFY_CHANNELS = ['email', 'whatsapp'];
const NOTIFY_RESULTS = ['sent', 'failed', 'skipped'];
const POSTER_RESULTS = ['success', 'failed'];
const REPORT_RESULTS = ['success', 'failed'];

function isValidDate(s) {
  if (typeof s !== 'string' || !DATE_RE.test(s)) return false;
  const d = new Date(`${s}T00:00:00.000Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
}

const dayMs = (s) => Date.parse(`${s}T00:00:00.000Z`);
const isoDay = (ms) => new Date(ms).toISOString().slice(0, 10);

// Returns { ok: true, from, to } or { ok: false, parameter, message }.
// `today` is a YYYY-MM-DD string, a Date or a timestamp.
function resolveRange(from, to, today) {
  const hasFrom = from !== undefined && from !== null && from !== '';
  const hasTo = to !== undefined && to !== null && to !== '';
  if (hasFrom && !isValidDate(from)) {
    return { ok: false, parameter: 'from', message: 'from debe ser una fecha válida YYYY-MM-DD' };
  }
  if (hasTo && !isValidDate(to)) {
    return { ok: false, parameter: 'to', message: 'to debe ser una fecha válida YYYY-MM-DD' };
  }
  const todayStr = typeof today === 'string' && isValidDate(today)
    ? today
    : isoDay(today === undefined ? Date.now() : new Date(today).getTime());
  const end = hasTo ? to : todayStr;
  const start = hasFrom ? from : isoDay(dayMs(end) - (DEFAULT_DAYS - 1) * DAY_MS);
  if (dayMs(start) > dayMs(end)) {
    return { ok: false, parameter: 'from', message: 'from no puede ser posterior a to' };
  }
  const days = Math.round((dayMs(end) - dayMs(start)) / DAY_MS) + 1;
  if (days > MAX_DAYS) {
    return { ok: false, parameter: hasFrom ? 'from' : 'to', message: `El rango no puede superar ${MAX_DAYS} días` };
  }
  return { ok: true, from: start, to: end };
}

// Inclusive eventKey bounds (for BETWEEN) covering every key whose UTC day is in [from, to].
function eventKeyBounds(from, to) {
  return { start: from, end: `${to}T23:59:59.999Z#\uffff` };
}

function zeroMap(keys) {
  const o = {};
  for (const k of keys) o[k] = 0;
  return o;
}

function emptyStats(from, to) {
  return {
    from,
    to,
    casesCreated: 0,
    statusChanges: 0,
    publishAttempts: {
      total: 0,
      byChannel: zeroMap(PUBLISH_CHANNELS),
      byResult: zeroMap(PUBLISH_RESULTS),
    },
    sightingsReported: 0,
    notifications: {
      byChannel: zeroMap(NOTIFY_CHANNELS),
      byResult: zeroMap(NOTIFY_RESULTS),
    },
    posterGenerations: { byResult: zeroMap(POSTER_RESULTS) },
    reportGenerations: { byResult: zeroMap(REPORT_RESULTS) },
  };
}

function bump(map, key) {
  if (Object.prototype.hasOwnProperty.call(map, key)) map[key] += 1;
}

// Counts events whose day is within [from, to]. ADMIN_USER_STATUS_CHANGED is never counted.
function aggregate(events, from, to) {
  const s = emptyStats(from, to);
  for (const e of events || []) {
    if (!e || typeof e.day !== 'string' || e.day < from || e.day > to) continue;
    switch (e.eventType) {
      case 'CASE_CREATED':
        s.casesCreated += 1;
        break;
      case 'STATUS_CHANGED':
        s.statusChanges += 1;
        break;
      case 'PUBLISH_ATTEMPT':
        s.publishAttempts.total += 1;
        bump(s.publishAttempts.byChannel, e.channel);
        bump(s.publishAttempts.byResult, e.result);
        break;
      case 'SIGHTING_REPORTED':
        s.sightingsReported += 1;
        break;
      case 'NOTIFICATION_SENT':
        bump(s.notifications.byChannel, e.channel);
        bump(s.notifications.byResult, e.result);
        break;
      case 'POSTER_GENERATED':
        bump(s.posterGenerations.byResult, e.result);
        break;
      case 'REPORT_GENERATED':
        bump(s.reportGenerations.byResult, e.result);
        break;
      default:
        break; // ADMIN_USER_STATUS_CHANGED and unknown types are not counted
    }
  }
  return s;
}

function addMaps(a, b) {
  const o = {};
  for (const k of Object.keys(a)) o[k] = a[k] + (b[k] || 0);
  return o;
}

function mergeTwo(a, b) {
  return {
    from: a.from,
    to: a.to,
    casesCreated: a.casesCreated + b.casesCreated,
    statusChanges: a.statusChanges + b.statusChanges,
    publishAttempts: {
      total: a.publishAttempts.total + b.publishAttempts.total,
      byChannel: addMaps(a.publishAttempts.byChannel, b.publishAttempts.byChannel),
      byResult: addMaps(a.publishAttempts.byResult, b.publishAttempts.byResult),
    },
    sightingsReported: a.sightingsReported + b.sightingsReported,
    notifications: {
      byChannel: addMaps(a.notifications.byChannel, b.notifications.byChannel),
      byResult: addMaps(a.notifications.byResult, b.notifications.byResult),
    },
    posterGenerations: {
      byResult: addMaps(a.posterGenerations.byResult, b.posterGenerations.byResult),
    },
    reportGenerations: {
      byResult: addMaps(a.reportGenerations.byResult, b.reportGenerations.byResult),
    },
  };
}

// Sums stats objects (accepts an array or several arguments). Result uses the first from/to.
function mergeStats(...args) {
  const list = args.length === 1 && Array.isArray(args[0]) ? args[0] : args;
  if (list.length === 0) return emptyStats(undefined, undefined);
  return list.slice(1).reduce(mergeTwo, mergeTwo(emptyStats(list[0].from, list[0].to), list[0]));
}

module.exports = { resolveRange, eventKeyBounds, emptyStats, aggregate, mergeStats, isValidDate };
