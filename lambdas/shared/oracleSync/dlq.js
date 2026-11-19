'use strict';
// Mensajes de DLQ sin PII: solo type, sourceTable, keys, sequenceNumber, reasonCode, attempts, failedAt.
// Nunca se incluyen NewImage/OldImage ni el texto del error (podría contener datos).

const TYPES = ['RECORD', 'BATCH_INFO'];
const TABLES = ['cases', 'sightings', 'history'];
const KEY_NAMES = ['caseId', 'sightingId', 'ts'];
const REASON_RE = /^[A-Za-z0-9_.:-]{1,64}$/;
const SEQ_RE = /^\d{1,40}$/;

function pickKeys(keys) {
  const out = {};
  if (!keys || typeof keys !== 'object') return out;
  for (const name of KEY_NAMES) {
    const v = keys[name];
    if (typeof v === 'string' || typeof v === 'number') out[name] = String(v);
  }
  return out;
}

/**
 * Constructor puro del mensaje (objeto). Descarta cualquier campo no permitido.
 * @param {{type?:string, sourceTable:string, keys:object, sequenceNumber?:string|number,
 *          reasonCode?:string, attempts?:number, failedAt?:Date|string|number}} input
 */
function buildDlqMessage(input = {}) {
  const type = TYPES.includes(input.type) ? input.type : 'RECORD';
  const sourceTable = TABLES.includes(input.sourceTable) ? input.sourceTable : 'unknown';
  const seqRaw = input.sequenceNumber == null ? '' : String(input.sequenceNumber);
  const sequenceNumber = SEQ_RE.test(seqRaw) ? seqRaw : null;
  const reasonCode = typeof input.reasonCode === 'string' && REASON_RE.test(input.reasonCode)
    ? input.reasonCode : 'UNKNOWN';
  const attemptsNum = Number(input.attempts);
  const attempts = Number.isInteger(attemptsNum) && attemptsNum >= 0 ? attemptsNum : 1;
  const d = input.failedAt == null ? new Date() : new Date(input.failedAt);
  const failedAt = Number.isNaN(d.getTime()) ? new Date().toISOString() : d.toISOString();
  return { type, sourceTable, keys: pickKeys(input.keys), sequenceNumber, reasonCode, attempts, failedAt };
}

function buildDlqBody(input) {
  return JSON.stringify(buildDlqMessage(input));
}

function resolveQueueUrl(queueUrl) {
  return queueUrl || process.env.SYNC_DLQ_URL || process.env.DLQ_URL || '';
}

function defaultClient() {
  const { SQSClient } = require('@aws-sdk/client-sqs');
  return new SQSClient({});
}

/**
 * Envía un mensaje a la DLQ. `sqs` es inyectable ({ send(cmd) }); `SendMessageCommand` también.
 */
async function sendToDlq(input, { sqs, queueUrl, SendMessageCommand } = {}) {
  const url = resolveQueueUrl(queueUrl);
  if (!url) throw new Error('DLQ no configurada (SYNC_DLQ_URL)');
  const Cmd = SendMessageCommand || require('@aws-sdk/client-sqs').SendMessageCommand;
  const client = sqs || defaultClient();
  const body = buildDlqBody(input);
  await client.send(new Cmd({ QueueUrl: url, MessageBody: body }));
  return JSON.parse(body);
}

module.exports = { buildDlqMessage, buildDlqBody, sendToDlq, TYPES, TABLES };
