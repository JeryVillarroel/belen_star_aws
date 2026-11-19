'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { buildReportPayload, resolveReporter, subsToResolve, buildSighting, NOT_AVAILABLE } = require('../lambdas/shared/reportData');

const TZ = 'America/Guatemala';
const caseItem = (extra) => ({
  caseId: '3f2a9c1e-aaaa-4bbb-8ccc-000000000001', status: 'ACTIVO', ownerSub: 'owner',
  person: { fullName: 'Ñandú Álvarez', nicknames: ['Nandi', 'Ñ'], age: 34, gender: 'Masculino' },
  physical: { heightCm: 172, build: 'delgada', hair: 'negro', distinguishingMarks: ['cicatriz', 'tatuaje'] },
  disappearance: { lastSeenAt: '2026-11-12T18:30:00.000Z', location: { lat: 14.6349, lon: -90.5069, address: '6a avenida' }, clothing: 'Camisa azul', circumstances: 'Salió del trabajo' },
  medical: { needsUrgentMedication: true, medicationDetails: 'Insulina', notes: 'Diabético' },
  legal: { policeReportStatus: 'EN_TRAMITE', officialCaseNumber: '2026-1' },
  complainant: { fullName: 'María', phone: '+50255512345', email: 'm@example.com' },
  media: { mainPhotoKey: 'cases/c1/main.jpg' },
  ...extra,
});
const sighting = (extra) => ({
  sightingId: 's1', caseId: 'c', reporterSub: 'rep1', createdAt: '2026-11-13T10:00:00.000Z', seenAt: '2026-11-13T09:00:00.000Z',
  location: { lat: 14.1, lon: -90.2, address: 'Mercado' }, description: 'Visto cerca del mercado',
  reporter: { name: 'José', email: 'j@example.com', phone: '+50255500000' },
  mediaKeys: ['a.jpg', 'b.png', 'c.mp4'], matchScore: 87.4, likelyMatch: true, ...extra,
});

test('payload de ficha: textos formateados y claves', () => {
  const p = buildReportPayload({ caseItem: caseItem(), sightings: [], profiles: {}, tz: TZ, portalUrl: 'https://p', publicContact: '911', now: Date.parse('2026-11-19T16:00:00Z') });
  assert.equal(p.outputKey, 'reports/3f2a9c1e-aaaa-4bbb-8ccc-000000000001.pdf');
  const r = p.record;
  assert.equal(r.caseShort, '3f2a9c1e');
  assert.equal(r.statusText, 'Activo');
  assert.equal(r.fullName, 'Ñandú Álvarez');
  assert.equal(r.nicknames, 'Nandi, Ñ');
  assert.equal(r.ageText, '34 años');
  assert.equal(r.heightText, '172 cm');
  assert.equal(r.marks, 'cicatriz, tatuaje');
  assert.equal(r.physicalText, 'Complexión delgada · Cabello negro');
  assert.equal(r.urgentMedication, 'true');
  assert.match(r.medicalText, /Medicación: Insulina\nNotas: Diabético/);
  assert.equal(r.legalText, 'En trámite · N.º 2026-1');
  assert.equal(r.complainantText, 'María · +50255512345 · m@example.com');
  assert.equal(r.photoKey, 'cases/c1/main.jpg');
  assert.equal(r.sightingsCount, '0');
  assert.match(r.lastSeenText, /12 de noviembre de 2026/);
  assert.ok(Array.isArray(r.sightings) && r.sightings.length === 0);
  const qr = JSON.parse(p.qr);
  assert.equal(qr.caseId, caseItem().caseId);
  assert.equal(qr.portalUrl, 'https://p/case/3f2a9c1e-aaaa-4bbb-8ccc-000000000001');
  for (const [k, v] of Object.entries(r)) if (k !== 'sightings') assert.equal(typeof v, 'string', k);
});

