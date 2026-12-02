'use strict';
// Bug condition exploration (sighting-image-upload-fix, task 1).
// Property 1: presigned PUT URLs must not carry SDK checksum params, which S3
// would validate against the real body (the signed value is for an empty body).
// Uses the REAL @aws-sdk/client-s3 (no mocks). The SDK is not a root dependency,
// so it is resolved from the installed Lambda build dirs when absent.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const Module = require('node:module');

const root = path.join(__dirname, '..');
const sdkDirs = ['cases', 'sightings'].map((n) => path.join(root, 'aux_files', 'build', n, 'node_modules'));
const sdkDir = sdkDirs.find((d) => fs.existsSync(path.join(d, '@aws-sdk', 'client-s3')));
if (!sdkDir) throw new Error('No installed @aws-sdk/client-s3 found (run install/deploy.ps1 packaging or npm i in lambdas/cases)');
process.env.NODE_PATH = [sdkDir, process.env.NODE_PATH].filter(Boolean).join(path.delimiter);
Module._initPaths();

process.env.MEDIA_BUCKET = 'test-bucket';
process.env.AWS_REGION = 'us-east-1';
process.env.AWS_ACCESS_KEY_ID = 'AKIATESTTESTTESTTEST';
process.env.AWS_SECRET_ACCESS_KEY = 'testsecretkeytestsecretkeytestsecretkey';

const { presignUpload } = require('../lambdas/shared/media');
const sdkVersion = require(path.join(sdkDir, '@aws-sdk', 'client-s3', 'package.json')).version;

const CHECKSUM_PARAMS = ['x-amz-checksum-crc32', 'x-amz-sdk-checksum-algorithm'];

const cases = [];
for (const type of ['image/jpeg', 'image/png']) {
  for (const withLength of [false, true]) {
    for (const [label, prefix, expires] of [
      ['sighting', 'sightings/pending/user-sub', 900],
      ['case media', 'cases/case-1/main', 300],
    ]) {
      cases.push({ type, withLength, label, prefix, expires });
    }
  }
}

for (const c of cases) {
  test(`presignUpload ${c.label} ${c.type} ${c.withLength ? 'with' : 'without'} contentLength has no checksum params (SDK ${sdkVersion})`, async () => {
    const r = await presignUpload(c.prefix, c.type, false, c.expires, c.withLength ? 12345 : undefined);
    const url = new URL(r.uploadUrl);
    const q = new Map([...url.searchParams].map(([k, v]) => [k.toLowerCase(), v]));

    assert.ok(q.has('x-amz-signature'), 'URL must be signed');
    assert.match(q.get('x-amz-signedheaders') || '', /content-type/, 'content-type must be signed');
    assert.ok(r.key.startsWith(c.prefix + '/'));

    const found = CHECKSUM_PARAMS.filter((p) => q.has(p));
    assert.deepEqual(found, [], `presigned URL carries checksum params ${found.map((p) => `${p}=${q.get(p)}`).join(', ')}`);
  });
}

// Root cause 2: page origin vs CORS (config.ps1 feeds both the bucket CORS rule and CORS_ORIGIN).
test('configured CorsOrigin is a wildcard or a bare http(s) origin', () => {
  const cfg = fs.readFileSync(path.join(root, 'install', 'config.ps1'), 'utf8');
  const m = cfg.match(/^\$CorsOrigin\s*=\s*'([^']*)'/m);
  assert.ok(m, 'CorsOrigin not found in install/config.ps1');
  const v = m[1];
  assert.ok(v === '*' || /^https?:\/\/[^/]+$/.test(v), `unexpected CorsOrigin: ${v}`);
});

// Design expects ContentType to be signed. Kept separate from the checksum property
// because the presigner does not sign content-type by default (it hoists it out of
// SignedHeaders), so this is a distinct finding.
for (const type of ['image/jpeg', 'image/png']) {
  test(`presigned URL signs content-type for ${type} (SDK ${sdkVersion})`, async () => {
    const r = await presignUpload('cases/case-1/main', type, false, 300);
    const q = new URL(r.uploadUrl).searchParams;
    assert.match(q.get('X-Amz-SignedHeaders') || '', /content-type/, 'SignedHeaders=' + q.get('X-Amz-SignedHeaders'));
  });
}