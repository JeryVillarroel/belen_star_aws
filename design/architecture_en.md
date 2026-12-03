# Detailed architecture: Belen Star (missing persons)

This document describes every component, from the Flutter client to the Oracle replica. The diagrams use Mermaid. The source of truth for routes is `api_gateway/routes.json`, for tables it is `database/*.table.json`, and for deployment it is `install/`.

## 1. Overview

```mermaid
flowchart TB
  subgraph Cliente["Client"]
    Flutter["Responsive Flutter Web es/en<br/>(public portal + info + authenticated app)"]
  end
  subgraph Hosting["Frontend hosting"]
    CF["CloudFront (OAC)<br/>HTTPS, fallback to index.html"]
    S3Web[("Private S3 web bucket<br/>flutter build web output")]
  end
  subgraph Edge["Entry point"]
    APIGW["API Gateway REST<br/>36 routes (routes.json → OpenAPI)<br/>Cognito authorizer on auth:true routes<br/>No auth: GET /public/cases and<br/>GET /public/info-content"]
  end
  subgraph Identidad["Identity"]
    Cognito["Cognito User Pool<br/>Groups: Administrador, Policia,<br/>Denunciante, Reportador"]
    AuthTrg["auth_trigger Lambda<br/>PreSignUp / PostConfirmation /<br/>PreAuthentication / PostAuthentication"]
  end
  subgraph Negocio["Business Lambdas (Node.js 20 + shared/)"]
    Users["users<br/>profile, WhatsApp, Case_Token"]
    Cases["cases<br/>CRUD, status, history,<br/>media, public portal"]
    Sight["sightings<br/>sightings + face comparison"]
    Poster["poster<br/>PNG poster with QR"]
    Report["report<br/>record + sightings PDF"]
    Jasper["jasper-renderer (Java 17)<br/>JasperReports"]
    Pub["publisher<br/>per-channel publishing + retry"]
    Notif["notifier<br/>email and WhatsApp"]
    Admin["admin<br/>users, statistics,<br/>site content, sync monitor"]
    Info["info-content<br/>public emergency contacts and<br/>configuration"]
  end
  subgraph Datos["Data on AWS"]
    DDB[("DynamoDB (8 tables)<br/>cases, history, sightings,<br/>users, verifications (TTL),<br/>activity, phone-claims, site-content")]
    S3[("Private S3 Media_Bucket<br/>photos, evidence, posters, PDFs")]
  end
  subgraph IA["AI and messaging"]
    Rek["Rekognition<br/>IndexFaces / CompareFaces"]
    SES["Amazon SES"]
  end
  subgraph Externos["External services"]
    Kapso["Kapso (WhatsApp)"]
    FB["Facebook Graph API"]
    TT["TikTok Content Posting API<br/>(removed from this stage)"]
    Tiles["Map tile provider<br/>(TILE_URL_*)"]
  end
  subgraph Sync["Oracle synchronization (optional)"]
    Streams["DynamoDB Streams<br/>cases, sightings, history<br/>NEW_AND_OLD_IMAGES"]
    Repl["replicator Lambda<br/>reserved concurrency"]
    Back["backfiller Lambda<br/>initial load"]
    Recon["reconciler Lambda<br/>diff + repair"]
    DLQ[("SQS DLQ<br/>no PII")]
    Wallet[("S3 Wallet_Bucket<br/>versioned, TLS only")]
    Secrets["Secrets Manager<br/>wallet-password, app-credentials"]
    CW["CloudWatch<br/>EMF metrics + alarms"]
    SNS["SNS sync-alarms"]
    Sched["EventBridge Scheduler"]
    ADB[("Oracle Autonomous DB<br/>BELENSTAR schema<br/>V_* and VR_* views (mTLS)")]
  end
  Flutter -->|"HTTPS (site download)"| CF
  CF -->|"OAC"| S3Web
  Flutter -->|"HTTPS + JWT"| APIGW
  Flutter -->|"login/sign-up"| Cognito
  Flutter -->|"PUT/GET presigned URL"| S3
  Flutter -->|"tiles"| Tiles
  Cognito -->|triggers| AuthTrg
  AuthTrg --> DDB
  APIGW -->|"validates JWT"| Cognito
  APIGW --> Users
  APIGW --> Cases
  APIGW --> Sight
  APIGW --> Poster
  APIGW --> Report
  APIGW --> Pub
  APIGW --> Admin
  APIGW --> Info
  Users --> DDB
  Users -->|"OTP code"| Kapso
  Cases --> DDB
  Cases --> S3
  Cases -->|"IndexFaces / DeleteFaces"| Rek
  Cases -.->|"async Event"| Notif
  Cases -.->|"async, AUTO_PUBLISH"| Pub
  Sight --> DDB
  Sight --> S3
  Sight -->|CompareFaces| Rek
  Sight -.->|"async Event"| Notif
  Poster --> S3
  Poster --> DDB
  Report --> DDB
  Report --> S3
  Report -->|"synchronous invoke"| Jasper
  Pub -->|"synchronous invoke"| Poster
  Pub --> DDB
  Pub --> FB
  Pub --> TT
  Pub --> Kapso
  Notif --> SES
  Notif --> Kapso
  Notif --> DDB
  Admin --> DDB
  Admin -->|"AdminDisable/Enable/GlobalSignOut,<br/>ListUsersInGroup"| Cognito
  Admin -->|"read-only, if OracleSyncEnabled"| ADB
  Info -->|"Query by pk"| DDB
  DDB --> Streams
  Streams -->|"ESM batches, ReportBatchItemFailures"| Repl
  Repl -->|"permanent errors"| DLQ
  Repl -->|"reads wallet"| Wallet
  Repl -->|"credentials"| Secrets
  Repl -->|"conditional MERGE by LAST_SEQ"| ADB
  Repl --> CW
  Back -->|"Scan"| DDB
  Back --> ADB
  Recon -->|"Scan + DOC_HASH"| DDB
  Recon --> ADB
  Sched -->|"periodic"| Recon
  CW --> SNS
  Repl -->|"REPLAY_DLQ"| DLQ
```

