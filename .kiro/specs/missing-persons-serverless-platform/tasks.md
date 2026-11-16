# Implementation Plan: Missing Persons Serverless Platform

## Overview

Implementation language: JavaScript (Node.js Lambdas, PowerShell deployment scripts), as in the design and the existing skeleton. Tests use `node:test` and `fast-check`.

The plan starts with the test harness and pure, AWS-free logic in `lambdas/shared`, so the correctness properties can be tested early. It then adds the data, Cognito and API definitions, the AWS-bound shared modules and request guard, and each Lambda in turn (`auth_trigger`, `users`, `cases`, `sightings`, `poster`, `publisher`, `notifier`, `admin`). The IAM policies and the deploy, destroy and validate scripts come last. Each step builds on the previous one and ends wired into the request guard and the routes.

Decisions fixed by the design and applied in every task:
- Only a `Denunciante` creates Cases, and `POST /cases` needs a per-case WhatsApp `caseToken` consumed in the same DynamoDB transaction as the Case write.
- Only the Case_Owner modifies Case_Data (`PUT /cases/{caseId}`), publishes, and retries a failed channel. Staff get 403 on those actions.
- Status changes are allowed to the Case_Owner, `Policia` and `Administrador`.
- Every authenticated route except the four Onboarding_Routes needs `whatsappVerified = true`, for all four profiles. Check order: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, then handler checks.
- Phone uniqueness is enforced by an atomic conditional Phone_Claim in `{prefix}-phone-claims`.
- On publish retry, the publisher passes the Case_Owner identity through to the poster Lambda (option A), so poster authorization passes. A poster failure becomes a stored `failed` result with step `poster_generation_failed` and HTTP 200.
- `routes.json` lists exactly 25 routes. The Skeleton Alignment table of the design lists the fixes to the existing code; each is assigned to a task below.
- No SQS or other queue. Background work uses asynchronous Lambda invocation. Activity events are direct DynamoDB writes that never change a response.

## Tasks

- [x] 1. Project structure, test harness and design records
  - [x] 1.1 Create the repository structure and test harness
    - Ensure the directories `lambdas/` (with `auth_trigger`, `cases`, `notifier`, `poster`, `publisher`, `sightings`, `shared`, plus new `users` and `admin`), `database/`, `api_gateway/`, `cognito/`, `install/`, `design/chat_messages/spanish`, `design/chat_messages/english`, `aux_files/` (category subdirectories only) and `tests/` exist
    - Add a root `package.json` with `fast-check`, `qrcode`, `jsqr` as dev dependencies and a `test` script running `node --test tests/`
    - Add `package.json` files listing dependencies for each Lambda that has third-party dependencies, including `users` and `admin`
    - Add `install/config.ps1` and secrets to `.gitignore`
    - _Requirements: 14.4, 16.1, 16.2, 16.3, 16.7_

  - [x] 1.2 Create the chat message record helper and records
    - Create `aux_files/tools/next-chat-file.js` with a pure `nextChatFileName(existingNames)` (smallest unused nine-digit number above the highest, never touching existing files) and a script that writes the UTF-8 Spanish file and its English translation with the same name
    - Report a conflict when the target name already exists and use the next unused number
    - Record the messages of this spec session in `design/chat_messages/spanish` and `design/chat_messages/english`, continuing after `000000001.txt`
    - _Requirements: 16.4, 16.5, 16.6, 16.7_

  - [ ]* 1.3 Write property test for chat message numbering
    - **Property 25: Chat message numbering**
    - **Validates: Requirements 16.4, 16.5, 16.6**

  - [x] 1.4 Create in-memory test fakes
    - Add `tests/helpers/fakes.js` with an in-memory DynamoDB document client (Get, Put, Update, Delete, Query, Scan, and an all-or-nothing `TransactWriteItems` that evaluates condition expressions and reports per-item cancellation reasons, with a way to interleave two transactions)
    - Add fakes for S3, Rekognition, Lambda invoke (sync and async, recording calls), Cognito admin client (records calls, fails at a chosen step), Kapso (accepted, invalid number, error, timeout), SES, and a controllable clock
    - Add a log capture so tests can assert that secrets, codes, hashes and unmasked contact data never appear
    - _Requirements: 17.5, 17.10, 20.19, 21.23_

- [x] 2. Shared foundations: logging, HTTP, authorization
  - [x] 2.1 Implement `log.js` and extend `http.js`
    - Create `lambdas/shared/log.js` with `maskEmail`, `maskPhone` (last 4 digits), `safeLog` (never logs credentials, documents, full phones or emails)
    - Extend `HttpError` with an optional `code` and `extra` (for example `retryAfterSeconds`, `attemptsRemaining`); add the `Retry-After` header for 429
    - Keep validation errors as `{ error, details: [] }` and unexpected errors as a generic 500 without stack or message
    - Make CORS origin come only from the configured origin; JSON content type on every response
    - _Requirements: 12.4, 12.6, 12.7, 17.5, 17.13_

  - [ ]* 2.2 Write property tests for error shape and log masking
    - **Property 21: Error response shape**
    - **Property 24: Log masking**
    - **Property 56 (masking part): Personal data exposure in logs**
    - **Validates: Requirements 12.6, 12.7, 17.5, 17.13**

  - [x] 2.3 Extend `auth.js` with claims parsing and the permission table
    - Keep `getUser` parsing `sub`, `email` and groups (array, bracketed string, comma or space separated) and returning null without `sub`; keep `needUser` (401) and `needGroup` (403)
    - Add the pure `can(user, action, caseItem)` implementing the authorization table: create case only `Denunciante`; status change for Staff or owner; Case_Data update, publish and retry only for the owner; poster for Staff or owner; read all for Staff and `Reportador`, own only for `Denunciante`; sightings list for Staff or owner; `/cases/verification/*` only `Denunciante`; `/admin/*` only `Administrador`
    - Union of permissions for users in several groups
    - _Requirements: 1.18, 2.6, 3.8, 4.7, 4.10, 4.11, 4.13, 6.8, 6.15, 6.22, 8.8, 10.4, 10.10, 10.11, 10.12, 10.13, 10.15, 10.16, 10.17, 11.10, 11.11, 18.6, 21.27, 22.7_

  - [ ]* 2.4 Write property tests for claims parsing and the permission matrix
    - **Property 8: Permission matrix**
    - **Property 9: Claims parsing**
    - **Validates: Requirements 10.4, 10.10 to 10.13, 10.15 to 10.17, 1.18, 4.13, 6.8, 6.22, 18.6, 22.7**

