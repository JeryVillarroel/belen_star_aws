'use strict';
// Public, read-only Content_API: GET /public/info-content?country=&lang=
// Only Query by pk is used (never Scan). No personal data is stored or returned.

const crypto = require('node:crypto');
const { QueryCommand } = require('@aws-sdk/lib-dynamodb');
const { wrap, res, HttpError } = require('../shared/http');
const { doc } = require('../shared/db');
const { safeLog } = require('../shared/log');
const { publicContactsFor, LANGS, ISO_COUNTRY_CODES } = require('../shared/siteContent');

const ISO_CC = /^[A-Z]{2}$/;
const CACHE_CONTROL = 'public, max-age=300, stale-while-revalidate=86400';
const CONCURRENCY = 25;

const tableName = () => process.env.TABLE_SITE_CONTENT;

async function queryPk(pk) {
  const items = [];
  let key;
  do {
    const out = await doc.send(new QueryCommand({
      TableName: tableName(),
      KeyConditionExpression: 'pk = :pk',
      ExpressionAttributeValues: { ':pk': pk },
      ExclusiveStartKey: key,
    }));
    items.push(...(out.Items || []));
    key = out.LastEvaluatedKey;
  } while (key);
  return items;
}

async function queryAllPks(pks) {
  const items = [];
  for (let i = 0; i < pks.length; i += CONCURRENCY) {
    const batch = await Promise.all(pks.slice(i, i + CONCURRENCY).map(queryPk));
    for (const b of batch) items.push(...b);
  }
  return items;
}

// Without a country filter every CONTACTS# partition is read (one Query per known partition).
const allContactPks = () => ['CONTACTS#INTL', ...[...ISO_COUNTRY_CODES].map((c) => `CONTACTS#${c}`)];

async function getInfoContent(event) {
  const qs = (event && event.queryStringParameters) || {};
  const { country, lang } = qs;
  const bad = [];
  if (country !== undefined && country !== 'INTL' && !ISO_CC.test(country)) bad.push('country');
  if (lang !== undefined && !LANGS.includes(lang)) bad.push('lang');
  if (bad.length) throw new HttpError(400, 'Datos inválidos', bad);

  let contacts;
  let configItems;
  let sources;
  try {
    const pks = country === undefined
      ? allContactPks()
      : [...new Set([`CONTACTS#${country}`, 'CONTACTS#INTL'])];
    [contacts, configItems, sources] = await Promise.all([
      queryAllPks(pks), queryPk('SITE'), queryPk('SOURCES'),
    ]);
  } catch (err) {
    safeLog('info_content_read_error', { name: err && err.name });
    throw new HttpError(503, 'Servicio no disponible');
  }

  const config = configItems.find((i) => i.sk === 'CONFIG') || null;
  const body = publicContactsFor(contacts, country, config, sources);
  const etag = `"${crypto.createHash('sha256').update(JSON.stringify(body)).digest('hex')}"`;
  const headers = { ETag: etag, 'Cache-Control': CACHE_CONTROL };

  const h = (event && event.headers) || {};
  const inm = h['If-None-Match'] || h['if-none-match'];
  if (inm && inm.split(',').map((s) => s.trim().replace(/^W\//, '')).includes(etag)) {
    return { ...res(304, {}, headers), body: '' };
  }
  return res(200, body, headers);
}

const handler = wrap(async (event) => getInfoContent(event));

module.exports = { handler, getInfoContent };
