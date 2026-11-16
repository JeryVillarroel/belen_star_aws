'use strict';
// Invocada directamente por otras Lambdas (InvocationType=Event). No expuesta por API Gateway.
const { randomUUID } = require('node:crypto');
const msg = require('./messages');

const list = (v) => (v || '').split(',').map((s) => s.trim()).filter(Boolean);
const KNOWN = new Set(['CASE_CREATED', 'STATUS_CHANGED', 'SIGHTING_REPORTED']);

function defaultDeps() {
  const { GetCommand, QueryCommand } = require('@aws-sdk/lib-dynamodb');
  const { SESv2Client, SendEmailCommand } = require('@aws-sdk/client-sesv2');
  const { doc, T } = require('./shared/db');
  const kapso = require('./shared/kapso');
  const { buildEvent, recordActivity } = require('./shared/activity');
  const ses = new SESv2Client({});
  return {
    getCase: async (caseId) => (await doc.send(new GetCommand({ TableName: T.cases, Key: { caseId } }))).Item,
    getSighting: async (caseId, sightingId) => {
      const r = await doc.send(new QueryCommand({
        TableName: T.sightings, IndexName: 'caseId-createdAt-index', KeyConditionExpression: 'caseId = :c',
        ExpressionAttributeValues: { ':c': caseId }, ScanIndexForward: false, Limit: 50,
      }));
      return (r.Items || []).find((x) => x.sightingId === sightingId);
    },
    sendEmail: async (to, subject, text) => {
      await ses.send(new SendEmailCommand({
        FromEmailAddress: process.env.SES_FROM_EMAIL, Destination: { ToAddresses: [to] },
        Content: { Simple: { Subject: { Data: subject, Charset: 'UTF-8' }, Body: { Text: { Data: text, Charset: 'UTF-8' } } } },
      }));
    },
    sendWhatsapp: (to, text) => kapso.sendText(to, text),
    record: (type, userSub, attrs) => recordActivity(buildEvent(type, userSub, attrs, Date.now(), randomUUID())),
    sesFrom: () => process.env.SES_FROM_EMAIL,
    policeEmails: () => list(process.env.POLICE_EMAILS),
    policePhones: () => list(process.env.POLICE_PHONES),
  };
}

const reason = (e) => String((e && e.message) || e).slice(0, 200);

// Envía por un canal a una lista de destinatarios, de forma independiente.
// Devuelve 'sent' | 'failed' | 'skipped' agregado.
async function sendChannel(channel, recipients, caseId, send) {
  let sent = 0; let failed = 0;
  if (!recipients.length) {
    console.log(JSON.stringify({ event: 'notify_skipped', caseId, channel, reason: 'missing contact' }));
    return 'skipped';
  }
  for (const to of recipients) {
    if (!to) {
      console.log(JSON.stringify({ event: 'notify_skipped', caseId, channel, reason: 'missing contact' }));
      continue;
    }
    try { await send(to); sent += 1; } catch (e) {
      failed += 1;
      console.error(JSON.stringify({ event: 'notify_failed', caseId, channel, reason: reason(e) }));
    }
  }
  if (sent) return 'sent';
  return failed ? 'failed' : 'skipped';
}

function createHandler(deps = defaultDeps()) {
  return async (event) => {
    const type = event && event.type;
    const caseId = event && event.caseId;
    if (!KNOWN.has(type)) {
      console.log(JSON.stringify({ event: 'notify_ignored', type, caseId, reason: 'unknown type' }));
      return { ok: false, error: 'unknown event type' };
    }
    let c;
    try { c = caseId ? await deps.getCase(caseId) : null; } catch (e) {
      console.error(JSON.stringify({ event: 'notify_case_read_failed', type, caseId, reason: reason(e) }));
      return { ok: false, error: 'case read failed' };
    }
    if (!c) {
      console.log(JSON.stringify({ event: 'notify_ignored', type, caseId, reason: 'case not found' }));
      return { ok: false, error: 'case not found' };
    }

    let content;
    const police = { emails: [], phones: [] };
    if (type === 'CASE_CREATED') content = msg.buildCaseCreated(c);
    else if (type === 'STATUS_CHANGED') content = msg.buildStatusChanged(c, event.note);
    else {
      let s;
      try { s = await deps.getSighting(c.caseId, event.sightingId); } catch (e) {
        console.error(JSON.stringify({ event: 'notify_sighting_read_failed', type, caseId, reason: reason(e) }));
      }
      if (!s) {
        console.log(JSON.stringify({ event: 'notify_ignored', type, caseId, reason: 'sighting not found' }));
        return { ok: false, error: 'sighting not found' };
      }
      content = msg.buildSightingReported(c, s);
      police.emails = deps.policeEmails();
      police.phones = deps.policePhones();
    }

    const cc = c.complainant || {};
    const emails = [cc.email, ...police.emails];
    const phones = [cc.phone, ...police.phones];
    const emailRecipients = emails.filter(Boolean);
    const phoneRecipients = phones.filter(Boolean);
    if (!cc.email) console.log(JSON.stringify({ event: 'notify_skipped', caseId, channel: 'email', reason: 'missing contact' }));
    if (!cc.phone) console.log(JSON.stringify({ event: 'notify_skipped', caseId, channel: 'whatsapp', reason: 'missing contact' }));

    const noSender = !deps.sesFrom();
    if (noSender) console.error(JSON.stringify({ event: 'notify_failed', caseId, channel: 'email', reason: 'SES sender not configured' }));
    const [em, wa] = await Promise.all([
      noSender && emailRecipients.length
        ? 'failed'
        : sendChannel('email', emailRecipients, caseId, (to) => deps.sendEmail(to, content.subject, content.text)),
      sendChannel('whatsapp', phoneRecipients, caseId, (to) => deps.sendWhatsapp(to, content.text)),
    ]);

    const ownerSub = c.ownerSub;
    await Promise.all([['email', em], ['whatsapp', wa]].map(async ([channel, result]) => {
      try { await deps.record('NOTIFICATION_SENT', ownerSub, { caseId: c.caseId, channel, result }); } catch (_) { /* nunca falla */ }
    }));
    return { ok: true, email: em, whatsapp: wa };
  };
}

exports.createHandler = createHandler;
let cached;
exports.handler = (event) => (cached || (cached = createHandler()))(event);
