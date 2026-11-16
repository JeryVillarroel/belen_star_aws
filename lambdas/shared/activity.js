'use strict';

const { safeLog } = require('./log');

// Builds one Activity_Event item (pure).
// eventKey = ts + '#' + eventId; day = UTC date (YYYY-MM-DD) of ts.
function buildEvent(type, userSub, attrs, now, eventId) {
  const ts = new Date(now).toISOString();
  return {
    ...(attrs || {}),
    userSub,
    eventType: type,
    eventId,
    eventKey: `${ts}#${eventId}`,
    ts,
    day: ts.slice(0, 10),
  };
}

// One PutItem; any failure is logged and swallowed. Never throws.
// `client` and `table` are injectable for tests.
async function recordActivity(event, client, table) {
  try {
    let doc = client;
    if (!doc) ({ doc } = require('./db'));
    const { PutCommand } = require('@aws-sdk/lib-dynamodb');
    await doc.send(new PutCommand({
      TableName: table || process.env.TABLE_ACTIVITY,
      Item: event,
    }));
    return true;
  } catch (err) {
    try {
      safeLog('activity_write_failed', {
        name: err && err.name,
        eventType: event && event.eventType,
      });
    } catch { /* never throw */ }
    return false;
  }
}

module.exports = { buildEvent, recordActivity };