- [x] 3. Shared validation
  - [x] 3.1 Update `validate.js` for cases, status changes and sightings
    - Apply the Skeleton Alignment fixes: E.164 phone (`+`, first digit 1 to 9, 8 to 15 digits), full name from 1 character, official case number at most 50, emails at most 254, nicknames, languages, nationality, all text bounds, height 20 to 260, age integer 0 to 120, coordinate ranges, last-seen not more than 5 minutes in the future, police report status set
    - Return every failure by field name in `details`; reject a `caseToken` or flag value is handled by the handlers, not stored by the validator
    - Validate status changes (case-sensitive statuses, note at most 1000) and sightings (coordinates, description 5 to 3000, reporter email and phone, optional name at most 100, optional seen time not in the future, 1 to 10 media keys with the `sightings/pending/{userSub}/` prefix and no `..`)
    - _Requirements: 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 1.12, 4.5, 4.6, 8.3, 8.4, 8.5, 18.2, 18.8_

  - [ ]* 3.2 Write property tests for case validation
    - **Property 1: Valid cases are accepted and normalized**
    - **Property 2: Any single invalid field is rejected and named**
    - **Property 3: Case validation round trip**
    - **Validates: Requirements 1.1 to 1.12, 15.11, 18.2, 18.8**

  - [ ]* 3.3 Write property test for sighting validation and media key scoping
    - **Property 15: Sighting validation**
    - **Property 4: Media key scoping**
    - **Validates: Requirements 2.1, 2.4, 8.1, 8.3, 8.4, 8.5**

  - [ ]* 3.4 Write validator unit tests
    - At least one valid input and one case per invalid-input rule of Requirements 1, 4 and 8; each reports pass or fail
    - _Requirements: 15.10_

