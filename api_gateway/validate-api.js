'use strict';
// Validación de respuestas de los servicios REST desplegados (Node >= 18, sin dependencias).
//
// Variables de entorno:
//   API_URL (obligatoria, con stage)
//   TOKEN_OWNER        id token de un Denunciante verificado (obligatorio)
//   TOKEN_OTHER        id token de otro Denunciante verificado (403 en caso ajeno)
//   TOKEN_POLICE       id token de Policia (personal)
//   TOKEN_ADMIN        id token de Administrador
//   TOKEN_UNVERIFIED   id token de un usuario con whatsappVerified = false
//   TOKEN_DISABLED     id token de un usuario deshabilitado (fixture)
//   CASE_TOKEN         Case_Token vigente de TOKEN_OWNER (para crear un caso; un solo uso)
//   CASE_ID            caso existente de TOKEN_OWNER (si no hay CASE_TOKEN)
//   WHATSAPP_CODE      código vigente para POST /users/me/whatsapp/verify (opcional)
//   CASE_VERIFY_CODE   código vigente para POST /cases/verification/confirm (opcional)
//   VALIDATE_SEND_CODES=1  también prueba las solicitudes de código (envían WhatsApp real por Kapso y reemplazan códigos sembrados)
// Uso: node validate-api.js   (código de salida 0 si todo pasa, 1 si alguna falla, 2 si falta configuración)
const fs = require('fs');
const path = require('path');

const API = (process.env.API_URL || '').replace(/\/$/, '');
const T = {
  owner: process.env.TOKEN_OWNER, other: process.env.TOKEN_OTHER, police: process.env.TOKEN_POLICE,
  admin: process.env.TOKEN_ADMIN, unverified: process.env.TOKEN_UNVERIFIED, disabled: process.env.TOKEN_DISABLED,
};
const TIMEOUT_MS = 30000;
if (!API || !T.owner) { console.error('Defina API_URL y TOKEN_OWNER'); process.exit(2); }

let routes;
try {
  routes = JSON.parse(fs.readFileSync(path.join(__dirname, 'routes.json'), 'utf8'));
  if (!Array.isArray(routes)) throw new Error('routes.json debe ser un arreglo');
} catch (e) { console.error(`No se pudo leer routes.json: ${e.message}`); process.exit(2); }

const routeOf = (method, p) => routes.find((r) => r.method === method && r.path === p) || {};
const failures = [];
let passed = 0, skipped = 0;
const ok = (name) => { passed++; console.log(`  OK    ${name}`); };
const fail = (name, expected, actual) => { failures.push({ name, expected, actual }); console.log(`  FALLA ${name}: esperado ${expected}; actual ${actual}`); };
const skip = (name, why) => { skipped++; console.log(`  SKIP  ${name}: ${why}`); };

// Nunca lanza: tiempo agotado o fallo de conexión se devuelven en `error`.
async function call(method, p, { token, body, raw } = {}) {
  try {
    const r = await fetch(API + p, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: token } : {}) },
      body: body === undefined ? undefined : (raw ? body : JSON.stringify(body)),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    let json = null; try { json = await r.json(); } catch { /* sin cuerpo JSON */ }
    return { status: r.status, json, headers: r.headers };
  } catch (e) {
    const timeout = e && (e.name === 'TimeoutError' || e.name === 'AbortError');
    return { error: timeout ? `timeout (>${TIMEOUT_MS / 1000}s)` : `fallo de conexión (${e && (e.cause && e.cause.code || e.message)})` };
  }
}

const show = (res) => (res.error ? res.error : `status ${res.status} ${JSON.stringify(res.json)}`);
const pick = (obj, key) => key.split('.').reduce((a, p) => (a == null ? a : a[p]), obj);

