'use strict';
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, TransactWriteCommand } = require('@aws-sdk/lib-dynamodb');

const doc = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

// Nombres de tabla desde variables de entorno (coherente con activity.js, claims.js y guard.js).
const T = {
  cases: process.env.TABLE_CASES,
  history: process.env.TABLE_HISTORY,
  sightings: process.env.TABLE_SIGHTINGS,
  users: process.env.TABLE_USERS,
  verifications: process.env.TABLE_VERIFICATIONS,
  phoneClaims: process.env.TABLE_PHONE_CLAIMS,
  activity: process.env.TABLE_ACTIVITY,
};

// items: [{ Put | Update | Delete | ConditionCheck }, ...] en formato lib-dynamodb.
function transactWrite(items) {
  return doc.send(new TransactWriteCommand({ TransactItems: items }));
}

module.exports = { doc, T, transactWrite };