- [x] 4. Pure domain helpers
  - [x] 4.1 Implement `geo.js`, `match.js` and `qr.js`
    - `geo.js`: `haversine`, `orderPublic(cases, ref, limit)` (ascending distance, ties by `createdAt` descending, distance in km to 1 decimal, newest first without a reference, public projection with no contact, medical notes or official case number)
    - `match.js`: `computeMatch(items, threshold)` (statuses `VIDEO_PENDIENTE_REVISION_MANUAL`, `SIN_ROSTRO_DETECTADO` with similarity 0, `ERROR_ANALISIS`, `CASO_SIN_FOTO_PRINCIPAL`; score is the maximum, 2 decimals, null when nothing is scored) and `resolveThreshold(env)` (configured value unchanged, 80 only when unset)
    - `qr.js`: `buildQrPayload` (version, caseId, name, age, status, last-seen time, lat, lon, portal URL, public contact; at most 1000 bytes, truncating long names; no private data), `encodeQr`, `decodeQr`
    - _Requirements: 7.2, 7.3, 7.4, 7.5, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 9.7, 9.8, 9.9, 9.10, 11.2, 11.3_

  - [ ]* 4.2 Write property tests for public listing and match computation
    - **Property 14: Public listing**
    - **Property 17: Match score and threshold**
    - **Property 18: Threshold resolution**
    - **Validates: Requirements 7.1 to 7.5, 7.7 to 7.9, 9.1 to 9.10**

  - [ ]* 4.3 Write property tests for the QR payload
    - **Property 19: QR payload content and size**
    - **Property 20: QR round trip**
    - **Validates: Requirements 11.2, 11.3, 11.8**

  - [x] 4.4 Implement `publish.js` and `caseUpdate.js`
    - `publish.js`: `decidePublish` and `decideRetry` (order 404, 403 unless `user.sub === ownerSub`, 409 for `ENCONTRADO` or `CERRADO`, 400), `mergeResults` (replaces only processed channels), `toPublishResult`, `posterFailureResult` (step `poster_generation_failed`), `normalizeChannel`
    - `caseUpdate.js`: `decideUpdate` (404, 403, 409; 401 before and 400 after), `mergeCaseUpdate` (keeps `caseId`, `ownerSub`, status, `createdAt`, media keys, face id, `publishResults` and the WhatsApp-verified flag), `changedFields`
    - _Requirements: 1.19, 6.8, 6.9, 6.10, 6.11, 6.12, 6.13, 6.15, 6.16, 6.17, 6.18, 6.19, 6.21, 6.22, 6.23, 18.1, 18.3, 18.4, 18.5, 18.6, 18.7, 18.9, 18.10_

  - [ ]* 4.5 Write property tests for publish decisions and result merging
    - **Property 13: Publish request validation and results (decision part)**
    - **Property 26: Retry decision state machine**
    - **Property 27: Publish results update only processed channels**
    - **Validates: Requirements 6.5 to 6.13, 6.15 to 6.19, 6.21, 6.22, 1.19**

  - [ ]* 4.6 Write property tests for case update helpers
    - **Property 30: Owner update replaces Case_Data and preserves protected fields**
    - **Property 31: Update decision order and non-owner denial**
    - **Property 32: Update history entry (changed fields part)**
    - **Validates: Requirements 18.1, 18.3, 18.4, 18.5, 18.6, 18.7, 18.9, 18.10**

  - [x] 4.7 Implement `userProfile.js` and `verification.js`
    - `userProfile.js`: `validateSignUp`, `validateProfileUpdate` (submitted fields only, same rules), `buildProfile`, `profileFromGroups`, `profileFromClaims`, `applyProfileUpdate` (protected fields kept; a changed phone sets `whatsappVerified` false and removes `whatsappVerifiedAt`), `publicProfile(profile, { includeDocument })`
    - `verification.js`: `codeFromBytes` (6 digits, leading zeros kept), `hashCode` (HMAC-SHA-256 over purpose, user, phone, code), `generateCaseToken` (32 random bytes, 43 base64url characters), `isCaseTokenFormat`, `hashToken`, `codesEqual` (constant time), `decideCaseToken` (`CASE_TOKEN_REQUIRED`, `CASE_TOKEN_INVALID`), `decideRequest` (60 s gap, 5 per 60 min, seconds to wait), `nextRecord` (expiry +10 min, `ttl` +1 h, attempts 0, pruned `sentLog`), `decideVerify` (400 for non-6-digit, `CODE_NOT_FOUND`, `CODE_EXPIRED`, `CODE_INCORRECT` with remaining attempts, `CODE_ATTEMPTS_EXCEEDED`, match)
    - _Requirements: 17.10, 17.11, 17.12, 19.2, 19.3, 19.10, 19.11, 19.12, 19.13, 19.14, 19.15, 20.1, 20.3, 20.4, 20.5, 20.6, 20.10, 20.11, 20.12, 20.13, 20.14, 21.9, 22.2, 22.3, 22.4, 22.5, 22.8, 22.9, 22.10, 22.11, 22.12, 22.18_

  - [ ]* 4.8 Write property tests for user profile helpers
    - **Property 36: Sign-up attribute validation**
    - **Property 37: User_Profile round trip**
    - **Property 39: Profile derived from groups and claims**
    - **Property 40: Profile update merge**
    - **Validates: Requirements 19.2, 19.3, 19.10, 19.11 to 19.15, 19.21, 15.15, 15.16, 21.9**

  - [ ]* 4.9 Write property tests for verification codes and Case_Tokens
    - **Property 41: Verification code format**
    - **Property 42: Codes are stored and compared only as keyed hashes**
    - **Property 43: Code request limits**
    - **Property 44: Verification outcome and attempt limits**
    - **Property 58: Case_Token generation and hashing**
    - **Property 59: Case_Token acceptance**
    - **Validates: Requirements 17.10 to 17.12, 20.1, 20.3 to 20.14, 22.2 to 22.6, 22.8 to 22.12, 22.18, 22.19**

  - [x] 4.10 Implement `claims.js` and `guard.js`
    - `claims.js`: pure builders `verifyTransaction` (claim `Put` with `attribute_not_exists(phone) OR userSub = :sub`, profile update, verification delete), `phoneChangeTransaction` (new-phone `ConditionCheck`, profile update, old claim delete only when owned, `CASE_CREATION` item delete), `deleteProfileTransaction`, `claimConflict` mapping a cancelled claim item to `PHONE_ALREADY_VERIFIED`
    - `guard.js`: `ONBOARDING_ROUTES` (the four routes), pure `decideGuard(user, profile, routeKey)` (401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, no profile exemption), `guardRequest(event)` reading the profile once and failing closed on read errors
    - _Requirements: 10.15, 10.18, 10.19, 10.20, 10.21, 19.14, 19.22, 19.24, 19.25, 20.10, 20.15, 20.20, 20.21, 20.22, 21.15, 21.16_

  - [ ]* 4.11 Write property tests for claims and the request guard
    - **Property 45: Phone claim uniqueness and atomic verification**
    - **Property 47: Request guard and onboarding gate**
    - **Property 57: Phone claim release is limited to the owner**
    - **Validates: Requirements 10.18 to 10.21, 19.14, 19.24, 20.10, 20.15, 20.20 to 20.22, 21.15, 21.16**

  - [x] 4.12 Implement `activity.js` and `stats.js`
    - `activity.js`: `buildEvent(type, userSub, attrs, now, eventId)` (`eventKey = ts#eventId`, `day` UTC) and `recordActivity` (one `PutItem`, errors logged and swallowed, never throws)
    - `stats.js`: `resolveRange` (30-day default, valid dates, `from <= to`, at most 92 days), `eventKeyBounds`, `emptyStats`, `aggregate`, `mergeStats` (events of type `ADMIN_USER_STATUS_CHANGED` are not counted)
    - _Requirements: 13.11, 13.13, 21.17, 21.18, 21.19, 21.21, 21.22, 21.23, 21.24, 21.25, 21.26_

  - [ ]* 4.13 Write property tests for activity events and statistics
    - **Property 52: Activity event construction**
    - **Property 53: Statistics range**
    - **Property 54: Statistics aggregation**
    - **Validates: Requirements 13.11, 13.13, 21.17 to 21.19, 21.21 to 21.26**

