# Design Document

## Overview

The platform is a serverless AWS backend for registering, tracking and publicizing missing person cases. A Flutter web client calls an Amazon API Gateway REST API. Eight Node.js Lambdas (`cases`, `sightings`, `poster`, `publisher`, `notifier`, `auth_trigger`, `users`, `admin`) and the `shared` library hold the business logic. Data lives in seven DynamoDB tables (`cases`, `history`, `sightings`, `users`, `verifications`, `activity`, `phone-claims`) and a private S3 bucket. Users sign up and sign in with Cognito, and a User_Profile is kept in the users table. Phone ownership is proven only by a one-time code sent over WhatsApp through Kapso, never by Cognito or SMS. Every user of every profile must prove the phone this way before calling anything except the four onboarding routes, and each verified phone belongs to exactly one user through an atomic conditional write of a Phone_Claim item. A Complainant also confirms a fresh WhatsApp code for every new Case. The confirmation yields a single-use Case_Token that `POST /cases` consumes in the same DynamoDB transaction that stores the Case. Administrators disable and enable users and read transaction statistics computed from activity events that each Lambda writes directly to DynamoDB. Amazon Cognito authenticates users, Amazon Rekognition compares faces, Amazon SES sends email, and WhatsApp goes only through Kapso. Facebook and TikTok publishing use their official APIs. There are no queues: background work uses direct asynchronous Lambda invocation (`InvocationType: Event`).

This design builds on the skeleton already in the workspace and keeps its identifiers (statuses, groups, police report states, table and index names, route list). Where the skeleton differs from `requirements.md`, the design states the required change (see "Skeleton Alignment").

