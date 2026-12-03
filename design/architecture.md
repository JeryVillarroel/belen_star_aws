# Arquitectura detallada: Belen Star (personas desaparecidas)

Este documento describe todos los componentes, desde el cliente Flutter hasta la réplica en Oracle. Los diagramas usan Mermaid. La fuente de verdad de las rutas es `api_gateway/routes.json`, la de las tablas es `database/*.table.json` y la del despliegue es `install/`.

## 1. Vista general

```mermaid
flowchart TB
  subgraph Cliente["Cliente"]
    Flutter["Flutter Web responsivo es/en<br/>(portal público + info + app autenticada)"]
  end
  subgraph Hosting["Hosting del frontend"]
    CF["CloudFront (OAC)<br/>HTTPS, fallback a index.html"]
    S3Web[("S3 bucket web privado<br/>build de flutter build web")]
  end
  subgraph Edge["Entrada"]
    APIGW["API Gateway REST<br/>36 rutas (routes.json → OpenAPI)<br/>Authorizer Cognito en rutas auth:true<br/>Sin auth: GET /public/cases y<br/>GET /public/info-content"]
  end
  subgraph Identidad["Identidad"]
    Cognito["Cognito User Pool<br/>Grupos: Administrador, Policia,<br/>Denunciante, Reportador"]
    AuthTrg["auth_trigger Lambda<br/>PreSignUp / PostConfirmation /<br/>PreAuthentication / PostAuthentication"]
  end
  subgraph Negocio["Lambdas de negocio (Node.js 20 + shared/)"]
    Users["users<br/>perfil, WhatsApp, Case_Token"]
    Cases["cases<br/>CRUD, estado, historial,<br/>multimedia, portal público"]
    Sight["sightings<br/>avistamientos + comparación facial"]
    Poster["poster<br/>cartel PNG con QR"]
    Report["report<br/>PDF de ficha + avistamientos"]
    Jasper["jasper-renderer (Java 17)<br/>JasperReports"]
    Pub["publisher<br/>publicación por canal + reintento"]
    Notif["notifier<br/>email y WhatsApp"]
    Admin["admin<br/>usuarios, estadísticas,<br/>contenido del sitio, monitor de sync"]
    Info["info-content<br/>contactos de emergencia y<br/>configuración públicos"]
  end
  subgraph Datos["Datos en AWS"]
    DDB[("DynamoDB (8 tablas)<br/>cases, history, sightings,<br/>users, verifications (TTL),<br/>activity, phone-claims, site-content")]
    S3[("S3 Media_Bucket privado<br/>fotos, evidencia, carteles, PDF")]
  end
  subgraph IA["IA y mensajería"]
    Rek["Rekognition<br/>IndexFaces / CompareFaces"]
    SES["Amazon SES"]
  end
  subgraph Externos["Servicios externos"]
    Kapso["Kapso (WhatsApp)"]
    FB["Facebook Graph API"]
    TT["TikTok Content Posting API<br/>(retirado de esta etapa)"]
    Tiles["Proveedor de teselas del mapa<br/>(TILE_URL_*)"]
  end
  subgraph Sync["Sincronización a Oracle (opcional)"]
    Streams["DynamoDB Streams<br/>cases, sightings, history<br/>NEW_AND_OLD_IMAGES"]
    Repl["replicator Lambda<br/>concurrencia reservada"]
    Back["backfiller Lambda<br/>carga inicial"]
    Recon["reconciler Lambda<br/>diff + repair"]
    DLQ[("SQS DLQ<br/>sin PII")]
    Wallet[("S3 Wallet_Bucket<br/>versionado, solo TLS")]
    Secrets["Secrets Manager<br/>wallet-password, app-credentials"]
    CW["CloudWatch<br/>métricas EMF + alarmas"]
    SNS["SNS sync-alarms"]
    Sched["EventBridge Scheduler"]
    ADB[("Oracle Autonomous DB<br/>esquema BELENSTAR<br/>vistas V_* y VR_* (mTLS)")]
  end
  Flutter -->|"HTTPS (descarga del sitio)"| CF
  CF -->|"OAC"| S3Web
  Flutter -->|"HTTPS + JWT"| APIGW
  Flutter -->|"login/registro"| Cognito
  Flutter -->|"PUT/GET presigned URL"| S3
  Flutter -->|"teselas"| Tiles
  Cognito -->|triggers| AuthTrg
  AuthTrg --> DDB
  APIGW -->|"valida JWT"| Cognito
  APIGW --> Users
  APIGW --> Cases
  APIGW --> Sight
  APIGW --> Poster
  APIGW --> Report
  APIGW --> Pub
  APIGW --> Admin
  APIGW --> Info
  Users --> DDB
  Users -->|"código OTP"| Kapso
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
  Report -->|"invoke síncrono"| Jasper
  Pub -->|"invoke síncrono"| Poster
  Pub --> DDB
  Pub --> FB
  Pub --> TT
  Pub --> Kapso
  Notif --> SES
  Notif --> Kapso
  Notif --> DDB
  Admin --> DDB
  Admin -->|"AdminDisable/Enable/GlobalSignOut,<br/>ListUsersInGroup"| Cognito
  Admin -->|"solo lectura, si OracleSyncEnabled"| ADB
  Info -->|"Query por pk"| DDB
  DDB --> Streams
  Streams -->|"ESM lotes, ReportBatchItemFailures"| Repl
  Repl -->|"errores permanentes"| DLQ
  Repl -->|"lee wallet"| Wallet
  Repl -->|"credenciales"| Secrets
  Repl -->|"MERGE condicional por LAST_SEQ"| ADB
  Repl --> CW
  Back -->|"Scan"| DDB
  Back --> ADB
  Recon -->|"Scan + DOC_HASH"| DDB
  Recon --> ADB
  Sched -->|"periódico"| Recon
  CW --> SNS
  Repl -->|"REPLAY_DLQ"| DLQ
```

