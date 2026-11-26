'use strict';
// Pure builders of TransactWriteItems parameters for Phone_Claims (no AWS calls).
// Table names come from the environment at call time, or from the optional `tables` argument.

const CODE_PHONE_CLAIMED = 'PHONE_ALREADY_VERIFIED';
const OWN_OR_ABSENT = 'attribute_not_exists(phone) OR userSub = :sub';

function tableNames(tables) {
  const t = tables || {};
  return {
    users: t.users || process.env.TABLE_USERS,
    verifications: t.verifications || process.env.TABLE_VERIFICATIONS,
    claims: t.claims || process.env.TABLE_PHONE_CLAIMS,
  };
}

const iso = (now) => (now instanceof Date ? now : new Date(now === undefined ? Date.now() : now)).toISOString();

// Index of the claim item inside each transaction (used by claimConflict).
const VERIFY_CLAIM_INDEX = 0;
const PHONE_CHANGE_CLAIM_INDEX = 0;

// verifyTransaction(profile, record, now)
// Items: [0] claim Put, [1] profile Update, [2] verification Delete.
function verifyTransaction(profile, record, now, tables) {
  const T = tableNames(tables);
  const ts = iso(now);
  const deleteItem = {
    TableName: T.verifications,
    Key: { userSub: profile.userSub, purpose: 'WHATSAPP_VERIFY' },
  };
  if (record && record.codeHash) {
    deleteItem.ConditionExpression = 'codeHash = :codeHash';
    deleteItem.ExpressionAttributeValues = { ':codeHash': record.codeHash };
  }
  return {
    TransactItems: [
      {
        Put: {
          TableName: T.claims,
          Item: { phone: profile.phone, userSub: profile.userSub, claimedAt: ts },
          ConditionExpression: OWN_OR_ABSENT,
          ExpressionAttributeValues: { ':sub': profile.userSub },
        },
      },
      {
        Update: {
          TableName: T.users,
          Key: { userSub: profile.userSub },
          UpdateExpression: 'SET whatsappVerified = :t, whatsappVerifiedAt = :ts, updatedAt = :ts',
          ConditionExpression: 'attribute_exists(userSub) AND phone = :phone',
          ExpressionAttributeValues: { ':t': true, ':ts': ts, ':phone': profile.phone },
        },
      },
      { Delete: deleteItem },
    ],
  };
}

// phoneChangeTransaction(profile, newPhone, now)
// profile is the stored profile (old phone). Items:
// [0] ConditionCheck new claim, [1] profile Update, [2] old claim Delete (own or absent),
// [3] CASE_CREATION verification Delete.
// `fields` (optional) carries other validated profile fields to save with the phone change.
function phoneChangeTransaction(profile, newPhone, now, tables, fields) {
  if (newPhone === profile.phone) throw new Error('phone unchanged');
  const T = tableNames(tables);
  const ts = iso(now);
  const names = {};
  // Only values used by the Update expressions: DynamoDB rejects unused ones (ValidationException).
  const values = { ':phone': newPhone, ':f': false, ':ts': ts, ':old': profile.phone };
  const sets = ['phone = :phone', 'whatsappVerified = :f', 'updatedAt = :ts'];
  let i = 0;
  for (const [k, v] of Object.entries(fields || {})) {
    if (k === 'phone' || v === undefined) continue;
    i += 1;
    names[`#f${i}`] = k;
    values[`:v${i}`] = v;
    sets.push(`#f${i} = :v${i}`);
  }
  const update = {
    TableName: T.users,
    Key: { userSub: profile.userSub },
    UpdateExpression: `SET ${sets.join(', ')} REMOVE whatsappVerifiedAt`,
    ConditionExpression: 'attribute_exists(userSub) AND phone = :old',
    ExpressionAttributeValues: values,
  };
  if (i > 0) update.ExpressionAttributeNames = names;
  return {
    TransactItems: [
      {
        ConditionCheck: {
          TableName: T.claims,
          Key: { phone: newPhone },
          ConditionExpression: OWN_OR_ABSENT,
          ExpressionAttributeValues: { ':sub': profile.userSub },
        },
      },
      { Update: update },
      {
        Delete: {
          TableName: T.claims,
          Key: { phone: profile.phone },
          ConditionExpression: OWN_OR_ABSENT,
          ExpressionAttributeValues: { ':sub': profile.userSub },
        },
      },
      {
        Delete: {
          TableName: T.verifications,
          Key: { userSub: profile.userSub, purpose: 'CASE_CREATION' },
        },
      },
    ],
  };
}

// deleteProfileTransaction(profile, claim?)
// Deletes the profile and the claim of its phone only when the claim belongs to the profile.
// `claim` is the claim read for profile.phone, if known: a claim of another user is never
// touched (the claim delete is left out so the transaction is not cancelled).
function deleteProfileTransaction(profile, claim, tables) {
  const T = tableNames(tables);
  const items = [{ Delete: { TableName: T.users, Key: { userSub: profile.userSub } } }];
  const foreign = claim && claim.userSub !== profile.userSub;
  if (profile.phone && !foreign) {
    items.push({
      Delete: {
        TableName: T.claims,
        Key: { phone: profile.phone },
        ConditionExpression: OWN_OR_ABSENT,
        ExpressionAttributeValues: { ':sub': profile.userSub },
      },
    });
  }
  return { TransactItems: items };
}

// claimConflict(cancellationReasons, claimIndex = 0)
// Returns 'PHONE_ALREADY_VERIFIED' when the claim item of the cancelled transaction failed its
// condition, otherwise null. Accepts the reasons array or an error carrying CancellationReasons.
function claimConflict(cancellationReasons, claimIndex) {
  const reasons = Array.isArray(cancellationReasons)
    ? cancellationReasons
    : cancellationReasons && cancellationReasons.CancellationReasons;
  if (!Array.isArray(reasons)) return null;
  const r = reasons[claimIndex === undefined ? 0 : claimIndex];
  return r && r.Code === 'ConditionalCheckFailed' ? CODE_PHONE_CLAIMED : null;
}

module.exports = {
  CODE_PHONE_CLAIMED,
  VERIFY_CLAIM_INDEX,
  PHONE_CHANGE_CLAIM_INDEX,
  verifyTransaction,
  phoneChangeTransaction,
  deleteProfileTransaction,
  claimConflict,
};