// route: { method, path, success, fields } de routes.json; shape opcional de tipos adicionales.
function check(name, res, expectedStatus, { fields, shape, code, json = true } = {}) {
  if (res.error) return fail(name, `status ${expectedStatus}`, res.error);
  if (res.status !== expectedStatus) return fail(name, `status ${expectedStatus}`, show(res));
  if (json) {
    const ct = res.headers.get('content-type') || '';
    if (!/^application\/json/i.test(ct)) return fail(name, 'Content-Type application/json', `Content-Type '${ct}'`);
  }
  if (!res.headers.get('access-control-allow-origin')) return fail(name, 'cabecera CORS', 'ausente');
  if (code && !(res.json && res.json.code === code)) return fail(name, `código ${code}`, show(res));
  for (const f of fields || []) {
    const v = pick(res.json, f);
    if (v === undefined) return fail(name, `campo '${f}' presente`, `ausente en ${JSON.stringify(res.json)}`);
  }
  for (const [k, t] of Object.entries(shape || {})) {
    const v = pick(res.json, k);
    const good = t === 'array' ? Array.isArray(v) : t === 'any' ? v !== undefined && v !== null : typeof v === t;
    if (!good) return fail(name, `campo '${k}' de tipo ${t}`, `valor ${JSON.stringify(v)}`);
  }
  ok(name);
}

// 400 con lista de errores no vacía.
function checkBad(name, res) {
  if (res.error) return fail(name, 'status 400 con lista de errores', res.error);
  const list = res.json && (Array.isArray(res.json.details) ? res.json.details : Array.isArray(res.json.errors) ? res.json.errors : null);
  if (res.status !== 400) return fail(name, 'status 400', show(res));
  if (!list || list.length < 1) return fail(name, 'lista de errores con al menos 1 entrada', JSON.stringify(res.json));
  ok(name);
}

const expect = (name, res, status, code) => check(name, res, status, { code });

// Descarga la URL prefirmada del reporte y comprueba que es un PDF (cabecera %PDF y tamaño razonable).
async function checkPdf(name, res) {
  const url = res && res.json && res.json.reportUrl;
  if (!url) return skip(name, 'sin reportUrl');
  try {
    const r = await fetch(url, { signal: AbortSignal.timeout(TIMEOUT_MS) });
    const buf = Buffer.from(await r.arrayBuffer());
    if (r.status !== 200) return fail(name, 'status 200', `status ${r.status}`);
    if (buf.subarray(0, 4).toString('latin1') !== '%PDF') return fail(name, 'cabecera %PDF', `primeros bytes ${JSON.stringify(buf.subarray(0, 8).toString('latin1'))}`);
    if (buf.length < 5000) return fail(name, 'PDF de más de 5 KB', `${buf.length} bytes`);
    ok(`${name} (${Math.round(buf.length / 1024)} KB)`);
  } catch (e) {
    fail(name, 'descarga del PDF', e && e.message);
  }
}

const validCase = () => ({
  person: { fullName: 'Persona de Prueba', nicknames: ['Pru'], age: 12, gender: 'F', nationality: 'GT', languages: ['es'] },
  physical: { heightCm: 140, build: 'delgada', hair: 'castaño largo', skinTone: 'trigueña', distinguishingMarks: ['lunar en mejilla izquierda'] },
  disappearance: { lastSeenAt: new Date(Date.now() - 3600e3).toISOString(), location: { lat: 14.6349, lon: -90.5069, address: 'Ciudad de Guatemala' }, clothing: 'Suéter azul y jeans', circumstances: 'Salió de la escuela' },
  medical: { needsUrgentMedication: true, medicationDetails: 'Insulina', cognitiveConditions: 'autismo' },
  legal: { policeReportStatus: 'EN_TRAMITE' },
  complainant: { fullName: 'Madre de Prueba', phone: '+50255512345', email: 'prueba@example.com' },
});

const ONBOARDING = ['GET /users/me', 'PUT /users/me', 'POST /users/me/whatsapp/code', 'POST /users/me/whatsapp/verify'];
const ZERO_ID = '00000000-0000-0000-0000-000000000000';
const ZERO_SUB = '00000000-0000-0000-0000-000000000001';