Solid lines are synchronous calls. Dotted lines are asynchronous invocations (`InvocationType: Event`). There are no queues in the business flow. The only queue is the synchronization DLQ.

Notes:
- The frontend is served from a private S3 bucket behind CloudFront with OAC. Amplify is not used.
- DynamoDB is the source of truth. The Oracle replica is optional (`OracleSyncEnabled`). When active, `admin` queries Oracle only for the `/admin/sync/*` routes. When disabled, those routes return 503 `SYNC_DISABLED`.
- TikTok is removed from this stage: its publishing is not implemented. The `publisher` code keeps the channel and returns `not_configured` if there is no `TIKTOK_ACCESS_TOKEN`.
- The `site-content` data (emergency contacts, configuration and sources) is loaded with `install/seed-site-content.ps1` when the table is empty. `info-content` only runs `Query` by `pk`, never `Scan`.

## 2. Flutter client: what it does and who it talks to

```mermaid
flowchart LR
  subgraph Flutter["Flutter Web"]
    Portal["Public portal<br/>active cases by proximity and country"]
    Info["Public information:<br/>emergency contacts, guide,<br/>FAQ, how it works, sources"]
    Auth["Sign-up / Login"]
    Onb["Onboarding:<br/>profile + verify WhatsApp"]
    Den["Denunciante:<br/>create/edit case, poster, PDF,<br/>publish and retry"]
    Rep["Reportador:<br/>view cases, report sighting"]
    Pol["Policía:<br/>view cases, change status"]
    Adm["Administrador:<br/>users, statistics,<br/>site content, sync monitor"]
  end
  Portal -->|"GET /public/cases (no auth)"| API[API Gateway]
  Info -->|"GET /public/info-content (no auth)"| API
  Auth -->|"Cognito (email + password)"| Cog[Cognito]
  Onb -->|"/users/me, /users/me/whatsapp/*"| API
  Den -->|"/cases*, /cases/verification/*, publish"| API
  Rep -->|"/cases, /cases/{id}/sightings"| API
  Pol -->|"PUT /cases/{id}/status"| API
  Adm -->|"/admin/*"| API
  Den -->|"PUT file"| S3[(S3 presigned URL)]
  Rep -->|"PUT evidence"| S3
```

