'use strict';
// Funciones puras para armar el JSON que consume la Lambda Java jasper-renderer.
// Contrato documentado en design/report-contract.md. Todos los valores del registro son cadenas ya formateadas.
const { buildQrPayload } = require('./qr');

const NOT_AVAILABLE = 'No disponible';
const MAX_THUMBS = 4;
const STATUS_TEXT = { ACTIVO: 'Activo', EN_INVESTIGACION: 'En investigación', ENCONTRADO: 'Encontrado', CERRADO: 'Cerrado' };
const POLICE_TEXT = { NO_REPORTADO: 'No reportada', EN_TRAMITE: 'En trámite', REGISTRADO: 'Registrada' };

const text = (v) => (v === undefined || v === null ? '' : String(v).trim());
const isVideoKey = (k) => String(k || '').toLowerCase().endsWith('.mp4');

function fmtDate(iso, tz) {
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return NOT_AVAILABLE;
  return new Date(t).toLocaleString('es-GT', { dateStyle: 'long', timeStyle: 'short', timeZone: tz });
}
function fmtShort(iso, tz) {
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return NOT_AVAILABLE;
  return new Date(t).toLocaleString('es-GT', { dateStyle: 'short', timeStyle: 'short', timeZone: tz });
}
const coords = (loc) => (loc && Number.isFinite(loc.lat) && Number.isFinite(loc.lon) ? `${loc.lat.toFixed(4)}, ${loc.lon.toFixed(4)}` : NOT_AVAILABLE);

// Perfil de reportante: primero lo declarado en el avistamiento, luego el perfil de la tabla users, por último "No disponible".
function resolveReporter(sighting, profile) {
  const r = (sighting && sighting.reporter) || {};
  const p = profile || {};
  return {
    name: text(r.name) || text(p.fullName) || NOT_AVAILABLE,
    email: text(r.email) || text(p.email) || NOT_AVAILABLE,
    phone: text(r.phone) || text(p.phone) || NOT_AVAILABLE,
  };
}

// Subs de reportantes cuyo perfil hace falta (algún dato del avistamiento está vacío).
function subsToResolve(sightings) {
  const subs = new Set();
  for (const s of sightings || []) {
    const r = s.reporter || {};
    if (s.reporterSub && (!text(r.name) || !text(r.email) || !text(r.phone))) subs.add(s.reporterSub);
  }
  return [...subs];
}

function buildSighting(s, index, profile, tz) {
  const rep = resolveReporter(s, profile);
  const keys = Array.isArray(s.mediaKeys) ? s.mediaKeys : [];
  const images = keys.filter((k) => !isVideoKey(k));
  const videos = keys.length - images.length;
  const extraImages = Math.max(0, images.length - MAX_THUMBS);
  const notes = [];
  if (extraImages) notes.push(`${extraImages} imagen${extraImages === 1 ? '' : 'es'} más no incluida${extraImages === 1 ? '' : 's'}`);
  if (videos) notes.push(`${videos} video${videos === 1 ? '' : 's'} adjunto${videos === 1 ? '' : 's'} (no incluido${videos === 1 ? '' : 's'} en el PDF)`);
  const out = {
    number: String(index + 1),
    seenAtText: s.seenAt ? fmtDate(s.seenAt, tz) : NOT_AVAILABLE,
    reportedAtText: fmtShort(s.createdAt, tz),
    address: text(s.location && s.location.address),
    coordsText: coords(s.location),
    description: text(s.description),
    matchText: Number.isFinite(s.matchScore) ? `${Math.round(s.matchScore)} %` : 'N/D',
    likelyMatch: s.likelyMatch === true ? 'true' : 'false',
    reporterName: rep.name,
    reporterEmail: rep.email,
    reporterPhone: rep.phone,
    mediaNote: notes.join(' · '),
  };
  for (let i = 0; i < MAX_THUMBS; i++) out[`thumb${i + 1}`] = images[i] || '';
  return out;
}

