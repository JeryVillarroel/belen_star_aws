'use strict';
// Localización compartida de afiches y reportes. Idiomas: es (por defecto) y en.
// Los valores es copian exactamente los textos originales de poster/index.js, report/index.js y reportData.js.

const LANGS = ['es', 'en'];
const DEFAULT_LANG = 'es';

// 'en', 'EN', 'en-US', 'en_GB' -> 'en'. Cualquier otro valor (vacío, 'fr', no cadena) -> 'es'.
function resolveLang(raw) {
  if (typeof raw !== 'string') return DEFAULT_LANG;
  const m = /^\s*([a-z]{2,3})(?:[-_][a-z0-9]+)*\s*$/i.exec(raw);
  return m && m[1].toLowerCase() === 'en' ? 'en' : DEFAULT_LANG;
}

const plural = (n, one, other) => (n === 1 ? one : other);

const DICT = {
  es: {
    // Afiche
    posterWanted: 'SE BUSCA',
    posterNoPhoto: 'Sin fotografía',
    posterAge: (age) => `Edad: ${age} años`,
    posterGender: (g) => `Género: ${g}`,
    posterHeight: (h) => `Estatura: ${h}`,
    posterMarks: (m) => `Señas: ${m}`,
    posterNA: 'N/D',
    posterLastSeen: 'Visto por última vez',
    posterClothing: 'Vestimenta',
    posterUrgentMed: 'REQUIERE MEDICACIÓN URGENTE',
    posterScanQr: 'Escanee el QR con los datos del caso',
    posterContact: (c) => `Si tiene información llame al ${c}`,
    posterCaseShare: (id) => `Caso ${id} · Compártalo`,
    // Reporte
    notAvailable: 'No disponible',
    matchNA: 'N/D',
    status: { ACTIVO: 'Activo', EN_INVESTIGACION: 'En investigación', ENCONTRADO: 'Encontrado', CERRADO: 'Cerrado' },
    police: { NO_REPORTADO: 'No reportada', EN_TRAMITE: 'En trámite', REGISTRADO: 'Registrada' },
    ageText: (n) => `${n} años`,
    heightText: (h) => `${h} cm`,
    extraImagesNote: (n) => `${n} imagen${plural(n, '', 'es')} más no incluida${plural(n, '', 's')}`,
    videosNote: (n) => `${n} video${plural(n, '', 's')} adjunto${plural(n, '', 's')} (no incluido${plural(n, '', 's')} en el PDF)`,
    physicalBuild: (v) => `Complexión ${v}`,
    physicalHair: (v) => `Cabello ${v}`,
    physicalSkin: (v) => `Piel ${v}`,
    physicalFace: (v) => `Rostro ${v}`,
    medicalMedication: (v) => `Medicación: ${v}`,
    medicalPhysical: (v) => `Discapacidades físicas: ${v}`,
    medicalCognitive: (v) => `Condiciones cognitivas: ${v}`,
    medicalNotes: (v) => `Notas: ${v}`,
    legalNumber: (v) => `N.º ${v}`,
    // Publicación (pie de foto). Pie = `${captionWanted}: ${captionBody(...)}. ${captionMore}: ${url} ${captionHashtags}`
    captionWanted: 'SE BUSCA',
    captionBody: (name, age, lastSeen, address) =>
      `${name}, ${age} años. Visto por última vez el ${lastSeen}${address ? ' en ' + address : ''}`,
    captionMore: 'Más información',
    captionHashtags: '#PersonaDesaparecida #AyudaACompartir',
    // Errores
    errNotFound: 'Caso no encontrado',
    errForbidden: 'No tiene acceso a este caso',
    errMethodNotAllowed: 'Método no permitido',
    errUnauthenticated: 'No autenticado',
    errPosterPhoto: 'No se pudo obtener la fotografía principal del caso',
    errPosterQr: 'No se pudo generar el código QR',
    errPosterImage: 'No se pudo generar la imagen del afiche',
    errPosterTimeout: 'La generación del afiche superó el tiempo límite',
    errPosterStore: 'No se pudo guardar el afiche',
    errPosterSign: 'No se pudo firmar la URL del afiche',
    errPosterGeneric: 'No se pudo generar el afiche',
    errReportData: 'No se pudieron reunir los datos del reporte',
    errReportNotConfigured: 'Generador de reportes no configurado',
    errReportPdf: 'No se pudo generar el PDF del reporte',
    errReportStore: 'No se pudo guardar el reporte',
    errReportSign: 'No se pudo firmar la URL del reporte',
    errReportGeneric: 'No se pudo generar el reporte',
  },
  en: {
    posterWanted: 'MISSING',
    posterNoPhoto: 'No photo',
    posterAge: (age) => `Age: ${age}`,
    posterGender: (g) => `Gender: ${g}`,
    posterHeight: (h) => `Height: ${h}`,
    posterMarks: (m) => `Marks: ${m}`,
    posterNA: 'N/A',
    posterLastSeen: 'Last seen',
    posterClothing: 'Clothing',
    posterUrgentMed: 'REQUIRES URGENT MEDICATION',
    posterScanQr: 'Scan the QR for the case details',
    posterContact: (c) => `If you have information, call ${c}`,
    posterCaseShare: (id) => `Case ${id} · Please share`,
    notAvailable: 'Not available',
    matchNA: 'N/A',
    status: { ACTIVO: 'Active', EN_INVESTIGACION: 'Under investigation', ENCONTRADO: 'Found', CERRADO: 'Closed' },
    police: { NO_REPORTADO: 'Not reported', EN_TRAMITE: 'In progress', REGISTRADO: 'Registered' },
    ageText: (n) => `${n} ${plural(n, 'year', 'years')}`,
    heightText: (h) => `${h} cm`,
    extraImagesNote: (n) => `${n} more ${plural(n, 'image', 'images')} not included`,
    videosNote: (n) => `${n} ${plural(n, 'video', 'videos')} attached (not included in the PDF)`,
    physicalBuild: (v) => `Build ${v}`,
    physicalHair: (v) => `Hair ${v}`,
    physicalSkin: (v) => `Skin ${v}`,
    physicalFace: (v) => `Face ${v}`,
    medicalMedication: (v) => `Medication: ${v}`,
    medicalPhysical: (v) => `Physical disabilities: ${v}`,
    medicalCognitive: (v) => `Cognitive conditions: ${v}`,
    medicalNotes: (v) => `Notes: ${v}`,
    legalNumber: (v) => `No. ${v}`,
    captionWanted: 'MISSING',
    captionBody: (name, age, lastSeen, address) =>
      `${name}, ${age} years old. Last seen on ${lastSeen}${address ? ' at ' + address : ''}`,
    captionMore: 'More info',
    captionHashtags: '#MissingPerson #HelpShare',
    errNotFound: 'Case not found',
    errForbidden: 'You do not have access to this case',
    errMethodNotAllowed: 'Method not allowed',
    errUnauthenticated: 'Not authenticated',
    errPosterPhoto: "Could not retrieve the case's main photo",
    errPosterQr: 'Could not generate the QR code',
    errPosterImage: 'Could not generate the poster image',
    errPosterTimeout: 'Poster generation exceeded the time limit',
    errPosterStore: 'Could not save the poster',
    errPosterSign: 'Could not sign the poster URL',
    errPosterGeneric: 'Could not generate the poster',
    errReportData: 'Could not gather the report data',
    errReportNotConfigured: 'Report generator not configured',
    errReportPdf: 'Could not generate the report PDF',
    errReportStore: 'Could not save the report',
    errReportSign: 'Could not sign the report URL',
    errReportGeneric: 'Could not generate the report',
  },
};

// Acepta cualquier valor: se resuelve con resolveLang.
const messages = (lang) => DICT[resolveLang(lang)];
const dateLocale = (lang) => (resolveLang(lang) === 'en' ? 'en-US' : 'es-GT');

// Idioma: ?lang, primer tag de Accept-Language, campo lang (invocación directa), es.
function langFromEvent(event) {
  const q = event && event.queryStringParameters && event.queryStringParameters.lang;
  if (q) return resolveLang(q);
  const h = (event && event.headers) || {};
  const key = Object.keys(h).find((k) => k.toLowerCase() === 'accept-language');
  const first = key && typeof h[key] === 'string' ? h[key].split(',')[0].split(';')[0].trim() : '';
  if (first) return resolveLang(first);
  return resolveLang(event && event.lang);
}

module.exports = { LANGS, DEFAULT_LANG, resolveLang, messages, dateLocale, langFromEvent };