- [x] 5. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 6. Data, Cognito and API definitions
  - [x] 6.1 Create and fix the DynamoDB table definitions
    - Add `database/users.table.json` (`email-index`, `phone-index`, `status-createdAt-index`), `database/verifications.table.json` (key `userSub` plus sort key `purpose`, TTL attribute `ttl`), `database/activity.table.json` (`userSub`/`eventKey`, `day-eventKey-index`), `database/phone-claims.table.json` (key `phone`)
    - Rename the history table to `__PREFIX__-history`; verify `cases` (`status-createdAt-index`, `ownerSub-createdAt-index`) and `sightings` (`caseId-createdAt-index`)
    - On-demand billing and server-side encryption in all seven tables
    - _Requirements: 13.1, 13.2, 13.3, 13.4, 13.9, 13.10, 13.11, 13.12, 13.14, 13.15_

  - [x] 6.2 Update the Cognito definitions
    - `cognito/user-pool.json`: required `name`, `email`, `phone_number`, custom `country` and immutable `profile`, optional `document`; email-only auto-verification; no SMS configuration, no MFA; four trigger placeholders (PreSignUp, PostConfirmation, PreAuthentication, PostAuthentication)
    - `cognito/app-client.json`: email and password sign-in, token refresh, write attributes excluding `custom:profile`
    - `cognito/groups.json`: exactly `Administrador`, `Policia`, `Denunciante`, `Reportador`
    - _Requirements: 10.1, 10.14, 19.1, 19.20_

  - [x] 6.3 Update `routes.json` to 25 routes and harden `build-openapi.js`
    - Add `PUT /cases/{caseId}` (`fn: cases`), `POST /cases/{caseId}/publish/{channel}/retry` (`fn: publisher`), the four `/users/me*` routes and the two `/cases/verification/*` routes (`fn: users`), and the four `/admin/*` routes (`fn: admin`), all `auth: true`, with success status and required response fields from the design
    - Make `build-openapi.js` exit non-zero without output when `routes.json` is missing, invalid JSON, or an entry lacks `method`, `path` or `fn`; keep CORS preflight generation
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.8, 12.9, 12.10, 10.2_

  - [ ]* 6.4 Write property test for OpenAPI generation
    - **Property 22: OpenAPI equals routes**
    - **Validates: Requirements 12.8, 12.9**

  - [x] 6.5 Implement prefix substitution helper
    - Create `install/lib/prefix.js` replacing `__PREFIX__`, rejecting an empty prefix or a remaining placeholder before any table is created; callable from `deploy.ps1`
    - _Requirements: 13.7, 13.8_

  - [ ]* 6.6 Write property test for prefix substitution
    - **Property 23: Prefix substitution**
    - **Validates: Requirements 13.7, 13.8**

