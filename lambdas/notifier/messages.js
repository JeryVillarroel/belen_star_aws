'use strict';
// Constructores puros de mensajes del notifier (sin AWS).

const STATUS_LABEL = {
  ACTIVO: 'Activo',
  EN_INVESTIGACION: 'En investigación',
  ENCONTRADO: 'Encontrado/Localizado',
  CERRADO: 'Cerrado',
};
const NOTE_MAX = 1000;

const mapsUrl = (l) => `https://www.google.com/maps?q=${l.lat},${l.lon}`;
const statusLabel = (s) => STATUS_LABEL[s] || String(s);
const truncateNote = (n) => String(n).slice(0, NOTE_MAX);

function scoreText(score) {
  return score === null || score === undefined ? 'no disponible (revisión manual)' : `${score}%`;
}

function buildCaseCreated(c) {
  const name = c.person.fullName;
  return {
    subject: `Caso registrado: ${name}`,
    text: `Su reporte de desaparición de ${name} fue registrado.\nCaso: ${c.caseId}\nEstado: ${statusLabel(c.status)}\nPuede seguir su avance en la plataforma.`,
  };
}

function buildStatusChanged(c, note) {
  const name = c.person.fullName;
  const n = note ? `\nNota: ${truncateNote(note)}` : '';
  return {
    subject: `Actualización del caso de ${name}`,
    text: `El caso de ${name} cambió a: ${statusLabel(c.status)}.${n}\nCaso: ${c.caseId}`,
  };
}

function buildSightingReported(c, s) {
  const name = c.person.fullName;
  const score = scoreText(s.matchScore);
  const likely = s.likelyMatch ? 'Sí (ALTA)' : 'No';
  const reporter = s.reporter || {};
  const contact = [reporter.phone, reporter.email].filter(Boolean).join(' / ');
  return {
    subject: `Posible identificación de ${name} (${score})`,
    text: `Posible identificación de ${name}.\nCoincidencia facial: ${score}\nProbable coincidencia: ${likely}\nUbicación: ${s.location ? mapsUrl(s.location) : 'no disponible'}\nDescripción: ${s.description}${contact ? `\nContacto del reportante: ${contact}` : ''}\nCaso: ${c.caseId}`,
  };
}

module.exports = { STATUS_LABEL, NOTE_MAX, statusLabel, truncateNote, scoreText, buildCaseCreated, buildStatusChanged, buildSightingReported };
