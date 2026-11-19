# Arquitectura detallada: Belen Star (personas desaparecidas)

Este documento describe todos los componentes, desde el cliente Flutter hasta la réplica en Oracle. Los diagramas usan Mermaid.

## 1. Vista general

```mermaid
flowchart TB
  subgraph Cliente["Cliente"]
    Flutter["Flutter Web responsivo<br/>(portal público + app autenticada)"]
  end

  subgraph Edge["Entrada"]
    APIGW["API Gateway REST<br/>25 rutas (routes.json → OpenAPI)<br/>Authorizer Cognito en rutas auth:true<br/>GET /public/cases sin auth"]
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
    Jasper["jasper_renderer (Java)<br/>JasperReports"]
    Pub["publisher<br/>publicación por canal + reintento"]
    Notif["notifier<br/>email y WhatsApp"]
    Admin["admin<br/>usuarios y estadísticas"]
  end

  subgraph Datos["Datos en AWS"]
    DDB[("DynamoDB<br/>cases, history, sightings,<br/>users, verifications (TTL),<br/>activity, phone-claims")]
    S3[("S3 Media_Bucket privado<br/>fotos, evidencia, carteles")]
  end

  subgraph IA["IA y mensajería"]
    Rek["Rekognition<br/>IndexFaces / CompareFaces"]
    SES["Amazon SES"]
  end

  subgraph Externos["Servicios externos"]
    Kapso["Kapso (WhatsApp)"]
    FB["Facebook Graph API"]
    TT["TikTok Content Posting API"]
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

  Flutter -->|"HTTPS + JWT"| APIGW
  Flutter -->|"login/registro"| Cognito
  Flutter -->|"PUT/GET presigned URL"| S3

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

  Users --> DDB
  Users -->|"código OTP"| Kapso
  Cases --> DDB
  Cases --> S3
  Cases -->|IndexFaces| Rek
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
  Admin --> DDB
  Admin -->|"AdminDisable/Enable/GlobalSignOut"| Cognito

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

## 2. Cliente Flutter: qué hace y con qué habla

```mermaid
flowchart LR
  subgraph Flutter["Flutter Web"]
    Portal["Portal público<br/>casos activos por cercanía"]
    Auth["Registro / Login"]
    Onb["Onboarding:<br/>perfil + verificar WhatsApp"]
    Den["Denunciante:<br/>crear/editar caso, cartel, PDF,<br/>publicar y reintentar"]
    Rep["Reportador:<br/>ver casos, reportar avistamiento"]
    Pol["Policía:<br/>ver casos, cambiar estado"]
    Adm["Administrador:<br/>usuarios y estadísticas"]
  end
  Portal -->|"GET /public/cases (sin auth)"| API[API Gateway]
  Auth -->|"Cognito (email + contraseña)"| Cog[Cognito]
  Onb -->|"/users/me, /users/me/whatsapp/*"| API
  Den -->|"/cases*, /cases/verification/*, publish"| API
  Rep -->|"/cases, /cases/{id}/sightings"| API
  Pol -->|"PUT /cases/{id}/status"| API
  Adm -->|"/admin/*"| API
  Den -->|"PUT archivo"| S3[(S3 URL prefirmada)]
  Rep -->|"PUT evidencia"| S3
```

Reglas que el cliente debe respetar:
- Orden de comprobación del backend: 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permisos de grupo y propiedad.
- Solo cuatro rutas funcionan sin WhatsApp verificado: `GET/PUT /users/me` y `POST /users/me/whatsapp/code|verify`.
- Para crear un caso, el Denunciante pide y confirma un código nuevo (`/cases/verification/request` y `/confirm`). La confirmación devuelve un `caseToken` de un solo uso (10 minutos) que `POST /cases` consume.
- Los archivos se suben directo a S3 con URL prefirmada (`media-upload-url`) y luego se confirman (`POST /cases/{id}/media`).

## 3. Flujo: crear un caso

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
  C-)N: async: notificar
  C-)P: async: publicar (si AUTO_PUBLISH)
  P->>P: invoke poster, publica en Facebook y TikTok
```

## 4. Flujo: avistamiento con validación facial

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
  S->>D: Put sighting (likelyMatch según umbral)
  S-)N: async: aviso al denunciante (email + WhatsApp)
  S-->>F: 201
```

## 5. Sincronización DynamoDB → Oracle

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
```

Piezas de apoyo:
- `backfiller`: recorre cada tabla con `Scan` y aplica con `seq = 0` (carga inicial al desplegar).
- `reconciler`: compara `DOC_HASH` entre DynamoDB y Oracle. Con `repair` corrige faltantes y diferencias en modo FORCE y marca huérfanos como tombstone.
- `replicator` acepta `REPLAY_DLQ` (reprocesa la DLQ) y `QUERY_PROBE` (lectura para validación).
- La conexión usa mTLS con el Wallet (S3) y credenciales de Secrets Manager. El instalador crea el usuario `BELENSTAR` como `ADMIN` y ejecuta el DDL como `BELENSTAR`.

## 6. Despliegue

```mermaid
flowchart LR
  Cfg["install/config.ps1"] --> Dep["deploy.ps1"]
  Dep --> Aws["AWS CLI: S3, DynamoDB, Cognito, IAM,<br/>Lambdas, API Gateway (OpenAPI)"]
  Dep -->|"si OracleSyncEnabled"| OI["oracle-install.ps1 → oracle-install.js"]
  OI --> ADB[("Oracle ADB")]
  Dep --> Sync["Wallet bucket, secretos, DLQ,<br/>ESM, alarmas, backfill, Scheduler"]
  Val["validate.ps1"] -->|"pruebas de contrato y extremo a extremo"| Aws
  Des["destroy.ps1"] -->|"elimina recursos AWS (no toca Oracle)"| Aws
```