Clarifications applied from the requirements:
- Only a `Denunciante` (Complainant) can create a case. `Policia`, `Administrador` and a `Reportador` who is not also `Denunciante` receive 403 on `POST /cases` (Requirement 1.18).
- Only the Case_Owner can modify Case_Data through `PUT /cases/{caseId}`. Staff (`Administrador`, `Policia`) can read and change status but cannot create or modify Case_Data (Requirements 10.11, 18.6).
- Status changes are allowed to `Administrador`, `Policia` and the owning `Denunciante`. A non-owner `Denunciante` and a non-owner `Reportador` receive 403 (Requirements 4.7, 4.10, 4.11, 4.13).
- `Reportador` has read access to all cases.
- Publish results are stored per channel on the Case. Only the Case_Owner (the owning `Denunciante`) starts a publication through `POST /cases/{caseId}/publish` and retries one failed channel through `POST /cases/{caseId}/publish/{channel}/retry`. Staff (`Administrador`, `Policia`) and every other caller get 403 on both routes (Requirements 6.8, 6.15, 6.22, 10.11). Automatic publication at case creation runs on behalf of the Case_Owner (Requirement 1.17). Failed channels are never retried automatically (Requirement 6).
- Staff write access to a Case is limited to status changes. Staff cannot create or modify Case_Data, publish, or retry.
- A failed `PublishResult` carries a failing step identifier and a human-readable message. A poster failure during a retry returns HTTP 200 with a `failed` result whose step is `poster_generation_failed` (Requirement 6.23).
- `GET /cases/{caseId}/poster` is allowed to Staff and the Case_Owner and doubles as manual poster regeneration. Nothing regenerates a poster automatically (Requirement 11.9 to 11.14).
- A failed history write or failed notifier invocation after a case is stored or updated is logged and not retried.
- The match threshold is used as configured. The default of 80 applies only when it is unset.
- Sign-up and login use Cognito (email and password). Cognito sends no SMS and never verifies the phone. The User_Pool has no SMS configuration, no MFA and no `phone_number_verified` dependency (Requirements 10.14, 20.16).
- `POST /cases` requires a Complainant with `whatsappVerified = true` and a valid Case_Token. The check order is 401, 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED`, 403 not a Complainant, 403 `CASE_TOKEN_REQUIRED`, 403 `CASE_TOKEN_INVALID`, 400 (Requirement 1.21). The Case flag `complainantWhatsappVerified` is true only when the validated Case_Token is bound to the creator's verified phone and the complainant phone equals that phone. It is never taken from the payload (Requirement 1.13). The `caseToken` field is never stored, returned or logged (Requirement 1.23).
- Every authenticated route except the four Onboarding_Routes (`GET /users/me`, `PUT /users/me`, `POST /users/me/whatsapp/code`, `POST /users/me/whatsapp/verify`) rejects a caller whose profile is missing or has `whatsappVerified` not true, with 403 `WHATSAPP_NOT_VERIFIED`, for all four profiles. There is no Reporter exemption (Requirement 10.18). The check order for every authenticated request is 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, then the group and ownership checks of the handler (Requirement 10.19).
- A phone is owned by one user through a Phone_Claim item in the `phone-claims` table, written by a conditional write inside the verification transaction (Requirement 20.10). The claim replaces the earlier accepted race window: two simultaneous verifications of one phone produce exactly one claim and one 409 `PHONE_ALREADY_VERIFIED` (Requirement 20.20). A disabled user keeps the claim (Requirement 20.21). Changing the phone or deleting the profile releases only the caller's own claim (Requirements 19.14, 20.22).
- A Complainant creates a Case only after confirming a WhatsApp code of purpose `CASE_CREATION` through `POST /cases/verification/request` and `POST /cases/verification/confirm`. The confirmation returns a `caseToken` (43 base64url characters, valid 10 minutes, stored only as a keyed hash). `POST /cases` consumes it in the same transaction as the Case write, so one token authorizes at most one Case (Requirement 22).
- A disabled user is rejected on every authenticated route with 403 `USER_DISABLED` by a per-request check of the users table, because Cognito access tokens stay valid until they expire (Requirement 21.15).
- Administrators manage users through `/admin/*` (Requirement 21). They still cannot create or modify Cases, publish, or retry (Requirement 10.17).
- Every transaction writes one Activity_Event with a direct DynamoDB `PutItem` by the Lambda that performed it. A failed write is logged and never changes the response (Requirements 21.22 to 21.24). Verification-code messages are not notifications and are not counted (Requirement 21.25).

### Research Summary

Findings from reviewing the skeleton that shape the design:
- `api_gateway/routes.json` is the single source of truth for the routes (13 in the skeleton, 25 required: the skeleton plus `PUT /cases/{caseId}`, the publish retry route, four `/users/me*` routes, four `/admin/*` routes and two `/cases/verification/*` routes). The static resource `/cases/verification` coexists with `/cases/{caseId}` in API Gateway, and its children `request` and `confirm` do not collide with the literal children of `/cases/{caseId}`.
- The skeleton `auth_trigger` handles only `PostConfirmation_ConfirmSignUp` and puts every new user in both `Denunciante` and `Reportador`. `cognito/user-pool.json` has an optional `phone_number`, no custom attributes and only a `PostConfirmation` trigger placeholder. `shared/auth.js` reads claims only and never consults the database, so a disabled user is not detected today.
- Cognito issues access and ID tokens that stay valid until expiry. `AdminDisableUser` blocks new sign-ins and `AdminUserGlobalSignOut` revokes refresh tokens, but neither invalidates a token already issued. That is why the design adds a per-request profile check (see "Disabled-user guard").
- A Cognito Lambda trigger can reject an operation by throwing an error. PostConfirmation and PostAuthentication errors would break the sign-in flow, so those handlers catch and log failures.
- DynamoDB TTL deletes expired items with a delay of up to 48 hours. Code expiry and rate-limit windows are therefore evaluated from stored timestamps, and TTL is only cleanup. `build-openapi.js` turns it into OpenAPI and `validate-api.js` uses it for response checks.
- DynamoDB `TransactWriteItems` is all-or-nothing, evaluates each item's condition expression, and reports a per-item cancellation reason (`CancellationReasons`, in request order). This is what makes the phone claim and the Case_Token consumption atomic: the claim `Put` with its condition, the profile update and the code deletion succeed or fail together, and the token `Update` and the Case `Put` do the same. The per-item reason tells the handler which condition failed (claim held by another user, token no longer valid, or duplicate `caseId`). A transaction uses the item-level IAM actions of its members, plus `dynamodb:ConditionCheckItem` for a `ConditionCheck` member.
- Lambda proxy integration and Cognito authorizer claims (`requestContext.authorizer.claims`) are already parsed by `shared/auth.js`.
- `cases/index.js` dispatches on `${httpMethod} ${resource}` and `shared/http.js` wraps handlers to map `HttpError` to responses and hide unexpected errors behind a generic 500.
- Table definitions use the `__PREFIX__` placeholder, on-demand billing and SSE.
- Configuration is injected through Lambda environment variables (`TABLE_*`, `FN_*`, `REKOGNITION_COLLECTION`, `AUTO_PUBLISH`, `CORS_ORIGIN`) sourced from `install/config.ps1`.

## Architecture

```mermaid
flowchart LR
  Web[Flutter web client] -->|HTTPS| APIGW[API Gateway REST\nCognito authorizer]
  APIGW --> Cases[cases Lambda]
  APIGW --> Sightings[sightings Lambda]
  APIGW --> Poster[poster Lambda]
  APIGW --> Publisher[publisher Lambda]
  Cognito[(Cognito User Pool)] -->|PreSignUp, PostConfirmation, PreAuthentication, PostAuthentication| Auth[auth_trigger Lambda]
  Cases --> DDB[(DynamoDB\ncases, history, sightings)]
  Sightings --> DDB
  Cases --> S3[(S3 Media_Bucket)]
  Sightings --> S3
  Poster --> S3
  Cases --> Rek[Rekognition]
  Sightings --> Rek
  Cases -. async invoke .-> Notifier[notifier Lambda]
  Sightings -. async invoke .-> Notifier
  Cases -. async invoke, optional .-> Publisher
  Publisher -->|sync invoke| Poster
  Publisher -->|read case, store publishResults| DDB
  Notifier --> SES[Amazon SES]
  Notifier --> Kapso[Kapso WhatsApp]
  Publisher --> Kapso
  Publisher --> FB[Facebook Graph API]
  Publisher --> TT[TikTok Content Posting API]
  APIGW --> Users[users Lambda]
  APIGW --> Admin[admin Lambda]
  Auth --> UsersT[(users table)]
  Users --> UsersT
  Users --> VerT[(verifications table, TTL)]
  Users -->|verification code| Kapso
  Users -->|conditional claim, release| ClaimsT[(phone-claims table)]
  Auth -->|read claim| ClaimsT
  Cases -->|validate and consume Case_Token| VerT
  Admin --> UsersT
  Admin --> ActT[(activity table)]
  Admin -->|AdminDisableUser, AdminEnableUser, AdminUserGlobalSignOut, ListUsersInGroup, AdminGetUser, AdminListGroupsForUser| Cognito
  Cases -->|guard: read profile| UsersT
  Cases -->|PutItem event| ActT
  Sightings -->|PutItem event| ActT
  Poster -->|PutItem event| ActT
  Publisher -->|PutItem event| ActT
  Notifier -->|PutItem event| ActT
```

Every Lambda behind an authenticated route reads the caller's profile from the users table (the request guard: disabled check and onboarding gate) before running its handler. Lambdas that perform a transaction write one Activity_Event to the activity table. The `users` Lambda never calls Cognito (Requirement 20.16).

Key decisions:

| Decision | Rationale |
|---|---|
| One Lambda per capability group, routed by `httpMethod + resource` | Matches the skeleton and `routes.json` `fn` field. Keeps deployment small and IAM per function. |
| Async invocation for notifier and auto-publish | Required (no SQS). A failed invoke is logged and swallowed, as stated in Requirements 1.16 and 4.4. |
| Validation and business rules in pure functions in `shared/` | Makes properties testable without AWS. |
| Publisher calls Poster by synchronous Lambda invoke | Reuses poster generation (Requirement 6.1) and keeps image logic in one place. |
| Per-channel `publishResults` map on the Case, updated with a path-scoped `UpdateItem` (`SET publishResults.#channel = :result`) | Replaces only the processed channel, so other channels' results are never touched (Requirements 6.11, 6.13). |
| Manual retry only, no scheduler or automatic retry | Requirement 6.14. A failed channel stays `failed` until someone calls the retry route. |
| Presigned URLs for all media access | Bucket stays private (Requirement 17.7). |
| Config only through `install/config.ps1` and Lambda env vars | Keeps secrets out of source (Requirement 17.4). |
| Phone ownership proven by a WhatsApp code sent through Kapso, stored as an HMAC | Cognito SMS is not used. A leaked table does not reveal codes (Requirements 17.10, 20). |
| Phone uniqueness by a Phone_Claim item (`phone-claims` table, partition key `phone`) written with a conditional `Put` inside the verification `TransactWriteItems` | The profile update, the claim and the code deletion are atomic, so two simultaneous verifications of one phone yield one claim and one 409. A GSI query on the users table cannot give this guarantee (Requirement 20.20). |
| Claims survive disabling and are released only by the owner's phone change or profile deletion | A disabled user must not free the phone for someone else (Requirements 20.21, 20.22, 19.14). |
| One request guard in `wrap` for every `auth: true` route: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, then handler group checks | Disabling must take effect before the access token expires (Requirement 21.15), and registration is complete only with a verified phone (Requirements 10.18, 10.19, 19.25). One `GetItem` per request, no cache. Only the four Onboarding_Routes skip the verified check. |
| Case_Token consumed in the same transaction as the Case write | One token authorizes at most one Case, even for two concurrent requests, and a failed Case write never burns the token (Requirement 22.14). |
| Case_Token and code stored on one `verifications` item per `(userSub, purpose)` | The `CASE_CREATION` rate limits and attempt counters stay separate from `WHATSAPP_VERIFY` (Requirement 22.18). |
| Activity events written directly to DynamoDB by each Lambda | No queue is allowed. A write failure is logged and ignored (Requirements 21.22 to 21.24). |
| Statistics read from the activity table by key range (per user) or by day index (global) | Matches the table design and avoids scans (Requirement 21.26). |
| Cognito triggers bound after the User Pool exists | The trigger policies need the pool ARN and the pool needs the trigger ARNs, so deploy creates the pool first and attaches the triggers in a later step. |

### Request flow for case creation

```mermaid
sequenceDiagram
  participant C as Client
  participant G as API Gateway
  participant L as cases Lambda
  participant D as DynamoDB
  participant N as notifier Lambda
  C->>G: POST /cases (JWT)
  G->>L: proxy event + claims
  L->>L: guard (401, USER_DISABLED, WHATSAPP_NOT_VERIFIED), not Complainant (403)
  L->>L: caseToken missing (403 CASE_TOKEN_REQUIRED)
  L->>D: GetItem verifications (userSub, CASE_CREATION)
  L->>L: token invalid (403 CASE_TOKEN_INVALID), then validate payload (400, token stays valid)
  L->>D: TransactWriteItems [Put cases (attribute_not_exists(caseId)), Update verifications SET tokenUsedAt (tokenHash match, no tokenUsedAt, tokenExpiresAt in the future)]
  Note over L,D: A cancelled token item gives 403 CASE_TOKEN_INVALID, a cancelled Case item gives the duplicate error
  L->>D: Put history CREATED (log on failure)
  L-->>N: async invoke CASE_CREATED (log on failure)
  L-->>G: 201 case
```

The checks run in the order of Requirement 1.21 and the first failure wins: 401, 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED`, 403 not a Complainant, 403 `CASE_TOKEN_REQUIRED`, 403 `CASE_TOKEN_INVALID`, 400. Only a `Denunciante` passes the group check. A rejected request writes nothing, creates no history entry, leaves the Case_Token unconsumed, and invokes neither the notifier nor the publisher. A payload that fails validation (400) also leaves the token valid until its expiry (Requirement 22.15).

### Request flow for case data update

```mermaid
sequenceDiagram
  participant C as Client (Case_Owner)
  participant G as API Gateway
  participant L as cases Lambda
  participant D as DynamoDB
  C->>G: PUT /cases/{caseId} (JWT)
  G->>L: proxy event + claims
  L->>L: needUser (401)
  L->>D: Get case
  alt case missing
    L-->>G: 404
  else caller is not ownerSub
    L-->>G: 403
  else status ENCONTRADO or CERRADO
    L-->>G: 409
  else validateCase fails
    L-->>G: 400 with details
  else update allowed
    L->>L: mergeCaseUpdate (replace Case_Data, keep protected fields)
    L->>D: UpdateItem (conditional on ownerSub and open status)
    L->>D: Put history CASE_UPDATED (log on failure)
    L-->>G: 200 updated case
  end
```

Checks run in the order 401, 404, 403, 409, 400 (Requirement 18.10). Staff always get 403 here. The `CASE_UPDATED` history failure is logged and does not change the 200. No notifier or publisher is invoked.

### Request flow for manual publish retry

```mermaid
sequenceDiagram
  participant C as Client (Case_Owner)
  participant G as API Gateway
  participant P as publisher Lambda
  participant D as DynamoDB
  participant S as poster Lambda
  participant X as Channel API (Facebook / Kapso / TikTok)
  C->>G: POST /cases/{caseId}/publish/{channel}/retry (JWT)
  G->>P: proxy event + claims
  P->>D: Get case
  alt case missing
    P-->>G: 404
  else caller is not the Case_Owner (includes every Staff user)
    P-->>G: 403
  else status ENCONTRADO or CERRADO
    P-->>G: 409
  else channel invalid or publishResults[channel].status != failed
    P-->>G: 400 (channel and current state)
  else retry allowed
    P->>S: sync invoke poster
    alt poster generation fails
      S-->>P: error
      P->>D: UpdateItem SET publishResults.channel = failed (step poster_generation_failed, message)
      P-->>G: 200 failed Publish_Result
    else poster ok
      S-->>P: poster URL
      P->>X: publish single channel (30 s limit)
      X-->>P: success / error / timeout / not configured
      P->>D: UpdateItem SET publishResults.channel = result
      P-->>G: 200 new Publish_Result
    end
  end
```

The checks run in the order 404, 403, 409, 400 (Requirement 6.21). A failed or timed-out retry, and a poster failure, still return 200 with a `failed` result carrying a reason, a failing step, a message and a new timestamp. The channel stays retryable. The client shows the step and message, and the owner may regenerate the poster manually through `GET /cases/{caseId}/poster` and retry again; nothing does this automatically.

### Request flow for poster generation and manual regeneration

```mermaid
sequenceDiagram
  participant C as Client (Staff or Case_Owner)
  participant G as API Gateway
  participant S as poster Lambda
  participant D as DynamoDB
  participant B as S3 Media_Bucket
  C->>G: GET /cases/{caseId}/poster (JWT)
  G->>S: proxy event + claims
  S->>D: Get case
  alt case missing
    S-->>G: 404, no S3 write
  else caller is neither Staff nor owner
    S-->>G: 403, nothing generated or stored
  else
    S->>B: Get main photo
    S->>S: render PNG (10 s limit)
    S->>B: Put posters/{caseId}.png (overwrite)
    alt a step fails
      S-->>G: 502 { step, message }, no URL
    else success
      S-->>G: 200 presigned URL (3600 s)
    end
  end
```

Every request is a fresh generation, so the owner repeating the call after a failure is a manual regeneration. Error bodies always carry `step` (`poster_generation_failed` or the named step such as `photo_fetch_failed`, `poster_store_failed`) and a human-readable `message`.

### Request flow for sign-up, confirmation and sign-in

```mermaid
sequenceDiagram
  participant C as Client
  participant P as Cognito User Pool
  participant T as auth_trigger Lambda
  participant U as users table
  participant PC as phone-claims table
  C->>P: SignUp (name, email, phone_number, custom:country, custom:profile, custom:document?)
  P->>T: PreSignUp
  T->>T: validate attributes (all invalid names listed)
  T->>U: Query email-index (lowercase email)
  T->>PC: GetItem phone-claims (phone_number)
  alt invalid attribute, email already registered or phone claimed
    T-->>P: error (message names attributes, email registered, or contains PHONE_ALREADY_VERIFIED)
    P-->>C: sign-up rejected, no user, no profile
  else valid
    T-->>P: ok
    P-->>C: confirmation email code (Cognito email only)
    C->>P: ConfirmSignUp
    P->>T: PostConfirmation
    T->>P: AdminAddUserToGroup (Denunciante or Reportador)
    T->>U: PutItem profile, attribute_not_exists(userSub), up to 2 retries at 200 ms
    T-->>P: ok (failures logged, never thrown)
  end
  C->>P: InitiateAuth (email, password)
  P->>T: PreAuthentication
  T->>U: GetItem userSub
  alt status DISABLED
    T-->>P: error, sign-in rejected
  else
    P->>T: PostAuthentication
    T->>U: UpdateItem lastLoginAt (failure logged)
    P-->>C: tokens
  end
```

### Request flow for WhatsApp code request

```mermaid
sequenceDiagram
  participant C as Client
  participant G as API Gateway
  participant S as users Lambda
  participant U as users table
  participant V as verifications table
  participant K as Kapso
  C->>G: POST /users/me/whatsapp/code (JWT)
  G->>S: proxy event + claims
  S->>U: guard: GetItem (USER_DISABLED check, load profile; onboarding route, so no verified check)
  alt whatsappVerified is true
    S-->>G: 409 ALREADY_VERIFIED
  else
    S->>V: GetItem (userSub, WHATSAPP_VERIFY: lastSentAt, sentLog)
    alt last request less than 60 s ago
      S-->>G: 429 RESEND_TOO_SOON + seconds to wait
    else 5 requests in the last 60 min
      S-->>G: 429 CODE_REQUEST_LIMIT_EXCEEDED + seconds to wait
    else
      S->>S: generate 6-digit code (crypto random), compute HMAC-SHA-256
      S->>K: send text message to profile phone (10 s limit)
      alt Kapso says not a WhatsApp number
        S-->>G: 422 WHATSAPP_NUMBER_INVALID (nothing stored, not counted)
      else Kapso error or timeout
        S-->>G: 502 WHATSAPP_PROVIDER_ERROR (nothing stored, not counted)
      else accepted
        S->>V: PutItem hash, phone, expiresAt, attempts 0, lastSentAt, sentLog, ttl
        S-->>G: 200 { expiresAt, resendAvailableAt } (no code)
      end
    end
  end
```

### Request flow for WhatsApp code confirmation

```mermaid
sequenceDiagram
  participant C as Client
  participant S as users Lambda
  participant U as users table
  participant V as verifications table
  participant PC as phone-claims table
  C->>S: POST /users/me/whatsapp/verify { code } (via API Gateway, JWT)
  S->>U: guard: GetItem profile
  alt code not exactly 6 digits
    S-->>C: 400 (field code), attempts unchanged
  else
    S->>V: GetItem record
    alt no record, no active hash, or stored phone differs from profile phone
      S-->>C: 400 CODE_NOT_FOUND
    else expiresAt passed
      S-->>C: 400 CODE_EXPIRED
    else
      S->>V: UpdateItem ADD attempts 1 (condition attempts < 5)
      alt HMAC differs (constant-time compare)
        alt attempts now 5
          S->>V: remove hash (code invalidated, rate-limit log kept)
          S-->>C: 429 CODE_ATTEMPTS_EXCEEDED
        else
          S-->>C: 400 CODE_INCORRECT + attempts remaining
        end
      else HMAC equal
        S->>PC: TransactWriteItems (one transaction, all or nothing)
        Note over S,PC: 1. Put claim {phone, userSub, claimedAt} if attribute_not_exists(phone) OR userSub = caller<br/>2. Update profile whatsappVerified true, whatsappVerifiedAt now (if phone unchanged)<br/>3. Delete verifications record (userSub, WHATSAPP_VERIFY) if codeHash matches
        alt claim condition failed (claim of another user)
          S-->>C: 409 PHONE_ALREADY_VERIFIED, profile, record and every claim unchanged
        else committed
          S-->>C: 200 updated profile
        end
      end
    end
  end
```

### Request flow for phone change

```mermaid
sequenceDiagram
  participant C as Client
  participant S as users Lambda
  participant U as users table
  participant PC as phone-claims table
  participant V as verifications table
  C->>S: PUT /users/me { phone, ... } (onboarding route)
  S->>S: validate submitted fields (400 lists every field)
  alt new phone equals stored phone
    S->>U: UpdateItem other fields, verification state kept
    S-->>C: 200 profile
  else new phone differs
    S->>PC: TransactWriteItems
    Note over S,PC: 1. ConditionCheck claim of the NEW phone: attribute_not_exists(phone) OR userSub = caller<br/>2. Update profile: new phone, whatsappVerified false, remove whatsappVerifiedAt, updatedAt<br/>3. Delete claim of the OLD phone if attribute_not_exists(phone) OR userSub = caller<br/>4. Delete verifications item (userSub, CASE_CREATION)
    alt new phone claimed by another user
      S-->>C: 409 PHONE_ALREADY_VERIFIED, profile and every claim unchanged (old claim not released)
    else committed
      S-->>C: 200 profile (whatsappVerified false, old phone free for others)
    end
  end
```

Deleting a profile uses the same pattern: one transaction deletes the profile and the claim of the profile's phone when that claim's `userSub` equals the profile's `userSub`. A claim of another user is never deleted (Requirement 20.22). The Case_Token and the `CASE_CREATION` code are also bound to the phone, so a stale one stops working after any phone change even if its item survives.

### Request flow for Case verification (Requirement 22)

```mermaid
sequenceDiagram
  participant C as Complainant client
  participant S as users Lambda
  participant U as users table
  participant V as verifications table
  participant K as Kapso
  C->>S: POST /cases/verification/request
  S->>U: guard: 401, USER_DISABLED, WHATSAPP_NOT_VERIFIED
  alt caller is not a Complainant
    S-->>C: 403, nothing sent or stored
  else
    S->>V: GetItem (userSub, CASE_CREATION)
    alt less than 60 s since last request
      S-->>C: 429 RESEND_TOO_SOON + seconds
    else 5 requests in the last 60 min
      S-->>C: 429 CODE_REQUEST_LIMIT_EXCEEDED + seconds
    else
      S->>K: send text message to profile phone (10 s limit)
      alt not a WhatsApp number
        S-->>C: 422 WHATSAPP_NUMBER_INVALID (nothing stored, not counted)
      else Kapso error or timeout
        S-->>C: 502 WHATSAPP_PROVIDER_ERROR (nothing stored, not counted)
      else accepted
        S->>V: PutItem hash, phone, expiresAt, attempts 0, sentLog, ttl (replaces item: old code and unused token invalid)
        S-->>C: 200 { expiresAt, resendAvailableAt }
      end
    end
  end
  C->>S: POST /cases/verification/confirm { code }
  S->>U: guard and Complainant check (403 otherwise)
  alt code not exactly 6 digits
    S-->>C: 400 (field code), attempts unchanged
  else
    S->>V: GetItem (userSub, CASE_CREATION)
    alt no record, no codeHash, or stored phone differs from profile phone
      S-->>C: 400 CODE_NOT_FOUND
    else expired
      S-->>C: 400 CODE_EXPIRED
    else wrong code
      S->>V: UpdateItem ADD attempts 1 (attempts < 5)
      S-->>C: 400 CODE_INCORRECT + remaining, or 429 CODE_ATTEMPTS_EXCEEDED at 5 (codeHash removed)
    else correct code
      S->>S: caseToken = 32 random bytes, base64url (43 chars)
      S->>V: UpdateItem SET tokenHash, tokenExpiresAt (+10 min), tokenPhone; REMOVE codeHash, tokenUsedAt (condition: codeHash matches)
      S-->>C: 200 { caseToken, expiresAt } (only time the token is returned)
    end
  end
```

The two routes are served by the `users` Lambda and send no Activity_Event, so verification messages are not counted as notifications (Requirement 21.25).

### Request flow for disabling a user

```mermaid
sequenceDiagram
  participant A as Administrator
  participant S as admin Lambda
  participant P as Cognito
  participant U as users table
  participant T as activity table
  A->>S: PUT /admin/users/{userSub}/status { status: DISABLED, reason? } (via API Gateway)
  S->>S: 401, USER_DISABLED, WHATSAPP_NOT_VERIFIED, 403 group, 400 validation
  S->>P: AdminGetUser (404 if missing)
  S->>U: GetItem profile (create from Cognito attributes if missing)
  alt status already DISABLED
    S-->>A: 200 unchanged, no Cognito call, no event
  else target is the caller
    S-->>A: 409 CANNOT_DISABLE_SELF
  else target is the only enabled Administrador (ListUsersInGroup)
    S-->>A: 409 LAST_ADMIN
  else
    S->>P: 1. AdminDisableUser
    S->>P: 2. AdminUserGlobalSignOut
    S->>U: 3. UpdateItem status DISABLED, updatedAt
    S->>T: 4. PutItem ADMIN_USER_STATUS_CHANGED (failure logged only)
    S-->>A: 200 updated profile
  end
  Note over S,P: If step 1, 2 or 3 fails, the completed steps are reverted (AdminEnableUser, previous status) and the response is 502 with the failing step.
```

### Request guard (disabled user and onboarding gate)

`wrap` in `shared/http.js` calls `guardRequest(event)` before every handler of an authenticated route, so the handler does not run on a rejection. The only route without the guard is `GET /public/cases` (its `auth` is not true, Requirement 10.20). The guard evaluates, in this order, and the first failure wins (Requirement 10.19):

| Step | Condition | Result |
|---|---|---|
| 1 | No identity | 401 |
| 2 | Profile read by `userSub` has `status` `DISABLED` (a missing profile is treated as enabled here) | 403 `USER_DISABLED` |
| 3 | The route is not an Onboarding_Route and the profile is missing or `whatsappVerified` is not true | 403 `WHATSAPP_NOT_VERIFIED` |
| 4 | Passed | The handler runs and applies its group and ownership checks |

The Onboarding_Routes are the fixed set `GET /users/me`, `PUT /users/me`, `POST /users/me/whatsapp/code` and `POST /users/me/whatsapp/verify` (in `guard.js`), so a new user can finish registration. The gate applies equally to `Administrador`, `Policia`, `Denunciante` and `Reportador`; no profile is exempt (Requirement 10.18). It applies to the `/admin/*` routes and the case verification routes too. A rejection leaves the user's Cases, Sightings and Publish_Results unchanged. When `whatsappVerified` becomes true the next request passes the gate, because the guard reads the profile on every request (Requirement 10.21). If the profile read fails, the guard fails closed with the generic 500, so a disabled or unverified user is never let through by an outage. Internal invocations (notifier, publisher auto-publish, publisher to poster) carry no HTTP event and skip the guard because the original request was already checked.

## Components and Interfaces

### API Gateway

Generated from `routes.json` by `build-openapi.js` and imported to a REST API. Each route uses Lambda proxy integration to the Lambda named in `fn`. Routes with `auth: true` use the Cognito User Pool authorizer; `GET /public/cases` has none. Missing or invalid tokens are rejected with 401 by the authorizer before the Lambda runs. OPTIONS preflight is generated per route (mock integration) returning allowed methods, headers and `Access-Control-Allow-Origin` equal to the configured origin. Only HTTPS is exposed by REST API endpoints (Requirement 17.2, 17.3).

The ten routes added by Requirements 19 to 22 are all `auth: true`:

| Route | `fn` | Success | Required response fields |
|---|---|---|---|
| `GET /users/me` | `users` | 200 | `userSub`, `fullName`, `email`, `phone`, `country`, `profile`, `status`, `whatsappVerified` |
| `PUT /users/me` | `users` | 200 | same as above |
| `POST /users/me/whatsapp/code` | `users` | 200 | `expiresAt`, `resendAvailableAt` |
| `POST /users/me/whatsapp/verify` | `users` | 200 | `userSub`, `whatsappVerified` |
| `GET /admin/users` | `admin` | 200 | `items` (`nextToken` when more exist) |
| `PUT /admin/users/{userSub}/status` | `admin` | 200 | `userSub`, `status` |
| `GET /admin/stats` | `admin` | 200 | `from`, `to`, `casesCreated`, `statusChanges`, `publishAttempts`, `sightingsReported`, `notifications`, `posterGenerations` |
| `GET /admin/users/{userSub}/stats` | `admin` | 200 | same as `/admin/stats` |
| `POST /cases/verification/request` | `users` | 200 | `expiresAt`, `resendAvailableAt` |
| `POST /cases/verification/confirm` | `users` | 200 | `caseToken`, `expiresAt` |

`build-openapi.js` needs no logic change: it already derives paths, path parameters (`userSub`), the authorizer and OPTIONS preflight from `routes.json`. Routes that start with `/admin` are restricted to `Administrador` inside the `admin` Lambda; the authorizer only proves identity. The routes file is the single place where the 25 capabilities are listed, and `validate-api.js` reads the same file. The four Onboarding_Routes are fixed in `guard.js`, not in `routes.json`, so the gate cannot be bypassed by editing route metadata.

`build-openapi.js` contract: read `routes.json`; if the file is missing, invalid JSON, or an entry lacks `method`, `path` or `fn`, print an error and exit non-zero without writing output; otherwise emit OpenAPI whose method/path set equals the route set.

### Shared library (`lambdas/shared`)

| Module | Responsibility |
|---|---|
| `auth.js` | `getUser(event)` parses `sub`, `email`, groups from claims. `needUser` (401), `needGroup` (403), `isStaff`. Extended with a central `can(user, action, caseItem)` permission function (see Authorization). |
| `publish.js` (new) | Pure helpers: `decidePublish(user, caseItem, channels)` returns `{ ok: true }` or `{ code: 404 \| 403 \| 409 \| 400, ... }` (checked in that order; 403 unless `user.sub === caseItem.ownerSub`, so Staff are always denied); `decideRetry(user, caseItem, channel)` returns `{ ok: true }` or `{ code: 404 \| 403 \| 409 \| 400, ... }` (same order and the same owner-only rule); `mergeResults(prev, outcomes)` replaces only processed channels; `toPublishResult(outcome, now)` builds `{ channel, status, reason?, step?, message?, attemptedAt }`; `posterFailureResult(channel, message, now)` builds the `failed` result with `step: "poster_generation_failed"`; `normalizeChannel` maps `Facebook`/`WhatsApp`/`TikTok` to stored keys `facebook`/`whatsapp`/`tiktok`. |
| `caseUpdate.js` (new) | Pure helpers: `decideUpdate(user, caseItem)` returns `{ ok: true }` or `{ code: 404 \| 403 \| 409 }` in that order (401 is checked before loading the case, 400 after these); `mergeCaseUpdate(stored, validated)` replaces Case_Data and copies `caseId`, `ownerSub`, `status`, `createdAt`, `media`, `publishResults` and `legal.complainantWhatsappVerified` from the stored case; `changedFields(stored, merged)` returns the sorted list of changed top-level and nested field names. |
| `http.js` | `res`, `parseBody`, `HttpError`, `wrap`. Responses carry JSON content type and CORS headers. Validation errors return `{ error, details: [..] }`. Unexpected errors return HTTP 500 with `{ error: "Error interno" }`. |
| `validate.js` | `validateCase`, `validateSighting`, `validateStatusChange`. Pure, throw `HttpError(400, ..., details[])` listing every failure by field name. |
| `db.js` | DynamoDB document client and table names from env. |
| `invoke.js` | `invokeAsync` (swallows and logs failures) and `invokeSync`. |
| `media.js` | S3 client, `presignUpload` (300 s for cases, 900 s for sightings), `presignGet` (at most 900 s for public items, 3600 s for poster URL). |
| `kapso.js` | WhatsApp send through Kapso only, with plain text and image messages (no templates). Exports `sendText`, `sendImage`, `sendVerificationCode`, `buildVerificationMessage` and `getMode`. |
| `log.js` (new) | `maskEmail`, `maskPhone`, `safeLog` so logs never contain credentials or unmasked contact data (Requirement 17.5). |
| `match.js` (new) | Pure `computeMatch(items, threshold)` and `resolveThreshold(env)`. |
| `qr.js` (new, used by poster) | Pure `buildQrPayload(case, portalUrl, publicContact)` and `encodeQr`/`decodeQr` helpers. |
| `geo.js` (new) | Pure `haversine` and `orderPublic(cases, ref, limit)`. |
| `guard.js` (new) | `ONBOARDING_ROUTES` (the four routes), `decideGuard(user, profile, routeKey)` (pure: 401, 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED` in that order, otherwise allowed; a missing profile is enabled for step 2 and unverified for step 3), `guardRequest(event)` (reads the profile once, calls `decideGuard`, returns `{ user, profile }`), and `needGroup(ctx, ...groups)` for the handler's own 403 group check after the guard. `wrap` calls `guardRequest` for every route except `GET /public/cases`. |
| `claims.js` (new) | Pure builders of `TransactWriteItems` parameters: `verifyTransaction(profile, record, now)` (claim `Put` with condition `attribute_not_exists(phone) OR userSub = :sub`, profile `Update`, verification `Delete`), `phoneChangeTransaction(profile, newPhone, now)` (new-phone `ConditionCheck`, profile `Update`, old-claim `Delete` with the same own-or-absent condition, `CASE_CREATION` item `Delete`), `deleteProfileTransaction(profile)`, and `claimConflict(cancellationReasons)` which maps a failed claim item to `PHONE_ALREADY_VERIFIED`. |
| `userProfile.js` (new) | Pure helpers: `validateSignUp(attrs)`, `validateProfileUpdate(body)` (same rules, applied only to submitted fields), `buildProfile(attrs, group, now)`, `profileFromGroups(groups)` (first of `Administrador`, `Policia`, `Denunciante`, `Reportador` found), `profileFromClaims(claims, groups, now)`, `applyProfileUpdate(stored, validated, now)` (preserves protected fields, resets verification when the phone changes), `publicProfile(profile, { includeDocument })`. |
| `verification.js` (new) | Pure helpers, shared by both purposes (`WHATSAPP_VERIFY`, `CASE_CREATION`): `codeFromBytes(bytes)` (6 digits, rejection sampling, leading zeros kept), `hashCode(secret, purpose, userSub, phone, code)` (HMAC-SHA-256 over `purpose:userSub:phone:code`, so a code of one purpose never verifies the other), `generateCaseToken(bytes32)` (43 base64url characters, no padding), `isCaseTokenFormat(s)` (`^[A-Za-z0-9_-]{43}$`), `hashToken(secret, userSub, token)` (HMAC-SHA-256 over `case-token:userSub:token`), `codesEqual(a, b)` (`timingSafeEqual` on equal-length digests, used for codes and tokens), `decideCaseToken(record, profile, token, now, secret)` (`CASE_TOKEN_REQUIRED` when the token is absent, `CASE_TOKEN_INVALID` unless the hash matches, `tokenExpiresAt` is in the future, `tokenUsedAt` is absent, `tokenPhone` equals the profile `phone` and `whatsappVerified` is true; otherwise allowed), `decideRequest(record, now)` (`RESEND_TOO_SOON`, `CODE_REQUEST_LIMIT_EXCEEDED` or allowed, with seconds to wait), `nextRecord(prev, hash, phone, now)` (new record: expiry +10 min, `ttl` +1 h, attempts 0, `sentLog` pruned to the last 60 min plus now), `decideVerify(record, profile, code, now)` (`CODE_NOT_FOUND`, `CODE_EXPIRED`, `CODE_INCORRECT` with remaining attempts, `CODE_ATTEMPTS_EXCEEDED`, or match). |
| `activity.js` (new) | `buildEvent(type, userSub, attrs, now, eventId)` (pure: `eventKey = ts + "#" + eventId`, `day` = UTC date of `ts`) and `recordActivity(event)` which does a single `PutItem`, catches and logs any error, and never throws (Requirement 21.24). |
| `stats.js` (new) | Pure helpers: `resolveRange(from, to, today)` (validation, defaults, 92-day cap), `eventKeyBounds(from, to)`, `emptyStats(from, to)`, `aggregate(events, from, to)` and `mergeStats`. |
| `kapso.js` (extended) | Adds `sendVerificationCode(phone, code)` with a 10 s abort and a result of `{ ok }`, `{ invalidNumber }` or `{ error }`. It builds a plain text message with `buildVerificationMessage` (language from `KAPSO_MESSAGE_LANG`, `es` or `en`) and sends it with `sendText`; the code is never logged. `getMode()` reads `KAPSO_MODE` (`sandbox` default, or `production`); in `sandbox` every text is prefixed with `[SANDBOX] `. Kapso error 131030 is classified as `invalidNumber`. Sandbox limitation: the recipient must first join the Kapso sandbox and write to its number (24 h Meta window), otherwise delivery fails. |
| `http.js` (extended) | `HttpError` accepts an optional `code` (for example `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`) and an optional `extra` object (for example `retryAfterSeconds`, `attemptsRemaining`) that the error response includes. Adds the `Retry-After` header for 429. |

### cases Lambda

Routes: `POST /cases`, `GET /cases`, `GET /cases/{caseId}`, `PUT /cases/{caseId}`, `PUT /cases/{caseId}/status`, `GET /cases/{caseId}/history`, `POST /cases/{caseId}/media-upload-url`, `POST /cases/{caseId}/media`, `GET /public/cases`.

Behavior notes:
- Create: only a caller in `Denunciante` is allowed; any other caller gets 403 before validation, with no case stored, no history entry and no notifier or publisher invocation. Store the Case and consume the Case_Token in one `TransactWriteItems` (the Case `Put` keeps `attribute_not_exists(caseId)`); set `legal.complainantWhatsappVerified` as derived in the next bullet and `publishResults = {}`; write `CREATED` history; invoke notifier; when `AUTO_PUBLISH` is enabled, invoke the publisher asynchronously on behalf of the Case_Owner (the payload carries the owner's `ownerSub` as the acting identity) for all three channels. History, notifier and publisher invocation failures are logged and ignored; the 201 is still returned. A non-staff caller attempting to change the WhatsApp-verified flag gets 403 and the flag stays unchanged (Requirement 1.14).
- Create preconditions (Requirements 1.13, 1.20 to 1.23, 22.11 to 22.15): the request guard in `wrap` has already given 401, `USER_DISABLED` and `WHATSAPP_NOT_VERIFIED`. The handler then checks the group (403 when the caller is not in `Denunciante`), then reads the `caseToken` body field (403 `CASE_TOKEN_REQUIRED` when absent; the token is taken from no other source), then loads the `(userSub, CASE_CREATION)` item and runs `decideCaseToken` (403 `CASE_TOKEN_INVALID` for a malformed, expired, used, foreign or phone-mismatched token, or one that fails the constant-time hash comparison). Only after that is the payload validated (400, token untouched). The `caseToken` field is removed from the payload before the Case item is built, so it is never stored, echoed or logged (Requirement 1.23).
- Atomic consumption (Requirement 22.14): the write is one `TransactWriteItems` with two members. Member 1 is a `Put` on the cases table with `attribute_not_exists(caseId)`. Member 2 is an `Update` on the verifications item `(userSub, CASE_CREATION)` that sets `tokenUsedAt = :now` with the condition `tokenHash = :hash AND attribute_not_exists(tokenUsedAt) AND tokenExpiresAt > :now`. If two requests carry the same token, exactly one transaction commits and the other is cancelled on member 2 and returns 403 `CASE_TOKEN_INVALID`. A cancellation on member 1 returns the duplicate-`caseId` error and leaves the token unconsumed. A rejected request writes nothing, writes no history entry and invokes neither the notifier nor the publisher.
- Flag rule (Requirement 1.13): `legal.complainantWhatsappVerified = (validated token is bound to profile.phone) && (profile.whatsappVerified === true) && (complainant.phone === profile.phone)`, computed from the token record and the profile and never from a submitted value. Because `decideCaseToken` already requires the binding and the verified profile, the flag is true exactly when the complainant phone equals the profile phone, and false in every other case. No Reporter exemption exists: every profile is gated by the guard (Requirement 10.18).
- No other action asks for a Case_Token: status changes, Case data updates, media, publishing, retries, Poster requests and Sightings never read the verifications table (Requirements 1.22, 22.17).
- Activity events (Requirement 21.22): a stored Case writes `CASE_CREATED` for the creator, and a status change that is not a no-op writes `STATUS_CHANGED` for the author. Both writes happen after the main write and never change the response.
- Update: `PUT /cases/{caseId}` is for the Case_Owner only (Requirement 18). Check order: 401 (no identity), 404 (unknown case), 403 (caller is not `ownerSub`, including every Staff user, Reportador and other Denunciante), 409 (status `ENCONTRADO` or `CERRADO`), 400 (payload fails `validateCase`, listing every failed field). On success the handler replaces Case_Data with the validated values using `mergeCaseUpdate`, so `caseId`, `ownerSub`, status, `createdAt`, media keys, face id, `publishResults` and the WhatsApp-verified flag stay as stored whatever the payload contains. `updatedAt` is refreshed. The write is conditional on `ownerSub` and an open status, so a concurrent status change cannot be overwritten. Exactly one `CASE_UPDATED` history entry is written with `by`, `changedFields` and `ts`. A failed history write is logged and the response is still 200. A denied or invalid request writes nothing.
- Detail: `GET /cases/{caseId}` returns the Case including `publishResults`, so the client can offer a retry for each channel whose status is `failed` (Requirement 6.20).
- List: staff and `Reportador` read all cases (a `Scan` has no ordering, so listing all cases without a status filter must be ordered by `createdAt` descending after retrieval or served from a fixed-partition index; see Skeleton Alignment). `Denunciante` uses `ownerSub-createdAt-index`. `limit` must be an integer 1 to 100 (default 50), otherwise 400. Invalid `status` returns 400.
- Status change: groups allowed are `Policia`, `Administrador` (any case), and the owning `Denunciante`. A `Denunciante` who is not the owner and a `Reportador` who is neither staff nor owner get 403 with case and history unchanged. Status change is the only write Staff have on a Case. Equal status returns 200 with the unchanged case, no history, no notification. A changed status writes exactly one `STATUS_CHANGED` entry and invokes notifier asynchronously.
- Media upload URL: validates content type (JPEG, PNG) and declared size (1 byte to 10,485,760 bytes). Key is `cases/{caseId}/{kind}/...`. 300 s expiry.
- Media confirm: checks key prefix (400), object existence (404), and for the main photo calls Rekognition `IndexFaces` with a 10 s limit. On no face or timeout, returns an error and does not record key or face id. The `faceId` and key are written in one update after indexing succeeds.
- Public listing: only `ACTIVO` and `EN_INVESTIGACION`; `lat` and `lon` must both be present or both absent; `limit` integer 1 to 50 (default 20); ordering by distance then `createdAt` descending, or by `createdAt` descending without a reference. Output is projected to public fields only (no contact, medical notes, official case number).

### sightings Lambda

Routes: `POST /sightings/media-upload-url`, `POST /cases/{caseId}/sightings`, `GET /cases/{caseId}/sightings`.

Flow for `POST /cases/{caseId}/sightings`: authenticate, validate (`validateSighting`), load case (404), store sighting, run face comparison, persist results, invoke notifier (failure ignored), return 201 with `sightingId`.

Face analysis per media item (`match.js` + Rekognition `CompareFaces`/`SearchFacesByImage`):

| Item condition | Status | Similarity | In score? |
|---|---|---|---|
| Image, face found | `ANALIZADO` | similarity | yes |
| Video | `VIDEO_PENDIENTE_REVISION_MANUAL` | none | no |
| Image, no face | `SIN_ROSTRO_DETECTADO` | 0 | yes (as 0) |
| Case has no main photo | `CASO_SIN_FOTO_PRINCIPAL` (all items) | none | no, score is `null` |
| Rekognition error | `ERROR_ANALISIS` | none | no |

`matchScore` = max similarity over scored items, rounded to 2 decimals; `null` if no item is scored. `likelyMatch = matchScore !== null && matchScore >= threshold`. The threshold stored on the sighting is the effective value. `resolveThreshold` returns the configured value unchanged when set (not clamped, since validation happens at deployment) and 80 only when unset or empty.

`GET /cases/{caseId}/sightings` is allowed for staff and the case owner (403 otherwise), orders by `createdAt` descending through `caseId-createdAt-index`, and returns presigned URLs with 900 s expiry.

### notifier Lambda

Input events: `CASE_CREATED`, `STATUS_CHANGED`, `SIGHTING_REPORTED`. Unknown type or missing case: log type and caseId, send nothing, return. For each event it builds email and WhatsApp content with pure builders, then sends each channel independently. A failure in one channel is logged (caseId, channel, reason) and the other channel is still attempted. A missing email or phone skips that channel with a log. For `SIGHTING_REPORTED`, recipients are the complainant and each configured police email and phone; delivery failure for one recipient does not stop the others. Email goes only through SES with a verified sender; WhatsApp only through Kapso.

### publisher Lambda

Routes: `POST /cases/{caseId}/publish` (Case_Owner only), `POST /cases/{caseId}/publish/{channel}/retry` (Case_Owner only, `auth: true`, `fn: publisher`), and an internal invocation for auto-publish on behalf of the Case_Owner. Both routes live in the publisher Lambda, which needs `dynamodb:GetItem` and `dynamodb:UpdateItem` on the cases table (added to its IAM policy with explicit resources). Staff (`Administrador`, `Policia`), `Reportador` and a non-owner `Denunciante` get 403 on both routes (Requirements 6.8, 6.15, 6.22, 10.11).

**Publish** (`POST /cases/{caseId}/publish`). Case_Owner only. Order of checks, via `decidePublish`: authenticate (401 from the authorizer); load case (404); caller is not the Case_Owner (403, so no poster is generated and nothing is published); status `ENCONTRADO` or `CERRADO` (409); channel list empty, longer than 3, or containing a value other than `Facebook`, `WhatsApp`, `TikTok` (400). The owner check needs the stored `ownerSub`, so the case is loaded first; the first failing check wins. Requirements 6.8 to 6.10 do not fix an order for publish, so this order deliberately matches the retry order. Then call poster (sync invoke) and publish per channel in parallel, each bounded by a 30 s timeout. The response has one entry per requested channel: `{ channel, status: success | failed | not_configured, reason? }`. Missing credentials give `not_configured` (with a reason) without an attempt. A failure or timeout in one channel never changes another channel's result.

**Stored results.** After processing, for each processed channel the Publisher writes one Publish_Result `{ channel, status, reason?, step?, message?, attemptedAt }` into `publishResults.<channel>` with a path-scoped `UpdateItem`. This overwrites that channel's previous result and leaves unprocessed channels unchanged. It applies to Case_Owner publish requests and to the automatic publication at case creation, which runs on behalf of the Case_Owner (Requirements 1.17, 1.19, 6.11).

**Retry** (`POST /cases/{caseId}/publish/{channel}/retry`), `channel` in `facebook`, `whatsapp`, `tiktok`. Case_Owner only. Order of checks, via `decideRetry`:

| Step | Condition | Result |
|---|---|---|
| 0 | No identity | 401 (authorizer) |
| 1 | Case not found | 404, nothing published |
| 2 | Caller is not the Case_Owner (every Staff user, `Reportador` and non-owner `Denunciante`) | 403, nothing generated or changed |
| 3 | Case status is `ENCONTRADO` or `CERRADO` | 409, nothing generated or changed |
| 4 | `channel` not one of the three, or stored result of that channel is not `failed` (`success`, `not_configured`, or none) | 400 naming the channel and its current state, nothing generated or changed |
| 5 | Otherwise | Generate poster, attempt that single channel (30 s limit), replace only that channel's Publish_Result, return 200 with the new result |

The first failing check wins (Requirement 6.21). A retry that fails, times out, or finds the channel unconfigured stores `failed` (or `not_configured` with reason) with a new `attemptedAt` and still returns 200 with that result; a `failed` channel stays available for further manual retries.

If poster generation fails during a retry, the Publisher does not attempt the channel. It stores `{ status: "failed", step: "poster_generation_failed", message, reason, attemptedAt }` for that channel and returns 200 with that result, so the client can display the step and message (Requirement 6.23). The Publisher neither regenerates the poster nor retries on its own. The owner regenerates manually with `GET /cases/{caseId}/poster` and submits the retry again (Requirement 6.24, 11.12). Other failing steps use identifiers such as `facebook_publish_failed`, `whatsapp_publish_failed`, `tiktok_publish_failed` with `channel_timeout` for the 30 s limit. The Publisher never schedules or performs automatic retries (Requirement 6.14).

### poster Lambda

Route `GET /cases/{caseId}/poster`, allowed to Staff and the Case_Owner (Requirement 11.10, 11.11). Order: 401, 404 (no S3 write), 403 (caller is neither Staff nor owner; nothing generated or stored). Then it fetches the main photo, renders a PNG with bundled fonts (`lambdas/poster/fonts`), draws a dedicated urgent-medication block of at least 24 px above the QR when needed, stores to `posters/{caseId}.png` (overwrite), and returns a presigned URL valid 3600 s. Each call generates a fresh poster, so an owner repeating the call after a failure performs the manual regeneration (11.12). If the photo cannot be fetched or the PNG cannot be stored, it returns 502 with `{ error, step, message }` and no URL; any other generation failure returns the same shape with `step: "poster_generation_failed"` (11.13). Rendering must finish within 10 s. The Poster_Service never regenerates a poster on its own (11.14).

When the Publisher calls the poster Lambda by invoke, it passes the caller identity of the retry request so the same authorization applies, and it maps any returned error to a `failed` Publish_Result as described above.

QR payload (JSON, at most 1000 bytes UTF-8):

```json
{ "v": 1, "caseId": "...", "name": "...", "age": 0, "status": "ACTIVO",
  "lastSeenAt": "ISO", "lat": 0, "lon": 0, "portalUrl": "...", "contact": "+..." }
```

Long names are truncated so the encoded payload stays within 1000 bytes. The payload never includes complainant contact or medical details.

### auth_trigger Lambda

Cognito triggers PreSignUp, PostConfirmation, PreAuthentication and PostAuthentication, dispatched on `event.triggerSource` (details in the sub-sections below; other trigger sources return the event unchanged). It reads the requested profile from the sign-up attributes. `Denunciante` and `Reportador` are honored. Any other value, no value, or a request for `Administrador` or `Policia` results in `Denunciante` only. Privileged groups are assigned only by `cognito/assign-group.ps1`, which exits 0 on success and non-zero with a message naming the missing user or group, without changing membership.

#### auth_trigger behavior per trigger

| Trigger source | Behavior |
|---|---|
| `PreSignUp_SignUp` | Validate `name` (1 to 200), `email` (valid, at most 254), `phone_number` (E.164), `custom:country` (two uppercase letters), `custom:document` (0 to 50). On any failure throw an error whose message names every invalid attribute. Query `email-index` with the lowercased email and throw "email already registered" if an item exists. `GetItem` on `phone-claims` for the `phone_number` and throw an error whose message contains `PHONE_ALREADY_VERIFIED` (the 409 conflict of the Platform) if a claim exists (Requirement 19.22). Creates nothing. `custom:profile` is not validated here: an unknown value falls back to `Denunciante` at confirmation (Requirement 10.6). |
| `PostConfirmation_ConfirmSignUp` | Pick the group (`Reportador` only when requested, otherwise `Denunciante`; never `Administrador` or `Policia`). Add the user to that one group. Build the profile (`userSub` = `sub`, `profile` = the group, `status` `ENABLED`, `whatsappVerified` false, lowercase `email`, `createdAt` = `updatedAt` = now) and `PutItem` with `attribute_not_exists(userSub)`. A conditional failure means the profile exists and is left unchanged. The trigger never reads or writes a Phone_Claim here: if another user claimed the phone after PreSignUp, the profile is still created with `whatsappVerified` false and the user gets 409 `PHONE_ALREADY_VERIFIED` when verifying, until the phone is changed (Requirement 19.23). Any other failure is retried up to 2 more times with a 200 ms pause. If all attempts fail the error is logged and the confirmation completes, so the user can sign in and `GET /users/me` creates the profile later. |
| `PreAuthentication_Authentication` | `GetItem` by `sub`. `DISABLED` throws an error that rejects the sign-in. A missing profile or a lookup error lets the sign-in continue (the error is logged), because `AdminDisableUser` already blocks disabled users at Cognito and the per-request guard covers the rest. |
| `PostAuthentication_Authentication` | `UpdateItem` `lastLoginAt = now` with `attribute_exists(userSub)`. Any failure is logged and the sign-in completes. |

The user pool stores `custom:profile` as immutable so the value cannot be changed once set; the app client lists it in `WriteAttributes` only so that sign-up can set it. The group, not the attribute, decides privilege.

### users Lambda

Routes: `GET /users/me`, `PUT /users/me`, `POST /users/me/whatsapp/code`, `POST /users/me/whatsapp/verify` (the four Onboarding_Routes, which pass the guard while `whatsappVerified` is false), and `POST /cases/verification/request`, `POST /cases/verification/confirm` (gated like every other route and limited to Complainants). Every route runs behind the request guard, identifies the profile only by the caller's `sub` (Requirement 19.16), and never calls Cognito (Requirement 20.16).

- `GET /users/me`: return the profile (200). With no profile, build one from the token claims with `profileFromClaims` (validated by the same rules, `profile` from the groups, `whatsappVerified` false), write it with `attribute_not_exists(userSub)` and return 200. If the claims are missing or invalid return 404 `PROFILE_NOT_FOUND`. If the phone in the claims has a Phone_Claim of another user (`GetItem` on `phone-claims`), return 409 `PHONE_ALREADY_VERIFIED` and create no profile (Requirement 19.10). The response carries `whatsappVerified` so the client can send a user with `false` to the verification screen (Requirement 19.26).
- `PUT /users/me`: accepts `fullName`, `phone`, `country`, `document`. Validation uses the sign-up rules for submitted fields only and lists every failure by field (400, profile unchanged). `applyProfileUpdate` updates only the submitted fields and `updatedAt`. When `phone` differs from the stored value, one transaction (see "Request flow for phone change") sets `whatsappVerified = false`, removes `whatsappVerifiedAt`, deletes the old phone's Phone_Claim when it belongs to the caller, and deletes the `CASE_CREATION` verification item. If the new phone has a Phone_Claim of another user, the response is 409 `PHONE_ALREADY_VERIFIED` and nothing changes, not even the old claim (Requirement 19.24). `userSub`, `email`, `profile`, `status`, `whatsappVerified`, `whatsappVerifiedAt`, `createdAt` and `lastLoginAt` are never taken from the body. The Cognito `phone_number` attribute is not synchronized; the users table is the source of truth for the platform.
- `POST /users/me/whatsapp/code`: follows the sequence diagram above. Every profile may use it while its status is `ENABLED` (Requirement 20.18). It works on the `WHATSAPP_VERIFY` item of the caller. The code is generated with `crypto.randomBytes`, sent only through Kapso (no SNS, SES or Cognito), and only a hash is persisted. The record is replaced on every issued code, which invalidates the previous one. The `sentLog` keeps the issue times of the last 60 minutes and drives both limits (one per 60 s, five per 60 min). A Kapso rejection or timeout stores nothing, so the request is not counted.
- `POST /users/me/whatsapp/verify`: follows the sequence diagram above. The attempt counter is incremented with a conditional `UpdateItem` (`attempts < 5`) so concurrent guesses cannot exceed 5. On the fifth failure the hash is removed (the code is invalid and a new request is required) while `sentLog` stays so the rate limits still apply. The submitted code is hashed with the stored phone and compared in constant time. Success runs the claim transaction of `claims.js`: a conditional `Put` of the Phone_Claim, the profile update (`whatsappVerified`, `whatsappVerifiedAt`) conditioned on the phone still equal to the stored phone, and the deletion of the verification record. A cancelled claim member returns 409 `PHONE_ALREADY_VERIFIED` and nothing changes, including the verification record and every claim (Requirement 20.15). The claim condition accepts an existing claim with the caller's own `userSub`, so a retry after a half-observed success is idempotent. This closes the race window of the earlier design: two simultaneous verifications of one phone by different users produce exactly one claim and one 409 (Requirement 20.20). A claim is never removed when a user is disabled (Requirement 20.21). The `phone-index` of the users table is no longer used for uniqueness.
- `POST /cases/verification/request` and `POST /cases/verification/confirm`: follow the Case verification diagram. Only a Complainant passes (403 for Reporter-only, `Policia` and `Administrador`, with nothing sent or stored). They apply the same code format, expiry, resend gap, request limit, attempt limit, keyed-hash storage and constant-time comparison as the `WHATSAPP_VERIFY` flow, on the separate `(userSub, CASE_CREATION)` item, so the counters of each purpose stay separate (Requirement 22.18). A new code replaces the whole item, which invalidates the previous code and any unused Case_Token (Requirement 22.3). A correct code produces the Case_Token (32 random bytes, 43 base64url characters), stores only `tokenHash`, `tokenExpiresAt` (confirmation time plus 10 minutes) and `tokenPhone`, removes `codeHash`, and returns the token in plain text once. The `UpdateItem` is conditioned on the stored `codeHash`, so concurrent confirmations of one code issue at most one token. The `ttl` set at issuance (1 hour) always outlives the token (at most 20 minutes after issuance), so a consumed token keeps its `tokenUsedAt` until cleanup.
- Nothing in this Lambda writes an Activity_Event, because verification messages are not counted (Requirement 21.25). The Lambda writes no code, hash, full phone or email to logs (Requirements 17.10, 17.13).

### admin Lambda

Routes: `GET /admin/users`, `PUT /admin/users/{userSub}/status`, `GET /admin/stats`, `GET /admin/users/{userSub}/stats`. Every route runs behind the request guard (401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`) and then calls `needGroup(ctx, "Administrador")` (403 for anyone outside the group, with no data returned). The Admin_Service has no access to the `phone-claims` table, so disabling or enabling a user never touches a Phone_Claim (Requirements 17.15, 20.21).

- `GET /admin/users`: `limit` integer 1 to 100 (default 50), `status` `ENABLED` or `DISABLED`, opaque `nextToken`. With `status` it queries `status-createdAt-index` newest first; without it, it scans the table (no order is promised). `nextToken` is the base64url JSON of `LastEvaluatedKey`; the handler checks that the decoded object has exactly the key attributes of the table or index being read, otherwise 400. Items are passed through `publicProfile(profile, { includeDocument: false })`.
- `PUT /admin/users/{userSub}/status`: body `{ status, reason? }`. Checks run in the order 401, 403, 400, 404, 409 (Requirement 21.14). The target is read with `AdminGetUser` (a missing user gives 404). If there is no profile it is created from the Cognito attributes, with `profile` chosen by `profileFromGroups(AdminListGroupsForUser)`. A status equal to the stored one returns 200 unchanged without a Cognito call or event. A `DISABLED` request is refused with 409 `CANNOT_DISABLE_SELF` when the target is the caller, and with 409 `LAST_ADMIN` when the target is in `Administrador` and no other enabled member exists (counted from `ListUsersInGroup`, using the Cognito `Enabled` flag). A disable runs `AdminDisableUser`, `AdminUserGlobalSignOut`, the table update, then the `ADMIN_USER_STATUS_CHANGED` event, in that order. An enable runs `AdminEnableUser`, the table update, then the event. If a Cognito call or the table update fails, the completed steps are reverted (`AdminEnableUser` after a failed disable, `AdminDisableUser` after a failed enable; a failed table update after the Cognito calls reverts those calls) and the response is 502 with the failing step name. The sign-out cannot be undone and does not need to be.
- `GET /admin/stats` and `GET /admin/users/{userSub}/stats`: `from` and `to` are `YYYY-MM-DD` UTC and inclusive. `resolveRange` defaults to the 30 days ending today and rejects invalid dates, `from > to` and ranges over 92 days with 400 naming the parameter. The per-user route first reads the profile (404 when absent) and does one `Query` on `userSub` with `eventKey BETWEEN :from AND :toSuffix`, where `:from` is `YYYY-MM-DD` of the start and `:toSuffix` is the end date followed by `~`. Keys start with an ISO timestamp, so the start date sorts before every key of that day and the end date plus `~` sorts after every key of the last day and before the next day. The global route queries `day-eventKey-index` once per day in the range (at most 92 queries, run in small parallel batches and paginated) and merges the counts. Both use `aggregate`, which starts from `emptyStats` so every count is present and 0 when there are no events. `ADMIN_USER_STATUS_CHANGED` events are stored for audit and are not part of any statistics count.

### Activity events

`recordActivity` is called by the Lambda that performs the transaction, after the main write succeeds. It performs one `PutItem` and swallows errors (Requirements 21.23, 21.24).

| `eventType` | Written by | `userSub` | Type-specific attributes |
|---|---|---|---|
| `CASE_CREATED` | cases | creator | `caseId` |
| `STATUS_CHANGED` | cases | author | `caseId`, `fromStatus`, `toStatus` |
| `PUBLISH_ATTEMPT` | publisher | requester (the owner for automatic publication) | `caseId`, `channel`, `result` (`success`, `failed`, `not_configured`) |
| `SIGHTING_REPORTED` | sightings | reporter | `caseId`, `sightingId` |
| `NOTIFICATION_SENT` | notifier | Case_Owner | `caseId`, `channel` (`email`, `whatsapp`), `result` (`sent`, `failed`, `skipped`) |
| `POSTER_GENERATED` | poster | requester | `caseId`, `result` (`success`, `failed`) |
| `ADMIN_USER_STATUS_CHANGED` | admin | target user | `actorSub`, `targetUserSub`, `fromStatus`, `toStatus`, `reason?` |

Every item also has `eventId` (UUID), `eventKey` (`ts#eventId`), `day` (UTC `YYYY-MM-DD` of `ts`) and `ts`. The notifier writes one event per channel per invocation. For a `SIGHTING_REPORTED` notification with several recipients the result is `failed` if any recipient failed, otherwise `sent` if any was sent, otherwise `skipped`. The publisher records one event per processed channel for each publish, retry and automatic publication, including a retry whose poster generation failed (`failed`).

### Authorization

Centralized as a pure permission table (used by every Lambda):

| Action | Administrador | Policia | Denunciante | Reportador |
|---|---|---|---|---|
| Create case | no | no | yes | no |
| Read case, history, list | all | all | own only | all |
| Modify Case_Data (`PUT /cases/{caseId}`) | no | no | own cases (status `ACTIVO` or `EN_INVESTIGACION`) | no |
| Change status | yes | yes | own cases | no |
| Upload/confirm case media | yes | yes | own cases | no |
| Poster (generate or regenerate) | yes | yes | own cases | no |
| Publish (`POST .../publish`) | no | no | own cases | no |
| Retry one failed channel (`POST .../publish/{channel}/retry`) | no | no | own cases | no |
| Automatic publish at creation | no (not a caller) | no (not a caller) | runs on behalf of the owner | no |
| Create sighting | yes | yes | yes | yes |
| List sightings of a case | yes | yes | own cases | no |
| Own profile and WhatsApp verification (`/users/me*`, Onboarding_Routes) | yes (enabled, verification not required) | yes (enabled, verification not required) | yes (enabled, verification not required) | yes (enabled, verification not required) |
| Case verification (`/cases/verification/*`) | no | no | yes (verified) | no |
| User management and statistics (`/admin/*`) | yes | no | no | no |

A user in several groups gets the union. A `Denunciante` reading another user's case gets 403 with no case data. Missing identity gives 401.

Notes:
- Case creation requires membership in `Denunciante`. `Administrador`, `Policia`, and `Reportador` without `Denunciante` get 403 (Requirement 1.18). A user in both `Denunciante` and `Reportador` may create cases through the union rule.
- Status change is allowed to staff for any case and to the owning `Denunciante`. A non-owner `Denunciante` (4.10) and a `Reportador` who is neither staff nor owner (4.7) get 403. A `Reportador` who also owns the case through `Denunciante` membership is allowed through the union rule.
- Case_Data modification is owner only. Staff, `Reportador` and a non-owner `Denunciante` get 403 and nothing changes (18.6). Staff cannot create or modify Case_Data; their only Case write is a status change.
- Publish and retry are Case_Owner only (6.8, 6.15, 6.22, 10.11). Staff cannot publish or retry and get 403. Retry is further limited to a channel in state `failed` (6.12 to 6.17). Automatic publication at creation runs on behalf of the owner (1.17).
- The poster route stays open to the owner and to Staff, independently of publishing (11.10, 11.11). When the Publisher calls the poster Lambda during a publish or retry, the acting identity is the Case_Owner, so the poster authorization passes.
- Poster is allowed to Staff and the owner (11.10, 11.11); repeating the call is the manual regeneration after a failure (11.12).
- Every row applies only to an `ENABLED` user. A `DISABLED` user gets 403 `USER_DISABLED` on every authenticated route, including `/users/me*` (Requirements 10.15, 21.15).
- `/admin/*` is limited to `Administrador` (10.15, 10.16). Administrators gain user management but no Case permission (10.17). Everyone else, including `Policia`, gets 403 with no data.
- Every route other than the four Onboarding_Routes needs `whatsappVerified = true` on the caller's profile, for all four profiles (10.18, 20.17). There is no Reporter exemption. Every row of the table other than the `/users/me*` row therefore applies only to a verified user.
- Order for every authenticated request: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, then the group and ownership checks of the table (10.19).
- `POST /cases` also needs a valid Case_Token (1.21, 22). It is the only action that does.
- The case verification routes are limited to a Complainant; a Reporter who is not also a Complainant, a `Policia` and an `Administrador` get 403 and nothing is sent or stored (22.7).

### IAM policy changes (least privilege, no wildcards)

`install/iam-policy.json` is split into one policy per Lambda role. Actions and resources are listed explicitly, with table and index ARNs written out. The only wildcard resource is `Resource: "*"` for `rekognition:CompareFaces` in the `sightings` policy, because that action does not support resource-level permissions (Requirement 17.6). Cognito actions use the User Pool ARN. Lambda invoke actions use the target function ARNs.

| Lambda | New or changed permissions |
|---|---|
| `users` | users table: `dynamodb:GetItem`, `PutItem`, `UpdateItem`, `DeleteItem` (the transactions and the profile-delete helper use these); verifications table: `GetItem`, `PutItem`, `UpdateItem`, `DeleteItem`; phone-claims table: `GetItem`, `PutItem`, `DeleteItem`, `ConditionCheckItem`. The `Query` grant on `phone-index` is removed because uniqueness no longer uses it. No Cognito action and no SES or SNS. |
| `admin` | users table: `GetItem`, `PutItem`, `UpdateItem`, `Scan`, and `Query` on `status-createdAt-index`; activity table: `PutItem`, `Query` on the table and on `day-eventKey-index`; Cognito on the User Pool ARN: `AdminDisableUser`, `AdminEnableUser`, `AdminUserGlobalSignOut`, `ListUsersInGroup`, `AdminGetUser`, `AdminListGroupsForUser`. |
| `auth_trigger` | users table: `GetItem`, `PutItem`, `UpdateItem`; `Query` on `email-index`; phone-claims table: `GetItem` only (read); Cognito `AdminAddUserToGroup` on the User Pool ARN. |
| `cases`, `sightings`, `poster`, `publisher` | Add `dynamodb:GetItem` on the users table (the guard) and `dynamodb:PutItem` on the activity table. `cases` and `sightings` keep their existing grants. `cases` additionally gets `dynamodb:GetItem` and `UpdateItem` on the verifications table, only to validate and consume a Case_Token (Requirement 17.15); the `TransactWriteItems` of case creation needs no further action beyond `PutItem` on cases and that `UpdateItem`. No Lambda other than `users` and `auth_trigger` reaches the phone-claims table, and `admin` has no access to it. |
| `notifier` | Add `dynamodb:PutItem` on the activity table. It has no guard, so no users table access. |

Log delivery needs write access to the Lambda's own log group. It is granted through a separate managed execution policy attached to each role, outside the per-Lambda policy documents, so the policy documents themselves contain no `*` (Requirement 17.14). The Cognito trigger permissions (`lambda:AddPermission` for `cognito-idp.amazonaws.com` with the pool ARN as source) are granted by the deploy script, not by the function roles.

### Deployment scripts (`install/`)

`deploy.ps1` loads `config.ps1` and aborts before any AWS call if the file or a required value is missing. It then creates or updates, idempotently via the AWS CLI: S3 bucket (public access block, SSE), DynamoDB tables (after replacing `__PREFIX__`, aborting if the prefix is empty or the literal remains), Rekognition collection, IAM role and per-Lambda policies from `iam-policy.json` and `trust-policy.json`, Cognito pool/client/groups, Lambdas, and API Gateway from the generated OpenAPI. Each step runs through a helper that stops on a non-zero AWS CLI exit, prints step name and CLI error, and exits non-zero while leaving created resources. On success it prints the API base URL, User Pool id and app client id. `destroy.ps1` prompts for a confirmation value; any other input prints "cancelled" and exits non-zero without deleting. No SQS resources are created. `config.ps1` is listed in `.gitignore`.

`validate.ps1` and `validate-api.js` call every route (now 25, including `PUT /cases/{caseId}`, the retry route, the eight user and admin routes and the two case verification routes) once per check, compare status code, JSON content type and required fields from `routes.json`, run the 401, 400, 403 and public checks (the 401 check covers the two new routes because both are `auth: true`). For `PUT /cases/{caseId}` the 200 check updates a validator-owned open case with the owner token; an optional check confirms a Staff token gets 403. For the retry route's 200 check, `validate.ps1` prepares a fixture: a validator-owned case with a `failed` Publish_Result for one channel, written with the AWS CLI, and passes the case id and channel to `validate-api.js`. A missing fixture is reported as a failed check, not skipped. Optionally the validator also checks that retrying a channel that is not `failed` returns 400. The validator also checks that `POST /cases` with a non-Complainant token returns 403, and that a Staff token (`Administrador` or `Policia`) gets 403 on `POST /cases/{caseId}/publish` and on `POST /cases/{caseId}/publish/{channel}/retry` against the same fixture case, with the fixture's `publishResults` unchanged afterwards. The 200 checks for publish and retry use the owner token. Both scripts record timeouts (30 s) and connection failures as failures, continue after failures, list all failures, and exit non-zero if any failed.

### Deployment script impact (Requirements 14.12, 14.13, 15.12 to 15.20)

`deploy.ps1`:
- `config.example.ps1` gains `$KapsoMode` (`sandbox` default or `production`; any other value stops the script), the credential pairs `$KapsoSandboxApiKey`/`$KapsoSandboxPhoneNumberId` and `$KapsoProductionApiKey`/`$KapsoProductionPhoneNumberId`, optional `$KapsoBaseUrl` and `$KapsoMessageLanguage`, and `VERIFICATION_HMAC_SECRET`. The API key and phone number id of the selected mode, and the HMAC secret, are required; an empty value stops the script before any AWS call and prints the value name (Requirement 14.3). No Kapso template id is needed. No secret is committed. `VERIFICATION_HMAC_SECRET` is passed to the `users` and `cases` Lambda environments only (`cases` hashes the Case_Token with it). The Kapso variables (`KAPSO_MODE`, `KAPSO_API_KEY`, `KAPSO_PHONE_NUMBER_ID`, `KAPSO_BASE_URL`, `KAPSO_MESSAGE_LANG`) reach `users`, `notifier` and `publisher` only. Every Lambda also receives `TABLE_PHONE_CLAIMS` where it needs the table (`users`, `auth_trigger`).
- Tables: `users.table.json`, `verifications.table.json` (key `userSub` plus sort key `purpose`), `activity.table.json` and `phone-claims.table.json` (key `phone`) are created with the same prefix substitution and prefix checks as the other tables, on-demand and encrypted. Table creation runs before the Lambdas, since the policies and environment variables reference all seven tables. After creating the verifications table the script enables TTL on `ttl` (`update-time-to-live`), after first checking `describe-time-to-live` so a second run does not fail.
- Cognito order: create the User Pool (with the new attributes, no SMS) and app client, then groups, then the Lambda roles and policies (they need the pool ARN), then the Lambdas, then `update-user-pool` with the `LambdaConfig` of the four triggers and one `lambda add-permission` per trigger for `cognito-idp.amazonaws.com`. `user-pool.json` keeps four placeholders (`__PRE_SIGN_UP_LAMBDA_ARN__`, `__POST_CONFIRMATION_LAMBDA_ARN__`, `__PRE_AUTHENTICATION_LAMBDA_ARN__`, `__POST_AUTHENTICATION_LAMBDA_ARN__`) that are filled in the second step. Re-running updates in place.
- Lambdas `users` and `admin` are packaged like the others (with `shared`) and created or updated idempotently. `admin` also receives `USER_POOL_ID`.
- Output still prints the API base URL, User Pool id and app client id.

`destroy.ps1` also deletes the `users` and `admin` Lambdas, the four new tables (`users`, `verifications`, `activity`, `phone-claims`), and the trigger bindings (by removing the pool), after the existing confirmation prompt.

`validate.ps1` and `validate-api.js` add these checks (all 25 routes are called once per check):
- 200 checks with the status, JSON content type and required fields from `routes.json` for the ten new routes. The admin status check disables and re-enables a fixture user (never the validator's own admin) so the end state is unchanged. The code request check sends a real WhatsApp message to the fixture user's phone (`VALIDATION_WHATSAPP_PHONE` in `config.ps1`). The verify 200 check unverifies the fixture user, deletes the fixture's own Phone_Claim, writes a `WHATSAPP_VERIFY` verification record whose hash is computed in PowerShell from the configured secret and a known code, then calls the route. The case verification 200 checks use a verified fixture Complainant: the request check sends a real WhatsApp message to `VALIDATION_WHATSAPP_PHONE`, and the confirm check writes a `CASE_CREATION` record with a known code hash and expects a 43-character `caseToken`. A missing fixture is reported as a failed check.
- 403 on the four `/admin/*` routes with a Complainant token (15.13), and 401 without a token on all ten.
- 400 with a non-empty error list for an invalid `PUT /users/me`, an invalid `POST /users/me/whatsapp/verify` code, an invalid `POST /cases/verification/confirm` code, an invalid `PUT /admin/users/{userSub}/status` body and an invalid date range on `GET /admin/stats` (15.14).
- A disabled-fixture check: after the fixture is disabled, an authenticated call returns 403 `USER_DISABLED`.
- Gate checks with an unverified fixture user (`whatsappVerified` false): `POST /cases` and every other protected route that is not an Onboarding_Route return 403 `WHATSAPP_NOT_VERIFIED`, and each Onboarding_Route returns something other than that error (15.17, 15.20).
- Case token checks with a verified Complainant: `POST /cases` without `caseToken` returns 403 `CASE_TOKEN_REQUIRED`, and with a malformed or already used `caseToken` returns 403 `CASE_TOKEN_INVALID` (15.18). The two `/cases/verification/*` routes return 403 with a verified token of a non-Complainant (15.19).
- Unit tests for the user validators cover one valid input and every invalid-input rule of Requirements 19, 20, 21 and 22 (15.15).

## Data Models

### Cases table `{prefix}-cases`

Partition key `caseId` (S). GSIs: `status-createdAt-index` (`status`, `createdAt`), `ownerSub-createdAt-index` (`ownerSub`, `createdAt`). On-demand, SSE enabled.

```
Case {
  caseId: string (UUID), status: ACTIVO|EN_INVESTIGACION|ENCONTRADO|CERRADO,
  ownerSub: string, createdAt: ISO UTC, updatedAt: ISO UTC,
  person:        { fullName(1-200), nicknames[0-10 x 1-100], age(0-120), birthDate?, gender,
                   nationality(1-100), languages[0-10 x 1-50] },
  physical:      { heightCm(20-260)?, build?, hair?, facialFeatures?, skinTone?,
                   distinguishingMarks (each text 0-500) },
  disappearance: { lastSeenAt, location{lat,lon,address(1-500)}, clothing(1-1000), circumstances(0-2000)? },
  medical:       { needsUrgentMedication: bool, medicationDetails(0-1000)?, physicalDisabilities(0-1000)?,
                   cognitiveConditions(0-1000)?, notes(0-2000)? },
  legal:         { policeReportStatus: NO_REPORTADO|EN_TRAMITE|REGISTRADO, officialCaseNumber(0-50)?,
                   complainantWhatsappVerified: bool },
  complainant:   { fullName(1-200), phone(E.164), email(<=254) },
  media:         { mainPhotoKey: string|null, faceId?: string, secondaryKeys: string[<=10] },
  publishResults: { facebook?: PublishResult, whatsapp?: PublishResult, tiktok?: PublishResult }
}

PublishResult {
  channel: "facebook"|"whatsapp"|"tiktok",
  status: "success"|"failed"|"not_configured",
  reason?: string,          // required when status is failed or not_configured
  step?: string,            // failing step, required when status is failed, e.g. poster_generation_failed,
                            // facebook_publish_failed, whatsapp_publish_failed, tiktok_publish_failed, channel_timeout
  message?: string,         // human-readable error, required when status is failed
  attemptedAt: ISO UTC
}
```

`updatedAt` is set by the case update and the status change. `CASE_UPDATED` is a new history type (below).

`publishResults` starts as `{}` at creation. A channel key is absent until the channel is first processed. Each write replaces only the processed channel through `SET publishResults.#channel = :result`, so concurrent or later writes to other channels do not overwrite it. No new index or table is needed. `GET /cases/{caseId}` returns the map. The public listing projection never includes it.

### History table

Partition key `caseId`, sort key `ts` (ISO UTC). Items: `{ caseId, ts, type: CREATED|STATUS_CHANGED|MEDIA_ADDED|CASE_UPDATED, fromStatus?, toStatus?, note?, changedFields?: string[], by }`. `CASE_UPDATED` entries carry `by`, `changedFields` and `ts` and no status fields. The requirements name this table `{prefix}-history`; the skeleton names it `__PREFIX__-case-history` (see Skeleton Alignment).

### Sightings table `{prefix}-sightings`

Partition key `sightingId`, GSI `caseId-createdAt-index`.

```
Sighting {
  sightingId, caseId, reporterSub, createdAt,
  location{lat,lon,address?}, description(5-3000), seenAt?, reporter{email,phone,name?},
  mediaKeys[1-10],
  analysis: { items: [{ key, status, similarity? }], matchScore: number|null,
              threshold: number, likelyMatch: bool }
}
```

### Users table `{prefix}-users`

Partition key `userSub` (S). On-demand, SSE enabled. Definition file: `database/users.table.json`.

| Index | Keys | Projection | Use |
|---|---|---|---|
| `email-index` | `email` (HASH) | KEYS_ONLY | Sign-up uniqueness check (lowercased email) |
| `phone-index` | `phone` (HASH) | INCLUDE `whatsappVerified`, `status` | Lookup of profiles by phone (Requirement 13.9). Uniqueness is not checked here: it is enforced by the `phone-claims` table |
| `status-createdAt-index` | `status` (HASH), `createdAt` (RANGE) | ALL | Admin listing by status, newest first |

```
User_Profile {
  userSub: string (Cognito sub), fullName(1-200), email (lowercase, <=254), phone (E.164),
  country (ISO 3166-1 alpha-2), document?(0-50),
  profile: "Administrador"|"Policia"|"Denunciante"|"Reportador",
  status: "ENABLED"|"DISABLED",
  whatsappVerified: bool, whatsappVerifiedAt?: ISO UTC,
  createdAt: ISO UTC, updatedAt: ISO UTC, lastLoginAt?: ISO UTC
}
```

### Verifications table `{prefix}-verifications`

Partition key `userSub` (S), sort key `purpose` (S, `WHATSAPP_VERIFY` or `CASE_CREATION`). On-demand, SSE enabled, TTL enabled on `ttl` (epoch seconds). Definition file: `database/verifications.table.json`.

```
Verification {
  userSub, purpose: "WHATSAPP_VERIFY"|"CASE_CREATION",
  codeHash?: hex HMAC-SHA-256 (removed once invalidated or consumed),
  phone: E.164 the code was sent to,
  expiresAt: ISO UTC (issue + 10 min), attempts: 0-5,
  lastSentAt: ISO UTC, sentLog: ISO UTC[] (issues in the last 60 min, at most 5),
  ttl: epoch seconds (issue + 1 h),
  // purpose CASE_CREATION only, set by POST /cases/verification/confirm:
  tokenHash?: hex HMAC-SHA-256 of the Case_Token,
  tokenExpiresAt?: ISO UTC (confirmation + 10 min),
  tokenPhone?: E.164 the token is bound to,
  tokenUsedAt?: ISO UTC (set in the transaction that stores the Case)
}
```

Each purpose has its own item, so its resend gap, request limit and attempt counter are independent. Issuing a new code replaces the whole item, which drops the old code and any unused token. The plain code and the plain Case_Token are never stored. `ttl` is cleanup only; expiry, the 60 s resend gap and the 5-per-60-min limit are computed from `expiresAt`, `lastSentAt` and `sentLog` (TTL deletion can lag by up to 48 hours).

### Phone-claims table `{prefix}-phone-claims`

Partition key `phone` (S, E.164). On-demand, SSE enabled, no indexes, no TTL. Definition file: `database/phone-claims.table.json`.

```
Phone_Claim { phone: E.164, userSub: string, claimedAt: ISO UTC }
```

At most one item exists per phone because `phone` is the only key. The item is created only by the conditional `Put` in the verification transaction (`attribute_not_exists(phone) OR userSub = :sub`), and is deleted only by the owner's phone change or the deletion of the owner's profile, both with the same own-or-absent condition. Disabling a user never touches it. Only the `users` Lambda writes it; the `auth_trigger` reads it.

### Activity table `{prefix}-activity`

Partition key `userSub` (S), sort key `eventKey` (S, `<ISO ts>#<eventId>`). On-demand, SSE enabled. Definition file: `database/activity.table.json`.

| Index | Keys | Projection | Use |
|---|---|---|---|
| `day-eventKey-index` | `day` (HASH, `YYYY-MM-DD` UTC), `eventKey` (RANGE) | INCLUDE `userSub`, `eventType`, `channel`, `result` | Global statistics, one query per day |

```
Activity_Event { userSub, eventKey, eventId, ts, day, eventType, ...type-specific attributes (see Activity events) }
```

### Cognito User Pool changes (`cognito/user-pool.json`)

- Schema: required `name`, `email`, `phone_number`; custom `country` (String) and `profile` (String, immutable); optional custom `document` (String).
- `AutoVerifiedAttributes` stays `["email"]`. No `SmsConfiguration`, no SMS MFA (`MfaConfiguration: OFF`), and phone number is not a verification or sign-in attribute (Requirement 10.14).
- Sign-in by email and password, token refresh enabled in `app-client.json`, with `custom:profile` in the app client write attributes so sign-up can set it (the attribute is immutable afterwards and the group decides privilege).
- `LambdaConfig` holds PreSignUp, PostConfirmation, PreAuthentication and PostAuthentication, all pointing at `auth_trigger`.

### S3 key layout

`cases/{caseId}/main/*`, `cases/{caseId}/secondary/*`, `sightings/pending/{userSub}/*`, `posters/{caseId}.png`.

### Configuration (Lambda env vars from `config.ps1`)

`TABLE_CASES`, `TABLE_HISTORY`, `TABLE_SIGHTINGS`, `TABLE_USERS`, `TABLE_VERIFICATIONS`, `TABLE_ACTIVITY`, `USER_POOL_ID` (admin), `TABLE_PHONE_CLAIMS` (users, auth_trigger), `KAPSO_MODE`, `KAPSO_API_KEY`, `KAPSO_PHONE_NUMBER_ID`, `KAPSO_BASE_URL`, `KAPSO_MESSAGE_LANG` (users, notifier, publisher) and `VERIFICATION_HMAC_SECRET` (users and cases), `MEDIA_BUCKET`, `REKOGNITION_COLLECTION`, `FN_NOTIFIER`, `FN_PUBLISHER`, `FN_POSTER`, `CORS_ORIGIN`, `PORTAL_URL`, `PUBLIC_CONTACT`, `SES_FROM`, `POLICE_EMAILS`, `POLICE_PHONES`, Kapso, Facebook and TikTok settings, `AUTO_PUBLISH`, `MATCH_THRESHOLD`.

## Skeleton Alignment

Differences found between the skeleton and `requirements.md` that implementation tasks must resolve:

| Area | Skeleton | Required |
|---|---|---|
| Phone validation | `PHONE_RE = /^\+?[0-9]{8,15}$/`, `+` optional | E.164: `+`, first digit 1-9, 8 to 15 digits (1.11) |
| Name/field limits | `fullName` min 2; `officialCaseNumber` max 100; email max 200 | min 1; max 50; email max 254 (1.2, 1.6, 1.11) |
| Missing fields | `gender`, `nationality` optional/loose, nicknames not validated, no unknown-field errors | Validate nicknames, languages, nationality, all text bounds; list every failure (1.2 to 1.7) |
| Case creation roles | `Denunciante`, `Administrador` | `Denunciante` only; remove `Administrador` from the allowed groups. `Administrador`, `Policia` and `Reportador`-only get 403 with no side effects (1.1, 1.18) |
| Status-change roles | `Policia`, `Administrador` only | Staff plus the owning `Denunciante`; non-owner `Denunciante` and non-owner `Reportador` get 403 (4.1, 4.7, 4.10, 4.11, 4.13) |
| Publish roles | Publish allowed to Staff (and skeleton may allow other groups) | Publish and retry only for the Case_Owner; Staff, `Reportador` and non-owner `Denunciante` get 403; auto-publish runs on behalf of the owner (1.17, 6.8, 6.15, 6.22, 10.11) |
| Publish results | Not stored on the Case | `publishResults` map written by the publisher for auto, owner publish and retry, with `step` and `message` on failures; included in case detail (1.19, 6.11, 6.20, 6.23) |
| Case data update | No `PUT /cases/{caseId}` route or handler | Add the route (`fn: cases`, `auth: true`, success status 200, required response field `caseId`) and handler with owner-only check, 401/404/403/409/400 order, `mergeCaseUpdate`, `CASE_UPDATED` history (18.1 to 18.11). Cases Lambda IAM gains `dynamodb:UpdateItem` (already needed for status) and keeps `PutItem` on history |
| Publish retry route | Absent from `routes.json` | Add `POST /cases/{caseId}/publish/{channel}/retry`, `fn: publisher`, `auth: true`, success status 200; publisher IAM policy gains `dynamodb:GetItem`/`UpdateItem` on the cases table (6.12, 12.2) |
| Route count | 13 routes; `validate-api.js` and `build-openapi.js` read `routes.json` | 25 routes (15 plus four `/users/me*`, four `/admin/*` and two `/cases/verification/*`). OpenAPI regenerates from `routes.json` (path parameters `caseId` and `channel`, OPTIONS preflight added automatically). `validate-api.js` and `validate.ps1` gain checks for the update and retry routes (see Testing Strategy) |
| Auto-publish at creation | Invoke only, no result stored | Publisher stores a Publish_Result per channel (1.17, 1.19) |
| Publish error codes | Single check order | Publish: 404, 403, 409, 400 (owner check needs the stored case). Retry: 404, 403, 409, 400 (6.15 to 6.18, 6.21). Update: 401, 404, 403, 409, 400 (18.10) |
| Poster authorization and errors | Check the poster handler | Staff and owner allowed; 404 before 403; 502 and generic failures return `{ error, step, message }`; no automatic regeneration (11.9 to 11.14) |
| Staff write access | Staff may create cases (`Administrador`) and update through any path | Staff cannot create or modify Case_Data, publish, or retry; only status change remains (1.18, 6.8, 10.11, 18.6) |
| Same-status update | Returns 409 | Returns 200 unchanged, no history/notify (4.9) |
| Status change failures | History/notify errors propagate in `addHistory` | Catch, log, still return success (1.16, 4.4) |
| List all cases | `Scan` with `Limit`, unordered; non-staff and `Reportador` rules | Newest first; `Reportador` also reads all (3.2, 10.11); invalid `limit` returns 400 instead of clamping (3.6) |
| Detail/history auth | `assertAccess` allows only staff and owner | Also `Reportador` (10.11) |
| Media upload | No content type/size/ size validation shown, no 404 for missing object | Validate JPEG/PNG and size, 404 on missing object, 10 s Rekognition limit (2.1, 2.7, 2.8) |
| Media confirm | Writes key before nothing fails; collection auto-created in handler | Record keys only after indexing succeeds; collection created at deploy |
| Public listing | Clamps `limit`, accepts one of lat/lon, returns `physical` and unfiltered fields | 400 on bad `limit` and on single coordinate; explicit public projection (7.4 to 7.9) |
| History table name | `__PREFIX__-case-history` | `{prefix}-history` (13.1); rename in `history.table.json` and deploy script |
| Sightings table | Verify `sightingId` key and `caseId-createdAt-index` | 13.3 |
| CORS headers | `CORS_ORIGIN || '*'`, methods lack nothing but default `*` | Origin from config only; deploy must set it |
| Threshold | Verify `sightings` uses `resolveThreshold` | Configured value unchanged, default 80 only when unset (9.5, 9.6) |
| Cognito triggers | `auth_trigger` handles only `PostConfirmation_ConfirmSignUp`; `user-pool.json` has one trigger placeholder | Four triggers (PreSignUp, PostConfirmation, PreAuthentication, PostAuthentication) dispatched by `triggerSource`, bound after pool creation (19.2 to 19.8, 19.17, 19.18) |
| Sign-up groups | Every new user joins `Denunciante` and `Reportador` | Exactly one group: `Reportador` if requested, otherwise `Denunciante` (10.5 to 10.7) |
| User pool schema | Optional `phone_number`, no custom attributes | Required `name`, `email`, `phone_number`, `custom:country`, `custom:profile` (immutable), optional `custom:document`; email-only auto-verification, no SMS (10.14, 19.1) |
| Auth guard | `auth.js` reads claims only, so disabled users keep access until token expiry | `guard.js` and `wrap` read the profile on every authenticated request: 401, 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED` (all profiles, Onboarding_Routes excepted), then the handler's group checks (10.15, 10.18 to 10.21, 21.15) |
| New Lambdas | None for users or admin | `lambdas/users/index.js` and `lambdas/admin/index.js` (with `package.json` where there are dependencies) (16.2, 16.3) |
| New tables | Three table files | Add `users.table.json`, `verifications.table.json` (sort key `purpose`), `activity.table.json` and `phone-claims.table.json`; TTL on `ttl` enabled by the deploy script (13.1, 13.9 to 13.15) |
| Case creation checks | Group check only | Order 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, not Complainant, `CASE_TOKEN_REQUIRED`, `CASE_TOKEN_INVALID`, 400; flag derived from the validated token and profile; the `caseToken` is never stored (1.13, 1.20 to 1.23) |
| Case_Token | None | Case and token consumed in one `TransactWriteItems`; `cases` reads and updates the verifications table (22.8, 22.11 to 22.17, 17.15) |
| Case verification routes | None | `POST /cases/verification/request` and `/confirm` in `routes.json` (`fn: users`, `auth: true`, Complainant only) and in the `users` Lambda (12.2, 22.1 to 22.10) |
| Phone uniqueness | None (design relied on `phone-index` with an accepted race) | `phone-claims` table, claim `Put` inside the verification transaction, release on phone change and profile deletion; PreSignUp, `GET /users/me` and `PUT /users/me` return or raise `PHONE_ALREADY_VERIFIED` (13.15, 19.10, 19.14, 19.22 to 19.24, 20.10, 20.15, 20.20 to 20.22) |
| Reporter exemption | Verified-phone rule applied to Complainants creating Cases only | Removed: the gate applies to every profile on every non-onboarding route (10.18, 20.17) |
| Activity events | None | `recordActivity` calls in cases, sightings, poster, publisher and notifier (21.22 to 21.24) |
| Kapso | Sends messages only | Plain text and image only; adds `sendVerificationCode`, `buildVerificationMessage` and `getMode` (`sandbox` default or `production`, `[SANDBOX] ` text prefix), error classification (131030 or invalid number vs provider error) and a 10 s limit (20.1, 20.7, 20.8) |
| IAM | One policy file for all roles | Per-Lambda policies with explicit table, index and Cognito resources (17.6, 17.14) |
| Config | No verification values | `KapsoMode` with per-mode Kapso API key and phone number id (selected mode required), `VERIFICATION_HMAC_SECRET` required in `config.ps1`; the secret reaches `users` and `cases` (14.12, 17.11) |

These are noted as gaps for the task plan; this design does not require rewriting the whole skeleton.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

Reflection: criteria 1.2 to 1.12 are merged into properties 1 and 2. Listing criteria 3.2, 3.3, 3.5 merge into property 5. Permission criteria 1.18, 2.6, 3.8, 4.7, 4.10, 4.11, 6.8, 6.15, 6.22, 8.8, 10.10 to 10.13 merge into property 8. Retry precondition criteria 6.15 to 6.18 merge into property 26. Retry outcome criteria 6.12, 6.13, 6.19 merge into property 27 together with the stored-result criteria 6.11 and 1.19 for publish, and 6.14 is property 28. Case detail exposure (6.20) is property 29. Public listing criteria 7.2 to 7.4 merge into property 12. Threshold criteria 9.3 and 9.4 merge into property 15. The case round trip (15.11) is property 3 and subsumes validation determinism. Update criteria 18.1, 18.3 and 18.5 merge into property 30; 18.6, 18.7, 18.9 and 18.10 merge into property 31; 18.4 is property 32. Poster criteria 11.10 to 11.13 merge into properties 33 and 34, and 6.23 is property 35. Criteria 18.2 and 18.8 reuse the validators of properties 1 and 2 and are covered there. For Requirements 19 to 21: sign-up and profile-update validation merge into property 36; the code request limits and Kapso failure handling (20.3 to 20.8) merge into property 43; verification outcomes and attempt limits (20.10 to 20.14) merge into property 44; the disable and enable effects (21.4 to 21.6, 21.10) merge into property 48 together with the round trip; the range criteria (21.18, 21.19) and the key range (21.26) merge into property 53; the count criteria (21.17, 21.21, 21.25) merge into property 54. The phone claim criteria (19.10, 19.14, 19.22 to 19.24, 20.10, 20.15, 20.20 to 20.22) merge into properties 45, 57 and 62; the gate criteria (10.18 to 10.21) merge into property 47; and the Case_Token criteria of Requirement 22 merge into properties 58 to 61 (the shared code rules of 22.18 are covered by properties 41 to 44, which run for both purposes). Criteria 19.4, 19.8, 19.17, 19.18, 20.9 and 21.20 are example tests; 10.14, 12.2, 13.9 to 13.15, 14.12, 14.13, 17.14 and 20.2, 20.16, 20.19 are smoke or integration checks.

### Property 1: Valid cases are accepted and normalized

*For any* case input whose fields are within the limits of Requirement 1.2 to 1.6, validation SHALL succeed, the built item SHALL have status `ACTIVO`, the caller as `ownerSub`, a UTC ISO 8601 `createdAt`, a `caseId` distinct from every other generated id, `complainantWhatsappVerified` derived only from the validated Case_Token and the creator's profile as stated in Property 46 (never from a submitted value), and an empty `publishResults` map.

**Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 18.2**

### Property 2: Any single invalid field is rejected and named

*For any* valid case input and any single mutation that makes one field invalid (missing required field, over-length text, age outside 0 to 120 or non-integer, latitude outside -90 to 90, longitude outside -180 to 180, last-seen time invalid or more than 5 minutes in the future, phone not E.164, email invalid or longer than 254, police report status not in the allowed set), validation SHALL fail with HTTP 400 and the error list SHALL name that field.

**Validates: Requirements 1.7, 1.8, 1.9, 1.10, 1.11, 1.12, 18.2, 18.8**

### Property 3: Case validation round trip

*For any* valid case input, validating, serializing to JSON, parsing and validating again SHALL produce a case whose field values equal those of the first validation result.

**Validates: Requirements 15.11**

### Property 4: Media key scoping

*For any* case id and key, a key SHALL be accepted for confirmation only if it begins with `cases/{caseId}/` and does not contain `..`, and *for any* user sub and sighting media key, a key SHALL be accepted only if it begins with `sightings/pending/{userSub}/` and does not contain `..`. Upload keys generated for a case or user SHALL always satisfy these prefixes.

**Validates: Requirements 2.1, 2.4, 8.1, 8.5**

### Property 5: Listing is scoped, filtered, ordered and bounded

*For any* set of cases, caller and valid `limit` (1 to 100, default 50) and optional valid `status`, the list result SHALL contain only cases the caller may read (all for staff and `Reportador`, only own for `Denunciante`), only cases with the requested status when given, SHALL be sorted by `createdAt` descending, and SHALL have at most `limit` items. *For any* `limit` that is not an integer from 1 to 100, or `status` outside the four statuses, the request SHALL return 400 with no cases.

**Validates: Requirements 3.2, 3.3, 3.5, 3.6, 3.9**

### Property 6: History ordering

*For any* set of history entries of a case, the history response SHALL list them in ascending timestamp order, each with event type, previous status, new status, note, author and timestamp, and SHALL be an empty list when there are none.

**Validates: Requirements 3.4**

### Property 7: Status change effects

*For any* case and valid new status different from the current one (with a note of 0 to 1000 characters), the update SHALL set the status to the new value and produce exactly one `STATUS_CHANGED` entry containing previous status, new status, note (empty if none), author and timestamp. *For any* new status equal to the current status, the case, the history and the notification calls SHALL be unchanged. *For any* status outside the four values (case-sensitive) or note longer than 1000 characters, the request SHALL return 400 and leave case and history unchanged.

**Validates: Requirements 4.1, 4.2, 4.5, 4.6, 4.9**

### Property 8: Permission matrix

*For any* user with any combination of groups, any action and any case, the decision SHALL equal the union of the permissions of the user's groups in the authorization table: no identity gives 401; insufficient groups give 403. Specifically: case creation is allowed exactly when the user is in `Denunciante` (`Administrador`, `Policia` and `Reportador`-only are denied); a status change is allowed exactly when the user is staff or is a `Denunciante` whose sub equals the case `ownerSub` (a non-owner `Denunciante` and a non-owner `Reportador` are denied); publish (`POST .../publish`) and retry (`POST .../publish/{channel}/retry`) are allowed exactly when the user's sub equals the case `ownerSub` (every `Administrador`, `Policia`, `Reportador` and non-owner `Denunciante` is denied, whatever other groups they hold); case data modification is allowed exactly for the case owner; poster generation is allowed exactly for staff and the case owner; a `Denunciante` acting on a case with a different `ownerSub` gets 403 and no case data. the Onboarding_Routes (`/users/me*`) are allowed to every authenticated enabled user whatever `whatsappVerified` says, every other route additionally needs a verified profile (Property 47), the `/cases/verification/*` routes are allowed exactly when the user is in `Denunciante`, and every `/admin/*` route is allowed exactly when the user is in `Administrador` (an Administrator gains no Case permission). A denied request SHALL NOT modify any data, write history, or invoke the notifier or publisher.

**Validates: Requirements 10.15, 10.16, 10.17, 21.27, 22.7, 1.18, 2.6, 3.8, 3.10, 4.7, 4.10, 4.11, 4.13, 6.8, 6.15, 6.22, 8.8, 8.9, 10.10, 10.11, 10.12, 10.13, 11.10, 11.11, 18.6**

### Property 9: Claims parsing

*For any* authorizer claims object containing `sub` and a groups value in array, bracketed-string or comma/space-separated form, `getUser` SHALL return that `sub` and exactly those groups, and SHALL return null when `sub` is absent.

**Validates: Requirements 10.4**

### Property 10: Sign-up group assignment

*For any* requested profile value, the auth trigger SHALL assign `Reportador` when it is `Reportador`, and `Denunciante` otherwise (including `Denunciante`, absent, unknown, `Administrador` or `Policia`), and SHALL never assign `Administrador` or `Policia`.

**Validates: Requirements 10.5, 10.6, 10.7**

### Property 11: Notification content

*For any* case and event of type `CASE_CREATED` or `STATUS_CHANGED`, the built email and WhatsApp messages SHALL contain the case id, and for `STATUS_CHANGED` also the new status label and the note truncated to at most 1000 characters. *For any* `SIGHTING_REPORTED` event, the built messages SHALL contain the match score (or a not-available indication when null), the likely-match indicator, the location and the description.

**Validates: Requirements 5.1, 5.2, 9.13**

### Property 12: Notification channel and recipient independence

*For any* subset of channels or recipients that fail or have missing contact values, the notifier SHALL still attempt every other channel and recipient, and SHALL send nothing for unknown event types or unknown cases.

**Validates: Requirements 5.5, 5.7, 5.8, 9.14**

### Property 13: Publish request validation and results

*For any* user, case and channel list, `decidePublish` SHALL return, in this precedence: 404 when the case does not exist; else 403 when the user's sub differs from `ownerSub` (every Staff user included), with no poster generated and no publishing; else 409 when the status is `ENCONTRADO` or `CERRADO`; else 400 when the channel list is empty, longer than 3, or contains a channel other than Facebook, WhatsApp, TikTok; else allowed. Any non-allowed decision SHALL publish nothing and leave every Publish_Result unchanged. *For any* allowed request and any assignment of success, failure, timeout or missing credentials to each channel, the response SHALL contain exactly one entry per requested channel, with status `success`, `failed` (with a reason) or `not_configured` (with a reason), and each entry SHALL depend only on its own channel.

**Validates: Requirements 6.5, 6.6, 6.7, 6.8, 6.9, 6.10**

### Property 14: Public listing

*For any* set of cases, valid optional reference location and valid `limit` (1 to 50, default 20), the public result SHALL include only cases with status `ACTIVO` or `EN_INVESTIGACION`; with a reference it SHALL be sorted by ascending distance, ties by `createdAt` descending, each with distance in km rounded to one decimal; without a reference it SHALL be sorted by `createdAt` descending with no distance; it SHALL contain at most `limit` items; and no item SHALL contain complainant contact, medical notes or the official case number. *For any* invalid `lat`, `lon`, only one of them, or invalid `limit`, the request SHALL return 400 with no cases.

**Validates: Requirements 7.1, 7.2, 7.3, 7.4, 7.5, 7.7, 7.8, 7.9**

### Property 15: Sighting validation

*For any* valid sighting input, validation SHALL succeed. *For any* single invalid field (latitude or longitude out of range, description length outside 5 to 3000, invalid reporter email or phone, missing required field, invalid or future sighting time, media key count outside 1 to 10, media key without the user prefix or containing `..`), validation SHALL fail with HTTP 400 naming the field.

**Validates: Requirements 8.3, 8.4, 8.5**

### Property 16: Sighting listing order

*For any* set of sightings of a case, the listing SHALL be ordered by `createdAt` descending and SHALL be empty when there are none.

**Validates: Requirements 8.7**

### Property 17: Match score and threshold

*For any* list of analyzed media items (images with similarity, images with no face, videos, errors) and any configured threshold T, `matchScore` SHALL equal the maximum similarity among scored items rounded to 2 decimals (null when none is scored), videos SHALL have status `VIDEO_PENDIENTE_REVISION_MANUAL` and be excluded, no-face images SHALL have status `SIN_ROSTRO_DETECTADO` with similarity 0, errored items SHALL have status `ERROR_ANALISIS` and be excluded, and `likelyMatch` SHALL be true exactly when `matchScore` is not null and `matchScore >= T`. *For any* case with no main photo, every item SHALL have status `CASO_SIN_FOTO_PRINCIPAL`, the score SHALL be null and `likelyMatch` SHALL be false. The stored analysis SHALL record per-item identifier, status and similarity and the threshold used.

**Validates: Requirements 9.1, 9.2, 9.3, 9.4, 9.7, 9.8, 9.9, 9.10**

### Property 18: Threshold resolution

*For any* configured value, `resolveThreshold` SHALL return that value unchanged, and SHALL return 80 only when the value is unset or empty.

**Validates: Requirements 9.5, 9.6**

### Property 19: QR payload content and size

*For any* valid case, the QR payload SHALL contain exactly the fields version, caseId, name, age, status, last-seen time, latitude, longitude, portal URL and public contact, SHALL encode to at most 1000 bytes, and SHALL NOT contain complainant contact data or medical details.

**Validates: Requirements 11.2, 11.3**

### Property 20: QR round trip

*For any* valid case, decoding the QR code generated for its poster SHALL yield a payload equal to the payload built from the case data.

**Validates: Requirements 11.8**

### Property 21: Error response shape

*For any* `HttpError` with a status below 500 and a details list, the response SHALL be JSON with an error message string and a details array. *For any* unexpected error (including messages containing stack text or identifiers), the response SHALL be HTTP 500 with the generic message and SHALL NOT include the original message, stack or identifiers.

**Validates: Requirements 12.6, 12.7**

### Property 22: OpenAPI equals routes

*For any* valid `routes.json` content (random sets of method and path pairs with `fn`), the generated OpenAPI SHALL contain exactly the same set of method and path pairs. *For any* input that is invalid JSON or has an entry missing `method`, `path` or `fn`, the build SHALL exit non-zero and produce no output.

**Validates: Requirements 12.8, 12.9**

### Property 23: Prefix substitution

*For any* non-empty prefix and table definition text, replacing `__PREFIX__` SHALL yield text without the placeholder. *For any* empty prefix, deployment SHALL abort before creating any resource.

**Validates: Requirements 13.7, 13.8**

### Property 24: Log masking

*For any* email address, phone number or credential-like string passed to the log helper, the logged output SHALL NOT contain the unmasked value. Property 56 states the masking format for profile data.

**Validates: Requirements 17.5, 17.13**

### Property 25: Chat message numbering

*For any* set of existing chat message file names, the next file name SHALL be the smallest unused nine-digit zero-padded number greater than the highest existing one, existing files SHALL NOT be modified, and the English translation SHALL use the same file name.

**Validates: Requirements 16.4, 16.5, 16.6**

### Property 26: Retry decision state machine

*For any* user (any groups and sub), case (any owner, any status, any `publishResults`) and channel string, `decideRetry` SHALL return, in this precedence: 404 when the case does not exist; else 403 when the user's sub differs from the case `ownerSub` (every Staff user included); else 409 when the case status is `ENCONTRADO` or `CERRADO`; else 400 (identifying the channel and its current state) when the channel is not `facebook`, `whatsapp` or `tiktok` or its stored result is not `failed` (including `success`, `not_configured` and absent); else allowed. A retry is allowed exactly when the user is the case owner, the case is open, and the stored result of that channel is `failed`. Any non-allowed decision SHALL generate no poster, call no channel and leave every Publish_Result unchanged.

**Validates: Requirements 6.12, 6.15, 6.16, 6.17, 6.18**

### Property 27: Publish results update only processed channels

*For any* prior `publishResults` map, any non-empty subset of processed channels and any outcome per processed channel (success, failure, timeout, not configured), `mergeResults` SHALL set each processed channel's result to the new outcome (status `success`, `failed` with a reason, a failing step and a message, or `not_configured` with a reason, and a new UTC ISO timestamp) and SHALL leave every unprocessed channel's result byte-for-byte equal to its prior value. For a retry the processed subset is exactly the retried channel, a failed or timed-out retry yields a stored `failed` result with HTTP 200, and the channel remains retryable according to Property 26.

**Validates: Requirements 1.19, 6.11, 6.13, 6.19**

### Property 28: No automatic retry

*For any* sequence of publish and retry requests and any channel outcomes, the number of attempts made to a channel SHALL equal the number of requests that processed that channel (one per accepted publish or retry request, plus one for the automatic publication at creation when enabled), so a `failed` result never triggers a further attempt without a new request.

**Validates: Requirements 6.14**

### Property 29: Case detail exposes publish results

*For any* case with any `publishResults` map and any caller allowed to read it, the `GET /cases/{caseId}` response SHALL contain a `publishResults` field equal to the stored map, so that every channel with status `failed` can be identified by the client.

**Validates: Requirements 6.20**

### Property 30: Owner update replaces Case_Data and preserves protected fields

*For any* stored open case (status `ACTIVO` or `EN_INVESTIGACION`) and any valid update payload, including payloads that carry arbitrary values for `caseId`, `ownerSub`, `status`, `createdAt`, media keys, face id, `publishResults` or the WhatsApp-verified flag, `mergeCaseUpdate` called by the case owner SHALL return a case whose Case_Data fields equal the validated payload and whose `caseId`, `ownerSub`, `status`, `createdAt`, media keys, face id, `publishResults` and WhatsApp-verified flag equal the stored values.

**Validates: Requirements 18.1, 18.3, 18.5**

### Property 31: Update decision order and non-owner denial

*For any* user (any groups and sub, or no identity), stored case (or none) and payload (valid or invalid), the update decision SHALL be, in this precedence: 401 when there is no identity; else 404 when the case does not exist; else 403 when the user's sub differs from `ownerSub` (including every `Administrador`, `Policia`, `Reportador` and non-owner `Denunciante`); else 409 when the status is `ENCONTRADO` or `CERRADO`; else 400 when the payload is invalid; else allowed. Any non-allowed decision SHALL leave the case and the history unchanged.

**Validates: Requirements 18.6, 18.7, 18.8, 18.9, 18.10**

### Property 32: Update history entry

*For any* stored case and valid owner update, the update SHALL write exactly one `CASE_UPDATED` history entry containing the author, a timestamp and the list of field names whose values differ between the stored and updated case, and that list SHALL be empty exactly when the payload leaves every field unchanged. *For any* failure of the history write, the response SHALL still be 200 with the updated case.

**Validates: Requirements 18.4, 18.11**

### Property 33: Poster authorization and generation scope

*For any* user and case, a poster request SHALL return 404 when the case does not exist (no S3 write), 403 when the user is neither staff nor the case owner (no generation or storage), and otherwise generate the poster; *for any* sequence of requests after a failure, each request SHALL perform a new generation attempt and no generation SHALL occur without a request.

**Validates: Requirements 11.7, 11.10, 11.11, 11.12, 11.14**

### Property 34: Poster error shape

*For any* poster failure at any step (photo fetch, render, store), the response SHALL be an error carrying a non-empty step identifier (`poster_generation_failed` or the named step) and a non-empty human-readable message, and SHALL contain no presigned URL.

**Validates: Requirements 11.9, 11.13**

### Property 35: Poster failure during retry becomes a failed result

*For any* allowed retry (per Property 26) and any prior `publishResults` map, when poster generation fails the Publisher SHALL make no channel attempt, SHALL store for the retried channel a result with status `failed`, step `poster_generation_failed`, a non-empty message and a new timestamp, SHALL leave every other channel's result unchanged, and SHALL return HTTP 200 with that result.

**Validates: Requirements 6.23, 6.24**

### Property 36: Sign-up attribute validation

*For any* sign-up attribute set, validation SHALL succeed exactly when `name` has 1 to 200 characters, `email` is a valid address of at most 254 characters, `phone_number` is E.164, `custom:country` is two uppercase letters and `custom:document` has 0 to 50 characters. *For any* attribute set with one or more invalid attributes, validation SHALL fail and the message SHALL name every invalid attribute and no valid one. The same rules SHALL apply to the submitted fields of `PUT /users/me`.

**Validates: Requirements 19.2, 19.3, 19.12, 19.13, 15.15**

### Property 37: User_Profile round trip

*For any* valid sign-up attribute set, building a User_Profile, serializing it to JSON, parsing the JSON and validating it SHALL produce a User_Profile equal to the original.

**Validates: Requirements 15.16, 19.21**

### Property 38: Profile creation at confirmation is idempotent

*For any* valid sign-up attributes and assigned group, the created profile SHALL have `userSub` equal to the Cognito `sub`, `profile` equal to the group, `status` `ENABLED`, `whatsappVerified` false, a lowercase `email`, and `createdAt` equal to `updatedAt`. *For any* repetition of the confirmation with an existing profile for that `userSub`, the stored profile SHALL stay unchanged. *For any* write that fails up to 2 times and then succeeds, the profile SHALL be created, and if it fails every attempt the confirmation SHALL still complete. *For any* phone that is claimed by another user, the profile SHALL still be created with `whatsappVerified` false and no Phone_Claim SHALL be created or changed.

**Validates: Requirements 19.5, 19.6, 19.7, 19.8, 19.23**

### Property 39: Profile derived from groups and claims

*For any* set of groups, `profileFromGroups` SHALL return the first of `Administrador`, `Policia`, `Denunciante`, `Reportador` that is in the set. *For any* claims with valid attributes, `profileFromClaims` SHALL produce a profile that passes Property 36 with that profile value and `whatsappVerified` false, and *for any* claims with a missing or invalid attribute it SHALL produce no profile (`PROFILE_NOT_FOUND`).

**Validates: Requirements 19.10, 21.9**

### Property 40: Profile update merge

*For any* stored profile and any valid update body (including bodies carrying arbitrary values for `userSub`, `email`, `profile`, `status`, `whatsappVerified`, `whatsappVerifiedAt`, `createdAt` or `lastLoginAt`), `applyProfileUpdate` SHALL change only the submitted updatable fields among `fullName`, `phone`, `country` and `document`, SHALL set `updatedAt` to the current time, and SHALL keep every protected field equal to the stored value, except that a `phone` different from the stored one SHALL set `whatsappVerified` to false and remove `whatsappVerifiedAt`. A `phone` equal to the stored one SHALL keep the verification state.

**Validates: Requirements 19.11, 19.14, 19.15**

### Property 41: Verification code format

*For any* sequence of random bytes, `codeFromBytes` SHALL return a string of exactly 6 characters, each a digit 0 to 9, including values with leading zeros.

**Validates: Requirements 20.1**

### Property 42: Codes are stored and compared only as keyed hashes

*For any* purpose, user, phone, code and secret, the stored Verification record and every response and log line produced while issuing the code SHALL NOT contain the plain code, and the log SHALL NOT contain the hash. *For any* submitted code and stored hash, `codesEqual` SHALL be true exactly when the HMAC of the submitted code (same user, phone and secret) equals the stored hash, and a hash computed with a different secret, purpose, user, phone or code SHALL not match.

**Validates: Requirements 17.10, 17.11, 17.12, 20.3**

### Property 43: Code request limits

*For any* purpose (`WHATSAPP_VERIFY` or `CASE_CREATION`), history of issue timestamps (the `sentLog` of that purpose's item, independent of the other purpose's) and any current time, `decideRequest` SHALL return `RESEND_TOO_SOON` exactly when the latest issue was less than 60 seconds ago, otherwise `CODE_REQUEST_LIMIT_EXCEEDED` exactly when 5 or more issues fall within the previous 60 minutes, otherwise allowed. A refusal SHALL carry the number of seconds until the next request is allowed, and a refusal SHALL send no message. *For any* Kapso outcome of invalid number, provider error or timeout, the stored record and the counters SHALL be unchanged. *For any* accepted issue, the new record SHALL have expiry 10 minutes after issue, `ttl` 1 hour after issue, attempts 0 and the hash of the new code only, so the previous code no longer verifies.

**Validates: Requirements 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 22.2, 22.3, 22.4, 22.5, 22.6, 22.18**

### Property 44: Verification outcome and attempt limits

*For any* purpose (`WHATSAPP_VERIFY` or `CASE_CREATION`) and stored record state (absent, no hash, phone different from the profile phone, expired, active), submitted value and attempt count, `decideVerify` SHALL return in this order: 400 (field `code`, counter unchanged) when the value is not exactly 6 digits; `CODE_NOT_FOUND` when there is no record, no hash, or a stored phone different from the profile phone; `CODE_EXPIRED` when the expiry has passed; otherwise a match when the hash is equal, or `CODE_INCORRECT` with `5 - attempts` remaining, or `CODE_ATTEMPTS_EXCEEDED` when the failed count reaches 5 (the hash is removed so even the correct code no longer verifies). A match for `WHATSAPP_VERIFY` SHALL proceed to the claim transaction of Property 45, and a match for `CASE_CREATION` SHALL issue a Case_Token (Property 61). Any other outcome SHALL leave `whatsappVerified` unchanged and issue no token.

**Validates: Requirements 20.10, 20.11, 20.12, 20.13, 20.14, 22.8, 22.9, 22.10**

### Property 45: Phone claim uniqueness and atomic verification

*For any* set of existing Phone_Claims (including claims of disabled users), any verifying user with a matching, unexpired code, and any interleaving of concurrent verification transactions for the same phone, the verification SHALL fail with `PHONE_ALREADY_VERIFIED` exactly when a claim for that phone with a different `userSub` exists, and otherwise SHALL succeed. A success SHALL leave exactly one claim `{phone, userSub, claimedAt}` for that phone, set `whatsappVerified` true and `whatsappVerifiedAt`, and delete the verification record, all in one transaction. A failure SHALL leave `whatsappVerified`, the verification record and every claim unchanged. *For any* number of simultaneous verifications of one phone by different users, exactly one SHALL succeed and the others SHALL fail with `PHONE_ALREADY_VERIFIED`. A verification repeated by the claim's own user SHALL succeed.

**Validates: Requirements 20.10, 20.15, 20.20, 20.21, 19.10**

### Property 46: Case creation preconditions

*For any* request context (identity present or not, groups, profile present or not, `status`, `whatsappVerified`, `caseToken` absent, malformed, valid or not valid, payload valid or not), `decideCreate` SHALL return the first failing check in the order 401 (no identity), 403 `USER_DISABLED`, 403 `WHATSAPP_NOT_VERIFIED` (no profile or not verified), 403 (not in `Denunciante`), 403 `CASE_TOKEN_REQUIRED`, 403 `CASE_TOKEN_INVALID`, 400 (invalid payload), otherwise allowed. A refusal SHALL store nothing, write no history entry and invoke neither the notifier nor the publisher. *For any* allowed creation and any submitted flag value, the stored `complainantWhatsappVerified` SHALL be true exactly when the validated token is bound to the verified profile phone and the complainant phone equals that phone, and the stored Case SHALL contain no `caseToken` field.

**Validates: Requirements 1.13, 1.20, 1.21, 1.23, 20.17**

### Property 47: Request guard and onboarding gate

*For any* identity (present or not), user profile (absent, `ENABLED` or `DISABLED`, `whatsappVerified` true or false, any of the four `profile` values) and any route with `auth: true`, `decideGuard` SHALL return the first failing check in the order 401 (no identity), 403 `USER_DISABLED` (profile `DISABLED`), 403 `WHATSAPP_NOT_VERIFIED` (route is not one of the four Onboarding_Routes and the profile is absent or `whatsappVerified` is not true), otherwise allowed, and no handler code SHALL run on a refusal, so no Case, Sighting or Publish_Result of that user changes. The result SHALL not depend on the `profile` value, so no profile is exempt. For an Onboarding_Route, an enabled user SHALL always pass whatever `whatsappVerified` says. A route without `auth: true` SHALL never be affected. After `whatsappVerified` becomes true, the next request on any route SHALL pass the gate step.

**Validates: Requirements 10.15, 10.18, 10.19, 10.20, 10.21, 21.15, 21.16, 19.25**

### Property 48: User status change effects and round trip

*For any* administrator, target profile and requested status, when the requested status equals the stored one the response SHALL be 200 with the unchanged profile and no Cognito call and no event. *For any* change to `DISABLED`, the calls SHALL occur in the order `AdminDisableUser`, `AdminUserGlobalSignOut`, table update, one `ADMIN_USER_STATUS_CHANGED` event (with `actorSub`, target `userSub`, previous status, new status, reason of 0 to 500 characters and timestamp). *For any* change to `ENABLED`, the calls SHALL occur in the order `AdminEnableUser`, table update, one event. Disabling and then enabling a user SHALL restore `status` `ENABLED` and leave every other profile field except `updatedAt` unchanged. A reason longer than 500 characters or a status other than `ENABLED` or `DISABLED` (case-sensitive) SHALL give 400 and change nothing.

**Validates: Requirements 21.4, 21.5, 21.6, 21.7, 21.10**

### Property 49: Admin status change decision order

*For any* request context (identity, groups, body validity, target existence, self or last-administrator condition), the status change decision SHALL be the first failing check in the order 401, 403, 400, 404, 409, otherwise allowed. A target that exists in Cognito but has no profile SHALL get a profile created from its Cognito attributes with `profile` per Property 39 before the change.

**Validates: Requirements 21.8, 21.9, 21.14, 21.27**

### Property 50: Self and last-administrator protection

*For any* set of members of the group `Administrador` with their enabled flags, any caller and any target, a `DISABLED` request SHALL be refused with `CANNOT_DISABLE_SELF` when the target is the caller, and otherwise with `LAST_ADMIN` exactly when the target is an enabled member and no other member is enabled; a refusal SHALL change nothing. A request for any other target SHALL not be refused for these reasons.

**Validates: Requirements 21.11, 21.12**

### Property 51: Failed status change is reverted

*For any* status change and any single failing step (a Cognito call or the table update), the steps that completed before it SHALL be reverted (a failed disable leaves the user enabled in Cognito and in the table, a failed enable leaves the user disabled in Cognito and in the table), and the response SHALL be 502 naming the failing step. A failing Activity_Event write SHALL not trigger a revert and SHALL not change the response.

**Validates: Requirements 21.13, 21.24**

### Property 52: Activity event construction

*For any* transaction type, user, type-specific attributes, timestamp and event id, `buildEvent` SHALL return an item with `userSub`, `eventType`, `eventId`, `eventKey` equal to the UTC ISO timestamp followed by `#` and the event id, `day` equal to the UTC date of that timestamp, and the attributes required for that type; two events with different ids SHALL have different keys. *For any* failure of the write, the Lambda response SHALL equal the response it would return without the failure.

**Validates: Requirements 13.11, 13.13, 21.22, 21.23, 21.24**

### Property 53: Statistics range

*For any* pair of optional strings `from` and `to` and any current date, `resolveRange` SHALL accept exactly when both are valid `YYYY-MM-DD` dates (omitted values take the defaults), `from` is not after `to`, and the range has at most 92 days; otherwise it SHALL fail naming the parameter. When both are omitted the range SHALL be the 30 days ending today. *For any* event key and range, `eventKeyBounds` SHALL include the key exactly when the UTC day of the key is within the range, both ends inclusive.

**Validates: Requirements 21.17, 21.18, 21.19, 21.26**

### Property 54: Statistics aggregation

*For any* set of Activity_Events and any valid range, `aggregate` SHALL return `from`, `to` and counts equal to the number of events of each kind whose day is in the range (`casesCreated`, `statusChanges`, `publishAttempts` total and per channel and per result, `sightingsReported`, `notifications` per channel and per result, `posterGenerations` per result), with every count present and 0 when there are no events. Events outside the range, `ADMIN_USER_STATUS_CHANGED` events and events of other users (for the per-user route) SHALL not be counted. The per-user counts summed over all users SHALL equal the global counts, and verification-code messages SHALL not be counted.

**Validates: Requirements 21.17, 21.21, 21.25, 21.26**

### Property 55: Admin user listing

*For any* set of profiles and any valid `limit` (1 to 100, default 50), optional `status` and `nextToken`, the listing SHALL return at most `limit` items, only profiles with the requested status when given (newest `createdAt` first), no `document` field, and a `nextToken` exactly when more items exist; following the tokens SHALL return every matching profile once. *For any* `limit` that is not an integer from 1 to 100, any `status` other than `ENABLED` or `DISABLED`, or any malformed `nextToken`, the response SHALL be 400 with no users.

**Validates: Requirements 21.1, 21.2, 21.3**

### Property 56: Personal data exposure

*For any* User_Profile, the owner projection SHALL contain the personal data fields, the administrator projection SHALL contain them except `document`, and no response of a route other than `/users/me*` and `/admin/*`, no public Portal item and no QR_Payload SHALL contain a User_Profile field, and no log line SHALL contain a full phone, an email or a document value of a profile. Log helpers SHALL mask phone numbers to their last 4 digits and email addresses to the first character and the domain, and SHALL not log `document` values.

**Validates: Requirements 17.9, 17.13**

### Property 57: Phone claim release is limited to the owner

*For any* set of Phone_Claims, user profile and new phone, a `PUT /users/me` that changes the phone SHALL, in one transaction, set `whatsappVerified` false, remove `whatsappVerifiedAt`, and delete the claim of the old phone exactly when that claim's `userSub` equals the caller's, leaving every other claim unchanged. When the new phone has a claim of another user the result SHALL be `PHONE_ALREADY_VERIFIED` and the profile and every claim, including the old phone's, SHALL be unchanged. *For any* profile deletion, the claim of the profile's phone SHALL be deleted exactly when its `userSub` equals the profile's `userSub`. Disabling or enabling a user SHALL never create, change or delete a claim.

**Validates: Requirements 19.14, 19.24, 20.21, 20.22**

### Property 58: Case_Token generation and hashing

*For any* sequence of 32 random bytes, `generateCaseToken` SHALL return a string of exactly 43 characters from the base64url alphabet that decodes to those bytes, and `isCaseTokenFormat` SHALL accept it. *For any* string that is not 43 base64url characters, `isCaseTokenFormat` SHALL reject it. *For any* secret, user and token, the stored record and every response other than the confirm response, every log line and the stored Case SHALL NOT contain the plain token, and a hash computed with a different secret, user or token SHALL not match.

**Validates: Requirements 17.10, 17.12, 22.8, 22.11, 1.23**

### Property 59: Case_Token acceptance

*For any* verification record, profile, submitted token and current time, `decideCaseToken` SHALL return `CASE_TOKEN_REQUIRED` when the token is absent, `CASE_TOKEN_INVALID` unless all of the following hold, and otherwise allowed: the keyed hash of the token equals `tokenHash`, `tokenExpiresAt` is later than the current time, `tokenUsedAt` is absent, `tokenPhone` equals the profile `phone`, and the profile has `whatsappVerified` true. A token of another user, an expired token, a used token, a token after a phone change, and a malformed token SHALL each be refused.

**Validates: Requirements 22.11, 22.12, 22.13, 22.19**

### Property 60: Case_Token is single-use and consumed atomically with the Case

*For any* Case_Token and any number of `POST /cases` requests carrying it, including requests that interleave, exactly one request SHALL store a Case and the others SHALL return 403 `CASE_TOKEN_INVALID`. *For any* request that fails the duplicate-`caseId` condition, the token SHALL stay unconsumed. *For any* request that fails payload validation or any earlier check, the token SHALL stay valid until its expiry. *For any* actions other than `POST /cases` (status change, Case update, media, publish, retry, Poster, Sighting), no token SHALL be required or consumed.

**Validates: Requirements 22.14, 22.15, 22.16, 22.17, 1.22**

### Property 61: Case verification issues and invalidates tokens

*For any* Complainant and any sequence of case code requests and confirmations, a confirmation with the active, unexpired code for the stored phone SHALL return a `caseToken` and `expiresAt` 10 minutes later, store only its hash, and remove the code hash, so the same code cannot issue a second token. A new code request SHALL invalidate the previous code and any unused token. A phone change SHALL make the code and token of that user unusable. *For any* user who is not a Complainant, both routes SHALL return 403 and send or store nothing.

**Validates: Requirements 22.1, 22.3, 22.7, 22.8, 22.19**

### Property 62: Sign-up rejects a claimed phone

*For any* set of Phone_Claims and any sign-up whose attributes are otherwise valid, PreSignUp SHALL reject the sign-up with a message containing `PHONE_ALREADY_VERIFIED` exactly when a claim exists for the `phone_number`, and SHALL create no user and no profile. *For any* `GET /users/me` that would create a profile from claims whose phone has a claim of another user, the response SHALL be 409 `PHONE_ALREADY_VERIFIED` and no profile SHALL be created.

**Validates: Requirements 19.10, 19.22**

## Error Handling

| Condition | Response |
|---|---|
| No or invalid identity | 401 (authorizer for protected routes; `needUser` as defense) |
| Wrong group or other owner's case | 403, no data disclosed |
| Validation failure | 400 `{ error, details: [fieldMessages] }`, nothing stored |
| Unknown case or missing S3 object | 404 |
| `POST /cases` by a caller not in `Denunciante` | 403, nothing stored, no history, no notifier or publisher invoke |
| Status change by non-owner `Denunciante` or non-owner `Reportador` | 403, case and history unchanged |
| `PUT /cases/{caseId}` without identity | 401 |
| `PUT /cases/{caseId}` on unknown case | 404, no history entry |
| `PUT /cases/{caseId}` by anyone but the Case_Owner (Staff, Reportador, other Denunciante) | 403, case and history unchanged |
| `PUT /cases/{caseId}` on `ENCONTRADO` or `CERRADO` case | 409, case and history unchanged |
| `PUT /cases/{caseId}` with invalid payload | 400 listing every failed field, case and history unchanged |
| `CASE_UPDATED` history write fails after the update | Logged, 200 with the updated case |
| Poster request by caller who is neither Staff nor owner | 403, nothing generated or stored |
| Poster generation fails during a publish retry | 200 with stored `failed` result, step `poster_generation_failed`, message; no channel attempt |
| Poster failure on `GET /cases/{caseId}/poster` | 502 (or error status of the step) with `{ error, step, message }`, no URL; owner repeats the call to regenerate |
| Publish on unknown case | 404, nothing published |
| Publish by caller who is not the Case_Owner (Administrador, Policia, Reportador, non-owner Denunciante) | 403, no poster, no publishing, results unchanged |
| Publish on `ENCONTRADO` or `CERRADO` case | 409 |
| Publish with empty, oversized or invalid channel list | 400, no poster, no publishing |
| Publish request failing several checks | The first failing check in the order 404, 403, 409, 400 is returned |
| Retry on unknown case | 404, nothing published |
| Retry by caller who is not the Case_Owner (including every Staff user) | 403, nothing generated, results unchanged |
| Retry on `ENCONTRADO` or `CERRADO` case | 409, nothing generated, results unchanged |
| Retry with invalid channel, or stored result not `failed` | 400 naming channel and current state, nothing generated, results unchanged |
| Retry attempt fails or times out (30 s) | 200 with a stored `failed` result (reason, step, message, new timestamp); channel stays retryable |
| Retry request failing several checks | The first failing check in the order 404, 403, 409, 400 is returned |
| Writing `publishResults` fails after publishing | Logged and the response still reports the outcome; the stored result is stale until the next request |
| Duplicate `caseId` (conditional write fails) | Rejected with an error indicating the duplicate; existing case unchanged |
| No usable face in main photo or indexing over 10 s | Error response; media key and face id not recorded |
| Poster photo fetch or S3 store failure | 502 naming the failed step and a message, no URL |
| Unexpected exception | 500 `{ error: "Error interno" }`; details only in logs |
| History write or notifier invoke fails after case store | Logged, not retried, success returned |
| One publish channel fails or exceeds 30 s | That channel `failed` with reason; others unaffected |
| Rekognition error on one image | `ERROR_ANALISIS` for that item; analysis continues |
| Deployment CLI failure | Print step and CLI error, stop, keep created resources, non-zero exit |
| Sign-up with invalid attributes | PreSignUp error naming every invalid attribute; no user, no profile |
| Sign-up with an email already in the users table | PreSignUp error "email already registered"; no user |
| Profile write fails at PostConfirmation | Up to 2 retries at 200 ms, then logged; confirmation completes |
| Profile already exists at PostConfirmation | Existing profile unchanged; confirmation completes |
| `lastLoginAt` write fails | Logged; sign-in completes |
| Disabled user signs in | PreAuthentication rejects (and Cognito refuses a disabled user) |
| Disabled user calls any authenticated route | 403 `USER_DISABLED`, handler not run, nothing modified |
| Users table read fails inside the guard | Generic 500 (fails closed) |
| `GET /users/me` with no profile and invalid claims | 404 `PROFILE_NOT_FOUND` |
| `PUT /users/me` invalid | 400 listing every failed field, profile unchanged |
| Any route other than the four Onboarding_Routes, by a user of any profile with no verified phone or no profile | 403 `WHATSAPP_NOT_VERIFIED`, handler not run, nothing read or modified |
| Code request when already verified | 409 `ALREADY_VERIFIED`, no message sent |
| Code request less than 60 s after the previous one | 429 `RESEND_TOO_SOON` with seconds to wait, no message |
| Fifth code request within 60 minutes exceeded | 429 `CODE_REQUEST_LIMIT_EXCEEDED` with seconds to wait, no message |
| Kapso reports a non-WhatsApp number | 422 `WHATSAPP_NUMBER_INVALID`, nothing stored, not counted |
| Kapso error or no answer within 10 s | 502 `WHATSAPP_PROVIDER_ERROR`, nothing stored, not counted |
| Verify with a code that is not exactly 6 digits | 400 naming `code`, attempts unchanged |
| Verify with a wrong code | 400 `CODE_INCORRECT` with attempts remaining |
| Fifth wrong code | 429 `CODE_ATTEMPTS_EXCEEDED`, code invalidated, new request required |
| Verify with no record, no active hash, or a changed phone | 400 `CODE_NOT_FOUND`, `whatsappVerified` unchanged |
| Verify after expiry | 400 `CODE_EXPIRED`, `whatsappVerified` unchanged |
| Verify when a Phone_Claim of another user (enabled or disabled) exists for the phone, including a lost race | 409 `PHONE_ALREADY_VERIFIED`, transaction cancelled, `whatsappVerified`, verification record and every claim unchanged |
| `/admin/*` by a caller outside `Administrador` | 403, no data returned or modified |
| `GET /admin/users` with invalid `limit`, `status` or `nextToken` | 400, no users returned |
| Admin status change with invalid status or reason over 500 characters | 400 naming the field, nothing changed |
| Admin status change for a user missing from the pool | 404, nothing changed |
| Disabling oneself | 409 `CANNOT_DISABLE_SELF`, nothing changed |
| Disabling the only enabled Administrador | 409 `LAST_ADMIN`, nothing changed |
| Cognito or table failure during a status change | Revert completed steps, 502 with the failing step, logged |
| Admin status equals current status | 200 unchanged, no Cognito call, no event |
| Admin status request failing several checks | First failure in the order 401, 403, 400, 404, 409 |
| Invalid `from` or `to`, `from > to`, or range over 92 days | 400 naming the parameter, no counts |
| Stats for an unknown user | 404 |
| Activity event write fails | Logged; the transaction response is unchanged |
| Request fails several checks (authenticated route) | First failure in the order 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, handler group and ownership checks |
| Sign-up phone has a Phone_Claim | PreSignUp error containing `PHONE_ALREADY_VERIFIED`; no user, no profile |
| Phone claimed by another user after PostConfirmation | Profile created with `whatsappVerified` false; verify returns 409 `PHONE_ALREADY_VERIFIED` until the phone is changed |
| `GET /users/me` would create a profile for a claimed phone | 409 `PHONE_ALREADY_VERIFIED`, no profile created |
| `PUT /users/me` changes the phone to one claimed by another user | 409 `PHONE_ALREADY_VERIFIED`, profile and every claim unchanged, old claim not released |
| `PUT /users/me` changes the phone | Old claim released if it is the caller's, `whatsappVerified` false, `CASE_CREATION` item deleted |
| Case verification request or confirm by a user who is not a Complainant | 403, nothing sent or stored |
| Case code request: resend too soon, limit exceeded, Kapso invalid number or error | 429 `RESEND_TOO_SOON`, 429 `CODE_REQUEST_LIMIT_EXCEEDED`, 422 `WHATSAPP_NUMBER_INVALID`, 502 `WHATSAPP_PROVIDER_ERROR`; nothing stored for 422 and 502, not counted |
| Case code confirm: malformed, wrong, fifth wrong, expired, missing | 400 naming `code` (attempts unchanged), 400 `CODE_INCORRECT` with attempts left, 429 `CODE_ATTEMPTS_EXCEEDED` (code invalidated), 400 `CODE_EXPIRED`, 400 `CODE_NOT_FOUND` |
| `POST /cases` without `caseToken` | 403 `CASE_TOKEN_REQUIRED`, nothing stored or invoked |
| `POST /cases` with malformed, expired, used, foreign or phone-mismatched token | 403 `CASE_TOKEN_INVALID`, nothing stored or invoked |
| Two `POST /cases` requests with the same token at the same time | One stores the Case; the other returns 403 `CASE_TOKEN_INVALID` |
| `POST /cases` fails payload validation or the Case write is cancelled by a duplicate `caseId` | 400 or duplicate error; token stays unconsumed and valid until expiry |

Logs use `safeLog` and mask contact data. Credentials are never logged.

## Testing Strategy

Property-based testing applies to the pure logic in `shared/` (validators, permission table, claims parsing, listing and public ordering, match computation, QR payload, message builders, masking, error mapping, OpenAPI build, naming helpers). It does not apply to infrastructure, deployment scripts, IAM, Cognito configuration, or calls to AWS, Kapso, Facebook and TikTok. Those use example-based, smoke and integration tests.

**Library:** `fast-check` with Node's built-in `node:test` runner (no from-scratch PBT). QR round trip uses a QR encoder and decoder library (for example `qrcode` and `jsqr`) in test only.

**Property tests**
- Properties 8, 13 and 26 to 29 test the pure `publish.js` helpers (`decidePublish`, `decideRetry`, `mergeResults`), generating users with arbitrary group sets (including Staff and Staff who also hold `Denunciante`) and arbitrary subs, so that only a sub equal to `ownerSub` is ever allowed. They also test the publisher handler and the publisher handler with fake channel adapters that count calls and take generated outcomes. The in-memory case store records every write so unchanged results can be compared exactly.
- Properties 30 to 32 test `caseUpdate.js` and the cases handler's `PUT /cases/{caseId}` with an in-memory case and history store; Properties 33 to 35 test the poster handler with fake S3 and fake renderer steps that fail on demand, and the publisher with a fake poster invoker.
- One property-based test per Correctness Property above, each configured with at least 100 iterations (`numRuns: 100` or more).
- Each test carries a comment tag: `Feature: missing-persons-serverless-platform, Property {n}: {property text}`.
- DynamoDB, S3, Rekognition, Lambda invoke, SES, Kapso and social APIs are replaced by in-memory fakes so properties exercise handler logic cheaply. Fake channel adapters take generated outcomes (success, error, timeout, unconfigured) for Properties 12, 13 and 17.

- Properties 36 to 62 follow the same rules and test the pure helpers in `userProfile.js`, `verification.js`, `activity.js`, `stats.js` and `guard.js`, plus the `users` and `admin` handlers over in-memory fakes. The fakes are a users, verifications, activity and phone-claims table (the fake implements `TransactWriteItems` all-or-nothing with condition evaluation and per-item cancellation reasons, and can interleave two transactions to model concurrency for Properties 45 and 60; `claims.js` and the case creation transaction builder are tested as pure functions plus against this fake), a Cognito client that records calls and can fail at a chosen step (Properties 48, 50, 51), a Kapso client with generated outcomes (accepted, invalid number, error, timeout) and a controllable clock (Properties 43, 44). Generators for `sentLog` timestamps, attempt counts, expiry offsets, group-membership sets and event sets (with random days, types, channels and results, including events outside the range) are written once and shared.
- Property 42 additionally captures every string passed to the log function and the response bodies while issuing and verifying codes, and asserts that neither the code nor the hash appears.
- Property 54 compares `aggregate` with a brute-force count over the generated events and checks that the per-user counts summed over all users equal the global counts.

**Unit and example tests**
- Create case with history and notifier failures still returns 201 (1.15, 1.16); auto-publish invoke (1.17).
- Media upload URL expiry 300 s and 900 s; poster URL 3600 s; public photo URL null without photo (2.1, 7.6, 8.1, 11.5).
- Rekognition no face and timeout leave the case unchanged (2.8); 404 for missing object (2.7).
- Status change invokes notifier asynchronously and tolerates its failure (4.3, 4.4).
- `POST /cases` by Administrador, Policia and Reportador-only returns 403 with no write, history or invoke (1.18); auto-publish at creation stores one Publish_Result per channel (1.19).
- Retry examples: owner retries a `failed` Facebook result and gets 200 with the new result while WhatsApp and TikTok results stay as they were; an `Administrador` and a `Policia` retry gets 403 with results unchanged; retry of a `success`, `not_configured` or absent result gives 400; non-owner gets 403; closed case gets 409; unknown case gets 404; a timed-out retry stores `failed` and still returns 200 (6.12 to 6.19).
- Update examples: owner updates an open case and gets 200 with `CASE_UPDATED`; Administrador, Policia, Reportador and non-owner Denunciante get 403; unknown case 404; `CERRADO` case 409; invalid payload 400 listing fields; a payload that sets `status` or `ownerSub` leaves them unchanged; history write failure still returns 200 (18.1 to 18.11).
- Retry with poster failure: owner retries, the fake poster fails, the result is 200 with step `poster_generation_failed` and a message while other channels stay unchanged; the owner then calls the poster route again and retries successfully (6.23, 6.24, 11.12). The owner calling `POST /cases/{caseId}/publish` gets 200 with one result per channel; an `Administrador`, a `Policia`, a `Reportador` and a non-owner `Denunciante` calling it get 403 with no poster generated (6.1, 6.8, 6.22). Auto-publish at creation passes the owner as acting identity and stores results (1.17, 1.19). Staff still get 200 from `GET /cases/{caseId}/poster` (11.10).
- Poster contents, urgent medication block of at least 24 px above the QR, 404, 502 and 403 paths, and owner access (11.1, 11.4, 11.7, 11.9, 11.10, 11.11).
- Duplicate `caseId` rejection (13.5, 13.6).
- `assign-group.ps1` success and not-found exit codes (10.8, 10.9).
- Validator unit tests: at least one valid input and one case per invalid-input rule from Requirements 1, 4 and 8, each reporting pass or fail (15.10). The same applies to every invalid-input rule of Requirements 19, 20, 21 and 22 (15.15).
- Auth trigger examples: PreSignUp rejects a duplicate email in `email-index` (case-insensitive) and an invalid phone; PostConfirmation creates the profile and group, retries a failing write twice and still completes, and leaves an existing profile untouched; PreAuthentication rejects a `DISABLED` profile; PostAuthentication sets `lastLoginAt` and still completes when the write fails (19.3 to 19.8, 19.17, 19.18).
- Users examples: `GET /users/me` creates a missing profile from claims; `PUT /users/me` with a changed phone resets verification; a code request for an already verified user returns 409 `ALREADY_VERIFIED`; a Kapso timeout returns 502 and stores nothing; five wrong codes return 429 and the correct code then fails with `CODE_NOT_FOUND` (19.9 to 19.15, 20.1 to 20.14).
- Admin examples: disabling a user calls Cognito in order and stores one audit event; the second disable is a no-op; the sole enabled administrator cannot be disabled; a user missing from the pool returns 404; stats for an unknown user return 404; a 93-day range returns 400 (21.1 to 21.20).
- Case creation examples: a Complainant with a disabled profile gets `USER_DISABLED`, one with an unverified profile gets `WHATSAPP_NOT_VERIFIED`, a verified Reporter-only caller gets 403, a verified Complainant without a token gets `CASE_TOKEN_REQUIRED`, one with an expired, used or foreign token gets `CASE_TOKEN_INVALID`, one with an invalid payload gets 400 and can reuse the same token afterwards, and a verified Complainant whose complainant phone differs from the profile phone gets a Case with the flag false (1.13, 1.20 to 1.23, 22.12 to 22.15).
- Gate examples: an unverified `Administrador`, `Policia`, `Denunciante` and `Reportador` each get `WHATSAPP_NOT_VERIFIED` on a non-onboarding route (including `/admin/*` and `/cases/verification/*`) and pass on the four Onboarding_Routes; after verification the next request passes (10.18 to 10.21).
- Phone claim examples: two users verify the same phone, the second gets 409 and the first stays verified; a disabled user's claim still blocks others; a phone change frees the old phone and a profile deletion frees only the owner's claim; PreSignUp rejects a claimed phone; `GET /users/me` refuses to create a profile for a claimed phone; PostConfirmation creates an unverified profile for a phone claimed in between (19.10, 19.14, 19.22 to 19.24, 20.10, 20.15, 20.20 to 20.22).
- Case verification examples: request and confirm happy path returns a 43-character token; a second request invalidates the first token; a Reporter-only caller gets 403; wrong code five times returns 429 and the correct code then fails with `CODE_NOT_FOUND`; a token expires after 10 minutes; a phone change makes the token unusable (22.1 to 22.19).
- A disabled user calling a route of each Lambda gets 403 `USER_DISABLED` and the table contents are unchanged (21.15, 21.16).

**Smoke and policy checks**
- `routes.json` contains exactly the 25 capabilities (the ten `/users/me*`, `/admin/*` and `/cases/verification/*` routes have `auth: true` and `fn` `users` or `admin`, 12.10), including `PUT /cases/{caseId}` with `fn: cases` and `auth: true` and `POST /cases/{caseId}/publish/{channel}/retry` with `fn: publisher` and `auth: true`, and `build-openapi.js` output matches (12.2, 12.8).
- Table definitions: on-demand, SSE, required keys and indexes (13.1 to 13.4); history table renamed to `{prefix}-history`.
- Bucket public access block and encryption; no SQS resources; `config.ps1` ignored by git; no credential values in tracked files; IAM policies contain no `*` in actions or resources (2.5, 5.6, 14.4, 14.10, 17.1, 17.4, 17.6).
- Bundled fonts exist in `lambdas/poster/fonts` (11.6).
- `user-pool.json`: email is the only auto-verified attribute, no `SmsConfiguration`, no SMS MFA, required attributes and the four triggers are present (10.14, 19.1, 19.20).
- Table definitions for users, verifications, activity and phone-claims: keys (verifications has sort key `purpose`, phone-claims has partition key `phone` and attributes `userSub`, `claimedAt`), indexes (`email-index`, `phone-index`, `status-createdAt-index`, `day-eventKey-index`), on-demand billing, SSE, and TTL on `ttl` for verifications (13.9 to 13.15).
- Phone-claims access: only the `users` policy has write actions on the phone-claims table, `auth_trigger` has `GetItem` only, `admin` has no action on it, and `cases` has only `GetItem` and `UpdateItem` on verifications with no other verifications or claims access (17.15).
- Each Lambda policy document lists explicit actions and resources with no `*`; the `users` policy has no Cognito action, the `admin` policy has exactly the six Cognito actions of Requirement 17.14, and no source file imports SNS or SES in `users` (17.14, 20.2, 20.16).
- No SQS or other queue resource or client appears in the code or deployment scripts (14.10, 20.19, 21.23).
- `VERIFICATION_HMAC_SECRET` and the Kapso API keys do not appear in tracked files (17.11).

**Integration tests (post-deploy via `install/validate.ps1`)**
- Every route returns the status, JSON content type and required fields defined in `routes.json`; protected routes return 401 without token; `GET /public/cases` returns 200 without token; invalid payloads return 400 with a non-empty error list; a Complainant requesting another user's case gets 403 (15.1 to 15.6).
- Failures, timeouts (30 s) and connection errors are recorded and do not stop remaining checks; any failure gives a non-zero exit (15.7 to 15.9). The aggregation logic is tested with a mocked fetch.
- HTTP (non-TLS) requests are rejected; expired or absent presigned URLs are denied (17.2, 17.3, 17.8).
- The ten user, admin and case verification routes are checked as described under "Deployment script impact" (15.12 to 15.20). Deploy and destroy are checked for the new Lambdas, tables, TTL setting and trigger bindings, a second deploy creates nothing new, and an invalid `KapsoMode`, a missing Kapso API key or phone number id of the selected mode, or a missing `VERIFICATION_HMAC_SECRET` stops the deploy before any AWS call (14.3, 14.12, 14.13).
- A disabled fixture user's still-valid access token is rejected with 403 `USER_DISABLED`, and the user cannot sign in again until enabled (21.15, 19.18).
- A real concurrent check: two simultaneous `POST /cases` requests with one fresh Case_Token produce one 201 and one 403 `CASE_TOKEN_INVALID`, and two fixture users verifying one phone at the same time produce one 200 and one 409 `PHONE_ALREADY_VERIFIED` (20.20, 22.14).
- Idempotent second deploy creates no additional resources (14.6); teardown confirmation behavior (14.7, 14.8).
