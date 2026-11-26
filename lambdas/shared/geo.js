'use strict';
// Pure geographic helpers and the public listing projection (Requirement 7).

const PUBLIC_STATUSES = ['ACTIVO', 'EN_INVESTIGACION'];

function haversine(lat1, lon1, lat2, lon2) {
  const R = 6371, rad = (d) => (d * Math.PI) / 180;
  const a = Math.sin(rad(lat2 - lat1) / 2) ** 2
    + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lon2 - lon1) / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(a)));
}

const round1 = (n) => Math.round(n * 10) / 10;
const byCreatedDesc = (a, b) => (a.createdAt < b.createdAt ? 1 : a.createdAt > b.createdAt ? -1 : 0);

// Public item: no complainant contact, medical notes or official case number (7.5).
// `photoKey` is the S3 key; the handler replaces it with a presigned `photoUrl` (7.6).
function publicProjection(c, distanceKm) {
  const item = {
    caseId: c.caseId,
    status: c.status,
    fullName: c.person && c.person.fullName,
    age: c.person && c.person.age,
    gender: c.person && c.person.gender,
    lastSeenAt: c.disappearance && c.disappearance.lastSeenAt,
    location: c.disappearance && c.disappearance.location
      ? { lat: c.disappearance.location.lat, lon: c.disappearance.location.lon, address: c.disappearance.location.address }
      : undefined,
    clothing: c.disappearance && c.disappearance.clothing,
    needsUrgentMedication: !!(c.medical && c.medical.needsUrgentMedication),
    createdAt: c.createdAt,
    photoKey: (c.media && c.media.mainPhotoKey) || null,
  };
  if (distanceKm !== undefined) item.distanceKm = distanceKm;
  if (c.country) item.country = c.country;
  return item;
}

// cases: Case items; ref: { lat, lon } or null/undefined; limit: max items;
// country: already-uppercased Country_Code or undefined (no filter). Applied before `limit`.
function orderPublic(cases, ref, limit, country) {
  let open = (cases || []).filter((c) => PUBLIC_STATUSES.includes(c.status));
  if (country) open = open.filter((c) => c.country === country);
  let ordered;
  if (ref && typeof ref.lat === 'number' && typeof ref.lon === 'number') {
    ordered = open.map((c) => ({
      c, d: haversine(ref.lat, ref.lon, c.disappearance.location.lat, c.disappearance.location.lon),
    })).sort((x, y) => (x.d - y.d) || byCreatedDesc(x.c, y.c))
      .map(({ c, d }) => publicProjection(c, round1(d)));
  } else {
    ordered = open.slice().sort(byCreatedDesc).map((c) => publicProjection(c));
  }
  return typeof limit === 'number' ? ordered.slice(0, limit) : ordered;
}

module.exports = { PUBLIC_STATUSES, haversine, orderPublic, publicProjection };