- [x] 7. AWS-bound shared modules and request guard
  - [x] 7.1 Update `db.js`, `invoke.js` and `media.js`
    - `db.js`: table names from env for all seven tables, `TransactWriteItems` helper
    - `invoke.js`: `invokeAsync` (logs and swallows failures) and `invokeSync`
    - `media.js`: `presignUpload` (300 s for cases, 900 s for sightings), `presignGet` (at most 900 s for public items, 3600 s for posters)
    - _Requirements: 2.1, 5.6, 7.6, 8.1, 11.5, 13.5, 17.7_

  - [x] 7.2 Extend `kapso.js` with `sendTemplate`
    - Return `{ ok }`, `{ invalidNumber }` or `{ error }`, abort after 10 s, pass the code only as a template parameter and never log it; WhatsApp is sent only through Kapso
    - _Requirements: 5.3, 20.1, 20.2, 20.7, 20.8, 22.6_

  - [x] 7.3 Wire the request guard into `wrap`
    - `wrap` calls `guardRequest` before every handler of an authenticated route (not for `GET /public/cases`), returning 401, 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED`; internal invocations without an HTTP event skip the guard
    - Expose `{ user, profile }` to handlers
    - _Requirements: 10.3, 10.4, 10.18, 10.19, 10.20, 10.21, 21.15, 21.16_

  - [ ]* 7.4 Write unit tests for the guard integration and Kapso client
    - Disabled, unverified (all four profiles), onboarding routes, verified next-request pass, fail-closed on read error; Kapso outcome classification and timeout
    - _Requirements: 10.18, 10.19, 10.21, 20.7, 20.8, 21.15_

- [x] 8. auth_trigger Lambda
  - [x] 8.1 Implement the four Cognito triggers
    - Dispatch on `triggerSource`: PreSignUp (validate attributes naming every invalid one, `email-index` duplicate check case-insensitive, `phone-claims` check raising `PHONE_ALREADY_VERIFIED`), PostConfirmation (exactly one group: `Reportador` only when requested, otherwise `Denunciante`; never `Administrador` or `Policia`; conditional profile write with 2 retries at 200 ms; existing profile unchanged; never fails the confirmation), PreAuthentication (reject `DISABLED`), PostAuthentication (`lastLoginAt`, failures logged)
    - _Requirements: 10.5, 10.6, 10.7, 19.2, 19.3, 19.4, 19.5, 19.6, 19.7, 19.8, 19.17, 19.18, 19.22, 19.23_

  - [ ]* 8.2 Write tests for the auth trigger
    - **Property 10: Sign-up group assignment**
    - **Property 38: Profile creation at confirmation is idempotent**
    - **Property 62 (sign-up part): Sign-up rejects a claimed phone**
    - Examples: duplicate email, invalid phone, failing write retried twice, `lastLoginAt` failure still signs in
    - **Validates: Requirements 10.5 to 10.7, 19.3 to 19.8, 19.17, 19.18, 19.22, 19.23**

- [x] 9. users Lambda
  - [x] 9.1 Implement `GET /users/me` and `PUT /users/me`
    - Return the profile with `whatsappVerified`; create a missing profile from validated claims (404 `PROFILE_NOT_FOUND` for bad claims, 409 `PHONE_ALREADY_VERIFIED` for a claimed phone)
    - `PUT /users/me`: validate submitted fields (400 listing all), update only `fullName`, `phone`, `country`, `document`; a changed phone runs the phone-change transaction (release only the owner's old claim, reset verification, delete the `CASE_CREATION` item; 409 when the new phone is claimed by another user)
    - Identify the profile only by the caller `sub`; never call Cognito
    - _Requirements: 19.9, 19.10, 19.11, 19.12, 19.13, 19.14, 19.15, 19.16, 19.19, 19.24, 19.26, 22.19_

  - [x] 9.2 Implement WhatsApp code request and verification
    - `POST /users/me/whatsapp/code`: 409 `ALREADY_VERIFIED`; `RESEND_TOO_SOON`; `CODE_REQUEST_LIMIT_EXCEEDED`; send through Kapso; 422 and 502 store nothing and are not counted; store only the keyed hash, expiry, attempts, `sentLog`, `ttl`; return `expiresAt` and `resendAvailableAt` without the code
    - `POST /users/me/whatsapp/verify`: 6-digit format check, conditional attempt counter, constant-time compare, then the verification transaction (claim, profile, record delete); 409 `PHONE_ALREADY_VERIFIED` leaves everything unchanged
    - Allowed to every profile while `ENABLED`; no SNS, SES or Cognito
    - _Requirements: 20.1, 20.2, 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9, 20.10, 20.11, 20.12, 20.13, 20.14, 20.15, 20.16, 20.18, 20.19, 20.20, 20.21_

  - [x] 9.3 Implement case verification routes
    - `POST /cases/verification/request` and `POST /cases/verification/confirm`: Complainant only (403 otherwise, nothing sent or stored), same rules on the separate `(userSub, CASE_CREATION)` item; confirm returns a `caseToken` (43 base64url characters) and `expiresAt` once, stores only its hash, phone and expiry, and removes the code hash
    - No Activity_Event for these messages
    - _Requirements: 21.25, 22.1, 22.2, 22.3, 22.4, 22.5, 22.6, 22.7, 22.8, 22.9, 22.10, 22.18, 22.19, 22.20_

  - [ ]* 9.4 Write tests for the users Lambda
    - **Property 43 and 44 at handler level, Property 45 (concurrent claim), Property 57 (phone change), Property 61: Case verification issues and invalidates tokens, Property 62 (profile creation part)**
    - Examples: Kapso timeout stores nothing, five wrong codes then `CODE_NOT_FOUND`, second request invalidates the first token, Reporter-only caller gets 403
    - **Validates: Requirements 19.9 to 19.15, 19.22 to 19.24, 20.1 to 20.22, 22.1 to 22.10, 22.18, 22.19**

- [x] 10. cases Lambda
  - [x] 10.1 Implement `POST /cases`
    - Check order: guard (401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`), 403 not `Denunciante`, 403 `CASE_TOKEN_REQUIRED`, 403 `CASE_TOKEN_INVALID` (via `decideCaseToken` and constant-time hash), then 400 payload validation with the token left unconsumed
    - One `TransactWriteItems`: Case `Put` with `attribute_not_exists(caseId)` plus token `Update` conditioned on hash, no `tokenUsedAt`, and unexpired; map cancellations to 403 `CASE_TOKEN_INVALID` or the duplicate `caseId` error
    - `complainantWhatsappVerified` derived only from the token, profile and complainant phone; `caseToken` never stored, returned or logged; `publishResults = {}`
    - Then `CREATED` history, async notifier, auto-publish on behalf of the owner when enabled, `CASE_CREATED` activity event; failures after the write are logged and the 201 is still returned
    - Remove `Administrador` from the allowed creators (Skeleton Alignment)
    - _Requirements: 1.1, 1.13, 1.14, 1.15, 1.16, 1.17, 1.18, 1.19, 1.20, 1.21, 1.22, 1.23, 13.5, 13.6, 21.22, 22.11, 22.12, 22.13, 22.14, 22.15, 22.16, 22.17_

  - [x] 10.2 Implement list, detail, history and the public listing
    - `GET /cases` newest first, scoped (all for Staff and `Reportador`, own for `Denunciante`), `limit` 1 to 100 default 50 and `status` validated with 400 (no clamping)
    - `GET /cases/{caseId}` and history with 403 for non-owner `Denunciante`, 404, ascending history, `publishResults` in the detail
    - `GET /public/cases`: only `ACTIVO` and `EN_INVESTIGACION`, `lat` and `lon` together, `limit` 1 to 50 default 20, public projection, 15-minute photo URL or null; no authentication
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10, 6.20, 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 7.7, 7.8, 7.9, 7.10, 10.11, 10.13_

  - [x] 10.3 Implement `PUT /cases/{caseId}/status`
    - Allowed for `Administrador`, `Policia` and the owning `Denunciante`; 403 for others; 404; same status returns 200 unchanged without history or notification
    - Exactly one `STATUS_CHANGED` entry, async notifier, `STATUS_CHANGED` activity event; failures logged, 200 returned
    - _Requirements: 4.1, 4.2, 4.3, 4.4, 4.5, 4.6, 4.7, 4.8, 4.9, 4.10, 4.11, 4.12, 4.13, 21.22_

  - [x] 10.4 Implement `PUT /cases/{caseId}` (owner-only Case_Data update)
    - Order 401, 404, 403, 409, 400 using `decideUpdate` and `validateCase`; `mergeCaseUpdate` keeps protected fields; conditional write on owner and open status; refresh `updatedAt`
    - One `CASE_UPDATED` history entry with `by`, `changedFields`, `ts`; a failed history write is logged and the response is still 200; no notifier or publisher call
    - _Requirements: 18.1, 18.2, 18.3, 18.4, 18.5, 18.6, 18.7, 18.8, 18.9, 18.10, 18.11_

  - [x] 10.5 Implement media upload URL and media confirmation
    - Upload URL: JPEG or PNG, 1 to 10,485,760 bytes, key under `cases/{caseId}/`, 300 s, owner or Staff only
    - Confirm: key prefix check (400), object existence (404), main photo indexed in Rekognition within 10 s; record key and face id together only after success; error and nothing recorded otherwise; 1 to 10 secondary keys
    - Create the Rekognition collection at deploy time, not in the handler
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8_

  - [ ]* 10.6 Write property tests for the cases Lambda
    - **Property 5: Listing is scoped, filtered, ordered and bounded**
    - **Property 6: History ordering**
    - **Property 7: Status change effects**
    - **Property 29: Case detail exposes publish results**
    - **Property 32 (history failure part): Update history entry**
    - **Property 46: Case creation preconditions**
    - **Property 60: Case_Token is single-use and consumed atomically with the Case**
    - **Validates: Requirements 1.13, 1.20 to 1.23, 3.2 to 3.6, 3.9, 4.1, 4.2, 4.5, 4.6, 4.9, 6.20, 18.11, 20.17, 22.14 to 22.17**

  - [ ]* 10.7 Write example and integration-level unit tests for the cases Lambda
    - History and notifier failures still return 201; duplicate `caseId`; Administrador, Policia and Reportador-only creation gets 403 with no side effects; update examples (owner 200, Staff 403, closed 409); status change by non-owner gets 403; media 404 and Rekognition failure paths; public listing examples
    - _Requirements: 1.15, 1.16, 1.18, 2.7, 2.8, 4.3, 4.4, 4.7, 4.10, 13.6, 18.1 to 18.11_