test('caso sin datos opcionales: valores por defecto', () => {
  const p = buildReportPayload({ caseItem: { caseId: 'abc12345-x', status: 'CERRADO', person: { fullName: 'X', age: 5 } }, sightings: [], tz: TZ });
  const r = p.record;
  assert.equal(r.photoKey, '');
  assert.equal(r.urgentMedication, 'false');
  assert.equal(r.medicalText, '');
  assert.equal(r.marks, NOT_AVAILABLE);
  assert.equal(r.heightText, NOT_AVAILABLE);
  assert.equal(r.lastSeenText, NOT_AVAILABLE);
  assert.equal(r.statusText, 'Cerrado');
  assert.equal(r.legalText, 'No reportada');
  assert.equal(r.complainantText, NOT_AVAILABLE);
});

test('avistamiento: miniaturas solo de imágenes, máximo 4, y notas de adjuntos omitidos', () => {
  const s = buildSighting(sighting({ mediaKeys: ['1.jpg', '2.jpg', '3.png', '4.jpg', '5.jpg', 'v.mp4'] }), 0, null, TZ);
  assert.deepEqual([s.thumb1, s.thumb2, s.thumb3, s.thumb4], ['1.jpg', '2.jpg', '3.png', '4.jpg']);
  assert.equal(s.mediaNote, '1 imagen más no incluida · 1 video adjunto (no incluido en el PDF)');
  assert.equal(s.matchText, '87 %');
  assert.equal(s.likelyMatch, 'true');
  assert.equal(s.number, '1');
  assert.equal(s.coordsText, '14.1000, -90.2000');
  const few = buildSighting(sighting({ mediaKeys: ['solo.jpg'] }), 4, null, TZ);
  assert.equal(few.thumb2, '');
  assert.equal(few.mediaNote, '');
  assert.equal(few.number, '5');
});

test('reportante: datos del avistamiento, luego perfil, luego "No disponible"', () => {
  assert.deepEqual(resolveReporter(sighting(), { fullName: 'Otro', email: 'o@x.co', phone: '+1' }), { name: 'José', email: 'j@example.com', phone: '+50255500000' });
  assert.deepEqual(resolveReporter(sighting({ reporter: { email: 'j@example.com', phone: '+50255500000' } }), { fullName: 'Del Perfil' }),
    { name: 'Del Perfil', email: 'j@example.com', phone: '+50255500000' });
  assert.deepEqual(resolveReporter(sighting({ reporter: {} }), null), { name: NOT_AVAILABLE, email: NOT_AVAILABLE, phone: NOT_AVAILABLE });
  assert.deepEqual(resolveReporter({}, undefined), { name: NOT_AVAILABLE, email: NOT_AVAILABLE, phone: NOT_AVAILABLE });
});

test('subsToResolve solo pide perfiles cuando falta algún dato', () => {
  const complete = sighting({ reporterSub: 'a' });
  const missing = sighting({ reporterSub: 'b', reporter: { email: 'x@y.co' } });
  const missing2 = sighting({ reporterSub: 'b', reporter: {} });
  const noSub = sighting({ reporterSub: undefined, reporter: {} });
  assert.deepEqual(subsToResolve([complete, missing, missing2, noSub]), ['b']);
  assert.deepEqual(subsToResolve(undefined), []);
});

test('payload con avistamientos numera en el orden recibido y resuelve perfiles', () => {
  const p = buildReportPayload({
    caseItem: caseItem(), tz: TZ,
    sightings: [sighting({ reporterSub: 'rep1', reporter: {} }), sighting({ reporterSub: 'rep2' })],
    profiles: { rep1: { fullName: 'Desde Perfil', email: 'p@x.co', phone: '+50255511111' } },
  });
  assert.equal(p.record.sightingsCount, '2');
  assert.equal(p.record.sightings[0].reporterName, 'Desde Perfil');
  assert.equal(p.record.sightings[0].number, '1');
  assert.equal(p.record.sightings[1].reporterName, 'José');
  assert.equal(p.record.sightings[1].number, '2');
});

test('sightings con fecha inválida o sin puntaje no rompen', () => {
  const s = buildSighting({ sightingId: 'x', createdAt: 'no-fecha', location: {}, mediaKeys: undefined }, 0, null, TZ);
  assert.equal(s.reportedAtText, NOT_AVAILABLE);
  assert.equal(s.matchText, 'N/D');
  assert.equal(s.coordsText, NOT_AVAILABLE);
  assert.equal(s.thumb1, '');
  assert.equal(s.description, '');
});