Líneas sólidas son llamadas síncronas. Líneas punteadas son invocaciones asíncronas (`InvocationType: Event`). No hay colas en el flujo de negocio. La única cola es la DLQ de la sincronización.

Notas:
- El frontend se sirve desde un bucket S3 privado detrás de CloudFront con OAC. Amplify no se usa.
- DynamoDB es la fuente de verdad. La réplica a Oracle es opcional (`OracleSyncEnabled`). Cuando está activa, `admin` consulta Oracle solo para las rutas `/admin/sync/*`. Si está desactivada, esas rutas responden 503 `SYNC_DISABLED`.
- TikTok está retirado de esta etapa: no se implementa su publicación. El código del `publisher` conserva el canal y responde `not_configured` si no hay `TIKTOK_ACCESS_TOKEN`.
- Los datos de `site-content` (contactos de emergencia, configuración y fuentes) se cargan con `install/seed-site-content.ps1` cuando la tabla está vacía. `info-content` solo hace `Query` por `pk`, nunca `Scan`.

## 2. Cliente Flutter: qué hace y con qué habla

```mermaid
flowchart LR
  subgraph Flutter["Flutter Web"]
    Portal["Portal público<br/>casos activos por cercanía y país"]
    Info["Información pública:<br/>contactos de emergencia, guía,<br/>FAQ, cómo funciona, fuentes"]
    Auth["Registro / Login"]
    Onb["Onboarding:<br/>perfil + verificar WhatsApp"]
    Den["Denunciante:<br/>crear/editar caso, cartel, PDF,<br/>publicar y reintentar"]
    Rep["Reportador:<br/>ver casos, reportar avistamiento"]
    Pol["Policía:<br/>ver casos, cambiar estado"]
    Adm["Administrador:<br/>usuarios, estadísticas,<br/>contenido del sitio, monitor de sync"]
  end
  Portal -->|"GET /public/cases (sin auth)"| API[API Gateway]
  Info -->|"GET /public/info-content (sin auth)"| API
  Auth -->|"Cognito (email + contraseña)"| Cog[Cognito]
  Onb -->|"/users/me, /users/me/whatsapp/*"| API
  Den -->|"/cases*, /cases/verification/*, publish"| API
  Rep -->|"/cases, /cases/{id}/sightings"| API
  Pol -->|"PUT /cases/{id}/status"| API
  Adm -->|"/admin/*"| API
  Den -->|"PUT archivo"| S3[(S3 URL prefirmada)]
  Rep -->|"PUT evidencia"| S3
```