Client structure: `lib/features/<feature>/{bloc,data,presentation}` (`admin`, `auth`, `case_form`, `case_map`, `cases`, `home`, `info`, `media`, `onboarding`, `portal`, `profile`, `publish`, `settings`, `sightings`), cross-cutting code in `lib/core/` and wiring in `lib/app_wiring/`. State uses `flutter_bloc`, navigation uses `go_router`, HTTP uses `dio` and maps use `flutter_map`. Texts live in `lib/l10n/app_es.arb` and `app_en.arb`. Configuration (API, Cognito, `TILE_*`) comes in through `--dart-define`.

Rules the client must respect:
- Backend check order: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, group permissions and ownership.
- Only four routes work without a verified WhatsApp: `GET/PUT /users/me` and `POST /users/me/whatsapp/code|verify`.
- To create a case, the Denunciante requests and confirms a new code (`/cases/verification/request` and `/confirm`). The confirmation returns a single-use `caseToken` (10 minutes) that `POST /cases` consumes.
- Files are uploaded directly to S3 with a presigned URL (`media-upload-url`) and then confirmed (`POST /cases/{id}/media`).
- PDFs and posters accept the `lang` parameter (`es` or `en`), according to `design/report-contract_en.md`.

## 3. Route map by Lambda

| Lambda | Routes |
|---|---|
| `cases` | `POST/GET /cases`, `GET/PUT /cases/{caseId}`, `PUT /cases/{caseId}/status`, `GET /cases/{caseId}/history`, `POST /cases/{caseId}/media-upload-url`, `POST/GET/DELETE /cases/{caseId}/media`, `GET /public/cases` (no auth) |
| `users` | `GET/PUT /users/me`, `POST /users/me/whatsapp/code`, `POST /users/me/whatsapp/verify`, `POST /cases/verification/request`, `POST /cases/verification/confirm` |
| `sightings` | `POST/GET /cases/{caseId}/sightings`, `POST /sightings/media-upload-url` |
| `poster` | `GET /cases/{caseId}/poster` |
| `report` | `GET /cases/{caseId}/report` |
| `publisher` | `POST /cases/{caseId}/publish`, `POST /cases/{caseId}/publish/{channel}/retry` |
| `info-content` | `GET /public/info-content` (no auth, public `Cache-Control` of 5 minutes) |
| `admin` | `GET /admin/users`, `PUT /admin/users/{userSub}/status`, `GET /admin/users/{userSub}/stats`, `GET /admin/stats`, `GET /admin/sync/status`, `GET /admin/sync/cases`, `GET /admin/sync/errors`, `GET /admin/info-content`, `PUT/DELETE /admin/info-content/contacts/{countryCode}/{contactId}`, `PUT /admin/info-content/config` |

## 4. Flow: create a case

```mermaid
sequenceDiagram
  autonumber
  participant F as Flutter
  participant G as API Gateway
  participant U as users Lambda
  participant K as Kapso
  participant C as cases Lambda
  participant D as DynamoDB
  participant S as S3
  participant R as Rekognition
  participant N as notifier
  participant P as publisher
  F->>G: POST /cases/verification/request (JWT)
  G->>U: event + claims
  U->>D: stores code (HMAC) in verifications
  U->>K: sends code via WhatsApp
  F->>G: POST /cases/verification/confirm (code)
  U->>D: validates code, generates caseToken (hash)
  U-->>F: caseToken
  F->>G: POST /cases/{caseId}/media-upload-url
  G->>C: requests URL
  C-->>F: presigned URL
  F->>S: PUT photo
  F->>G: POST /cases (caseToken + data)
  G->>C: event
  C->>D: Transact: Put case + consume caseToken
  F->>G: POST /cases/{id}/media (confirm)
  C->>S: HeadObject
  C->>R: IndexFaces
  C-->>F: 201 case created
  C-)N: async: CASE_CREATED
  C-)P: async: publish (if AUTO_PUBLISH)
  P->>P: synchronous invoke poster (poster)
  P->>P: publishes per channel (Facebook, WhatsApp)
```

