'use strict';
// Pure QR payload helpers (Requirement 11). qrcode and jsqr are loaded lazily so that
// buildQrPayload can be used without them.

const MAX_BYTES = 1000;
const byteLen = (s) => Buffer.byteLength(s, 'utf8');

// Only public data: no complainant contact and no medical details.
function buildQrPayload(c, portalUrl, publicContact) {
  const loc = (c.disappearance && c.disappearance.location) || {};
  const make = (name) => ({
    v: 1,
    caseId: c.caseId,
    name,
    age: c.person && c.person.age,
    status: c.status,
    lastSeenAt: c.disappearance && c.disappearance.lastSeenAt,
    lat: loc.lat,
    lon: loc.lon,
    portalUrl: portalUrl || '',
    contact: publicContact || '',
  });
  const full = Array.from((c.person && c.person.fullName) || '');
  let payload = make(full.join(''));
  if (byteLen(JSON.stringify(payload)) <= MAX_BYTES) return payload;
  // Truncate the name (by code points) with binary search so the JSON fits in 1000 bytes.
  let lo = 0, hi = full.length;
  while (lo < hi) {
    const mid = Math.ceil((lo + hi) / 2);
    if (byteLen(JSON.stringify(make(full.slice(0, mid).join('')))) <= MAX_BYTES) lo = mid; else hi = mid - 1;
  }
  payload = make(full.slice(0, lo).join(''));
  return payload;
}

const toJson = (payload) => JSON.stringify(payload);

// Returns { width, height, data } (RGBA, Uint8ClampedArray) of the QR code with a quiet zone.
function encodeQr(payload, { scale = 6, margin = 4 } = {}) {
  const QRCode = require('qrcode');
  const json = typeof payload === 'string' ? payload : toJson(payload);
  const qr = QRCode.create(json, { errorCorrectionLevel: 'M' });
  const n = qr.modules.size;
  const size = (n + margin * 2) * scale;
  const data = new Uint8ClampedArray(size * size * 4).fill(255);
  for (let y = 0; y < n; y++) {
    for (let x = 0; x < n; x++) {
      if (!qr.modules.get(x, y)) continue;
      for (let dy = 0; dy < scale; dy++) {
        for (let dx = 0; dx < scale; dx++) {
          const i = (((y + margin) * scale + dy) * size + (x + margin) * scale + dx) * 4;
          data[i] = 0; data[i + 1] = 0; data[i + 2] = 0; data[i + 3] = 255;
        }
      }
    }
  }
  return { width: size, height: size, data };
}

// Decodes an { width, height, data } RGBA image and returns the parsed payload, or null.
function decodeQr(image) {
  const jsQR = require('jsqr');
  const r = jsQR(image.data, image.width, image.height);
  if (!r) return null;
  try { return JSON.parse(r.data); } catch { return null; }
}

module.exports = { MAX_BYTES, buildQrPayload, encodeQr, decodeQr };
