'use strict';
const { randomUUID } = require('crypto');
const { S3Client, PutObjectCommand, GetObjectCommand } = require('@aws-sdk/client-s3');
const { getSignedUrl } = require('@aws-sdk/s3-request-presigner');
const { HttpError } = require('./http');

// Sin checksums por defecto: desde el SDK 3.729 se añaden al PutObject y la URL
// prefirmada deja de ser válida para clientes que no los envían.
const s3 = new S3Client({
  requestChecksumCalculation: 'WHEN_REQUIRED',
  responseChecksumValidation: 'WHEN_REQUIRED',
});
const BUCKET = process.env.MEDIA_BUCKET;
const IMAGE_TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png' };
const VIDEO_TYPES = { 'video/mp4': 'mp4' };

// Vigencias (segundos): subida de casos 300, de avistamientos 900;
// lectura pública (ítems públicos) máx. 900, afiches 3600.
const UPLOAD_CASES_SECONDS = 300;
const UPLOAD_SIGHTINGS_SECONDS = 900;
const GET_PUBLIC_SECONDS = 900;
const GET_POSTER_SECONDS = 3600;
// El PDF del reporte incluye datos personales de reportantes: vigencia corta.
const GET_REPORT_SECONDS = 900;

// contentLength (opcional): si se indica, queda firmado y S3 rechaza cuerpos de otro tamaño.
async function presignUpload(prefix, contentType, allowVideo, expiresIn = UPLOAD_CASES_SECONDS, contentLength) {
  const ext = IMAGE_TYPES[contentType] || (allowVideo && VIDEO_TYPES[contentType]);
  if (!ext) throw new HttpError(400, 'Validación fallida', [`contentType no permitido: ${contentType}`]);
  const key = `${prefix}/${randomUUID()}.${ext}`;
  const params = { Bucket: BUCKET, Key: key, ContentType: contentType };
  if (contentLength !== undefined) params.ContentLength = contentLength;
  const url = await getSignedUrl(s3, new PutObjectCommand(params), {
    expiresIn,
    // El presigner no firma content-type por defecto; se firma para que S3 exija el mismo tipo.
    signableHeaders: new Set(['content-type']),
  });
  return { key, uploadUrl: url, contentType, expiresInSeconds: expiresIn };
}

const presignGet = (key, expiresIn = GET_PUBLIC_SECONDS) =>
  getSignedUrl(s3, new GetObjectCommand({ Bucket: BUCKET, Key: key }), { expiresIn });

const isVideoKey = (k) => k.toLowerCase().endsWith('.mp4');

module.exports = {
  s3, BUCKET, presignUpload, presignGet, isVideoKey,
  UPLOAD_CASES_SECONDS, UPLOAD_SIGHTINGS_SECONDS, GET_PUBLIC_SECONDS, GET_POSTER_SECONDS, GET_REPORT_SECONDS,
};
