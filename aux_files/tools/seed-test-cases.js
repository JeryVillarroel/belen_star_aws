'use strict';
// Carga 5 casos de prueba (EE. UU.) con avistamientos y fotos. Escribe directo en DynamoDB y S3
// (sin Case_Token, sin notificador ni auto-publicación). Todos los registros llevan seedTag para borrarlos.
// Uso: NODE_PATH=<carpeta con @aws-sdk> node aux_files/tools/seed-test-cases.js [--delete]
const { randomUUID } = require('crypto');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, PutCommand, ScanCommand, DeleteCommand } = require('@aws-sdk/lib-dynamodb');
const { S3Client, PutObjectCommand } = require('@aws-sdk/client-s3');
// Reutiliza las traducciones al inglés (el require no ejecuta la parte de AWS de ese script).
const { translateCase, translateSighting, COUNTRY } = require('./translate-test-cases-en');

const REGION = 'us-east-1', PREFIX = 'belen-star', BUCKET = 'belen-star-media-070139308857';
const OWNER_SUB = '84d8f418-a0d1-704c-11c3-2cc5ab59d34f';
const OWNER = { fullName: 'Denunciante Prueba', phone: '+59170000001', email: 'jvillarroel+owner@dazasoftware.com' };
const TAG = 'test-data-usa-2026';
const doc = DynamoDBDocumentClient.from(new DynamoDBClient({ region: REGION }), { marshallOptions: { removeUndefinedValues: true } });
const s3 = new S3Client({ region: REGION });
const T = { cases: `${PREFIX}-cases`, history: `${PREFIX}-history`, sightings: `${PREFIX}-sightings` };
const portrait = (g, n) => `https://randomuser.me/api/portraits/${g}/${n}.jpg`;
const ago = (h) => new Date(Date.now() - h * 3600e3).toISOString();