- [x] 11. sightings Lambda
  - [x] 11.1 Implement the sightings routes
    - `POST /sightings/media-upload-url` (900 s, prefix `sightings/pending/{userSub}/`), `POST /cases/{caseId}/sightings` (validation, 404, store, Rekognition comparison with `computeMatch` and `resolveThreshold`, persist analysis, async `SIGHTING_REPORTED`, 201 with `sightingId`), `GET /cases/{caseId}/sightings` (Staff or owner, descending, presigned URLs 900 s)
    - Notifier failure keeps the stored Sighting and still returns success; write `SIGHTING_REPORTED` activity event
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5, 8.6, 8.7, 8.8, 8.9, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 9.7, 9.8, 9.9, 9.10, 9.11, 9.12, 21.22_

  - [ ]* 11.2 Write tests for sightings
    - **Property 16: Sighting listing order**
    - Examples: no main photo gives `CASO_SIN_FOTO_PRINCIPAL`, Rekognition error continues, 403 for a non-owner listing
    - **Validates: Requirements 8.7, 8.8, 9.9, 9.10, 9.12**

- [x] 12. poster Lambda
  - [x] 12.1 Implement `GET /cases/{caseId}/poster`
    - Order 401, 404 (no S3 write), 403 unless Staff or owner; accept an acting identity passed by an internal invoke from the publisher (the Case_Owner on retry, option A) and apply the same authorization
    - Render the PNG with fonts bundled in `lambdas/poster/fonts`, urgent-medication block of at least 24 px above the QR, QR payload from `qr.js`, store `posters/{caseId}.png`, return a 3600 s presigned URL within 10 s
    - Errors return `{ error, step, message }` (502 for photo fetch or store failures, otherwise `poster_generation_failed`) and no URL; each call is a fresh manual regeneration; write `POSTER_GENERATED` activity event
    - _Requirements: 11.1, 11.2, 11.3, 11.4, 11.5, 11.6, 11.7, 11.9, 11.10, 11.11, 11.12, 11.13, 11.14, 21.22_

  - [ ]* 12.2 Write tests for the poster Lambda
    - **Property 33: Poster authorization and generation scope**
    - **Property 34: Poster error shape**
    - **Validates: Requirements 11.7, 11.9 to 11.14**

