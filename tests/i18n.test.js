'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { resolveLang, messages, dateLocale } = require('../lambdas/shared/i18n');

const TZ = 'America/Guatemala';

test('resolveLang maps inputs to es or en', () => {
  for (const v of ['en', 'EN', 'en-US', 'en_GB', ' en ']) assert.equal(resolveLang(v), 'en', String(v));
  for (const v of ['es', 'ES', 'es-GT', 'fr', 'eng', '', undefined, null, 5, {}]) assert.equal(resolveLang(v), 'es', String(v));
});

test('es and en dictionaries have the same keys and value types', () => {
  const es = messages('es');
  const en = messages('en');
  assert.deepEqual(Object.keys(en).sort(), Object.keys(es).sort());
  for (const k of Object.keys(es)) {
    assert.equal(typeof en[k], typeof es[k], k);
    if (typeof es[k] === 'object') assert.deepEqual(Object.keys(en[k]).sort(), Object.keys(es[k]).sort(), k);
  }
});

test('messages falls back to es for unsupported languages', () => {
  assert.equal(messages('fr'), messages('es'));
  assert.equal(messages(undefined), messages('es'));
});

test('es values equal the original literals', () => {
  const m = messages('es');
  assert.equal(m.posterWanted, 'SE BUSCA');
  assert.equal(m.posterAge(34), 'Edad: 34 años');
  assert.equal(m.posterMarks('x'), 'Señas: x');
  assert.equal(m.posterContact('911'), 'Si tiene información llame al 911');
  assert.equal(m.posterCaseShare('abc'), 'Caso abc · Compártalo');
  assert.equal(m.notAvailable, 'No disponible');
  assert.equal(m.status.EN_INVESTIGACION, 'En investigación');
  assert.equal(m.police.EN_TRAMITE, 'En trámite');
  assert.equal(m.ageText(34), '34 años');
  assert.equal(m.physicalBuild('delgada'), 'Complexión delgada');
  assert.equal(m.medicalPhysical('x'), 'Discapacidades físicas: x');
  assert.equal(m.legalNumber('2026-1'), 'N.º 2026-1');
  assert.equal(m.errNotFound, 'Caso no encontrado');
  assert.equal(m.errReportPdf, 'No se pudo generar el PDF del reporte');
});

test('plural-aware media notes', () => {
  const es = messages('es');
  assert.equal(es.extraImagesNote(1), '1 imagen más no incluida');
  assert.equal(es.extraImagesNote(2), '2 imagenes más no incluidas');
  assert.equal(es.videosNote(1), '1 video adjunto (no incluido en el PDF)');
  assert.equal(es.videosNote(3), '3 videos adjuntos (no incluidos en el PDF)');
  const en = messages('en');
  assert.equal(en.extraImagesNote(1), '1 more image not included');
  assert.equal(en.extraImagesNote(2), '2 more images not included');
  assert.equal(en.videosNote(1), '1 video attached (not included in the PDF)');
  assert.equal(en.videosNote(3), '3 videos attached (not included in the PDF)');
  assert.equal(en.ageText(1), '1 year');
  assert.equal(en.ageText(34), '34 years');
});

test('dateLocale and date formatting keep the configured time zone', () => {
  assert.equal(dateLocale('es'), 'es-GT');
  assert.equal(dateLocale('en'), 'en-US');
  assert.equal(dateLocale('fr'), 'es-GT');
  const d = new Date('2025-03-15T20:30:00.000Z'); // 14:30 in America/Guatemala (UTC-6)
  const en = d.toLocaleString(dateLocale('en'), { dateStyle: 'long', timeStyle: 'short', timeZone: TZ });
  assert.match(en, /March 15, 2025/);
  assert.match(en, /2:30\s?PM/);
  const es = d.toLocaleString(dateLocale('es'), { dateStyle: 'long', timeStyle: 'short', timeZone: TZ });
  assert.match(es, /15 de marzo de 2025/);
  assert.match(es, /2:30/); // 14:30 local; ICU renders the 12-hour form for es-GT
});
