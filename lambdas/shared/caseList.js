'use strict';
// Helpers puros para GET /cases: alcance del listado, URL de foto y resumen de avistamientos.

const { GROUPS, isStaff } = require('./auth');

// Máximo de avistamientos recientes leídos por caso para calcular el resumen.
const SIGHTING_SCAN_BOUND = 20;

// 'all' para Administrador, Policia o Reportador; 'own' para el resto.
function listScope(user) {
  const groups = user && Array.isArray(user.groups) ? user.groups : [];
  return isStaff({ groups }) || groups.includes(GROUPS.REPORTER) ? 'all' : 'own';
}

// Agrega mainPhotoUrl a cada item. Nunca lanza: ante error de firma el valor es null.
async function attachPhotoUrls(items, presign) {
  return Promise.all(
    (items || []).map(async (item) => {
      const key = item && item.media && item.media.mainPhotoKey;
      let mainPhotoUrl = null;
      if (key) {
        try {
          mainPhotoUrl = (await presign(key)) || null;
        } catch (_) {
          mainPhotoUrl = null;
        }
      }
      return { ...item, mainPhotoUrl };
    }),
  );
}

// Cuenta sobre una lista ya acotada de avistamientos.
function summarizeSightings(sightings) {
  const list = Array.isArray(sightings) ? sightings : [];
  return {
    sightingCount: list.length,
    likelyMatchCount: list.filter((s) => s && s.likelyMatch === true).length,
  };
}

// Agrega sightingCount y likelyMatchCount; si la consulta falla devuelve el item sin cambios.
async function attachSightingSummaries(items, fetchSightings) {
  return Promise.all(
    (items || []).map(async (item) => {
      try {
        const sightings = await fetchSightings(item.caseId);
        return { ...item, ...summarizeSightings(sightings) };
      } catch (_) {
        return item;
      }
    }),
  );
}

module.exports = {
  SIGHTING_SCAN_BOUND,
  listScope,
  attachPhotoUrls,
  summarizeSightings,
  attachSightingSummaries,
};
