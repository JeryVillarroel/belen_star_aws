'use strict';
const { HttpError } = require('./http');

const GROUPS = {
  ADMIN: 'Administrador',
  COMPLAINANT: 'Denunciante',
  REPORTER: 'Reportador',
  POLICE: 'Policia',
};

// Lee los claims que inyecta el authorizer de Cognito en API Gateway (REST).
function getUser(event) {
  const c = event.requestContext && event.requestContext.authorizer && event.requestContext.authorizer.claims;
  if (!c || !c.sub) return null;
  let g = c['cognito:groups'] || '';
  g = Array.isArray(g) ? g : String(g).replace(/[[\]]/g, '').split(/[\s,]+/).filter(Boolean);
  return { sub: c.sub, email: c.email, groups: g };
}

function needUser(event) {
  const u = getUser(event);
  if (!u) throw new HttpError(401, 'No autenticado');
  return u;
}

function needGroup(event, ...allowed) {
  const u = needUser(event);
  if (!u.groups.some((g) => allowed.includes(g))) throw new HttpError(403, 'Perfil sin permisos para esta acción');
  return u;
}

const isStaff = (u) => u.groups.includes(GROUPS.ADMIN) || u.groups.includes(GROUPS.POLICE);

const ACTIONS = {
  CREATE_CASE: 'createCase',
  READ_CASE: 'readCase',
  UPDATE_CASE: 'updateCase',
  CHANGE_STATUS: 'changeStatus',
  CASE_MEDIA: 'caseMedia',
  POSTER: 'poster',
  REPORT: 'report',
  PUBLISH: 'publish',
  RETRY: 'retry',
  CREATE_SIGHTING: 'createSighting',
  LIST_SIGHTINGS: 'listSightings',
  PROFILE: 'profile',
  CASE_VERIFICATION: 'caseVerification',
  ADMIN: 'admin',
};

// Tabla de permisos pura. Devuelve true/false; sin usuario siempre false (el llamador responde 401).
// Las acciones sobre un caso concreto requieren caseItem; sin él se deniegan.
function can(user, action, caseItem) {
  if (!user || !user.sub) return false;
  const groups = Array.isArray(user.groups) ? user.groups : [];
  const has = (g) => groups.includes(g);
  const staff = has(GROUPS.ADMIN) || has(GROUPS.POLICE);
  const owner = !!caseItem && !!caseItem.ownerSub && caseItem.ownerSub === user.sub;
  switch (action) {
    case ACTIONS.CREATE_CASE:
    case ACTIONS.CASE_VERIFICATION:
      return has(GROUPS.COMPLAINANT);
    case ACTIONS.ADMIN:
      return has(GROUPS.ADMIN);
    case ACTIONS.PROFILE:
      return true;
    case ACTIONS.CREATE_SIGHTING:
      return groups.length > 0;
    case ACTIONS.READ_CASE:
      // Sin caseItem es un listado: Denunciante lista solo los suyos (el filtro lo aplica el llamador).
      if (staff || has(GROUPS.REPORTER)) return true;
      return has(GROUPS.COMPLAINANT) && (!caseItem || owner);
    case ACTIONS.CHANGE_STATUS:
    case ACTIONS.CASE_MEDIA:
    case ACTIONS.POSTER:
    case ACTIONS.REPORT:
    case ACTIONS.LIST_SIGHTINGS:
      return !!caseItem && (staff || owner);
    case ACTIONS.UPDATE_CASE:
    case ACTIONS.PUBLISH:
    case ACTIONS.RETRY:
      return owner;
    default:
      return false;
  }
}

module.exports = { GROUPS, ACTIONS, getUser, needUser, needGroup, isStaff, can };