(async () => {
  console.log(`Validando ${API}`);

  // ---- 401 sin token en cada ruta protegida; ruta pública sin token
  console.log('\n[401 sin token]');
  for (const r of routes.filter((x) => x.auth !== false)) {
    const p = r.path.replace('{caseId}', ZERO_ID).replace('{userSub}', ZERO_SUB).replace('{channel}', 'facebook');
    const res = await call(r.method, p, { body: r.method === 'GET' ? undefined : {} });
    if (res.error) fail(`${r.method} ${r.path} sin token -> 401`, 'status 401', res.error);
    else if (res.status !== 401) fail(`${r.method} ${r.path} sin token -> 401`, 'status 401', show(res));
    else ok(`${r.method} ${r.path} sin token -> 401`);
  }
  console.log('\n[Ruta pública]');
  check('GET /public/cases (sin token) -> 200', await call('GET', '/public/cases?lat=14.6&lon=-90.5&limit=5'), 200, { shape: { items: 'array', count: 'number' } });
  checkBad('GET /public/cases lat inválida -> 400', await call('GET', '/public/cases?lat=999&lon=0'));

  // ---- Perfil propio y onboarding
  console.log('\n[Perfil y WhatsApp]');
  const me = await call('GET', '/users/me', { token: T.owner });
  const meR = routeOf('GET', '/users/me');
  check('GET /users/me', me, meR.success || 200, { fields: meR.fields });
  const ownerSub = me.json && me.json.userSub;
  const putMeR = routeOf('PUT', '/users/me');
  checkBad('PUT /users/me inválido -> 400', await call('PUT', '/users/me', { token: T.owner, body: { fullName: '', phone: 'no-es-telefono' } }));
  if (me.json && me.json.fullName) {
    check('PUT /users/me', await call('PUT', '/users/me', { token: T.owner, body: { fullName: me.json.fullName } }), putMeR.success || 200, { fields: putMeR.fields });
  } else skip('PUT /users/me', 'no se obtuvo el perfil');
  checkBad('POST /users/me/whatsapp/verify código inválido -> 400', await call('POST', '/users/me/whatsapp/verify', { token: T.owner, body: { code: 'abc' } }));
  const codeR = routeOf('POST', '/users/me/whatsapp/code'), verR = routeOf('POST', '/users/me/whatsapp/verify');
  // Las pruebas válidas de código de WhatsApp se ejecutan después de las guardas, porque verifican a TOKEN_UNVERIFIED.
  const SEND_CODES = process.env.VALIDATE_SEND_CODES === '1';

  // ---- Guardas: WHATSAPP_NOT_VERIFIED, USER_DISABLED
  console.log('\n[Guardas de usuario]');
  if (T.unverified) {
    const blocked = routes.filter((r) => r.auth !== false && !ONBOARDING.includes(`${r.method} ${r.path}`));
    for (const r of blocked) {
      const p = r.path.replace('{caseId}', ZERO_ID).replace('{userSub}', ZERO_SUB).replace('{channel}', 'facebook');
      expect(`${r.method} ${r.path} sin WhatsApp verificado -> 403 WHATSAPP_NOT_VERIFIED`,
        await call(r.method, p, { token: T.unverified, body: r.method === 'GET' ? undefined : {} }), 403, 'WHATSAPP_NOT_VERIFIED');
    }
    // POST /users/me/whatsapp/code se comprueba después de la verificación: pedirlo aquí enviaría un WhatsApp real
    // y reemplazaría el código sembrado (WHATSAPP_CODE).
    for (const key of ONBOARDING.filter((k) => k !== 'POST /users/me/whatsapp/code')) {
      const [method, p] = key.split(' ');
      const res = await call(method, p, { token: T.unverified, body: method === 'GET' ? undefined : (p.endsWith('verify') ? { code: '000000' } : {}) });
      if (res.error) fail(`${key} onboarding no devuelve WHATSAPP_NOT_VERIFIED`, 'sin 403 WHATSAPP_NOT_VERIFIED', res.error);
      else if (res.status === 403 && res.json && res.json.code === 'WHATSAPP_NOT_VERIFIED') fail(`${key} onboarding no devuelve WHATSAPP_NOT_VERIFIED`, 'sin 403 WHATSAPP_NOT_VERIFIED', show(res));
      else ok(`${key} (onboarding) no devuelve WHATSAPP_NOT_VERIFIED`);
    }
  } else skip('WHATSAPP_NOT_VERIFIED', 'TOKEN_UNVERIFIED no definido');
  if (T.unverified) {
    // Primero la confirmación con el código sembrado; solo si no hay código sembrado se pide uno nuevo (envía un mensaje real).
    if (process.env.WHATSAPP_CODE) {
      const ver = await call('POST', '/users/me/whatsapp/verify', { token: T.unverified, body: { code: process.env.WHATSAPP_CODE } });
      check('POST /users/me/whatsapp/verify', ver, verR.success || 200, { fields: verR.fields });
      // Ya verificado, la ruta responde 409 ALREADY_VERIFIED sin enviar mensaje: basta para comprobar que no aplica la guarda.
      if (ver.status === 200) {
        const res = await call('POST', '/users/me/whatsapp/code', { token: T.unverified, body: {} });
        if (res.status === 403 && res.json && res.json.code === 'WHATSAPP_NOT_VERIFIED') fail('POST /users/me/whatsapp/code onboarding no devuelve WHATSAPP_NOT_VERIFIED', 'sin 403 WHATSAPP_NOT_VERIFIED', show(res));
        else ok('POST /users/me/whatsapp/code (onboarding) no devuelve WHATSAPP_NOT_VERIFIED');
      } else skip('POST /users/me/whatsapp/code (onboarding)', 'la verificación previa falló');
    } else skip('POST /users/me/whatsapp/verify (válido)', 'WHATSAPP_CODE no definido');
    if (SEND_CODES && !process.env.WHATSAPP_CODE) {
      check('POST /users/me/whatsapp/code', await call('POST', '/users/me/whatsapp/code', { token: T.unverified, body: {} }), codeR.success || 200, { fields: codeR.fields });
    } else skip('POST /users/me/whatsapp/code', 'requiere VALIDATE_SEND_CODES=1 y sin WHATSAPP_CODE (envía WhatsApp real)');
  } else skip('POST /users/me/whatsapp/code y verify (válidos)', 'TOKEN_UNVERIFIED no definido');
  if (T.disabled) expect('GET /cases con usuario deshabilitado -> 403 USER_DISABLED', await call('GET', '/cases', { token: T.disabled }), 403, 'USER_DISABLED');
  else skip('USER_DISABLED', 'TOKEN_DISABLED no definido');

  // ---- Verificación de caso y Case_Token
  console.log('\n[Verificación de caso y Case_Token]');
  let caseToken = process.env.CASE_TOKEN;
  const reqR = routeOf('POST', '/cases/verification/request'), confR = routeOf('POST', '/cases/verification/confirm');
  checkBad('POST /cases/verification/confirm inválido -> 400', await call('POST', '/cases/verification/confirm', { token: T.owner, body: { code: 'abc' } }));
  if (process.env.CASE_VERIFY_CODE) {
    const conf = await call('POST', '/cases/verification/confirm', { token: T.owner, body: { code: process.env.CASE_VERIFY_CODE } });
    check('POST /cases/verification/confirm', conf, confR.success || 200, { fields: confR.fields });
    if (!caseToken && conf.json && conf.json.caseToken) caseToken = conf.json.caseToken;
  } else skip('POST /cases/verification/confirm (válido)', 'CASE_VERIFY_CODE no definido');
  if (SEND_CODES) {
    check('POST /cases/verification/request', await call('POST', '/cases/verification/request', { token: T.owner, body: {} }), reqR.success || 200, { fields: reqR.fields });
  } else skip('POST /cases/verification/request', 'requiere VALIDATE_SEND_CODES=1 (envía WhatsApp real)');
  for (const [label, token] of [['Policia', T.police], ['Administrador', T.admin]]) {
    if (!token) { skip(`verificación de caso como ${label} -> 403`, 'token no definido'); continue; }
    expect(`POST /cases/verification/request como ${label} -> 403`, await call('POST', '/cases/verification/request', { token, body: {} }), 403);
    expect(`POST /cases/verification/confirm como ${label} -> 403`, await call('POST', '/cases/verification/confirm', { token, body: { code: '123456' } }), 403);
  }
  expect('POST /cases sin caseToken -> 403 CASE_TOKEN_REQUIRED', await call('POST', '/cases', { token: T.owner, body: validCase() }), 403, 'CASE_TOKEN_REQUIRED');
  expect('POST /cases con caseToken mal formado -> 403 CASE_TOKEN_INVALID', await call('POST', '/cases', { token: T.owner, body: { ...validCase(), caseToken: 'mal-formado' } }), 403, 'CASE_TOKEN_INVALID');
  expect('POST /cases con caseToken ya usado/inexistente -> 403 CASE_TOKEN_INVALID', await call('POST', '/cases', { token: T.owner, body: { ...validCase(), caseToken: 'A'.repeat(43) } }), 403, 'CASE_TOKEN_INVALID');
  if (T.police) expect('POST /cases como Policia -> 403', await call('POST', '/cases', { token: T.police, body: { ...validCase(), caseToken: 'A'.repeat(43) } }), 403);

  // ---- Casos
  console.log('\n[Casos]');
  checkBad('POST /cases payload inválido -> 400', await call('POST', '/cases', { token: T.owner, body: { person: {}, caseToken: caseToken || 'A'.repeat(43) } }));
  let id = process.env.CASE_ID;
  if (caseToken) {
    // El payload inválido anterior no consume el token (Requerimiento 22.15).
    const created = await call('POST', '/cases', { token: T.owner, body: { ...validCase(), caseToken } });
    check('POST /cases -> 201', created, routeOf('POST', '/cases').success || 201, { shape: { caseId: 'string', status: 'string', createdAt: 'string' } });
    if (created.json && created.json.caseId) id = created.json.caseId;
  } else skip('POST /cases (válido)', 'CASE_TOKEN no definido');
  if (!id) {
    skip('Rutas dependientes de un caso', 'sin CASE_ID ni CASE_TOKEN');
    return summary();
  }

  check('GET /cases/{id}', await call('GET', `/cases/${id}`, { token: T.owner }), 200, { shape: { caseId: 'string', 'person.fullName': 'string' } });
  check('GET /cases/{id} inexistente -> 404', await call('GET', `/cases/${ZERO_ID}`, { token: T.owner }), 404);
  check('GET /cases (propios)', await call('GET', '/cases', { token: T.owner }), 200, { shape: { items: 'array' } });
  check('GET /cases/{id}/history', await call('GET', `/cases/${id}/history`, { token: T.owner }), 200, { shape: { history: 'array', currentStatus: 'string' } });
  const putCaseR = routeOf('PUT', '/cases/{caseId}');
  check('PUT /cases/{id}', await call('PUT', `/cases/${id}`, { token: T.owner, body: (() => { const c = validCase(); c.disappearance.clothing = 'Suéter azul y jeans'; return c; })() }), putCaseR.success || 200, { fields: putCaseR.fields });
  check('PUT status como dueño -> 200', await call('PUT', `/cases/${id}/status`, { token: T.owner, body: { status: 'ACTIVO', note: 'Sin cambio' } }), 200, { shape: { status: 'string' } });
  const t0 = Date.now();
  const repOwner = await call('GET', `/cases/${id}/report`, { token: T.owner });
  check('GET /cases/{id}/report (dueño)', repOwner, 200, { shape: { reportUrl: 'string', reportKey: 'string', sightingsCount: 'number', expiresInSeconds: 'number' } });
  console.log(`        (reporte generado en ${Date.now() - t0} ms)`);
  await checkPdf('PDF del reporte (dueño) descargable', repOwner);
  check('GET /cases/{id}/report inexistente -> 404', await call('GET', `/cases/${ZERO_ID}/report`, { token: T.owner }), 404);
  check('POST media-upload-url', await call('POST', `/cases/${id}/media-upload-url`, { token: T.owner, body: { kind: 'main', contentType: 'image/jpeg', size: 1024 } }), 200, { shape: { uploadUrl: 'string', key: 'string' } });
  checkBad('POST media-upload-url tipo inválido -> 400', await call('POST', `/cases/${id}/media-upload-url`, { token: T.owner, body: { kind: 'main', contentType: 'text/html', size: 1024 } }));
  checkBad('POST /cases/{id}/media inválido -> 400', await call('POST', `/cases/${id}/media`, { token: T.owner, body: { keys: 'no-es-arreglo' } }));
  checkBad('POST sighting sin media -> 400', await call('POST', `/cases/${id}/sightings`, { token: T.owner, body: { description: 'visto', location: { lat: 1, lon: 1 }, reporter: { email: 'a@b.co', phone: '+50255512345' }, mediaKeys: [] } }));
  check('POST /sightings/media-upload-url', await call('POST', '/sightings/media-upload-url', { token: T.owner, body: { contentType: 'image/jpeg' } }), 200, { shape: { uploadUrl: 'string', key: 'string' } });

  if (T.other) {
    expect('GET caso ajeno como otro Denunciante -> 403', await call('GET', `/cases/${id}`, { token: T.other }), 403);
    expect('PUT caso ajeno como otro Denunciante -> 403', await call('PUT', `/cases/${id}`, { token: T.other, body: { disappearance: { clothing: 'x' } } }), 403);
    expect('GET historial ajeno -> 403', await call('GET', `/cases/${id}/history`, { token: T.other }), 403);
    expect('GET reporte PDF ajeno -> 403', await call('GET', `/cases/${id}/report`, { token: T.other }), 403);
  } else skip('403 sobre caso ajeno', 'TOKEN_OTHER no definido');

  // ---- Personal (Policia)
  console.log('\n[Policia]');
  if (!T.police) skip('Flujos de Policia (status, publish, sightings, poster)', 'TOKEN_POLICE no definido');
  else {
    const before = await call('GET', `/cases/${id}`, { token: T.police });
    const upd = await call('PUT', `/cases/${id}/status`, { token: T.police, body: { status: 'EN_INVESTIGACION', note: 'Prueba automática' } });
    check('PUT status como Policia -> 200', upd, 200, { shape: { status: 'string' } });
    if (upd.json && upd.json.status !== 'EN_INVESTIGACION') fail('estado persistido', 'EN_INVESTIGACION', `recibido ${upd.json.status}`);
    checkBad('PUT status inválido -> 400', await call('PUT', `/cases/${id}/status`, { token: T.police, body: { status: 'XYZ' } }));
    check('PUT mismo status -> 200 sin cambios', await call('PUT', `/cases/${id}/status`, { token: T.police, body: { status: 'EN_INVESTIGACION' } }), 200, { shape: { status: 'string' } });
    const hist = await call('GET', `/cases/${id}/history`, { token: T.police });
    check('Historial refleja cambio', hist, 200, { shape: { history: 'array' } });
    if (hist.json && Array.isArray(hist.json.history) && !hist.json.history.some((h) => h.type === 'STATUS_CHANGED')) fail('historial', 'contiene STATUS_CHANGED', 'ausente');
    check('GET /cases?status=EN_INVESTIGACION (staff)', await call('GET', '/cases?status=EN_INVESTIGACION', { token: T.police }), 200, { shape: { items: 'array' } });
    check('GET /cases/{id}/sightings (staff)', await call('GET', `/cases/${id}/sightings`, { token: T.police }), 200, { shape: { items: 'array' } });
    check('GET /cases/{id}/poster', await call('GET', `/cases/${id}/poster`, { token: T.police }), 200, { shape: { posterUrl: 'string', qrPayload: 'any' } });
    const repStaff = await call('GET', `/cases/${id}/report`, { token: T.police });
    check('GET /cases/{id}/report (staff)', repStaff, 200, { shape: { reportUrl: 'string', reportKey: 'string', sightingsCount: 'number', expiresInSeconds: 'number' } });
    await checkPdf('PDF del reporte (staff) descargable', repStaff);

    // Publicar y reintentar son solo del dueño: el personal recibe 403 y los resultados no cambian.
    const snap = (r) => JSON.stringify(r.json && (r.json.publishResults || r.json.publish || null));
    expect('POST /cases/{id}/publish como Policia -> 403', await call('POST', `/cases/${id}/publish`, { token: T.police, body: { channels: ['facebook'] } }), 403);
    expect('POST /cases/{id}/publish/{channel}/retry como Policia -> 403', await call('POST', `/cases/${id}/publish/facebook/retry`, { token: T.police, body: {} }), 403);
    const after = await call('GET', `/cases/${id}`, { token: T.police });
    if (before.error || after.error) fail('resultados de publicación sin cambios', 'lectura del caso', before.error || after.error);
    else if (snap(before) !== snap(after)) fail('resultados de publicación sin cambios', snap(before), snap(after));
    else ok('resultados de publicación sin cambios tras publish/retry del personal');

    await call('PUT', `/cases/${id}/status`, { token: T.police, body: { status: 'CERRADO', note: 'Fin de prueba' } });
  }

  // ---- Administración
  console.log('\n[Administración]');
  const statsFields = routeOf('GET', '/admin/stats').fields;
  if (T.owner) {
    expect('GET /admin/users como Denunciante -> 403', await call('GET', '/admin/users', { token: T.owner }), 403);
    expect('PUT /admin/users/{sub}/status como Denunciante -> 403', await call('PUT', `/admin/users/${ZERO_SUB}/status`, { token: T.owner, body: { status: 'ENABLED' } }), 403);
    expect('GET /admin/stats como Denunciante -> 403', await call('GET', '/admin/stats', { token: T.owner }), 403);
    expect('GET /admin/users/{sub}/stats como Denunciante -> 403', await call('GET', `/admin/users/${ZERO_SUB}/stats`, { token: T.owner }), 403);
  }
  if (!T.admin) skip('Rutas de administración', 'TOKEN_ADMIN no definido');
  else {
    const usersR = routeOf('GET', '/admin/users');
    check('GET /admin/users', await call('GET', '/admin/users', { token: T.admin }), usersR.success || 200, { fields: usersR.fields, shape: { items: 'array' } });
    const range = 'from=2024-01-01&to=2024-01-02';
    check('GET /admin/stats', await call('GET', `/admin/stats?${range}`, { token: T.admin }), 200, { fields: statsFields });
    checkBad('GET /admin/stats rango inválido -> 400', await call('GET', '/admin/stats?from=2024-02-01&to=2024-01-01', { token: T.admin }));
    checkBad('GET /admin/stats fecha mal formada -> 400', await call('GET', '/admin/stats?from=ayer&to=hoy', { token: T.admin }));
    const target = ownerSub;
    if (target) {
      const uR = routeOf('GET', '/admin/users/{userSub}/stats'), sR = routeOf('PUT', '/admin/users/{userSub}/status');
      check('GET /admin/users/{sub}/stats', await call('GET', `/admin/users/${target}/stats?${range}`, { token: T.admin }), uR.success || 200, { fields: uR.fields });
      checkBad('GET /admin/users/{sub}/stats rango inválido -> 400', await call('GET', `/admin/users/${target}/stats?from=ayer&to=hoy`, { token: T.admin }));
      checkBad('PUT /admin/users/{sub}/status cuerpo inválido -> 400', await call('PUT', `/admin/users/${target}/status`, { token: T.admin, body: { status: 'XYZ' } }));
      check('PUT /admin/users/{sub}/status', await call('PUT', `/admin/users/${target}/status`, { token: T.admin, body: { status: 'ENABLED' } }), sR.success || 200, { fields: sR.fields });
    } else skip('Rutas /admin/users/{sub}', 'no se obtuvo userSub del fixture');
  }
  summary();
})().catch((e) => { console.error(e); failures.push({ name: 'ejecución', expected: 'sin excepciones', actual: String(e && e.message) }); summary(); });

function summary() {
  console.log(`\nResultado: ${passed} OK, ${failures.length} fallas, ${skipped} omitidas`);
  if (failures.length) {
    console.log('\nChecks fallidos:');
    for (const f of failures) console.log(`  - ${f.name}\n      esperado: ${f.expected}\n      actual:   ${f.actual}`);
  }
  process.exit(failures.length ? 1 : 0);
}