Estructura del cliente: `lib/features/<feature>/{bloc,data,presentation}` (`admin`, `auth`, `case_form`, `case_map`, `cases`, `home`, `info`, `media`, `onboarding`, `portal`, `profile`, `publish`, `settings`, `sightings`), código transversal en `lib/core/` y cableado en `lib/app_wiring/`. Estado con `flutter_bloc`, navegación con `go_router`, HTTP con `dio` y mapas con `flutter_map`. Los textos viven en `lib/l10n/app_es.arb` y `app_en.arb`. La configuración (API, Cognito, `TILE_*`) entra por `--dart-define`.

Reglas que el cliente debe respetar:
- Orden de comprobación del backend: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permisos de grupo y propiedad.
- Solo cuatro rutas funcionan sin WhatsApp verificado: `GET/PUT /users/me` y `POST /users/me/whatsapp/code|verify`.
- Para crear un caso, el Denunciante pide y confirma un código nuevo (`/cases/verification/request` y `/confirm`). La confirmación devuelve un `caseToken` de un solo uso (10 minutos) que `POST /cases` consume.
- Los archivos se suben directo a S3 con URL prefirmada (`media-upload-url`) y luego se confirman (`POST /cases/{id}/media`).
- Los PDF y carteles aceptan el parámetro `lang` (`es` o `en`), según `design/report-contract.md`.

## 3. Mapa de rutas por Lambda

| Lambda | Rutas |
|---|---|
| `cases` | `POST/GET /cases`, `GET/PUT /cases/{caseId}`, `PUT /cases/{caseId}/status`, `GET /cases/{caseId}/history`, `POST /cases/{caseId}/media-upload-url`, `POST/GET/DELETE /cases/{caseId}/media`, `GET /public/cases` (sin auth) |
| `users` | `GET/PUT /users/me`, `POST /users/me/whatsapp/code`, `POST /users/me/whatsapp/verify`, `POST /cases/verification/request`, `POST /cases/verification/confirm` |
| `sightings` | `POST/GET /cases/{caseId}/sightings`, `POST /sightings/media-upload-url` |
| `poster` | `GET /cases/{caseId}/poster` |
| `report` | `GET /cases/{caseId}/report` |
| `publisher` | `POST /cases/{caseId}/publish`, `POST /cases/{caseId}/publish/{channel}/retry` |
| `info-content` | `GET /public/info-content` (sin auth, `Cache-Control` público de 5 minutos) |
| `admin` | `GET /admin/users`, `PUT /admin/users/{userSub}/status`, `GET /admin/users/{userSub}/stats`, `GET /admin/stats`, `GET /admin/sync/status`, `GET /admin/sync/cases`, `GET /admin/sync/errors`, `GET /admin/info-content`, `PUT/DELETE /admin/info-content/contacts/{countryCode}/{contactId}`, `PUT /admin/info-content/config` |