function physicalText(ph) {
  const parts = [];
  if (text(ph.build)) parts.push(`Complexión ${text(ph.build)}`);
  if (text(ph.hair)) parts.push(`Cabello ${text(ph.hair)}`);
  if (text(ph.skinTone)) parts.push(`Piel ${text(ph.skinTone)}`);
  if (text(ph.facialFeatures)) parts.push(`Rostro ${text(ph.facialFeatures)}`);
  return parts.join(' · ');
}

function medicalText(m) {
  const parts = [];
  if (text(m.medicationDetails)) parts.push(`Medicación: ${text(m.medicationDetails)}`);
  if (text(m.physicalDisabilities)) parts.push(`Discapacidades físicas: ${text(m.physicalDisabilities)}`);
  if (text(m.cognitiveConditions)) parts.push(`Condiciones cognitivas: ${text(m.cognitiveConditions)}`);
  if (text(m.notes)) parts.push(`Notas: ${text(m.notes)}`);
  return parts.join('\n');
}

function legalText(l) {
  const parts = [POLICE_TEXT[l.policeReportStatus] || POLICE_TEXT.NO_REPORTADO];
  if (text(l.officialCaseNumber)) parts.push(`N.º ${text(l.officialCaseNumber)}`);
  return parts.join(' · ');
}

// caseItem: item de la tabla cases. sightings: items de la tabla sightings (más recientes primero).
// profiles: { [userSub]: perfil } de la tabla users. Devuelve el cuerpo para la Lambda Java.
function buildReportPayload({ caseItem, sightings, profiles, portalUrl, publicContact, tz, now }) {
  const c = caseItem || {};
  const person = c.person || {};
  const ph = c.physical || {};
  const d = c.disappearance || {};
  const loc = d.location || {};
  const m = c.medical || {};
  const l = c.legal || {};
  const comp = c.complainant || {};
  const list = (sightings || []).map((s, i) => buildSighting(s, i, (profiles || {})[s.reporterSub], tz));
  const marks = (ph.distinguishingMarks || []).filter(Boolean).join(', ');
  const record = {
    caseId: c.caseId,
    caseShort: String(c.caseId || '').slice(0, 8),
    statusText: STATUS_TEXT[c.status] || text(c.status) || NOT_AVAILABLE,
    fullName: text(person.fullName),
    nicknames: (person.nicknames || []).filter(Boolean).join(', '),
    ageText: Number.isFinite(person.age) ? `${person.age} años` : NOT_AVAILABLE,
    gender: text(person.gender) || NOT_AVAILABLE,
    heightText: ph.heightCm ? `${ph.heightCm} cm` : NOT_AVAILABLE,
    physicalText: physicalText(ph),
    marks: marks || NOT_AVAILABLE,
    lastSeenText: d.lastSeenAt ? fmtDate(d.lastSeenAt, tz) : NOT_AVAILABLE,
    address: text(loc.address) || coords(loc),
    clothing: text(d.clothing) || NOT_AVAILABLE,
    circumstances: text(d.circumstances),
    urgentMedication: m.needsUrgentMedication === true ? 'true' : 'false',
    medicalText: medicalText(m),
    legalText: legalText(l),
    complainantText: [text(comp.fullName), text(comp.phone), text(comp.email)].filter(Boolean).join(' · ') || NOT_AVAILABLE,
    contact: text(publicContact),
    photoKey: text(c.media && c.media.mainPhotoKey),
    sightingsCount: String(list.length),
    generatedAtText: fmtShort(new Date(now === undefined ? Date.now() : now).toISOString(), tz),
    sightings: list,
  };
  const qr = JSON.stringify(buildQrPayload(c, portalUrl ? `${portalUrl}/case/${c.caseId}` : '', publicContact || ''));
  return { caseId: c.caseId, outputKey: `reports/${c.caseId}.pdf`, qr, record };
}

module.exports = { NOT_AVAILABLE, MAX_THUMBS, resolveReporter, subsToResolve, buildSighting, buildReportPayload };