- [x] 13. publisher Lambda
  - [x] 13.1 Implement `POST /cases/{caseId}/publish`
    - Case_Owner only via `decidePublish` (404, 403, 409, 400); call the poster by sync invoke passing the owner identity; publish to Facebook (Graph API), WhatsApp (Kapso destinations) and TikTok (Content Posting API) in parallel with a 30 s limit each
    - Return one entry per requested channel (`success`, `failed` with reason, `not_configured`); store one Publish_Result per processed channel with a path-scoped `UpdateItem`; write `PUBLISH_ATTEMPT` activity events
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7, 6.8, 6.9, 6.10, 6.11, 6.22, 21.22_

  - [x] 13.2 Implement `POST /cases/{caseId}/publish/{channel}/retry`
    - Order 404, 403, 409, 400 via `decideRetry`; generate the poster passing the Case_Owner identity (option A); attempt only that channel with a 30 s limit
    - Replace only that channel's result; a failed or timed-out attempt stores `failed` with reason, step, message and new timestamp and returns 200; a poster failure makes no channel attempt and stores `failed` with step `poster_generation_failed`; no automatic retry or regeneration
    - _Requirements: 6.12, 6.13, 6.14, 6.15, 6.16, 6.17, 6.18, 6.19, 6.21, 6.22, 6.23, 6.24_

  - [x] 13.3 Implement automatic publication on behalf of the owner
    - Handle the internal async invocation from case creation with the owner as acting identity, for all three channels, storing Publish_Results and activity events; failures are logged and never retried
    - _Requirements: 1.17, 1.19, 6.11, 6.14_

  - [ ]* 13.4 Write tests for the publisher
    - **Property 13: Publish request validation and results (handler part)**
    - **Property 27: Publish results update only processed channels (handler part)**
    - **Property 28: No automatic retry**
    - **Property 35: Poster failure during retry becomes a failed result**
    - Examples: Administrador, Policia, Reportador and non-owner Denunciante get 403 on publish and retry; owner retry of a `failed` channel leaves the others unchanged; timed-out retry returns 200 `failed`
    - **Validates: Requirements 1.17, 1.19, 6.1 to 6.24**

- [x] 14. notifier Lambda
  - [x] 14.1 Implement the notifier
    - Handle `CASE_CREATED`, `STATUS_CHANGED`, `SIGHTING_REPORTED` with pure message builders (case id, new status label, note truncated to 1000, match score or not-available indication, likely-match indicator, location, description); email through SES, WhatsApp through Kapso
    - Channels and recipients are independent (log and continue on failure, skip and log on missing contact); unknown event type or unknown case sends nothing; sightings also notify configured police emails and phones
    - Write `NOTIFICATION_SENT` activity events per channel (result `sent`, `failed`, `skipped`)
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6, 5.7, 5.8, 9.13, 9.14, 21.22, 21.25_

  - [ ]* 14.2 Write tests for the notifier
    - **Property 11: Notification content**
    - **Property 12: Notification channel and recipient independence**
    - **Validates: Requirements 5.1, 5.2, 5.5, 5.7, 5.8, 9.13, 9.14**

- [x] 15. admin Lambda
  - [x] 15.1 Implement `GET /admin/users`
    - Guard, then `Administrador` only (403); `limit` 1 to 100 default 50, `status` `ENABLED` or `DISABLED`, opaque `nextToken` validated against the key shape (400); `status-createdAt-index` newest first; omit `document`
    - _Requirements: 17.9, 21.1, 21.2, 21.3, 21.27_

  - [x] 15.2 Implement `PUT /admin/users/{userSub}/status`
    - Check order 401, 403, 400, 404, 409; create a missing profile from Cognito attributes; same status returns 200 with no Cognito call or event; `CANNOT_DISABLE_SELF` and `LAST_ADMIN`
    - Disable: `AdminDisableUser`, `AdminUserGlobalSignOut`, table update, `ADMIN_USER_STATUS_CHANGED` event; enable: `AdminEnableUser`, table update, event; revert completed steps and return 502 with the failing step on failure; never touch Phone_Claims
    - _Requirements: 21.4, 21.5, 21.6, 21.7, 21.8, 21.9, 21.10, 21.11, 21.12, 21.13, 21.14, 21.16, 20.21_

  - [x] 15.3 Implement the statistics routes
    - `GET /admin/stats` (one `day-eventKey-index` query per day, merged) and `GET /admin/users/{userSub}/stats` (404 for an unknown user; one query by `userSub` and `eventKey` range); validated range (400 naming the parameter); `from`, `to` and all counts present with 0 defaults
    - _Requirements: 21.17, 21.18, 21.19, 21.20, 21.21, 21.25, 21.26, 21.27_

  - [ ]* 15.4 Write tests for the admin Lambda
    - **Property 48: User status change effects and round trip**
    - **Property 49: Admin status change decision order**
    - **Property 50: Self and last-administrator protection**
    - **Property 51: Failed status change is reverted**
    - **Property 55: Admin user listing**
    - Statistics handler checks reusing Properties 53 and 54
    - **Validates: Requirements 21.1 to 21.21, 21.24, 21.26, 21.27**