const CASES = [
  { photo: portrait('men', 32), createdH: 200, status: 'ACTIVO',
    person: { fullName: 'Michael Anderson', nicknames: ['Mike'], age: 34, gender: 'Masculino', nationality: 'Estadounidense', languages: ['Inglés'] },
    physical: { heightCm: 183, build: 'Atlética', hair: 'Castaño corto', skinTone: 'Claro', facialFeatures: 'Barba corta', distinguishingMarks: ['Tatuaje de ancla en el antebrazo izquierdo'] },
    dis: { h: 190, lat: 40.7128, lon: -74.006, address: 'Penn Station, 8th Ave, New York, NY 10001', clothing: 'Chaqueta azul marino, jeans y zapatillas blancas', circumstances: 'Salió del trabajo y no llegó a casa.' },
    sightings: [
      { h: 150, lat: 40.7527, lon: -73.9772, address: 'Grand Central Terminal, New York, NY', desc: 'Hombre con chaqueta azul marino sentado en la sala principal, parecía desorientado.', photo: portrait('men', 32) },
      { h: 96, lat: 40.7589, lon: -73.9851, address: 'Times Square, New York, NY', desc: 'Lo vi comprando agua; coincide con la descripción de la barba y el tatuaje.', photo: portrait('men', 33) },
      { h: 30, lat: 39.9526, lon: -75.1652, address: '30th Street Station, Philadelphia, PA', desc: 'Persona parecida bajó de un tren de Amtrak y caminó hacia la salida este.', photo: portrait('men', 32) },
    ] },
  { photo: portrait('women', 44), createdH: 150, status: 'EN_INVESTIGACION',
    person: { fullName: 'Jennifer Martinez', nicknames: ['Jenny'], age: 27, gender: 'Femenino', nationality: 'Estadounidense', languages: ['Inglés', 'Español'] },
    physical: { heightCm: 165, build: 'Delgada', hair: 'Negro largo', skinTone: 'Trigueño', distinguishingMarks: ['Cicatriz pequeña sobre la ceja derecha'] },
    dis: { h: 140, lat: 34.0522, lon: -118.2437, address: 'Union Station, 800 N Alameda St, Los Angeles, CA 90012', clothing: 'Vestido verde, sandalias y bolso negro', circumstances: 'Dejó de responder mensajes tras ir a una entrevista de trabajo.' },
    sightings: [
      { h: 120, lat: 34.0195, lon: -118.4912, address: 'Santa Monica Pier, Santa Monica, CA', desc: 'Mujer con vestido verde caminando sola por el muelle al atardecer.', photo: portrait('women', 44) },
      { h: 72, lat: 34.1016, lon: -118.3267, address: 'Hollywood Blvd & Highland Ave, Los Angeles, CA', desc: 'Parecía ella; llevaba un bolso negro y hablaba por teléfono público.', photo: portrait('women', 45) },
      { h: 40, lat: 32.7157, lon: -117.1611, address: 'Santa Fe Depot, San Diego, CA', desc: 'Una joven similar compró un boleto de tren hacia el norte.', photo: portrait('women', 44) },
      { h: 12, lat: 33.7701, lon: -118.1937, address: 'Long Beach Transit Mall, Long Beach, CA', desc: 'Mujer con cicatriz en la ceja pidiendo indicaciones al autobús.', photo: portrait('women', 46) },
    ] },
  { photo: portrait('men', 75), createdH: 100, status: 'ACTIVO',
    person: { fullName: 'Robert Thompson', nicknames: ['Bob'], age: 68, gender: 'Masculino', nationality: 'Estadounidense', languages: ['Inglés'] },
    physical: { heightCm: 175, build: 'Robusta', hair: 'Canoso', skinTone: 'Claro', facialFeatures: 'Gafas de montura gruesa', distinguishingMarks: [] },
    dis: { h: 90, lat: 41.8781, lon: -87.6298, address: 'Millennium Park, 201 E Randolph St, Chicago, IL 60602', clothing: 'Abrigo beige, gorra de lana gris y bastón', circumstances: 'Persona con inicios de Alzheimer; salió a caminar y no regresó.' },
    med: { needsUrgentMedication: true, medicationDetails: 'Medicación diaria para la presión arterial', cognitiveConditions: 'Alzheimer en etapa inicial' },
    sightings: [
      { h: 80, lat: 41.8916, lon: -87.6094, address: 'Navy Pier, Chicago, IL', desc: 'Anciano con bastón y gorra gris, preguntó cómo volver a casa.', photo: portrait('men', 75) },
      { h: 50, lat: 41.9742, lon: -87.9073, address: "O'Hare International Airport, Chicago, IL", desc: 'Hombre mayor sentado en la terminal 2 sin equipaje.', photo: portrait('men', 76) },
      { h: 20, lat: 42.0451, lon: -87.6877, address: 'Evanston Public Library, Evanston, IL', desc: 'Se parecía mucho a la foto; fue atendido por personal de la biblioteca.', photo: portrait('men', 75) },
    ] },
  { photo: portrait('women', 68), createdH: 60, status: 'ACTIVO',
    person: { fullName: 'Emily Johnson', nicknames: [], age: 22, gender: 'Femenino', nationality: 'Estadounidense', languages: ['Inglés'] },
    physical: { heightCm: 170, build: 'Media', hair: 'Rubio ondulado', skinTone: 'Claro', distinguishingMarks: ['Piercing en la nariz', 'Tatuaje de luna en la muñeca'] },
    dis: { h: 55, lat: 29.7604, lon: -95.3698, address: 'University of Houston, 4800 Calhoun Rd, Houston, TX 77004', clothing: 'Sudadera roja, leggings negros y mochila gris', circumstances: 'Estudiante universitaria que no volvió a su residencia tras clases nocturnas.' },
    sightings: [
      { h: 48, lat: 29.7355, lon: -95.389, address: 'Hermann Park, Houston, TX', desc: 'Joven con sudadera roja y mochila gris sentada en una banca.', photo: portrait('women', 68) },
      { h: 30, lat: 30.2672, lon: -97.7431, address: 'Downtown Austin Greyhound Station, Austin, TX', desc: 'Una chica con piercing en la nariz subió a un autobús.', photo: portrait('women', 69) },
      { h: 8, lat: 29.4241, lon: -98.4936, address: 'The Alamo, San Antonio, TX', desc: 'Creo haberla visto con una mochila gris cerca del Riverwalk.', photo: portrait('women', 68) },
    ] },
  { photo: portrait('men', 12), createdH: 24, status: 'EN_INVESTIGACION',
    person: { fullName: 'David Wilson', nicknames: ['Dave'], age: 45, gender: 'Masculino', nationality: 'Estadounidense', languages: ['Inglés'] },
    physical: { heightCm: 178, build: 'Media', hair: 'Rubio oscuro', skinTone: 'Claro', facialFeatures: 'Bigote', distinguishingMarks: ['Cicatriz en la mano derecha'] },
    dis: { h: 20, lat: 33.4484, lon: -112.074, address: 'Phoenix Sky Harbor Airport, 3400 E Sky Harbor Blvd, Phoenix, AZ 85034', clothing: 'Camisa a cuadros, pantalón caqui y botas de trabajo', circumstances: 'Conductor de camión; su vehículo fue hallado sin él en una estación de servicio.' },
    sightings: [
      { h: 16, lat: 33.4152, lon: -111.8315, address: 'Mesa Riverview, Mesa, AZ', desc: 'Hombre con camisa a cuadros y bigote comprando comida rápida.', photo: portrait('men', 12) },
      { h: 10, lat: 35.1983, lon: -111.6513, address: 'Flagstaff Visitor Center, Flagstaff, AZ', desc: 'Persona parecida preguntó por autobuses hacia Nevada.', photo: portrait('men', 13) },
      { h: 4, lat: 36.1699, lon: -115.1398, address: 'Fremont Street, Las Vegas, NV', desc: 'Lo vi caminando con botas de trabajo; evitó el contacto visual.', photo: portrait('men', 12) },
    ] },
];