## 4. Flujo: crear un caso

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
  G->>U: evento + claims
  U->>D: guarda código (HMAC) en verifications
  U->>K: envía código por WhatsApp
  F->>G: POST /cases/verification/confirm (código)
  U->>D: valida código, genera caseToken (hash)
  U-->>F: caseToken
  F->>G: POST /cases/{caseId}/media-upload-url
  G->>C: solicita URL
  C-->>F: URL prefirmada
  F->>S: PUT foto
  F->>G: POST /cases (caseToken + datos)
  G->>C: evento
  C->>D: Transact: Put case + consume caseToken
  F->>G: POST /cases/{id}/media (confirmar)
  C->>S: HeadObject
  C->>R: IndexFaces
  C-->>F: 201 caso creado
  C-)N: async: CASE_CREATED
  C-)P: async: publicar (si AUTO_PUBLISH)
  P->>P: invoke síncrono poster (cartel)
  P->>P: publica por canal (Facebook, WhatsApp)
```

El cambio de estado (`PUT /cases/{caseId}/status`) registra una entrada en `history` y avisa al `notifier` con `STATUS_CHANGED`.

## 5. Flujo: publicación en redes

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
  G->>P: evento (solo Case_Owner)
  P->>Po: invoke síncrono (cartel con lang)
  Po-->>P: URL del cartel
  par por canal, límite de 30 s
    P->>FB: POST /{FB_PAGE_ID}/photos
  and
    P->>K: envío a WHATSAPP_BROADCAST_TO
  end
  P->>D: guarda publishResults.{canal}
  P-->>F: resultado por canal (success / failed / not_configured)
  F->>G: POST /cases/{id}/publish/{canal}/retry
```

Estados por canal:
- `success`: el canal aceptó la publicación.
- `failed`: error o tiempo de espera de 30 s. Se puede reintentar con la ruta `retry`.
- `not_configured`: falta configuración. Para Facebook, faltan `FB_PAGE_ID` o `FB_PAGE_TOKEN` en el entorno de `publisher`. Para WhatsApp, falta `WHATSAPP_BROADCAST_TO`.

`deploy.ps1` toma `FB_PAGE_ID` y `FB_PAGE_TOKEN` por parámetro (`-FbPageId`, `-FbPageToken`), variable de entorno o solicitud. El entorno de la Lambda se reemplaza completo en cada despliegue, así que el paso 8 lee los valores actuales de `publisher` en memoria y los conserva si no se proporcionan de nuevo. Si alguno queda vacío, emite una advertencia con el nombre de la variable, sin mostrar valores.

## 6. Flujo: avistamiento con validación facial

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
  S-->>F: URL prefirmada
  F->>B: PUT foto de evidencia
  F->>G: POST /cases/{id}/sightings
  S->>B: HeadObject
  S->>R: CompareFaces contra la foto del caso
  S->>D: Put sighting (likelyMatch según MATCH_THRESHOLD)
  S-)N: async: aviso al denunciante (email + WhatsApp)
  S-->>F: 201
```

## 7. Sincronización DynamoDB → Oracle

```mermaid
flowchart LR
  T["Tablas cases / sightings / history"] -->|"Streams"| ESM["Event Source Mapping<br/>BatchSize, ventana,<br/>OnFailure → DLQ"]
  ESM --> Repl["replicator"]
  Repl --> X["transform.toRows<br/>(sin caseToken, codeHash, tokenHash)"]
  X -->|"PermanentDataError"| DLQ[("DLQ sin PII")]
  X --> A["apply.applyBatch<br/>MERGE ... WHERE t.LAST_SEQ < s.LAST_SEQ"]
  A -->|"PERMANENT_DB"| One["applyOne por registro"]
  One -->|"fallo"| DLQ
  A -->|"TRANSIENT / AUTH"| Retry["batchItemFailures<br/>(el stream reintenta)"]
  A --> Ora[("Oracle BELENSTAR<br/>CASES, SIGHTINGS, CASE_HISTORY,<br/>CASE_MEDIA, CASE_PUBLISH_RESULTS,<br/>SIGHTING_MEDIA, SYNC_CONTROL,<br/>SYNC_ERROR_LOG")]
  Ora --> V["Vistas V_* (internas)<br/>y VR_* enmascaradas → BELENSTAR_READER"]
  Repl --> M["Métricas EMF<br/>RecordsApplied, ReplicationLagSeconds,<br/>AuthFailures..."]
  M --> Al["Alarmas: IteratorAge, DLQ, Errors,<br/>AuthFailures → SNS"]
  Ora -->|"consultas de solo lectura"| Adm["admin: /admin/sync/*"]
