'use strict';
// Genera openapi.json (Swagger 2.0 con extensiones de API Gateway) a partir de routes.json.
// Uso: node build-openapi.js <region> <accountId> <prefix> <userPoolArn> <salida>
const fs = require('fs');
const path = require('path');
const [region, account, prefix, poolArn, out] = process.argv.slice(2);
if (!out) { console.error('Uso: node build-openapi.js <region> <accountId> <prefix> <userPoolArn> <salida>'); process.exit(1); }

function die(msg) { console.error(`build-openapi: ${msg}`); process.exit(1); }
let routes;
try {
  routes = JSON.parse(fs.readFileSync(path.join(__dirname, 'routes.json'), 'utf8'));
} catch (e) { die(`no se pudo leer routes.json: ${e.message}`); }
if (!Array.isArray(routes)) die('routes.json debe ser un arreglo');
routes.forEach((r, i) => {
  for (const k of ['method', 'path', 'fn']) {
    if (!r || typeof r[k] !== 'string' || !r[k].trim()) die(`la ruta #${i} no tiene "${k}"`);
  }
});
const fnArn = (fn) => `arn:aws:lambda:${region}:${account}:function:${prefix}-${fn}`;
const cors = { 'Access-Control-Allow-Origin': "'*'", 'Access-Control-Allow-Headers': "'Content-Type,Authorization'", 'Access-Control-Allow-Methods': "'GET,POST,PUT,DELETE,OPTIONS'" };
const corsHeaders = Object.fromEntries(Object.keys(cors).map((h) => [h, { type: 'string' }]));

const paths = {};
for (const r of routes) {
  const params = [...r.path.matchAll(/\{(\w+)\}/g)].map((m) => ({ name: m[1], in: 'path', required: true, type: 'string' }));
  for (const q of r.query || []) params.push({ name: q, in: 'query', required: false, type: 'string' });
  paths[r.path] = paths[r.path] || {};
  paths[r.path][r.method.toLowerCase()] = {
    summary: r.summary, produces: ['application/json'], parameters: params,
    responses: { 200: { description: 'OK' } },
    ...(r.auth ? { security: [{ cognito: [] }] } : {}),
    'x-amazon-apigateway-integration': {
      type: 'aws_proxy', httpMethod: 'POST', passthroughBehavior: 'when_no_match',
      uri: `arn:aws:apigateway:${region}:lambda:path/2015-03-31/functions/${fnArn(r.fn)}/invocations`,
    },
  };
}
for (const [p, ops] of Object.entries(paths)) {
  const params = [...p.matchAll(/\{(\w+)\}/g)].map((m) => ({ name: m[1], in: 'path', required: true, type: 'string' }));
  ops.options = {
    summary: 'CORS preflight', consumes: ['application/json'], produces: ['application/json'], parameters: params,
    responses: { 200: { description: 'OK', headers: corsHeaders } },
    'x-amazon-apigateway-integration': {
      type: 'mock', requestTemplates: { 'application/json': '{"statusCode": 200}' }, passthroughBehavior: 'when_no_match',
      responses: { default: { statusCode: '200', responseParameters: Object.fromEntries(Object.entries(cors).map(([h, v]) => [`method.response.header.${h}`, v])) } },
    },
  };
}

const api = {
  swagger: '2.0',
  info: { title: `${prefix}-api`, version: '1.0.0' },
  schemes: ['https'],
  securityDefinitions: {
    cognito: {
      type: 'apiKey', name: 'Authorization', in: 'header', 'x-amazon-apigateway-authtype': 'cognito_user_pools',
      'x-amazon-apigateway-authorizer': { type: 'cognito_user_pools', providerARNs: [poolArn] },
    },
  },
  paths,
  // Respuestas 4XX/5XX del gateway (401, 403, 429) también con cabeceras CORS.
  'x-amazon-apigateway-gateway-responses': {
    DEFAULT_4XX: { responseParameters: Object.fromEntries(Object.entries(cors).map(([h, v]) => [`gatewayresponse.header.${h}`, v])) },
    DEFAULT_5XX: { responseParameters: Object.fromEntries(Object.entries(cors).map(([h, v]) => [`gatewayresponse.header.${h}`, v])) },
  },
};
fs.writeFileSync(out, JSON.stringify(api, null, 2));
console.log(`openapi generado: ${out} (${routes.length} rutas)`);