A status change (`PUT /cases/{caseId}/status`) records an entry in `history` and notifies `notifier` with `STATUS_CHANGED`.

## 5. Flow: publishing on social networks

```mermaid
sequenceDiagram
  autonumber
  participant F as Flutter (Denunciante)
  participant G as API Gateway
  participant P as publisher
  participant Po as poster
  participant D as DynamoDB
  participant FB as Facebook Graph API
  participant K as Kapso
  F->>G: POST /cases/{id}/publish {channels?}
  G->>P: event (Case_Owner only)
  P->>Po: synchronous invoke (poster with lang)
  Po-->>P: poster URL
  par per channel, 30 s limit
    P->>FB: POST /{FB_PAGE_ID}/photos
  and
    P->>K: send to WHATSAPP_BROADCAST_TO
  end
  P->>D: stores publishResults.{channel}
  P-->>F: result per channel (success / failed / not_configured)
  F->>G: POST /cases/{id}/publish/{channel}/retry
```

States per channel:
- `success`: the channel accepted the post.
- `failed`: error or 30 s timeout. It can be retried with the `retry` route.
- `not_configured`: configuration is missing. For Facebook, `FB_PAGE_ID` or `FB_PAGE_TOKEN` is missing from the `publisher` environment. For WhatsApp, `WHATSAPP_BROADCAST_TO` is missing.

`deploy.ps1` takes `FB_PAGE_ID` and `FB_PAGE_TOKEN` from a parameter (`-FbPageId`, `-FbPageToken`), an environment variable or a prompt. The Lambda environment is fully replaced on each deployment, so step 8 reads the current `publisher` values in memory and keeps them if they are not provided again. If any is left empty, it emits a warning with the variable name, without showing values.

## 6. Flow: sighting with face validation

```mermaid
sequenceDiagram
  autonumber
  participant F as Flutter (Reportador)
  participant G as API Gateway
  participant S as sightings Lambda
  participant B as S3
  participant R as Rekognition
  participant D as DynamoDB
  participant N as notifier
  F->>G: POST /sightings/media-upload-url
  S-->>F: presigned URL
  F->>B: PUT evidence photo
  F->>G: POST /cases/{id}/sightings
  S->>B: HeadObject
  S->>R: CompareFaces against the case photo
  S->>D: Put sighting (likelyMatch per MATCH_THRESHOLD)
  S-)N: async: notice to the complainant (email + WhatsApp)
  S-->>F: 201
```

## 7. DynamoDB → Oracle synchronization

```mermaid
flowchart LR
  T["Tables cases / sightings / history"] -->|"Streams"| ESM["Event Source Mapping<br/>BatchSize, window,<br/>OnFailure → DLQ"]
  ESM --> Repl["replicator"]
  Repl --> X["transform.toRows<br/>(without caseToken, codeHash, tokenHash)"]
  X -->|"PermanentDataError"| DLQ[("DLQ no PII")]
  X --> A["apply.applyBatch<br/>MERGE ... WHERE t.LAST_SEQ < s.LAST_SEQ"]
  A -->|"PERMANENT_DB"| One["applyOne per record"]
  One -->|"failure"| DLQ
  A -->|"TRANSIENT / AUTH"| Retry["batchItemFailures<br/>(the stream retries)"]
  A --> Ora[("Oracle BELENSTAR<br/>CASES, SIGHTINGS, CASE_HISTORY,<br/>CASE_MEDIA, CASE_PUBLISH_RESULTS,<br/>SIGHTING_MEDIA, SYNC_CONTROL,<br/>SYNC_ERROR_LOG")]
  Ora --> V["V_* views (internal)<br/>and masked VR_* → BELENSTAR_READER"]
  Repl --> M["EMF metrics<br/>RecordsApplied, ReplicationLagSeconds,<br/>AuthFailures..."]
  M --> Al["Alarms: IteratorAge, DLQ, Errors,<br/>AuthFailures → SNS"]
  Ora -->|"read-only queries"| Adm["admin: /admin/sync/*"]
```