```

Piezas de apoyo:
- `backfiller`: recorre cada tabla (`cases`, `sightings`, `history`) con `Scan` y aplica con `seq = 0` (carga inicial al desplegar).
- `reconciler`: compara `DOC_HASH` entre DynamoDB y Oracle. Con `repair` corrige faltantes y diferencias en modo FORCE y marca huérfanos como tombstone.
- `replicator` acepta `REPLAY_DLQ` (reprocesa la DLQ) y `QUERY_PROBE` (lectura para validación).
- `admin` expone el estado, los casos replicados y los errores de sincronización (`/admin/sync/*`) con consultas de solo lectura y tiempo límite. Responde 503 si la réplica está desactivada o Oracle no está disponible, 504 si la consulta excede el tiempo y 502 si falla.
- La conexión usa mTLS con el Wallet (S3) y credenciales de Secrets Manager. El instalador crea el usuario `BELENSTAR` como `ADMIN` y ejecuta el DDL como `BELENSTAR`.
- El DDL está numerado en `database/oracle/` (`001_schema.sql`, `002_indexes.sql`, `003_views.sql`, `004_reader_grants.sql`, `900_purge.sql`).

## 8. Despliegue

```mermaid
flowchart LR
  Cfg["install/config.ps1<br/>(sin secretos)"] --> Dep["deploy.ps1"]
  Sec["Parámetros, variables de entorno<br/>o solicitud oculta<br/>(secretos y datos personales)"] --> Dep
  Dep --> Aws["AWS CLI: S3, DynamoDB, Rekognition,<br/>Cognito, IAM, Lambdas, API Gateway (OpenAPI)"]
  Dep --> Seed["seed-site-content.ps1<br/>(si site-content está vacía)"]
  Dep -->|"si OracleSyncEnabled"| OI["oracle-install.ps1 → oracle-install.js"]
  OI --> ADB[("Oracle ADB")]
  Dep --> Sync["Streams, ESM, wallet bucket, secretos, DLQ,<br/>SNS, alarmas, backfill, Scheduler"]
  Web["deploy-web.ps1"] -->|"flutter build web + --dart-define,<br/>sync a S3, invalidación /*"| CF["S3 web + CloudFront (OAC)"]
  Val["validate.ps1"] -->|"pruebas de contrato y extremo a extremo"| Aws
  Des["destroy.ps1"] -->|"elimina recursos AWS (no toca Oracle)"| Aws
```

Pasos de `deploy.ps1`: 1 cuenta de AWS, 2 S3, 3 DynamoDB (8 tablas, con carga de `site-content` si está vacía), 4 Rekognition, 5 Cognito, 6 IAM (un rol por Lambda), 7 empaquetado, 8 Lambdas (con sus variables de entorno), 9 triggers de Cognito y 10 API Gateway. Con Oracle activo se añaden Streams, instalación del esquema, wallet bucket, secretos y DLQ antes del paso 4, y ESM, SNS, alarmas, backfill y Scheduler después del paso 8.

`deploy-web.ps1` compila Flutter Web con `--dart-define` (API, Cognito, `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION`) y lo publica en el bucket web. Los archivos con hash llevan `Cache-Control: immutable`. `index.html` y `flutter_bootstrap.js` llevan `no-cache`. La clave de teselas es un secreto: se pasa por variable de entorno o solicitud oculta.

La política de mínimo privilegio de las Lambdas está en `install/iam-policy.json` y `install/trust-policy.json`. Los permisos de quien ejecuta `deploy.ps1` (por ejemplo `lambda:GetFunctionConfiguration`) se describen en `INSTALL.md`.