- [x] 16. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 17. IAM, deployment, teardown and validation scripts
  - [x] 17.1 Rewrite `install/iam-policy.json` as per-Lambda policies
    - Explicit actions and resources, no `*`: `users`, `admin` (six Cognito actions), `auth_trigger` (phone-claims `GetItem` only), `cases` (users `GetItem`, activity `PutItem`, verifications `GetItem` and `UpdateItem` only), `sightings`, `poster`, `publisher` (cases `GetItem` and `UpdateItem`, invoke poster), `notifier` (activity `PutItem`); `admin` has no phone-claims access; keep `install/trust-policy.json`; log permissions via a managed execution policy
    - _Requirements: 14.5, 17.6, 17.14, 17.15_

  - [x] 17.2 Update `install/config.example.ps1` and `install/deploy.ps1`
    - Add required `KAPSO_VERIFY_TEMPLATE_ID`, `VERIFICATION_HMAC_SECRET` and `VALIDATION_WHATSAPP_PHONE`; stop before any AWS call on a missing file or empty value
    - Idempotent steps via the AWS CLI with a step helper that stops, prints the step and CLI error, and exits non-zero: bucket (public access block, SSE), seven tables after prefix check, TTL on `ttl` (check first), Rekognition collection, roles and policies, Cognito pool, client and groups, Lambdas including `users` and `admin`, then `update-user-pool` with the four triggers and `add-permission` per trigger, API Gateway from the generated OpenAPI
    - Pass `VERIFICATION_HMAC_SECRET` only to `users` and `cases`, the template id only to `users`, `USER_POOL_ID` to `admin`; no queue resources; print API base URL, User Pool id and app client id
    - _Requirements: 14.1, 14.2, 14.3, 14.5, 14.6, 14.9, 14.10, 14.11, 14.12, 17.4, 17.11, 12.4_

  - [x] 17.3 Update `install/destroy.ps1`
    - Prompt for a confirmation value; any other input prints that teardown was cancelled and exits non-zero without deleting; remove everything deploy created, including the `users` and `admin` Lambdas and the four new tables; stop on CLI failure with step and error
    - _Requirements: 14.7, 14.8, 14.9, 14.13_

  - [x] 17.4 Update `api_gateway/validate-api.js`
    - Call each of the 25 routes once per check and compare status, JSON content type and required fields from `routes.json`; 401 without a token on every protected route; `GET /public/cases` 200 without a token; 400 with a non-empty error list for invalid payloads (cases, status, sightings, `PUT /users/me`, verify code, case verification confirm, admin status body, invalid stats range); 403 for a Complainant on a foreign case and on `/admin/*`
    - Additional checks: `WHATSAPP_NOT_VERIFIED` for an unverified fixture user on non-onboarding routes and none on Onboarding_Routes, `USER_DISABLED` for a disabled fixture, `CASE_TOKEN_REQUIRED` and `CASE_TOKEN_INVALID`, 403 on case verification routes for non-Complainants, 403 for Staff on `POST /cases`, publish and retry with fixture results unchanged
    - 30 s timeout and connection failures recorded as failures; run all checks, list every failure, exit non-zero if any failed, zero otherwise
    - _Requirements: 15.1, 15.2, 15.3, 15.4, 15.5, 15.6, 15.7, 15.8, 15.9, 15.12, 15.13, 15.14, 15.17, 15.18, 15.19, 15.20_

  - [x] 17.5 Update `install/validate.ps1`
    - Prepare fixtures with the AWS CLI: an owned open case with a `failed` Publish_Result, a verified fixture Complainant, an unverified user, a user to disable and re-enable (never the validator's own admin), `WHATSAPP_VERIFY` and `CASE_CREATION` records with a known code hash computed from the configured secret; a missing fixture is a failed check
    - Run `validate-api.js` and propagate its exit code
    - _Requirements: 15.1, 15.12, 15.17, 15.18, 15.19, 15.20_

  - [x] 17.6 Verify and fix `cognito/assign-group.ps1`
    - Exit 0 after adding an existing user to one of the four existing groups; for an unknown user or group make no change, print which value was not found and exit non-zero
    - _Requirements: 10.8, 10.9_

  - [ ]* 17.7 Write smoke and policy tests
    - `routes.json` has exactly the 25 capabilities with the required `fn` and `auth` values; table definitions (keys, indexes, on-demand, SSE, TTL on `ttl`); `user-pool.json` has email-only auto-verification, no SMS configuration, no SMS MFA, required attributes and four triggers; no `*` in any IAM action or resource, `users` has no Cognito action, `admin` has exactly the six Cognito actions and no phone-claims access, `auth_trigger` has only `GetItem` on phone-claims; no SQS or queue references in code or scripts; no credentials, secret or template id in tracked files; `install/config.ps1` ignored; bundled fonts present
    - _Requirements: 10.14, 12.2, 12.10, 13.1 to 13.4, 13.9 to 13.15, 14.4, 14.10, 17.4, 17.6, 17.11, 17.14, 17.15, 19.1, 20.2, 20.16, 20.19, 11.6_

- [x] 18. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP.
- Each task references specific requirements for traceability.
- Checkpoints ensure incremental validation.
- Property tests use `fast-check` with at least 100 iterations and carry the tag `Feature: missing-persons-serverless-platform, Property {n}: {text}`.
- Unit tests cover examples and edge cases; integration checks run after deployment through `install/validate.ps1`.
- Post-deploy checks (real Kapso messages, concurrent token use, concurrent phone claims) run through `validate.ps1` and are not separate coding tasks.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["1.2", "1.4", "2.1", "2.3", "3.1", "4.1", "4.4", "4.7", "4.10", "4.12", "6.1", "6.2", "6.3", "6.5"] },
    { "id": 2, "tasks": ["1.3", "2.2", "2.4", "3.2", "3.3", "3.4", "4.2", "4.3", "4.5", "4.6", "4.8", "4.9", "4.11", "4.13", "6.4", "6.6", "7.1", "7.2"] },
    { "id": 3, "tasks": ["7.3"] },
    { "id": 4, "tasks": ["7.4", "8.1", "9.1", "10.1", "11.1", "12.1", "13.1", "14.1", "15.1"] },
    { "id": 5, "tasks": ["8.2", "9.2", "10.2", "11.2", "12.2", "13.2", "14.2", "15.2", "17.1", "17.4", "17.6"] },
    { "id": 6, "tasks": ["9.3", "10.3", "13.3", "15.3", "17.2", "17.3"] },
    { "id": 7, "tasks": ["9.4", "10.4", "13.4", "15.4", "17.5"] },
    { "id": 8, "tasks": ["10.5"] },
    { "id": 9, "tasks": ["10.6", "10.7"] },
    { "id": 10, "tasks": ["17.7"] }
  ]
}
```