Supporting pieces:
- `backfiller`: walks each table (`cases`, `sightings`, `history`) with `Scan` and applies with `seq = 0` (initial load at deployment).
- `reconciler`: compares `DOC_HASH` between DynamoDB and Oracle. With `repair` it fixes missing rows and differences in FORCE mode and marks orphans as tombstones.
- `replicator` accepts `REPLAY_DLQ` (reprocesses the DLQ) and `QUERY_PROBE` (read for validation).
- `admin` exposes the status, the replicated cases and the synchronization errors (`/admin/sync/*`) with read-only queries and a time limit. It returns 503 if the replica is disabled or Oracle is unavailable, 504 if the query exceeds the time limit and 502 if it fails.
- The connection uses mTLS with the Wallet (S3) and credentials from Secrets Manager. The installer creates the `BELENSTAR` user as `ADMIN` and runs the DDL as `BELENSTAR`.
- The DDL is numbered in `database/oracle/` (`001_schema.sql`, `002_indexes.sql`, `003_views.sql`, `004_reader_grants.sql`, `900_purge.sql`).

## 8. Deployment

```mermaid
flowchart LR
  Cfg["install/config.ps1<br/>(no secrets)"] --> Dep["deploy.ps1"]
  Sec["Parameters, environment variables<br/>or hidden prompt<br/>(secrets and personal data)"] --> Dep
  Dep --> Aws["AWS CLI: S3, DynamoDB, Rekognition,<br/>Cognito, IAM, Lambdas, API Gateway (OpenAPI)"]
  Dep --> Seed["seed-site-content.ps1<br/>(if site-content is empty)"]
  Dep -->|"if OracleSyncEnabled"| OI["oracle-install.ps1 → oracle-install.js"]
  OI --> ADB[("Oracle ADB")]
  Dep --> Sync["Streams, ESM, wallet bucket, secrets, DLQ,<br/>SNS, alarms, backfill, Scheduler"]
  Web["deploy-web.ps1"] -->|"flutter build web + --dart-define,<br/>sync to S3, invalidation /*"| CF["S3 web + CloudFront (OAC)"]
  Val["validate.ps1"] -->|"contract and end-to-end tests"| Aws
  Des["destroy.ps1"] -->|"deletes AWS resources (does not touch Oracle)"| Aws
```

`deploy.ps1` steps: 1 AWS account, 2 S3, 3 DynamoDB (8 tables, with `site-content` loaded if empty), 4 Rekognition, 5 Cognito, 6 IAM (one role per Lambda), 7 packaging, 8 Lambdas (with their environment variables), 9 Cognito triggers and 10 API Gateway. With Oracle active, Streams, schema installation, wallet bucket, secrets and DLQ are added before step 4, and ESM, SNS, alarms, backfill and Scheduler after step 8.

`deploy-web.ps1` builds Flutter Web with `--dart-define` (API, Cognito, `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION`) and publishes it to the web bucket. Hashed files carry `Cache-Control: immutable`. `index.html` and `flutter_bootstrap.js` carry `no-cache`. The tile key is a secret: it is passed through an environment variable or a hidden prompt.

The least-privilege policy for the Lambdas is in `install/iam-policy.json` and `install/trust-policy.json`. The permissions of whoever runs `deploy.ps1` (for example `lambda:GetFunctionConfiguration`) are described in `INSTALL_en.md`.
