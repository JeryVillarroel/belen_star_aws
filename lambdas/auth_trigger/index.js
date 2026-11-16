'use strict';
// Cognito triggers (PreSignUp, PostConfirmation, PreAuthentication, PostAuthentication), dispatched on
// event.triggerSource. Privileged groups (Administrador, Policia) are never assigned here; see
// cognito/assign-group.ps1.
const { validateSignUp, buildProfile } = require('../shared/userProfile');
const { safeLog } = require('../shared/log');

const PUBLIC_GROUPS = ['Denunciante', 'Reportador'];
const DEFAULT_GROUP = 'Denunciante';
const RETRIES = 2;
const RETRY_PAUSE_MS = 200;

const tables = () => ({
  users: process.env.TABLE_USERS,
  claims: process.env.TABLE_PHONE_CLAIMS,
});

// Real AWS dependencies, loaded lazily so tests can inject fakes without the SDK.
function awsDeps() {
  const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
  const lib = require('@aws-sdk/lib-dynamodb');
  const { CognitoIdentityProviderClient, AdminAddUserToGroupCommand } = require('@aws-sdk/client-cognito-identity-provider');
  const doc = lib.DynamoDBDocumentClient.from(new DynamoDBClient({}), { marshallOptions: { removeUndefinedValues: true } });
  const idp = new CognitoIdentityProviderClient({});
  return {
    db: {
      get: (p) => doc.send(new lib.GetCommand(p)),
      put: (p) => doc.send(new lib.PutCommand(p)),
      update: (p) => doc.send(new lib.UpdateCommand(p)),
      query: (p) => doc.send(new lib.QueryCommand(p)),
    },
    cognito: { adminAddUserToGroup: (p) => idp.send(new AdminAddUserToGroupCommand(p)) },
  };
}

// Requested profile: the sign-up attribute custom:profile, or clientMetadata.profile as fallback.
// Anything other than Reportador (including Administrador and Policia) results in Denunciante.
function pickGroup(event) {
  const attrs = (event.request && event.request.userAttributes) || {};
  const meta = (event.request && event.request.clientMetadata) || {};
  const requested = attrs['custom:profile'] !== undefined ? attrs['custom:profile'] : meta.profile;
  return requested === 'Reportador' ? 'Reportador' : DEFAULT_GROUP;
}

const sleepReal = (ms) => new Promise((r) => setTimeout(r, ms));

async function withRetries(fn, sleep) {
  let lastErr;
  for (let i = 0; i <= RETRIES; i += 1) {
    try { return await fn(); } catch (e) {
      if (e && e.name === 'ConditionalCheckFailedException') throw e;
      lastErr = e;
      if (i < RETRIES) await sleep(RETRY_PAUSE_MS);
    }
  }
  throw lastErr;
}

async function preSignUp(event, { db }) {
  const attrs = (event.request && event.request.userAttributes) || {};
  const v = validateSignUp(attrs);
  if (!v.ok) throw new Error(`Invalid sign-up attributes: ${v.errors.map((e) => e.field).join(', ')}`);
  const T = tables();
  const email = v.value.email;
  const dup = await db.query({
    TableName: T.users,
    IndexName: 'email-index',
    KeyConditionExpression: 'email = :e',
    ExpressionAttributeValues: { ':e': email },
    Limit: 1,
  });
  if (dup.Items && dup.Items.length > 0) throw new Error('email already registered');
  const claim = await db.get({ TableName: T.claims, Key: { phone: v.value.phone } });
  if (claim.Item) throw new Error('PHONE_ALREADY_VERIFIED: the phone number is already verified by another user');
  return event;
}

async function postConfirmation(event, { db, cognito, sleep, now }) {
  const group = pickGroup(event);
  const attrs = (event.request && event.request.userAttributes) || {};
  const T = tables();
  try {
    await withRetries(
      () => cognito.adminAddUserToGroup({ UserPoolId: event.userPoolId, Username: event.userName, GroupName: group }),
      sleep,
    );
  } catch (e) {
    safeLog('auth_trigger: group assignment failed', { error: e });
  }
  try {
    const profile = buildProfile({ ...attrs, userSub: attrs.sub }, group, now());
    if (!profile || !profile.userSub) {
      safeLog('auth_trigger: profile not built from sign-up attributes');
      return event;
    }
    await withRetries(
      () => db.put({ TableName: T.users, Item: profile, ConditionExpression: 'attribute_not_exists(userSub)' }),
      sleep,
    );
  } catch (e) {
    // A conditional failure means the profile already exists and stays unchanged.
    if (!(e && e.name === 'ConditionalCheckFailedException')) safeLog('auth_trigger: profile write failed', { error: e });
  }
  return event;
}

async function preAuthentication(event, { db }) {
  const sub = event.request && event.request.userAttributes && event.request.userAttributes.sub;
  if (!sub) return event;
  let item;
  try {
    ({ Item: item } = await db.get({ TableName: tables().users, Key: { userSub: sub } }));
  } catch (e) {
    safeLog('auth_trigger: profile lookup failed', { error: e });
    return event;
  }
  if (item && item.status === 'DISABLED') throw new Error('USER_DISABLED: the account is disabled');
  return event;
}

async function postAuthentication(event, { db, now }) {
  const sub = event.request && event.request.userAttributes && event.request.userAttributes.sub;
  if (!sub) return event;
  try {
    await db.update({
      TableName: tables().users,
      Key: { userSub: sub },
      UpdateExpression: 'SET lastLoginAt = :t',
      ConditionExpression: 'attribute_exists(userSub)',
      ExpressionAttributeValues: { ':t': new Date(now()).toISOString() },
    });
  } catch (e) {
    safeLog('auth_trigger: lastLoginAt update failed', { error: e });
  }
  return event;
}

const HANDLERS = {
  PreSignUp_SignUp: preSignUp,
  PostConfirmation_ConfirmSignUp: postConfirmation,
  PreAuthentication_Authentication: preAuthentication,
  PostAuthentication_Authentication: postAuthentication,
};

function createHandler(overrides = {}) {
  let real;
  const deps = () => {
    if (!real && !(overrides.db && overrides.cognito)) real = awsDeps();
    return {
      db: overrides.db || real.db,
      cognito: overrides.cognito || (real && real.cognito),
      sleep: overrides.sleep || sleepReal,
      now: overrides.now || (() => Date.now()),
    };
  };
  return async (event) => {
    const fn = HANDLERS[event && event.triggerSource];
    if (!fn) return event;
    return fn(event, deps());
  };
}

exports.createHandler = createHandler;
exports.pickGroup = pickGroup;
exports.handler = createHandler();