async function download(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`No se pudo descargar ${url}: ${r.status}`);
  return Buffer.from(await r.arrayBuffer());
}
const upload = (Key, Body) => s3.send(new PutObjectCommand({ Bucket: BUCKET, Key, Body, ContentType: 'image/jpeg' }));

async function seed() {
  const cache = new Map();
  const img = async (u) => { if (!cache.has(u)) cache.set(u, await download(u)); return cache.get(u); };
  for (const c of CASES) {
    const caseId = randomUUID(), createdAt = ago(c.createdH);
    const mainKey = `cases/${caseId}/main/${randomUUID()}.jpg`;
    await upload(mainKey, await img(c.photo));
    const item = {
      caseId, status: c.status, ownerSub: OWNER_SUB, createdAt, updatedAt: createdAt, seedTag: TAG,
      person: { nicknames: [], languages: [], ...c.person },
      physical: { distinguishingMarks: [], ...c.physical },
      disappearance: { lastSeenAt: ago(c.dis.h), location: { lat: c.dis.lat, lon: c.dis.lon, address: c.dis.address }, clothing: c.dis.clothing, circumstances: c.dis.circumstances },
      medical: { needsUrgentMedication: false, ...(c.med || {}) },
      legal: { policeReportStatus: 'REGISTRADO', officialCaseNumber: `TEST-${caseId.slice(0, 8).toUpperCase()}`, complainantWhatsappVerified: false },
      complainant: OWNER,
      media: { mainPhotoKey: mainKey, secondaryKeys: [] }, publishResults: {},
      country: COUNTRY,
    };
    // Texto en inglés (person, physical, disappearance, medical) y country 'US'.
    const en = translateCase(item);
    if (!en) throw new Error(`Sin traducción al inglés para ${c.person.fullName}`);
    Object.assign(item, en);
    await doc.send(new PutCommand({ TableName: T.cases, Item: item }));
    await doc.send(new PutCommand({ TableName: T.history, Item: { caseId, ts: createdAt, type: 'CREATED', toStatus: 'ACTIVO', by: OWNER_SUB } }));
    if (c.status !== 'ACTIVO') {
      await doc.send(new PutCommand({ TableName: T.history, Item: { caseId, ts: ago(c.createdH / 2), type: 'STATUS_CHANGED', fromStatus: 'ACTIVO', toStatus: c.status, note: 'Case under investigation (test data)', by: OWNER_SUB } }));
    }
    let n = 0;
    for (const s of c.sightings) {
      n += 1;
      const sightingId = randomUUID(), reporterSub = `seed-reporter-${n}`;
      const key = `sightings/pending/${reporterSub}/${randomUUID()}.jpg`;
      await upload(key, await img(s.photo));
      const same = s.photo === c.photo;
      const similarity = same ? 97.5 - n : 41 + n * 3.5;
      const threshold = 80;
      const sighting = {
        sightingId, caseId, reporterSub, createdAt: ago(s.h), seedTag: TAG,
        location: { lat: s.lat, lon: s.lon, address: s.address }, description: s.desc, seenAt: ago(s.h + 1),
        reporter: { email: `testigo${n}@example.com`, phone: `+1202555010${n}`, name: `Testigo ${n}` },
        mediaKeys: [key], matchScore: similarity, matchThreshold: threshold, likelyMatch: similarity >= threshold,
        matchDetails: [{ mediaId: key, status: 'ANALIZADO', similarity }],
      };
      const sen = translateSighting(sighting);
      if (!sen) throw new Error(`Sin traducción al inglés para el avistamiento en ${s.address}`);
      Object.assign(sighting, sen);
      await doc.send(new PutCommand({ TableName: T.sightings, Item: sighting }));
    }
    console.log(`OK ${c.person.fullName} -> ${caseId} (${c.sightings.length} avistamientos)`);
  }
}

async function remove() {
  for (const table of [T.sightings, T.cases]) {
    const out = await doc.send(new ScanCommand({ TableName: table, FilterExpression: 'seedTag = :t', ExpressionAttributeValues: { ':t': TAG } }));
    for (const it of out.Items) {
      await doc.send(new DeleteCommand({ TableName: table, Key: table === T.cases ? { caseId: it.caseId } : { sightingId: it.sightingId } }));
    }
    console.log(`Borrados ${out.Items.length} de ${table}`);
  }
}

(process.argv.includes('--delete') ? remove() : seed()).catch((e) => { console.error(e); process.exit(1); });
