'use strict';
// Funciones puras para armar el JSON que consume la Lambda Java jasper-renderer.
// Contrato documentado en design/report-contract.md. Todos los valores del registro son cadenas ya formateadas.
const { buildQrPayload } = require('./qr');
const { resolveLang, messages, dateLocale } = require('./i18n');

// Valor en español, se mantiene exportado por compatibilidad.
const NOT_AVAILABLE = messages('es').notAvailable;
const MAX_THUMBS = 4;

const text = (v) => (v === undefined || v === null ? '' : String(v).trim());
const isVideoKey = (k) => String(k || '').toLowerCase().endsWith('.mp4');

function fmtDate(iso, tz, lang) {
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return messages(lang).notAvailable;
  return new Date(t).toLocaleString(dateLocale(lang), { dateStyle: 'long', timeStyle: 'short', timeZone: tz });
}
function fmtShort(iso, tz, lang) {
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return messages(lang).notAvailable;
  return new Date(t).toLocaleString(dateLocale(lang), { dateStyle: 'short', timeStyle: 'short', timeZone: tz });
}
const coords = (loc, lang) => (loc && Number.isFinite(loc.lat) && Number.isFinite(loc.lon) ? `${loc.lat.toFixed(4)}, ${loc.lon.toFixed(4)}` : messages(lang).notAvailable);

// Perfil de reportante: primero lo declarado en el avistamiento, luego el perfil de la tabla users, por último "No disponible".
function resolveReporter(sighting, profile, lang) {
  const NA = messages(lang).notAvailable;
  const r = (sighting && sighting.reporter) || {};
  const p = profile || {};
  return {
    name: text(r.name) || text(p.fullName) || NA,
    email: text(r.email) || text(p.email) || NA,
    phone: text(r.phone) || text(p.phone) || NA,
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

function buildSighting(s, index, profile, tz, rawLang) {
  const lang = resolveLang(rawLang);
  const t = messages(lang);
  const rep = resolveReporter(s, profile, lang);
  const keys = Array.isArray(s.mediaKeys) ? s.mediaKeys : [];
  const images = keys.filter((k) => !isVideoKey(k));
  const videos = keys.length - images.length;
  const extraImages = Math.max(0, images.length - MAX_THUMBS);
  const notes = [];
  if (extraImages) notes.push(t.extraImagesNote(extraImages));
  if (videos) notes.push(t.videosNote(videos));
  const out = {
    number: String(index + 1),
    seenAtText: s.seenAt ? fmtDate(s.seenAt, tz, lang) : t.notAvailable,
    reportedAtText: fmtShort(s.createdAt, tz, lang),
    address: text(s.location && s.location.address),
    coordsText: coords(s.location, lang),
    description: text(s.description),
    matchText: Number.isFinite(s.matchScore) ? `${Math.round(s.matchScore)} %` : t.matchNA,
    likelyMatch: s.likelyMatch === true ? 'true' : 'false',
    reporterName: rep.name,
    reporterEmail: rep.email,
    reporterPhone: rep.phone,
    mediaNote: notes.join(' · '),
  };
  for (let i = 0; i < MAX_THUMBS; i++) out[`thumb${i + 1}`] = images[i] || '';
  return out;
}

function physicalText(ph, lang) {
  const t = messages(lang);
  const parts = [];
  if (text(ph.build)) parts.push(t.physicalBuild(text(ph.build)));
  if (text(ph.hair)) parts.push(t.physicalHair(text(ph.hair)));
  if (text(ph.skinTone)) parts.push(t.physicalSkin(text(ph.skinTone)));
  if (text(ph.facialFeatures)) parts.push(t.physicalFace(text(ph.facialFeatures)));
  return parts.join(' · ');
}

function medicalText(m, lang) {
  const t = messages(lang);
  const parts = [];
  if (text(m.medicationDetails)) parts.push(t.medicalMedication(text(m.medicationDetails)));
  if (text(m.physicalDisabilities)) parts.push(t.medicalPhysical(text(m.physicalDisabilities)));
  if (text(m.cognitiveConditions)) parts.push(t.medicalCognitive(text(m.cognitiveConditions)));
  if (text(m.notes)) parts.push(t.medicalNotes(text(m.notes)));
  return parts.join('\n');
}

function legalText(l, lang) {
  const t = messages(lang);
  const parts = [t.police[l.policeReportStatus] || t.police.NO_REPORTADO];
  if (text(l.officialCaseNumber)) parts.push(t.legalNumber(text(l.officialCaseNumber)));
  return parts.join(' · ');
}

// caseItem: item de la tabla cases. sightings: items de la tabla sightings (más recientes primero).
// profiles: { [userSub]: perfil } de la tabla users. lang: 'es' (por defecto) o 'en'.
// Devuelve el cuerpo para la Lambda Java; `lang` va al nivel superior para que Java elija las etiquetas.
function buildReportPayload({ caseItem, sightings, profiles, portalUrl, publicContact, tz, now, lang: rawLang }) {
  const lang = resolveLang(rawLang);
  const t = messages(lang);
  const NA = t.notAvailable;
  const c = caseItem || {};
  const person = c.person || {};
  const ph = c.physical || {};
  const d = c.disappearance || {};
  const loc = d.location || {};
  const m = c.medical || {};
  const l = c.legal || {};
  const comp = c.complainant || {};
  const list = (sightings || []).map((s, i) => buildSighting(s, i, (profiles || {})[s.reporterSub], tz, lang));
  const marks = (ph.distinguishingMarks || []).filter(Boolean).join(', ');
  const record = {
    caseId: c.caseId,
    caseShort: String(c.caseId || '').slice(0, 8),
    statusText: t.status[c.status] || text(c.status) || NA,
    fullName: text(person.fullName),
    nicknames: (person.nicknames || []).filter(Boolean).join(', '),
    ageText: Number.isFinite(person.age) ? t.ageText(person.age) : NA,
    gender: text(person.gender) || NA,
    heightText: ph.heightCm ? t.heightText(ph.heightCm) : NA,
    physicalText: physicalText(ph, lang),
    marks: marks || NA,
    lastSeenText: d.lastSeenAt ? fmtDate(d.lastSeenAt, tz, lang) : NA,
    address: text(loc.address) || coords(loc, lang),
    clothing: text(d.clothing) || NA,
    circumstances: text(d.circumstances),
    urgentMedication: m.needsUrgentMedication === true ? 'true' : 'false',
    medicalText: medicalText(m, lang),
    legalText: legalText(l, lang),
    complainantText: [text(comp.fullName), text(comp.phone), text(comp.email)].filter(Boolean).join(' · ') || NA,
    contact: text(publicContact),
    photoKey: text(c.media && c.media.mainPhotoKey),
    sightingsCount: String(list.length),
    generatedAtText: fmtShort(new Date(now === undefined ? Date.now() : now).toISOString(), tz, lang),
    sightings: list,
  };
  const qr = JSON.stringify(buildQrPayload(c, portalUrl ? `${portalUrl}/case/${c.caseId}` : '', publicContact || ''));
  return { caseId: c.caseId, outputKey: `reports/${c.caseId}.pdf`, qr, lang, record };
}

module.exports = { NOT_AVAILABLE, MAX_THUMBS, resolveReporter, subsToResolve, buildSighting, buildReportPayload };
