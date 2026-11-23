# Documento de Diseño: Sincronización DynamoDB → Oracle Autonomous Database

## Overview

Este diseño replica de forma asíncrona las tablas `cases`, `sightings` e `history` de DynamoDB (prefijo `belen-star`) hacia Oracle Autonomous Database 26ai Free (Transaction Processing). Oracle sirve como respaldo y como medio de consulta SQL. No se modifica el código de `lambdas/cases` ni de `lambdas/sightings`.

### Hallazgos de la revisión del código existente

| Área | Convención observada | Consecuencia en el diseño |
|---|---|---|
| `lambdas/<fn>/index.js` + `lambdas/shared/*.js` | `deploy.ps1` copia `lambdas/<fn>` y `lambdas/shared` al paquete y reescribe `require('../shared/` a `require('./shared/` solo en `index.js`. | Las Lambdas nuevas (`replicator`, `backfiller`, `reconciler`) siguen esa estructura. La lógica compartida y pura vive en `lambdas/shared/oracleSync/` y se importa con rutas relativas internas (`./`). |
| `lambdas/shared/db.js` | Nombres de tabla desde `TABLE_CASES`, `TABLE_HISTORY`, `TABLE_SIGHTINGS`. `deploy.ps1` ya inyecta esas variables en todas las Lambdas (`$common`). | Las funciones nuevas reutilizan las mismas variables. |
| `lambdas/shared/log.js` | `safeLog(msg, data)` redacta claves con `token`, `hash`, `code`, `password`, correo y teléfono. | Todos los registros usan `safeLog`. Las métricas usan EMF (línea JSON cruda por `console.log`) para no depender de `PutMetricData`. |
| `database/*.table.json` | Marcador `__PREFIX__`, `PAY_PER_REQUEST`, SSE habilitado, etiqueta `app`. `install/lib/prefix.js` sustituye el marcador. | Se agrega `StreamSpecification` a `cases`, `sightings` y `history`. Los scripts SQL de Oracle usan el mismo marcador cuando necesitan el prefijo. |
| `install/deploy.ps1` | Pasos numerados con `Step`, helpers `Aws`/`AwsTry`, validación local antes de llamar a AWS, `.outputs.json`, un rol IAM por Lambda desde `iam-policy.json`, empaquetado con `npm install --omit=dev --os=linux --cpu=x64` y `tar`. | Se añade un bloque condicional "Sincronización Oracle" que reutiliza esos helpers y se omite si `$OracleSyncEnabled` no es `'true'`. |
| `tests/*.test.js` + `package.json` | Marco `node:test` (`npm test`), `fast-check` ya está en `devDependencies`. | Las pruebas nuevas usan `node:test` y `fast-check`; no se agrega otro marco. |
| `case` en DynamoDB | Documento anidado `person`, `physical`, `disappearance{lastSeenAt, location{lat,lon,address}, clothing, circumstances}`, `medical`, `legal{policeReportStatus, officialCaseNumber}`, `complainant{fullName, phone, email}`, `media{mainPhotoKey, secondaryKeys[]}`, `publishResults{canal → {status, ...}}`, más `caseId`, `ownerSub`, `status`, `createdAt`, `updatedAt` y banderas derivadas. | Define las columnas de `CASES` y las tablas hijas. |
| `sighting` en DynamoDB | `sightingId`, `caseId`, `reporterSub`, `createdAt`, `location`, `description`, `seenAt`, `reporter{email,phone,name}`, `mediaKeys[]`, `matchScore`, `matchDetails`, `matchThreshold`, `likelyMatch`. | Define `SIGHTINGS` y `SIGHTING_MEDIA`. |
| `history` en DynamoDB | `caseId` + `ts`, con `type`, `by`, `toStatus`, `changedFields`, `note`. | Define `CASE_HISTORY`. |
| Secretos | `cases` nunca almacena `caseToken`; `verifications` contiene `tokenHash`/`codeHash` (tabla fuera de alcance). | `caseToken`, `codeHash` y `tokenHash` se excluyen por lista de denegación como defensa en profundidad. |

### Investigación técnica y decisiones derivadas

- **`node-oracledb` en modo thin con Wallet.** El modo thin acepta `configDir` (directorio con `tnsnames.ora`), `walletLocation` (directorio con `ewallet.pem`) y `walletPassword`. No requiere Instant Client, por lo que cabe en el paquete Lambda. Fuente: [documentación de node-oracledb sobre conexiones mTLS](https://node-oracledb.readthedocs.io/en/latest/user_guide/connection_handling.html) y [guía de Oracle para ADB con node-oracledb](https://docs.oracle.com/en/cloud/paas/autonomous-database/serverless/adbsb/connect-node-oracledb.html).
- **Tipo `JSON` nativo.** En modo thin, `node-oracledb` 6.x puede enlazar objetos JavaScript a `DB_TYPE_JSON` contra Oracle 21c o superior. ADB 26ai lo cumple. Se usa `RAW_DOC JSON`.
- **`SequenceNumber` de DynamoDB Streams.** Es un número decimal de hasta 40 dígitos, mayor que `Number.MAX_SAFE_INTEGER`. Se trata como cadena en JavaScript, se enlaza como cadena y se almacena en `NUMBER(38,0)`. Oracle limita la precisión de `NUMBER` a 38 dígitos; un `SequenceNumber` de DynamoDB suele tener unos 21 dígitos pero puede llegar a 40, y un valor de más de 38 dígitos provoca `ORA-01438` (clasificado `PERMANENT_DB`, va a la DLQ). La comparación `<` ocurre en SQL y no en JavaScript. Para pruebas en JavaScript se compara con `BigInt`.
- **Reintentos de DynamoDB Streams.** Con `ReportBatchItemFailures`, el valor devuelto en `batchItemFailures[].itemIdentifier` es el `SequenceNumber` del primer registro fallido y Lambda reintenta desde ese punto. Fuente: [Lambda con DynamoDB Streams, informes de fallos parciales](https://docs.aws.amazon.com/lambda/latest/dg/services-ddb-batchfailurereporting.html).
- **Destino `OnFailure` de DynamoDB Streams.** Solo envía metadatos del lote (`DDBStreamBatchInfo`: `shardId`, `startSequenceNumber`, `endSequenceNumber`, `streamArn`), nunca el contenido. Esto es coherente con el requisito de no enviar PII a la DLQ.
- **Oracle 23ai/26ai admite `CREATE TABLE IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS` y `CREATE OR REPLACE VIEW`.** Los scripts SQL son idempotentes sin bloques PL/SQL de manejo de excepciones, salvo en la creación de usuarios.
- **Métrica `IteratorAge`.** Es una métrica de la función Lambda (`AWS/Lambda`, dimensión `FunctionName`), no del Event_Source_Mapping. La alarma del Requerimiento 13.3 se define sobre la función Replicator.

### Decisiones de diseño y justificación

1. **Una Lambda por rol** (`replicator`, `backfiller`, `reconciler`), cada una con su rol IAM mínimo, igual que el resto del proyecto. El código común (transformación, SQL, conexión) se comparte en `lambdas/shared/oracleSync/`.
2. **Transformación pura separada de la E/S.** `transform.js` no importa AWS ni `oracledb`. Esto permite pruebas basadas en propiedades sin red.
3. **Orden y convergencia por `LAST_SEQ` en SQL.** Un único `MERGE` con `WHERE t.LAST_SEQ < s.LAST_SEQ` en la rama `UPDATE`. La fila hija se reemplaza solo si el `MERGE` modificó la fila principal (`rowsAffected > 0`).
4. **Ruta rápida por lote y ruta lenta por registro.** Cada lote se aplica en una transacción. Si falla por un error permanente de base de datos (por ejemplo `ORA-12899`), se hace `ROLLBACK` y se reaplican los registros uno por uno, aislando el registro defectuoso hacia la DLQ. Un error transitorio devuelve el lote completo a DynamoDB Streams.
5. **`DOC_HASH` calculado al escribir.** El Reconciler compara `SHA-256` del documento normalizado en DynamoDB con `DOC_HASH` en Oracle, sin releer ni canonicalizar `RAW_DOC` de todas las filas. Esto concreta el Requerimiento 12.2.
6. **Datos de `history` con las mismas columnas de control** (`LAST_SEQ`, `IS_DELETED`, `DELETED_AT`) que `CASES` y `SIGHTINGS`, para usar un único `MERGE` genérico. Es un superconjunto de lo pedido en el Requerimiento 5.4.
7. **Vistas enmascaradas `VR_*` para el lector.** El usuario `BELENSTAR_READER` recibe `SELECT` solo sobre vistas `VR_*` que enmascaran teléfono, correo y datos médicos (Requerimiento 14.7, opción "vistas de enmascaramiento"). No se usa Data Redaction porque no está garantizado en la edición Free.
8. **Esquema fijo `BELENSTAR` creado por un script local, no por una Lambda.** El aprovisionamiento de Oracle (antes la acción `INIT_SCHEMA` de la Replicator) pasa a `install/oracle-install.ps1` (Requerimiento 17). Se ejecuta en la máquina del operador, por lo que el usuario `ADMIN` y las contraseñas nunca llegan a AWS (ni a Lambda, ni a Secrets Manager con el usuario administrador, ni a variables de entorno; Requerimiento 14.3). La Replicator pierde la acción `INIT_SCHEMA` y su paquete ya no incluye los scripts SQL.
9. **`ADMIN` solo crea usuarios y otorga privilegios; el DDL lo ejecuta `BELENSTAR`.** El script abre una conexión como `ADMIN` para `CREATE USER`, `ALTER USER` y `GRANT`, la cierra, y abre una segunda conexión como `BELENSTAR` para ejecutar `database/oracle/*.sql`. Así el propietario de todos los objetos es `BELENSTAR` por construcción, sin `ALTER SESSION SET CURRENT_SCHEMA` y sin prefijo de propietario en los scripts (Requerimientos 5.15 a 5.17, 17.7, 17.13).
10. **La contraseña del esquema es un argumento, nunca un archivo.** `-SchemaPassword` es la única fuente. El script PowerShell la convierte a `SecureString`, la valida antes de conectarse y la entrega al ayudante Node por la entrada estándar (no por línea de comandos, que es visible en la lista de procesos, ni por variable de entorno ni por archivo). Todo texto que sale del ayudante pasa por una función de redacción.
11. **Ayudante Node para hablar con Oracle.** PowerShell no tiene un cliente Oracle nativo en el repositorio. Se reutiliza `node-oracledb` en modo thin (la misma tecnología de la Replicator, sin Instant Client) mediante `install/lib/oracle-install.js`; `install/oracle-install.ps1` orquesta, valida y gestiona el Wallet temporal. La lógica de decisión (política de contraseña, redacción, verificación de propiedad) vive en módulos puros para poder probarla sin red.

### Riesgo señalado: reintentos finitos frente a indisponibilidad de Oracle

El Requerimiento 4.3 fija `MaximumRetryAttempts = 5`. Los reintentos de Lambda sobre un shard usan espera creciente (hasta unos 5 minutos), por lo que una caída de Oracle de unos 30 minutos agota los reintentos y el lote pasa a la DLQ como metadatos. Los datos no se pierden en DynamoDB, pero Oracle queda desactualizado hasta ejecutar la reproducción de la DLQ o el Reconciler con `repair`. Esto contradice parcialmente el Requerimiento 15.3. El diseño mantiene los valores solicitados, los expone como `$SyncMaxRetryAttempts` (el valor `-1` significa reintentos infinitos dentro de la retención de 24 h) y documenta la alternativa. El Requerimiento 15.4 cubre la recuperación.

## Architecture

```mermaid
flowchart LR
  subgraph AWS["Cuenta AWS (sin VPC)"]
    API[lambdas/cases y sightings] -->|Put/Update/Delete/TransactWrite| DDB[(DynamoDB cases, sightings, history)]
    DDB -->|Streams NEW_AND_OLD_IMAGES| ESM[Event Source Mappings x3]
    ESM -->|lotes de 100| REP[Lambda replicator]
    ESM -. OnFailure metadatos .-> DLQ[(SQS sync-dlq)]
    REP -->|registro permanente sin PII| DLQ
    REP -->|GetObject Wallet| S3W[(S3 wallet bucket)]
    REP -->|GetSecretValue| SM[Secrets Manager]
    BF[Lambda backfiller] -->|Scan| DDB
    RC[Lambda reconciler] -->|Scan| DDB
    SCH[EventBridge Scheduler] --> RC
    REP & BF & RC -->|EMF + safeLog| CW[CloudWatch Logs y métricas]
    CW --> AL[Alarmas] --> SNS[SNS sync-alarms]
  end
  REP & BF & RC -->|mTLS, node-oracledb thin, usuario BELENSTAR| ORA[(Oracle ADB 26ai Free<br/>esquema BELENSTAR)]
  OP[Operador / deploy.ps1] -->|backfill, replay| REP
  OP --> BF
  OP --> RC
  OP -->|invoca| INST[install/oracle-install.ps1]
  INST -->|mTLS: ADMIN solo CREATE/ALTER USER y GRANT; luego BELENSTAR ejecuta el DDL| ORA
```

El instalador se ejecuta fuera de AWS (máquina del operador). Las credenciales de `ADMIN` y las contraseñas de `BELENSTAR` y `BELENSTAR_READER` no se envían a ningún servicio de AWS; `deploy.ps1` solo las pasa en proceso al instalador y guarda en Secrets Manager únicamente las credenciales de `BELENSTAR` que usa la Replicator.

### Flujo del Oracle_Install_Script

```mermaid
flowchart TD
  A[Inicio: parámetros] --> B{¿-SchemaPassword presente?}
  B -- no --> X1[Salida 1: mensaje en español, sin conexión]
  B -- sí --> C[Convertir a SecureString y validar política 17.4]
  C -- inválida --> X1
  C -- válida --> D[Validar Wallet ZIP: ewallet.pem y tnsnames.ora]
  D -- falta --> X1
  D -- ok --> E[Extraer Wallet a directorio temporal 0700]
  E --> F[Conexión 1: ADMIN]
  F -- falla --> X2[Salida 2]
  F --> G{¿existe BELENSTAR?}
  G -- no --> H[CREATE USER BELENSTAR + cuota en DATA]
  G -- sí, con -ResetPassword --> I[ALTER USER BELENSTAR IDENTIFIED BY]
  G -- sí, sin -ResetPassword --> J[Conservar usuario y contraseña]
  H --> K[GRANT de 6 privilegios mínimos más GRANT DBA]
  I --> K
  J --> K
  K --> L[Crear o conservar BELENSTAR_READER con CREATE SESSION]
  L --> M[Cerrar conexión de ADMIN]
  M --> N[Conexión 2: BELENSTAR]
  N -- falla --> X2
  N --> O[Ejecutar database/oracle/*.sql en orden numérico]
  O -- error --> X3[Salida 3: nombre del script, sin credenciales]
  O --> P[Verificar propiedad con ALL_OBJECTS]
  P -- otro propietario o ausente --> X4[Salida 4]
  P --> Q[Borrar Wallet temporal y salir con 0]
```

### Flujo de un lote en la Replicator

```mermaid
sequenceDiagram
  participant S as DynamoDB Streams
  participant R as Replicator
  participant W as S3 + Secrets
  participant O as Oracle
  participant Q as DLQ
  S->>R: lote (hasta 100 registros)
  R->>R: transformar todos los registros (función pura)
  R->>Q: registros con error permanente de datos (sin imágenes)
  R->>W: (en frío) Wallet y secretos
  R->>O: conectar (reintentos 3x con backoff + jitter)
  R->>O: transacción: MERGE por registro + hijas
  alt todo aplicado
    R->>O: COMMIT y actualizar Sync_Control
    R-->>S: batchItemFailures = []
  else error transitorio
    R->>O: ROLLBACK
    R-->>S: batchItemFailures = [primer registro]
  else error permanente de BD
    R->>O: ROLLBACK, reaplicar uno por uno
    R->>Q: registro defectuoso
    R-->>S: batchItemFailures = [] (o solo los transitorios)
  end
```

### Estructura de archivos

```
lambdas/
  replicator/   index.js  package.json (oracledb, fflate, @aws-sdk/*)
  backfiller/   index.js  package.json
  reconciler/   index.js  package.json
  shared/oracleSync/
    transform.js    # pura: toRows(table, item), fromRawDoc(table, raw), sanitizeItem, docHash
    sequence.js     # pura: compareSeq (BigInt), orden de aplicación
    errors.js       # clasificación: transitorio | autenticación | permanente
    sql.js          # sentencias MERGE y de hijas (bind variables)
    wallet.js       # S3 -> /tmp, extracción segura, ETag
    connection.js   # pool de 1 conexión, reintentos, secretos
    apply.js        # aplicar registros (transacción por lote, ruta lenta)
    dlq.js          # mensajes de DLQ sin PII
    metrics.js      # EMF
database/oracle/
  001_schema.sql  002_indexes.sql  003_views.sql  004_reader_grants.sql  900_purge.sql  queries.example.sql
  # Sin prefijo de propietario ni CURRENT_SCHEMA: los ejecuta BELENSTAR. 900_purge.sql no entra en la instalación (manual).
install/
  oracle-install.ps1            # NUEVO (Requerimiento 17): orquestación, validación y Wallet temporal
  lib/oracle-install.js         # NUEVO: ayudante Node (node-oracledb thin): usuarios, DDL, verificación
  lib/password-policy.js        # NUEVO, puro: validatePassword, redact
  lib/ownership.js              # NUEVO, puro: verifyOwnership
  (cambios en deploy.ps1, destroy.ps1, validate.ps1, iam-policy.json, config.example.ps1)
tests/oracle-sync-*.test.js, tests/oracle-install-*.test.js
```

## Components and Interfaces

### 1. `transform.js` (puro)

```js
// table: 'cases' | 'sightings' | 'history'
toRows(table, item, { seq, eventAt, isDeleted }) -> {
  table, key: { caseId } | { sightingId } | { caseId, ts },
  main:   { /* columnas de la tabla principal, claves en MAYÚSCULAS */ },
  children: { CASE_MEDIA: [...], CASE_PUBLISH_RESULTS: [...], SIGHTING_MEDIA: [...] },
  rawDoc: object,       // item sanitizado (JSON puro)
  docHash: string       // SHA-256 hex del documento normalizado
}
fromRawDoc(rawDoc) -> object   // reconstruye el ítem sanitizado
sanitizeItem(item) -> object   // elimina claves secretas (caseToken, codeHash, tokenHash) en cualquier nivel
normalize(doc) -> string       // JSON con claves ordenadas, usado por docHash
```

Reglas:

- Entrada: ítem ya deserializado con `unmarshall` (`@aws-sdk/util-dynamodb`). Solo se admiten tipos `S`, `N`, `BOOL`, `NULL`, `L` y `M`, que son los que usan las Lambdas existentes. Los conjuntos y binarios se convierten a arreglo y base64 respectivamente y no participan en la propiedad de ida y vuelta.
- Falta de clave primaria (`caseId`, `sightingId`, o `caseId`+`ts`) lanza `PermanentDataError` (Requerimiento 11.7).
- Atributos opcionales ausentes producen `null`. Atributos desconocidos solo van a `rawDoc` (Requerimiento 11.6).
- Fechas ISO 8601 se convierten a `Date` UTC para columnas `TIMESTAMP WITH TIME ZONE`. Una fecha inválida en una columna obligatoria lanza `PermanentDataError`; en una opcional produce `null` y el valor original queda en `rawDoc`.
- Booleanos van como `'Y'`/`'N'` en columnas `CHAR(1)`. Los números se enlazan como cadena decimal para evitar pérdida de precisión.
- `docHash = sha256(normalize(sanitizeItem(item)))`.

### 2. `sequence.js` (puro)

```js
compareSeq(a, b) -> -1 | 0 | 1       // BigInt(a) vs BigInt(b)
shouldApply(storedSeq, incomingSeq)  // true si BigInt(stored) < BigInt(incoming); stored null => true
foldFinalState(events)               // modelo de referencia para pruebas: devuelve el evento con mayor seq
```

`shouldApply` modela en JavaScript la condición `t.LAST_SEQ < s.LAST_SEQ` del `MERGE`. La base de datos es la fuente de verdad; la función existe para pruebas y como modelo.

### 3. `errors.js`

```js
classify(err) -> 'TRANSIENT' | 'AUTH' | 'PERMANENT_DATA' | 'PERMANENT_DB'
```

| Clase | Ejemplos | Acción |
|---|---|---|
| `TRANSIENT` | `ORA-12170`, `ORA-12541`, `ORA-03113`, `ORA-03114`, `ORA-12514`, `NJS-040`, `NJS-500`, `ETIMEDOUT`, `ECONNRESET`, `ECONNREFUSED` | Reintentar conexión 3 veces (espera exponencial con jitter completo, base 200 ms, tope 2 s). Si persiste, devolver el lote. |
| `AUTH` | `ORA-01017`, `ORA-28000` (cuenta bloqueada) | Un solo reintento tras invalidar caché de Wallet y secretos. Luego métrica `AuthFailures`, registro y lote fallido. |
| `PERMANENT_DATA` | `PermanentDataError` de `transform.js` | Sync_Error_Log + DLQ; continuar. |
| `PERMANENT_DB` | `ORA-12899`, `ORA-01438`, `ORA-02290`, `ORA-01861`, `ORA-40441` | Ruta lenta por registro; el registro defectuoso va a Sync_Error_Log + DLQ. |
| Desconocido | cualquier otro | Se trata como `TRANSIENT` (falla segura: se conservan los registros en el stream). |

### 4. `wallet.js`

```js
ensureWallet({ s3, bucket, key }) -> { dir: '/tmp/wallet', etag }
```

- En frío: `HeadObject` para leer `ETag`; si `/tmp/wallet/.etag` coincide, se reutiliza. Si no, `GetObject`, se descomprime con `fflate` en memoria y se escriben **solo** `ewallet.pem` y `tnsnames.ora` (y `sqlnet.ora` si existe) en `/tmp/wallet` con modo `0600`, usando nombres base fijos. Esto evita el ataque de ruta (`zip-slip`) y no escribe la contraseña del Wallet en ningún archivo (Requerimiento 8.10).
- Si falta el objeto, el ZIP es inválido o no contiene `ewallet.pem` o `tnsnames.ora`, lanza `WalletError` con la causa. La Replicator devuelve todos los registros como fallidos (Requerimiento 8.9).
- `invalidateWallet()` borra la marca de ETag; se usa tras un error `AUTH` o de handshake TLS para forzar una descarga nueva.

### 5. `connection.js`

```js
getConnection() -> oracledb.Connection
closeIfNeeded()  // cierra si ORACLE_KEEP_CONNECTION === 'false'
```

- Secretos: `<prefijo>/oracle/wallet-password` (texto) y `<prefijo>/oracle/app-credentials` (JSON `{ "user": "...", "password": "..." }`). Se leen con `GetSecretValue` en frío y se guardan en memoria del proceso.
- Se crea un pool con `poolMin: 0`, `poolMax: 1`, `poolPingInterval` activo, y parámetros `configDir: '/tmp/wallet'`, `walletLocation: '/tmp/wallet'`, `walletPassword`, `connectString: ORACLE_SERVICE_NAME` (alias de `tnsnames.ora`, por defecto `<base>_low`).
- `oracledb.fetchAsString`/`autoCommit=false`. Todas las sentencias usan bind variables.
- Reintentos de conexión según `errors.classify`.
- La conexión se hace solo por mTLS: el alias del Wallet usa el protocolo `tcps`; no se admite ninguna cadena de conexión alternativa.

### 6. `apply.js`

```js
applyBatch(conn, rows[])           // transacción única, COMMIT al final
applyOne(conn, row)                // ruta lenta: una transacción por registro
applyRow(conn, row, { mode })      // mode: 'STREAM' (condicional) | 'FORCE' (reconciliación)
```

`applyRow`:

1. Ejecuta el `MERGE` de la tabla principal con `LAST_SEQ` como condición en `WHEN MATCHED ... WHERE t.LAST_SEQ < s.LAST_SEQ`.
2. Si `rowsAffected === 0` (registro antiguo o duplicado), omite las hijas y cuenta el registro como aplicado (`RecordsSkippedStale`).
3. Si el evento es `REMOVE`, marca como borradas las hijas: `UPDATE CASE_MEDIA SET IS_DELETED='Y', DELETED_AT=:ts WHERE CASE_ID=:id` (y lo mismo para `CASE_PUBLISH_RESULTS`).
4. Si es `INSERT` o `MODIFY`, ejecuta `DELETE` de las hijas del caso y `INSERT` con `executeMany` del conjunto nuevo, dentro de la misma transacción.

`MERGE` de `CASES` (resumen; las demás tablas siguen el mismo patrón):

```sql
MERGE INTO CASES t
USING (SELECT :case_id AS CASE_ID, TO_NUMBER(:seq) AS LAST_SEQ FROM dual) s
ON (t.CASE_ID = s.CASE_ID)
WHEN MATCHED THEN UPDATE SET
  t.STATUS = :status, t.OWNER_SUB = :owner_sub, /* ... resto de columnas ... */
  t.RAW_DOC = :raw_doc, t.DOC_HASH = :doc_hash,
  t.IS_DELETED = :is_deleted, t.DELETED_AT = :deleted_at,
  t.SOURCE_EVENT_AT = :event_at, t.SYNCED_AT = SYSTIMESTAMP,
  t.LAST_SEQ = s.LAST_SEQ
  WHERE t.LAST_SEQ < s.LAST_SEQ
WHEN NOT MATCHED THEN INSERT (CASE_ID, STATUS, /* ... */ LAST_SEQ)
  VALUES (s.CASE_ID, :status, /* ... */ s.LAST_SEQ)
```

En modo `FORCE` (solo Reconciler) se omite el `WHERE` y se usa `t.LAST_SEQ = GREATEST(t.LAST_SEQ, s.LAST_SEQ)`, de modo que la reparación nunca retrocede el número de secuencia.

Para `REMOVE`, la fila se construye con `OldImage` (o solo las claves si no existe), con `IS_DELETED='Y'` y `DELETED_AT` igual a `ApproximateCreationDateTime`. Un `INSERT`/`MODIFY` posterior con mayor secuencia fija `IS_DELETED='N'` y `DELETED_AT=NULL` porque el `UPDATE SET` los reescribe.

### 7. Handler de la Replicator (`lambdas/replicator/index.js`)

Entradas admitidas:

| Evento | Acción |
|---|---|
| `{ Records: [...] }` con `eventSource: 'aws:dynamodb'` | Replicación de un lote (flujo normal). |
| `{ action: 'REPLAY_DLQ', max?: 10 }` | Reproceso de la DLQ (Requerimiento 4.10). |
| `{ action: 'QUERY_PROBE', keys?, ownership?: true }` | Solo lectura, para `validate.ps1`: devuelve `IS_DELETED`, `STATUS` y `LAST_SEQ` de las claves, y con `ownership` el propietario (`ALL_TABLES.OWNER`) de las tablas del esquema. |

La acción `INIT_SCHEMA` de versiones anteriores del diseño se elimina: el aprovisionamiento lo hace `install/oracle-install.ps1` (componente 11). La Replicator no recibe ni conoce las credenciales de `ADMIN`.

Pasos del lote:

1. Determinar la tabla de origen por el nombre en `eventSourceARN` (`.../table/<nombre>/stream/...`) comparado con `TABLE_CASES`, `TABLE_SIGHTINGS` y `TABLE_HISTORY`. Un origen desconocido se descarta con `safeLog('record_discarded_unknown_table')` (Requerimiento 2.8).
2. Transformar cada registro (`unmarshall` de `NewImage`/`OldImage`, `toRows`). Los errores `PermanentDataError` se acumulan para la DLQ.
3. Conectar y abrir la transacción. Aplicar los registros en el orden recibido.
4. `COMMIT`, actualizar `Sync_Control` (con `MERGE`, `LAST_SEQ` por entidad con `GREATEST`) y emitir métricas.
5. Devolver `{ batchItemFailures }`.

`REPLAY_DLQ`:

- Lee hasta `max` mensajes. Los mensajes `type: 'RECORD'` (generados por la Replicator) contienen tabla, claves y `SequenceNumber`. Se vuelve a leer el ítem actual con `GetItem` y se aplica con ese `SequenceNumber` (si el ítem ya no existe, se aplica como `REMOVE`). Si Oracle ya tiene un número de secuencia mayor, la regla de idempotencia lo omite.
- Los mensajes `type: 'BATCH_INFO'` (generados por Lambda en `OnFailure`) se resuelven leyendo el rango del stream con `GetShardIterator(AT_SEQUENCE_NUMBER)` y `GetRecords` hasta `endSequenceNumber`. Si el rango ya expiró (más de 24 h) el mensaje se deja en la cola y se registra la recomendación de ejecutar el Reconciler con `repair`.
- Los mensajes aplicados se eliminan con `DeleteMessage`.

### 8. Backfiller (`lambdas/backfiller/index.js`)

Entrada: `{ table?: 'cases'|'sightings'|'history', startKey?: object, pagesPerSecond?: 25 }`. Salida: `{ table, done: boolean, lastEvaluatedKey, applied, nextTable }`.

- `Scan` paginado (`Limit: 100`). Cada ítem pasa por `toRows` con `seq = '0'` y se aplica con `applyBatch` (los 100 ítems de una página en una transacción).
- Control de ritmo: espera para no superar `pagesPerSecond` páginas por segundo.
- Si `context.getRemainingTimeInMillis() < 20000`, termina y devuelve `lastEvaluatedKey`. Registra el avance en `Sync_Control` (`BACKFILL_LAST_KEY`).
- Con `seq = '0'` y la regla `t.LAST_SEQ < s.LAST_SEQ`, una segunda ejecución no cambia filas con `LAST_SEQ > 0`. Las filas nuevas (sin evento de stream) quedan en `LAST_SEQ = 0` y una segunda carga las reescribe con el mismo contenido sin cambio observable, porque `0 < 0` es falso y el `MERGE` las omite.
- `deploy.ps1` invoca al Backfiller en un bucle por tabla hasta `done`, salvo `$OracleSkipBackfill = 'true'`.

### 9. Reconciler (`lambdas/reconciler/index.js`)

Entrada: `{ repair?: boolean, tables?: [...] }`.

1. Por tabla, `Scan` de DynamoDB y consulta ordenada en Oracle de `(clave, DOC_HASH, IS_DELETED)`. Se calcula `docHash(sanitizeItem(item))` para cada ítem de DynamoDB.
2. Compara conteos (ítems de DynamoDB frente a filas con `IS_DELETED='N'`).
3. Produce tres listas: `missing` (en DynamoDB, ausentes o con tombstone en Oracle), `different` (hash distinto) y `orphans` (sin tombstone en Oracle y ausentes en DynamoDB).
4. Con `repair=true`: `missing` y `different` se aplican con `toRows(..., seq='0')` en modo `FORCE`, sin retroceder `LAST_SEQ`; `orphans` se marcan con tombstone en modo `FORCE`.
5. Escribe el resultado en `Sync_Control` y emite métricas `ReconcileMissing`, `ReconcileDifferent`, `ReconcileOrphans`. El informe devuelto contiene únicamente claves e identificadores (sin PII).
6. Si `$OracleReconcileSchedule` está definido, `deploy.ps1` crea una regla de EventBridge Scheduler que invoca al Reconciler con `{ "repair": false }`.

### 10. Cambios en `install/`

| Archivo | Cambio |
|---|---|
| `config.example.ps1` | Variables del Requerimiento 9.1 con comentarios en español (`$OracleAppUser` aparece como constante `'BELENSTAR'` con el aviso de que no se puede cambiar; `$OracleAppPassword` documenta las reglas de complejidad del Requerimiento 17.4 y que `config.ps1` no se versiona; `$OracleResetSchemaPassword`, valor por defecto `'false'`), más `$OracleSkipBackfill`, `$OracleReconcileSchedule`, `$SyncAlarmEmail`, `$SyncMaxRetryAttempts`, `$OracleKeepConnection`. Un comentario explica que `$OracleWalletPassword` es la contraseña elegida al descargar el Wallet y no la de `ADMIN` (Requerimiento 8.14). |
| `deploy.ps1` | Bloque de validación local (Requerimientos 8.12, 8.13, 9.2, 9.14), que abre el ZIP con `System.IO.Compression` y comprueba `ewallet.pem` y `tnsnames.ora` antes de cualquier llamada a AWS. Orden de los pasos con la sincronización habilitada: tablas con streams, **`oracle-install.ps1`** (Requerimientos 9.7, 17.18), Wallet bucket, secretos, DLQ, SNS y alarmas, roles, empaquetado de la Replicator (sin scripts SQL), Lambdas, ESM, backfill, Scheduler. Llama al instalador en proceso con `-SchemaPassword` (`$OracleAppPassword` convertido a `SecureString`), `-ReaderPassword`, `-AdminUser`, `-AdminPassword`, `-WalletZipPath`, `-WalletPassword` y `-ServiceName`, y añade `-ResetPassword` solo si `$OracleResetSchemaPassword` es `'true'` (Requerimiento 17.19). Si `$LASTEXITCODE` es distinto de cero, `deploy.ps1` se detiene antes de crear secretos, Lambdas y ESM. Se escriben `walletBucket`, `syncDlqUrl`, `walletPasswordSecretArn` y `appCredentialsSecretArn` en `.outputs.json`. |
| `destroy.ps1` | Elimina Lambdas, ESM, DLQ, secretos (con `--force-delete-without-recovery`), SNS, alarmas, regla de Scheduler y Wallet bucket con todas sus versiones. No toca Oracle (ni usuarios ni datos). |
| `validate.ps1` | Prueba de extremo a extremo: ejecuta `oracle-install.ps1` dos veces (idempotencia, Requerimiento 17.16), verifica con `{ action: 'QUERY_PROBE', ownership: true }` que `BELENSTAR` es propietario de `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` y `SYNC_ERROR_LOG` (Requerimiento 17.21), crea un caso y un hallazgo de prueba con los fixtures existentes, consulta Oracle con `QUERY_PROBE` por clave, espera hasta 60 s y luego borra los datos de prueba y comprueba el tombstone. |
| `iam-policy.json` | Nuevos documentos `replicator`, `backfiller`, `reconciler` con marcadores `__WALLET_BUCKET__`, `__DLQ_ARN__`, `__WALLET_KEY__`. |
| `.gitignore` | Se agregan `install/config.ps1`, `*.wallet.zip`, `Wallet_*.zip` y `wallet/`. |

#### Política IAM por función

- **replicator:** `s3:GetObject` sobre `arn:aws:s3:::__WALLET_BUCKET__/__WALLET_KEY__` y `s3:ListBucket` no se concede (`HeadObject` usa `s3:GetObject`); `secretsmanager:GetSecretValue` sobre los dos secretos `__PREFIX__/oracle/*`; `dynamodb:DescribeStream`, `GetRecords`, `GetShardIterator` sobre los tres ARN de stream (`table/<tabla>/stream/*`); `dynamodb:GetItem` sobre las tres tablas (reproceso); `sqs:SendMessage`, `ReceiveMessage`, `DeleteMessage`, `GetQueueAttributes` sobre la DLQ.
- **backfiller y reconciler:** lo anterior de S3 y Secrets Manager, más `dynamodb:Scan` sobre las tres tablas.
- Sin comodines sobre recursos. Las operaciones `dynamodb:ListStreams` y `logs:*` quedan cubiertas por `AWSLambdaBasicExecutionRole` y por el permiso de registro ya usado por las demás funciones; `ListStreams` no se concede porque la Replicator no lo necesita.

#### Recursos AWS de sincronización

| Recurso | Configuración |
|---|---|
| Wallet bucket `<prefijo>-oracle-wallet-<cuenta>` | Bloqueo de acceso público, SSE (AES256 o KMS), versionado, política que deniega `aws:SecureTransport=false`. |
| DLQ `<prefijo>-sync-dlq` | SQS con `SqsManagedSseEnabled=true`, retención 1 209 600 s (14 días). |
| Secretos | `<prefijo>/oracle/wallet-password`, `<prefijo>/oracle/app-credentials`. `deploy.ps1` usa `create-secret` o `put-secret-value` y nunca imprime los valores. |
| Replicator | `nodejs20.x`, 60 s, 512 MB, concurrencia reservada 2, sin VPC. Variables: `TABLE_*`, `WALLET_BUCKET`, `WALLET_KEY`, `ORACLE_SERVICE_NAME`, `ORACLE_KEEP_CONNECTION`, `ORACLE_PURGE_DAYS`, `SYNC_DLQ_URL`, `METRICS_NAMESPACE`, `SECRET_WALLET_PASSWORD`, `SECRET_APP_CREDENTIALS`. |
| Backfiller y Reconciler | `nodejs20.x`, 300 s, 512 MB. |
| ESM (x3) | `BatchSize=100`, `MaximumBatchingWindowInSeconds=5`, `StartingPosition=TRIM_HORIZON`, `ParallelizationFactor=1`, `FunctionResponseTypes=[ReportBatchItemFailures]`, `BisectBatchOnFunctionError=true`, `MaximumRetryAttempts=5`, `MaximumRecordAgeInSeconds=86400`, `DestinationConfig.OnFailure` = DLQ. `deploy.ps1` busca un ESM existente con `list-event-source-mappings` y lo actualiza con `update-event-source-mapping` si existe. |
| Logs | `put-retention-policy` de 30 días en los tres grupos de logs. |
| Alarmas | `IteratorAge` (Lambda, replicator) mayor que 300 s; `ApproximateNumberOfMessagesVisible` de la DLQ mayor que 0; `Errors` de la Replicator mayor que 0 en 5 min; `AuthFailures` (métrica EMF) mayor que 0. Todas notifican al tema SNS `<prefijo>-sync-alarms` si `$SyncAlarmEmail` está definido. |
| Streams | Se agrega `StreamSpecification {StreamEnabled:true, StreamViewType:NEW_AND_OLD_IMAGES}` a los tres JSON de tabla. Para tablas existentes, `deploy.ps1` usa `describe-table`: si el stream no está habilitado ejecuta `update-table`; si ya tiene el mismo tipo lo conserva; si tiene otro tipo se detiene con un mensaje explicativo, porque cambiarlo exige deshabilitarlo y se perderían registros pendientes. |

#### Métricas (EMF, espacio de nombres `<prefijo>/OracleSync`)

`RecordsApplied`, `RecordsSkippedStale`, `RecordsFailed`, `BatchDurationMs`, `ReplicationLagSeconds` (ahora menos `ApproximateCreationDateTime`), `AuthFailures`, `ReconcileMissing`, `ReconcileDifferent`, `ReconcileOrphans`. La dimensión es `Table`.

### 11. Oracle_Install_Script (`install/oracle-install.ps1`, Requerimiento 17)

#### Interfaz

```powershell
.\install\oracle-install.ps1 `
  -SchemaPassword <SecureString|string> `   # obligatorio (validado manualmente, sin solicitud interactiva)
  -ReaderPassword <SecureString|string> `
  -WalletZipPath <ruta> -WalletPassword <SecureString|string> -ServiceName <alias> `
  -AdminUser ADMIN -AdminPassword <SecureString|string> `
  [-TablespaceQuota 1G] [-ResetPassword]
```

- No existe parámetro para el nombre del esquema: `BELENSTAR` y `BELENSTAR_READER` son constantes del script (Requerimiento 5.17).
- `-SchemaPassword` no usa `[Parameter(Mandatory)]`, porque PowerShell lo solicitaría de forma interactiva. El script comprueba la ausencia y se detiene con un mensaje en español y salida 1, sin valor por defecto ni lectura de archivos (Requerimientos 17.2, 17.3). Si el valor llega como texto se convierte con `ConvertTo-SecureString -AsPlainText -Force`.
- Las contraseñas se pasan al ayudante Node como JSON por la entrada estándar. Se obtienen del `SecureString` con `Marshal.SecureStringToBSTR` y se liberan con `ZeroFreeBSTR` en `finally`. El script no usa `Write-Host`, `Start-Transcript`, `-Verbose` ni `$ErrorActionPreference` que imprima el valor, y establece `$ProgressPreference='SilentlyContinue'`.
- Limitación documentada: si el operador escribe la contraseña en texto plano en la consola, el historial de PSReadLine la guarda; el script no puede evitarlo. La documentación recomienda `Read-Host -AsSecureString` o la integración con `deploy.ps1`, que la toma de `config.ps1` (no versionado).

#### Pasos

1. **Validación local** (antes de cualquier conexión): `-SchemaPassword` y `-ReaderPassword` con `validatePassword`; existencia del ZIP con `ewallet.pem` y `tnsnames.ora`; `-TablespaceQuota` con `^\d+[MG]$`. Cualquier fallo: salida 1 y mensaje con la regla incumplida, sin el valor.
2. **Wallet temporal:** se extraen solo `ewallet.pem`, `tnsnames.ora` (y `sqlnet.ora` si existe) a un directorio con nombre aleatorio bajo `$env:TEMP`, con ACL restringida al usuario actual. El bloque `finally` lo elimina siempre. La contraseña del Wallet no se escribe en disco.
3. **Conexión 1 (`ADMIN`):** `node-oracledb` thin con `configDir`, `walletLocation`, `walletPassword` y el alias de servicio (solo mTLS). Fallo: salida 2.
4. **Usuario `BELENSTAR`:** `SELECT COUNT(*) FROM all_users WHERE username = :u` (bind). El DDL de usuarios no admite binds para la contraseña, por lo que se construye con el identificador constante y la contraseña entre comillas dobles; la política garantiza que no contiene comillas dobles.

| Estado previo | `-ResetPassword` | Sentencias de `ADMIN` |
|---|---|---|
| No existe | indiferente | `CREATE USER BELENSTAR IDENTIFIED BY "…" DEFAULT TABLESPACE DATA QUOTA <q> ON DATA` |
| Existe | presente | `ALTER USER BELENSTAR IDENTIFIED BY "…"` |
| Existe | ausente | ninguna sobre el usuario (conserva contraseña y datos) |

5. **Privilegios de `BELENSTAR`:** `GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TYPE TO BELENSTAR` y, a continuación, `GRANT DBA TO BELENSTAR`; `ADMIN` ejecuta ambos en cada corrida del instalador (idempotente). Decisión explícita del propietario (Requerimientos 17.12 y 17.25). Al ser un privilegio amplio, la contraseña de `BELENSTAR` se protege con más rigor: solo se recibe por stdin, nunca se escribe en registros, argumentos ni archivos, y todo mensaje pasa por `redact()`. No se emite nunca `DROP USER` ni borrado de objetos (Requerimiento 17.9).
6. **Usuario `BELENSTAR_READER`:** se crea si no existe con `CREATE SESSION` y la contraseña `-ReaderPassword`; con `-ResetPassword` se reaplica `ALTER USER`. Las reglas de contraseña son las del paso 1. Los `GRANT SELECT` sobre las vistas los otorga `BELENSTAR` como propietario en `004_reader_grants.sql`.
7. **Conexión 2 (`BELENSTAR`)** con la contraseña recibida; se cierra la de `ADMIN` antes. Se ejecutan `database/oracle/*.sql` (excluido `900_purge.sql`) en orden numérico de nombre; las sentencias se separan con una línea `/`. Los scripts usan nombres sin calificar y `IF NOT EXISTS`/`CREATE OR REPLACE`. Un error detiene la instalación con salida 3 y el nombre del script.
8. **Verificación de propiedad** (Requerimiento 17.14), con la conexión de `BELENSTAR`: `SELECT object_name, object_type, owner FROM all_objects WHERE object_name IN (<lista esperada>)`. La función pura `verifyOwnership(rows, expected)` falla si algún objeto esperado tiene propietario distinto de `BELENSTAR` o no aparece. La lista esperada es una constante del ayudante (tablas `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `CASE_MEDIA`, `CASE_PUBLISH_RESULTS`, `SIGHTING_MEDIA`, `SYNC_CONTROL`, `SYNC_ERROR_LOG` y las vistas `V_*` y `VR_*`). Salida 4 con el nombre del objeto y su propietario. La comprobación no usa a `ADMIN`, porque el Requerimiento 17.7 limita su uso; por eso un objeto homónimo en otro esquema solo se detecta si `BELENSTAR` puede verlo. La garantía principal es que el DDL se ejecuta ya conectado como `BELENSTAR`.
9. **Salida:** 0 si todo termina bien. Dos ejecuciones seguidas con los mismos valores terminan en 0 sin cambios en los datos (Requerimiento 17.16): los usuarios y los `GRANT` son idempotentes y los scripts SQL también.

#### Códigos de salida

| Código | Causa | Mensaje (español, sin credenciales) |
|---|---|---|
| 0 | Instalación correcta | Resumen sin contraseñas |
| 1 | Parámetro ausente, contraseña que incumple la política, Wallet inválido, cuota inválida | Regla incumplida o archivo faltante |
| 2 | No se pudo conectar como `ADMIN` o como `BELENSTAR` | Código `ORA-`/`NJS-` y alias de servicio |
| 3 | Un script SQL falló, o falló una sentencia de usuario o privilegio | Nombre del script o de la etapa y código `ORA-` |
| 4 | Propietario incorrecto o objeto ausente | Objeto y propietario |

#### Módulos puros

```js
// install/lib/password-policy.js
validatePassword(pw) -> { ok: true } | { ok: false, rule: 'LONGITUD' | 'MAYUSCULA' | 'MINUSCULA' | 'DIGITO' | 'COMILLAS' | 'ESPACIOS' | 'NOMBRE_ESQUEMA' }
redact(text, secrets[]) -> string    // sustituye toda aparición de cada secreto por '***'
// install/lib/ownership.js
verifyOwnership(rows, expected) -> { ok: boolean, problems: [{ name, owner|null }] }
```

Reglas de `validatePassword` (Requerimiento 17.4): longitud de 12 a 30; al menos una mayúscula, una minúscula y un dígito; sin `"`; sin espacios; sin la subcadena `BELENSTAR` en cualquier combinación de mayúsculas y minúsculas. Se evalúan en el orden indicado y se devuelve la primera regla incumplida. El mensaje usa el nombre de la regla, nunca el valor.

`redact` se aplica a todo texto antes de escribirlo en consola o en el error devuelto: mensajes de `node-oracledb` (que pueden incluir el texto de la sentencia con `IDENTIFIED BY`), excepciones de PowerShell y la salida estándar y de error del proceso Node. Además el ayudante captura las excepciones y construye el mensaje desde `err.code` (por ejemplo `ORA-01920`) y el nombre de la etapa, sin copiar `err.message` completo.

## Data Models

### Esquema Oracle (`database/oracle/001_schema.sql`)

Todas las sentencias usan `IF NOT EXISTS`. Los nombres de columna siguen el estilo `SNAKE_CASE` en mayúsculas.

**Propiedad de los objetos (Requerimientos 5.15 a 5.17).** El propietario de todos los objetos es el usuario fijo `BELENSTAR`. Los scripts de `database/oracle/` escriben nombres sin calificar (`CASES`, no `BELENSTAR.CASES`) y no usan `ALTER SESSION SET CURRENT_SCHEMA`: el instalador los ejecuta conectado como `BELENSTAR`, de modo que el propietario es el usuario conectado. Las sentencias de las Lambdas (`sql.js`) también usan nombres sin calificar, porque la Replicator, el Backfiller y el Reconciler se conectan como `BELENSTAR`. Ningún objeto se crea en `ADMIN` ni en `SYS`. El nombre del esquema no es configurable.

#### `CASES`

| Columna | Tipo | Origen / notas |
|---|---|---|
| `CASE_ID` | `VARCHAR2(64)` PK | `caseId` |
| `STATUS` | `VARCHAR2(20)` NOT NULL, `CHECK IN ('ACTIVO','EN_INVESTIGACION','ENCONTRADO','CERRADO')` | `status` |
| `OWNER_SUB` | `VARCHAR2(64)` | `ownerSub` |
| `CREATED_AT`, `UPDATED_AT` | `TIMESTAMP WITH TIME ZONE` | `createdAt`, `updatedAt` |
| `PERSON_FULL_NAME` | `VARCHAR2(200)` | `person.fullName` |
| `PERSON_NICKNAMES` | `VARCHAR2(1100)` | `person.nicknames` unido con `; ` (el detalle está en `RAW_DOC`) |
| `PERSON_AGE` | `NUMBER(3)` | `person.age` |
| `PERSON_BIRTH_DATE` | `VARCHAR2(40)` | `person.birthDate` (texto, formato libre ISO) |
| `PERSON_GENDER` | `VARCHAR2(40)` | `person.gender` |
| `PERSON_NATIONALITY` | `VARCHAR2(100)` | `person.nationality` |
| `PERSON_LANGUAGES` | `VARCHAR2(600)` | `person.languages` unido |
| `PHYS_HEIGHT_CM` | `NUMBER(3)` | `physical.heightCm` |
| `PHYS_BUILD`, `PHYS_HAIR`, `PHYS_FACIAL_FEATURES`, `PHYS_SKIN_TONE` | `VARCHAR2(500)` | `physical.*` |
| `PHYS_MARKS` | `CLOB` | `physical.distinguishingMarks` unido |
| `DISAPP_LAST_SEEN_AT` | `TIMESTAMP WITH TIME ZONE` | `disappearance.lastSeenAt` |
| `DISAPP_LAT`, `DISAPP_LON` | `NUMBER(9,6)` | `disappearance.location.lat/lon` |
| `DISAPP_ADDRESS` | `VARCHAR2(500)` | `disappearance.location.address` |
| `DISAPP_CLOTHING` | `VARCHAR2(1000)` | `disappearance.clothing` |
| `DISAPP_CIRCUMSTANCES` | `VARCHAR2(2000)` | `disappearance.circumstances` |
| `MED_NEEDS_URGENT_MEDICATION` | `CHAR(1)` CHECK `('Y','N')` | `medical.needsUrgentMedication` |
| `MED_MEDICATION_DETAILS`, `MED_PHYSICAL_DISABILITIES`, `MED_COGNITIVE_CONDITIONS` | `VARCHAR2(1000)` | `medical.*` |
| `MED_NOTES` | `VARCHAR2(2000)` | `medical.notes` |
| `LEGAL_POLICE_REPORT_STATUS` | `VARCHAR2(30)` | `legal.policeReportStatus` |
| `LEGAL_OFFICIAL_CASE_NUMBER` | `VARCHAR2(50)` | `legal.officialCaseNumber` |
| `COMPLAINANT_NAME` | `VARCHAR2(200)` | `complainant.fullName` |
| `COMPLAINANT_PHONE` | `VARCHAR2(20)` | `complainant.phone` |
| `COMPLAINANT_EMAIL` | `VARCHAR2(254)` | `complainant.email` |
| `RAW_DOC` | `JSON` | Documento sanitizado completo |
| `DOC_HASH` | `CHAR(64)` | SHA-256 hexadecimal |
| `LAST_SEQ` | `NUMBER(38,0)` NOT NULL | `SequenceNumber` (0 en backfill) |
| `SOURCE_EVENT_AT` | `TIMESTAMP WITH TIME ZONE` | `ApproximateCreationDateTime` |
| `SYNCED_AT` | `TIMESTAMP WITH TIME ZONE` | `SYSTIMESTAMP` en cada escritura |
| `IS_DELETED` | `CHAR(1)` DEFAULT `'N'` NOT NULL, CHECK `('Y','N')` | |
| `DELETED_AT` | `TIMESTAMP WITH TIME ZONE` | |

El `CHECK` de `STATUS` hace que un estado nuevo en DynamoDB produzca `ORA-02290`, que se clasifica como `PERMANENT_DB` y va a la DLQ. Es el comportamiento exigido por el Requerimiento 5.8.

#### `SIGHTINGS`

`SIGHTING_ID VARCHAR2(64) PK`, `CASE_ID VARCHAR2(64) NOT NULL` (sin FK física), `REPORTER_SUB VARCHAR2(64)`, `CREATED_AT`, `SEEN_AT` (`TIMESTAMP WITH TIME ZONE`), `LOC_LAT`, `LOC_LON NUMBER(9,6)`, `LOC_ADDRESS VARCHAR2(500)`, `DESCRIPTION VARCHAR2(3000)`, `REPORTER_NAME VARCHAR2(200)`, `REPORTER_EMAIL VARCHAR2(254)`, `REPORTER_PHONE VARCHAR2(20)`, `MATCH_SCORE NUMBER(7,4)`, `MATCH_THRESHOLD NUMBER(7,4)`, `LIKELY_MATCH CHAR(1)` CHECK `('Y','N')`, más las columnas de control `RAW_DOC`, `DOC_HASH`, `LAST_SEQ`, `SOURCE_EVENT_AT`, `SYNCED_AT`, `IS_DELETED`, `DELETED_AT`. `matchDetails` queda únicamente en `RAW_DOC`.

#### `CASE_HISTORY`

`CASE_ID VARCHAR2(64)`, `TS VARCHAR2(40)` (cadena ISO tal como la usa la clave de DynamoDB), PK compuesta `(CASE_ID, TS)`, `EVENT_TYPE VARCHAR2(40)`, `BY_SUB VARCHAR2(64)`, `TO_STATUS VARCHAR2(20)`, `NOTE VARCHAR2(1000)`, `RAW_DOC JSON`, `DOC_HASH`, `LAST_SEQ`, `SOURCE_EVENT_AT`, `SYNCED_AT`, `IS_DELETED`, `DELETED_AT`. `TS` se conserva como texto para que la clave de Oracle sea idéntica a la de DynamoDB.

#### Tablas hijas

| Tabla | Columnas | PK |
|---|---|---|
| `CASE_MEDIA` | `CASE_ID`, `KIND` (`MAIN`/`SECONDARY`), `POSITION NUMBER(3)`, `S3_KEY VARCHAR2(500)`, `IS_DELETED`, `DELETED_AT` | `(CASE_ID, KIND, POSITION)` |
| `CASE_PUBLISH_RESULTS` | `CASE_ID`, `CHANNEL VARCHAR2(40)`, `STATUS VARCHAR2(20)`, `ATTEMPTED_AT TIMESTAMP WITH TIME ZONE`, `REASON VARCHAR2(500)`, `RAW_DOC JSON`, `IS_DELETED`, `DELETED_AT` | `(CASE_ID, CHANNEL)` |
| `SIGHTING_MEDIA` | `SIGHTING_ID`, `POSITION NUMBER(3)`, `S3_KEY VARCHAR2(500)` | `(SIGHTING_ID, POSITION)` |

`SIGHTING_MEDIA` no lleva `IS_DELETED`: sigue el estado de la fila padre y las vistas filtran por el padre.

#### Tablas de control

`SYNC_CONTROL`: `ENTITY VARCHAR2(30)` PK (`CASES`, `SIGHTINGS`, `HISTORY`), `LAST_SEQ NUMBER(38,0)`, `LAST_SYNC_AT TIMESTAMP WITH TIME ZONE`, `ROWS_APPLIED NUMBER(18)`, `ROWS_ERRORED NUMBER(18)`, `BACKFILL_LAST_KEY VARCHAR2(1000)`, `LAST_RECONCILE_AT`, `LAST_RECONCILE_SUMMARY VARCHAR2(1000)`.

`SYNC_ERROR_LOG`: `ERROR_ID NUMBER GENERATED ALWAYS AS IDENTITY` PK, `SOURCE_TABLE`, `ITEM_KEY VARCHAR2(200)`, `SEQUENCE_NUMBER NUMBER(38,0)`, `ERROR_CODE VARCHAR2(40)`, `ERROR_MESSAGE VARCHAR2(500)` (sin valores de usuario: se registra el código y la columna), `ATTEMPTS NUMBER(3)`, `CREATED_AT`, `STATE VARCHAR2(12)` CHECK `IN ('PENDIENTE','REPROCESADO','DESCARTADO')`.

#### Índices (`002_indexes.sql`)

`CASES(STATUS, CREATED_AT)`, `CASES(OWNER_SUB, CREATED_AT)`, `CASES(DISAPP_LAT, DISAPP_LON)`, `SIGHTINGS(CASE_ID, CREATED_AT)`, `SIGHTINGS(LOC_LAT, LOC_LON)`, `CASE_HISTORY(CASE_ID, TS)` (cubierto por la PK), `SYNC_ERROR_LOG(STATE, CREATED_AT)`.

#### Vistas (`003_views.sql`)

| Vista | Contenido |
|---|---|
| `V_CASES_ACTIVE` | `CASES` con `IS_DELETED='N'` y columnas de persona, desaparición y denunciante. |
| `V_CASE_SIGHTINGS` | Unión de casos y hallazgos no borrados, `ORDER BY S.CREATED_AT DESC`. |
| `V_CASE_SUMMARY` | Por caso: `COUNT(*)` de hallazgos, `SUM(CASE WHEN LIKELY_MATCH='Y' ...)` y `MAX(CREATED_AT)`; incluye casos sin hallazgos (`LEFT JOIN`). |
| `V_CASE_TIMELINE` | `CASE_HISTORY` no borrado, `ORDER BY CASE_ID, TS`. |
| `V_SYNC_STATUS` | `SYNC_CONTROL` más `COUNT(*)` de `SYNC_ERROR_LOG` con `STATE='PENDIENTE'` por entidad. |
| `VR_CASES_ACTIVE`, `VR_CASE_SIGHTINGS`, `VR_CASE_SUMMARY`, `VR_CASE_TIMELINE` | Versiones para el lector: teléfono como `'***' \|\| SUBSTR(x, -4)`, correo con la parte local enmascarada, columnas `MED_*` y `RAW_DOC` omitidas. |

El usuario `BELENSTAR_READER` solo recibe `SELECT` sobre las vistas `VR_*`. `004_reader_grants.sql` ejecuta los `GRANT SELECT ON VR_… TO BELENSTAR_READER` conectado como `BELENSTAR` (propietario de las vistas, sin privilegios de administrador); el lector se crea antes, en el paso 6 del instalador. Las vistas `V_*`, sin enmascarar, quedan solo para `BELENSTAR`. `900_purge.sql` contiene el `DELETE` manual de filas con `IS_DELETED='Y'` y `DELETED_AT < SYSTIMESTAMP - INTERVAL '&days' DAY`, que opera sobre las hijas antes que sobre el padre. `queries.example.sql` contiene las cinco consultas pedidas en el Requerimiento 7.6.

### Mensaje de la DLQ

```json
{
  "type": "RECORD",
  "sourceTable": "cases",
  "keys": { "caseId": "..." },
  "sequenceNumber": "1234500000000012345678",
  "reasonCode": "ORA-12899",
  "attempts": 1,
  "failedAt": "2026-01-01T00:00:00.000Z"
}
```

No contiene `NewImage` ni `OldImage`. Las claves (`caseId`, `sightingId`, `ts`) son identificadores y no PII.

### Modelo de evento interno

```js
// Resultado de normalizar un Stream_Record (usado por apply.js)
{ table, eventName: 'INSERT'|'MODIFY'|'REMOVE', keys, seq: '<cadena decimal>',
  eventAt: Date, image: object | null /* NewImage o OldImage deserializado */, isDelete: boolean }
```


## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

Alcance: las propiedades se aplican a la lógica propia (transformación, orden por secuencia, clasificación de errores, comparación del Reconciler). La infraestructura (streams, ESM, IAM, buckets, alarmas, scripts SQL, vistas) no se prueba con propiedades. Se usa un **modelo en memoria de Oracle** (`FakeOracle`) que implementa la semántica del `MERGE` condicional por `LAST_SEQ`, el reemplazo de hijas y el tombstone. El SQL real se verifica solo con `validate.ps1`.

Las propiedades 12 a 14 cubren la lógica pura del instalador (Requerimiento 17): la política de contraseña, la redacción y la verificación de propiedad. Los demás criterios del Requerimiento 17 (usuarios, privilegios, orden, `-ResetPassword`, códigos de salida) son ejemplos sobre un doble de `oracledb`, porque forman conjuntos cerrados de sentencias. La idempotencia contra Oracle real (17.16) es de integración y se verifica en `validate.ps1`.

Reflexión de redundancia: la idempotencia, el orden, la resurrección tras tombstone, la inserción en `MODIFY` sin fila previa, la fecha de origen y el reproceso de la DLQ son casos de una sola propiedad de convergencia (Propiedad 2). Los atributos desconocidos y la deserialización quedan cubiertos por la ida y vuelta (Propiedad 1).

### Property 1: Ida y vuelta de la transformación

*Para todo* ítem válido de `cases`, `sightings` o `history` (tipos `S`, `N`, `BOOL`, `NULL`, `L`, `M`, con o sin atributos no previstos en el esquema), `fromRawDoc(toRows(table, item).rawDoc)` es profundamente igual a `sanitizeItem(item)`, y `toRows` no hace llamadas a AWS ni a Oracle.

**Validates: Requirements 2.3, 10.9, 11.1, 11.2, 11.3, 11.6**

### Property 2: Convergencia al evento de mayor secuencia

*Para todo* conjunto de eventos de un mismo ítem (`INSERT`, `MODIFY`, `REMOVE`, con números de secuencia distintos) y *para toda* permutación de ese conjunto con duplicados arbitrarios, aplicar los eventos a `FakeOracle` (partiendo de vacío o de cualquier prefijo ya aplicado) deja la fila con el contenido, `LAST_SEQ`, `SOURCE_EVENT_AT` e `IS_DELETED` del evento de mayor secuencia. Aplicar de nuevo cualquier evento ya aplicado no cambia el estado.

**Validates: Requirements 2.1, 2.2, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.8, 3.9, 4.10, 6.1, 6.2**

### Property 3: Las filas hijas reflejan solo la última imagen aplicada

*Para todo* caso y *para toda* secuencia de actualizaciones con secuencias crecientes, tras aplicar la secuencia las filas de `CASE_MEDIA`, `CASE_PUBLISH_RESULTS` y `SIGHTING_MEDIA` coinciden exactamente con las derivadas de la última imagen. Un evento obsoleto (secuencia menor o igual) no modifica las hijas. Tras un `REMOVE` todas las hijas del caso quedan con `IS_DELETED='Y'`.

**Validates: Requirements 6.3, 6.4**

### Property 4: La carga inicial no sobrescribe datos replicados

*Para todo* estado de `FakeOracle` con filas de `LAST_SEQ` mayor que 0 y *para todo* ítem de origen, aplicar el ítem con secuencia `'0'` (Backfiller) deja las filas con `LAST_SEQ > 0` sin cambios, y ejecutar el Backfiller dos veces produce el mismo estado que una vez. Cualquier evento de stream posterior prevalece sobre una fila cargada con secuencia 0.

**Validates: Requirements 10.2, 10.8**

### Property 5: Conversión de tipos y atributos ausentes

*Para todo* ítem válido, las columnas numéricas contienen la misma cadena decimal que el ítem de origen, las columnas de fecha contienen el mismo instante en UTC que la cadena ISO 8601 de origen, los booleanos se mapean de forma consistente a `'Y'`/`'N'`, y *para todo* atributo opcional eliminado del ítem la columna correspondiente es `null`.

**Validates: Requirements 11.4, 11.5**

### Property 6: Ítems sin clave primaria son errores permanentes

*Para todo* ítem al que se le elimina `caseId` (en `cases` e `history`), `sightingId` (en `sightings`) o `ts` (en `history`), `toRows` lanza `PermanentDataError` y el registro se clasifica como `PERMANENT_DATA`.

**Validates: Requirements 11.7, 4.6**

### Property 7: Exclusión de secretos

*Para todo* ítem que contenga las claves `caseToken`, `codeHash` o `tokenHash` en cualquier nivel de anidación, ni `rawDoc` ni ninguna columna de `main` o `children` contiene esas claves ni sus valores, y las demás claves se conservan.

**Validates: Requirements 14.4**

### Property 8: Informe de fallos del lote según la clase de error

*Para todo* lote de registros y *para toda* posición y clase de error inyectada en el doble de `oracledb`: si el error es `TRANSIENT` o `AUTH` o el Wallet no está disponible, `batchItemFailures` contiene el `SequenceNumber` del primer registro del lote no aplicado y no hay `COMMIT` parcial; si el error es `PERMANENT_DATA` o `PERMANENT_DB`, `batchItemFailures` no contiene el registro defectuoso, el registro se envía una vez a la DLQ y los demás registros del lote se aplican. Un error desconocido se clasifica como `TRANSIENT`.

**Validates: Requirements 4.5, 4.6, 8.9, 8.11, 15.3, 2.4**

### Property 9: Los mensajes de la DLQ no contienen datos personales

*Para todo* registro fallido (con cualquier contenido en `NewImage` y `OldImage`), el mensaje de la DLQ contiene únicamente `type`, `sourceTable`, `keys`, `sequenceNumber`, `reasonCode`, `attempts` y `failedAt`, y ninguno de los valores de los atributos no clave del ítem aparece en el mensaje serializado.

**Validates: Requirements 4.9, 14.5**

### Property 10: Las columnas admiten todos los casos válidos

*Para todo* caso y hallazgo que cumple `validateCase` y `validateSighting`, ningún valor de columna generado por `toRows` excede la longitud definida en el esquema (por ejemplo `fullName` 200, `email` 254, `description` 3000) ni viola los `CHECK` de `STATUS` e `IS_DELETED`.

**Validates: Requirements 5.7, 5.8**

### Property 11: Clasificación de diferencias del Reconciler

*Para todo* par de mapas `clave → hash` de DynamoDB y de Oracle (con indicador de tombstone), `diff` devuelve `missing` igual a las claves de DynamoDB ausentes o con tombstone en Oracle, `different` igual a las claves presentes en ambos con hash distinto, y `orphans` igual a las claves de Oracle sin tombstone ausentes en DynamoDB. El resultado es disjunto, y tras aplicar `repair` sobre `FakeOracle` un segundo `diff` es vacío. El informe no contiene valores de atributos, solo claves.

**Validates: Requirements 12.1, 12.2, 12.3, 12.4, 12.7**

### Property 12: Validación de la contraseña del esquema antes de conectar

*Para toda* cadena `pw`, `validatePassword(pw)` es correcto si y solo si `pw` tiene entre 12 y 30 caracteres, al menos una mayúscula, una minúscula y un dígito, ninguna comilla doble, ningún espacio y no contiene `BELENSTAR` en ninguna combinación de mayúsculas y minúsculas; en cualquier otro caso devuelve la primera regla incumplida. *Para toda* contraseña rechazada, el orquestador del instalador termina con salida 1 sin llamar a la función de conexión del doble de `oracledb`.

**Validates: Requirements 17.4, 17.5, 17.22**

### Property 13: La contraseña nunca aparece en la salida

*Para toda* contraseña válida y *para todo* mensaje de error del driver que la contenga en posiciones arbitrarias (incluido el texto de una sentencia `CREATE USER … IDENTIFIED BY "…"`), `redact` devuelve un texto sin ninguna aparición de la contraseña, y el mensaje del instalador para cualquier etapa fallida o contraseña rechazada no la contiene. Ni la salida estándar, ni la de error, ni los archivos temporales creados durante una ejecución con el doble de `oracledb` contienen la contraseña.

**Validates: Requirements 17.5, 17.6**

### Property 14: Verificación de propiedad de los objetos

*Para todo* conjunto de filas `(object_name, owner)` y *para toda* lista de objetos esperados, `verifyOwnership` es correcto si y solo si cada objeto esperado aparece al menos una vez y todas sus apariciones tienen propietario `BELENSTAR`; en caso contrario devuelve exactamente los objetos ausentes o con otro propietario, y el instalador termina con salida 4.

**Validates: Requirements 17.14, 5.15**

## Error Handling

| Situación | Detección | Respuesta |
|---|---|---|
| Oracle caído, rechaza conexión o agota el tiempo (`ORA-12170`, `ORA-12541`, `ORA-03113`, `NJS-040`) | `errors.classify` → `TRANSIENT` | 3 reintentos de conexión con espera exponencial y jitter; después `batchItemFailures` con el primer registro. Lambda reintenta con su propia espera. |
| Instancia Free detenida por inactividad | Igual que lo anterior | El stream conserva los registros hasta 24 h. Pasado `MaximumRetryAttempts` el lote va a la DLQ como metadatos y se recupera con `REPLAY_DLQ` o con el Reconciler (`repair`). |
| Credenciales inválidas (`ORA-01017`) | `AUTH` | Un único reintento tras invalidar caché de Wallet y secretos; luego métrica `AuthFailures`, `safeLog` sin credenciales y lote fallido. La alarma de `AuthFailures` notifica. |
| Wallet ausente, ZIP corrupto o sin `ewallet.pem`/`tnsnames.ora` | `WalletError` | Se registra la causa y se devuelven todos los registros del lote como fallidos. |
| Ítem sin clave o con fecha obligatoria inválida | `PermanentDataError` | `SYNC_ERROR_LOG` + DLQ (tipo `RECORD`) y se continúa con el resto del lote. Si `SYNC_ERROR_LOG` no se puede escribir, solo se envía a la DLQ. |
| Violación de longitud o `CHECK` (`ORA-12899`, `ORA-02290`) | `PERMANENT_DB` | `ROLLBACK`, ruta lenta registro por registro; el registro defectuoso va a `SYNC_ERROR_LOG` + DLQ. |
| Registro de una tabla distinta de las tres | Comparación del ARN | Se descarta con `safeLog('record_discarded_unknown_table')`. |
| Evento obsoleto o duplicado | `rowsAffected = 0` en el `MERGE` | Se cuenta como aplicado y como `RecordsSkippedStale`; no se tocan las hijas. |
| Tiempo de la Lambda por agotarse | `context.getRemainingTimeInMillis()` | La Replicator no divide lotes (100 registros caben en 60 s). El Backfiller y el Reconciler devuelven la última clave evaluada. |
| Fallo del envío a la DLQ | Excepción de SQS | Se trata como transitorio: el lote se devuelve a DynamoDB Streams para no perder el registro. |
| Estado de `StreamViewType` distinto en una tabla existente | `deploy.ps1` | Se detiene con mensaje en español sin cambiar el stream. |
| Configuración local incompleta o Wallet inválido | `deploy.ps1` (validación local) | Se detiene antes de cualquier llamada a AWS indicando la variable o el archivo faltante. |
| `-SchemaPassword` ausente | `oracle-install.ps1` | Salida 1 con mensaje en español; sin conexión, sin valor por defecto y sin solicitud interactiva. |
| Contraseña (`-SchemaPassword` o `-ReaderPassword`) incumple la política | `validatePassword` | Salida 1 con el nombre de la regla incumplida, sin el valor y antes de conectar. |
| Fallo de conexión como `ADMIN` o `BELENSTAR` (credenciales, Wallet, red) | `oracledb` en el ayudante | Salida 2 con `ORA-`/`NJS-` y alias; se limpia el Wallet temporal. Sin reintentos: el operador corrige y repite, porque el script es idempotente. |
| `ORA-01920`, `ORA-28003` u otra falla al crear o alterar usuario (por ejemplo contraseña rechazada por el perfil de la base) | Ayudante, etapa de usuarios | Salida 3 con la etapa y el código; el mensaje se construye desde `err.code`, nunca desde el texto de la sentencia. |
| Error en un script SQL de `database/oracle/` | Ayudante, etapa DDL | Salida 3 con el nombre del script; los scripts son idempotentes, por lo que repetir es seguro. |
| Objeto de la lista esperada con otro propietario o ausente | `verifyOwnership` | Salida 4 con objeto y propietario. |
| `deploy.ps1` recibe salida distinta de cero del instalador | `$LASTEXITCODE` | `deploy.ps1` se detiene antes de crear secretos, Replicator y ESM; los recursos AWS ya creados se conservan y una nueva ejecución es idempotente. |
| Contraseña de `BELENSTAR` rotada con `-ResetPassword` pero secreto sin actualizar | Fallo `ORA-01017` en la Replicator | Mismo manejo `AUTH`. `deploy.ps1` actualiza el secreto `app-credentials` después del instalador en la misma ejecución, por lo que la rotación completa se hace volviendo a ejecutar `deploy.ps1`. |

Principios: la falla segura es conservar el registro en el stream (tratar lo desconocido como transitorio); nunca se registra PII ni credenciales; toda escritura es idempotente, por lo que cualquier reintento, reproceso o reconciliación es seguro.

### Documentación operativa (Requerimientos 14.8 a 14.10, 15.2, 15.4 y 15.5)

Se entregará `install/README-oracle-sync.md` con: rotación del secreto de Oracle y del Wallet (subir el nuevo ZIP, actualizar el secreto y ejecutar `deploy.ps1` para recrear el entorno de ejecución; para cambiar la contraseña de `BELENSTAR`, fijar `$OracleResetSchemaPassword = 'true'` y ejecutar `deploy.ps1`, que llama a `oracle-install.ps1 -ResetPassword` y actualiza el secreto); uso del instalador de forma independiente y aviso sobre el historial de PSReadLine; aviso de que la sincronización traslada PII fuera de la región AWS y necesita autorización de la organización; aviso de que sin ACL por IP el Wallet, su contraseña y las credenciales de la aplicación son la única barrera; ausencia de IP de salida fija; recuperación tras una caída mayor de 24 h; riesgo de los reintentos finitos; costos (solicitudes de Streams y Lambda, S3, Secrets Manager a unos 0,40 USD por secreto al mes, alarmas) y límites de la edición Free (almacenamiento y sesiones).

## Testing Strategy

### Enfoque dual

- **Pruebas unitarias** (`node:test`, archivos `tests/oracle-sync-*.test.js`): ejemplos concretos, casos límite y puntos de integración con dobles.
- **Pruebas basadas en propiedades** (`fast-check`, ya en `devDependencies`): propiedades universales de la sección Correctness Properties. No se implementa ninguna biblioteca de propiedades propia.
- Todas se ejecutan con `npm test` (`node --test "tests/**/*.test.js"`) sin red, sin AWS y sin Oracle.

### Configuración de las pruebas de propiedades

- Mínimo **100 iteraciones** por propiedad (`fc.assert(prop, { numRuns: 100 })`).
- Cada propiedad se implementa con **una sola** prueba de propiedades.
- Cada prueba lleva un comentario con la etiqueta: `Feature: dynamodb-oracle-adb-sync, Property N: <texto de la propiedad>`.
- Generadores: ítems de `cases`, `sightings` e `history` construidos con `fc.record` según las reglas de `validate.js` (nombres con acentos y emoji, listas vacías, `age` 0-120, `lat/lon` en rango, fechas ISO en UTC, atributos extra arbitrarios); secuencias de 40 dígitos con `fc.bigInt` convertido a cadena; permutaciones con `fc.shuffledSubarray` y duplicados con `fc.array(fc.constantFrom(...))`.

### Archivos y cobertura

| Archivo | Propiedades | Ejemplos y casos límite |
|---|---|---|
| `tests/oracle-sync-transform.test.js` | 1, 5, 6, 7, 10 | Caso real de `report.test.js`; ítem con conjuntos y binarios; fecha inválida obligatoria; `status` fuera del conjunto. |
| `tests/oracle-sync-apply.test.js` | 2, 3, 4 (con `FakeOracle`) | `MODIFY` sin fila previa; `REMOVE` sin fila previa con y sin `OldImage`; secuencias de 40 dígitos mayores que `Number.MAX_SAFE_INTEGER`. |
| `tests/oracle-sync-handler.test.js` | 8, 9 | Lote mixto; origen desconocido descartado; error `AUTH` con un solo reintento; Wallet ausente. |
| `tests/oracle-sync-wallet.test.js` | (ejemplos) | Extracción con `ewallet.pem` y `tnsnames.ora`; ZIP sin `ewallet.pem`; entrada `../../x` en el ZIP ignorada; ninguna escritura contiene la contraseña; reutilización por ETag; invalidación tras `AUTH`. |
| `tests/oracle-sync-reconcile.test.js` | 11 | Conteos distintos; reparación idempotente; informe sin PII. |
| `tests/oracle-sync-backfill.test.js` | (ejemplos) | Paginación con `LastEvaluatedKey`; corte por tiempo restante; limitación de ritmo con reloj inyectado. |
| `tests/oracle-install-password.test.js` | 12, 13 | Contraseña de 11 y 31 caracteres; con `"`; con espacio; `belenstar` en minúsculas y mezcla; sin dígito; contraseña válida de 12 y 30 caracteres; mensaje de rechazo sin el valor. |
| `tests/oracle-install-ownership.test.js` | 14 | Objeto ausente; mismo nombre con propietario `ADMIN`; todas las filas de `BELENSTAR`; filas duplicadas. |
| `tests/oracle-install-flow.test.js` | (ejemplos, doble de `oracledb`) | Ver detalle abajo. |
| `tests/oracle-install-static.test.js` | (ejemplos) | Revisión estática de `database/oracle/*.sql` y de los scripts de `install/`. |

Pruebas del instalador con doble (`tests/helpers/fakeOracleAdmin.js`, que registra cada sentencia con el usuario de la conexión que la ejecuta; el ayudante recibe el módulo `oracledb` por inyección):

- Sin `-SchemaPassword`, o con contraseña inválida: salida 1 y **cero** llamadas a `getConnection`.
- Usuario inexistente: `ADMIN` ejecuta `CREATE USER BELENSTAR … DEFAULT TABLESPACE DATA QUOTA … ON DATA`.
- Usuario existente sin `-ResetPassword`: no hay `ALTER USER … IDENTIFIED BY` ni `DROP`. Con `-ResetPassword`: hay un `ALTER USER`. Se cubren las cuatro combinaciones de la tabla de decisión.
- Las sentencias de `ADMIN` son solo `CREATE USER`, `ALTER USER` y `GRANT`; los `GRANT` a `BELENSTAR` son exactamente los seis privilegios `CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TYPE` más `GRANT DBA TO BELENSTAR`, y nada más para `ADMIN` aparte de `CREATE USER`, `ALTER USER` y `GRANT` (sin `DROP USER`).
- El DDL se ejecuta en la conexión de `BELENSTAR`, en orden numérico, sin `900_purge.sql`; se detiene en el primer error con salida 3 y el nombre del script.
- `BELENSTAR_READER`: creación idempotente y `GRANT SELECT` solo sobre `VR_*`.
- Códigos de salida 2 y 4 con fallos inyectados en la conexión y en la verificación.
- Contraseña nunca registrada: se capturan stdout, stderr y los archivos creados en el directorio temporal durante cada escenario, incluido un driver que lanza errores con el texto de la sentencia; ninguno contiene la contraseña, y el Wallet temporal se elimina incluso con fallos.
- `deploy.ps1`: prueba de ejemplo con `aws` y el instalador simulados que comprueba que el instalador se invoca antes de crear secretos, Replicator y ESM, que recibe `$OracleAppPassword` como `-SchemaPassword`, que `-ResetPassword` solo se pasa con `$OracleResetSchemaPassword = 'true'`, y que una salida distinta de cero detiene el despliegue.

Revisión estática (`oracle-install-static.test.js`): ningún archivo de `database/oracle/` (incluidos `900_purge.sql` y `queries.example.sql`) contiene `ALTER SESSION SET CURRENT_SCHEMA`, `DROP USER`, ni un identificador calificado con `BELENSTAR.`, `ADMIN.` o `SYS.`; `oracle-install.ps1` no declara un parámetro de nombre de esquema ni escribe la contraseña con `Write-Host`, `Out-File`, `Set-Content` o `Start-Transcript`; `.gitignore` cubre `install/config.ps1` y los Wallet.

### Dobles de prueba

`FakeOracle` (en `tests/helpers/fakeOracle.js`) implementa `execute`/`executeMany`/`commit`/`rollback` para las sentencias que genera `sql.js`; para evitar divergencias, `sql.js` expone cada sentencia con un identificador (`MERGE_CASES`, `DELETE_CASE_MEDIA`, etc.) y el doble interpreta el identificador. Se usan también dobles de S3, Secrets Manager y SQS con `node:test` (`mock`) y un sistema de archivos en memoria para el Wallet.

### Pruebas que no usan propiedades y motivo

IaC y scripts PowerShell (`deploy.ps1`, `destroy.ps1`, `iam-policy.json`), scripts SQL y vistas, y la configuración del Event_Source_Mapping no tienen entradas que varíen de forma significativa y dependen de servicios externos. Se cubren así:

- **Validación local de `deploy.ps1`:** ejemplos con ZIP sin `ewallet.pem`, sin `tnsnames.ora` y con variables vacías (comprueban el mensaje y la ausencia de llamadas a `aws`).
- **Política IAM:** prueba de ejemplo que lee `iam-policy.json`, comprueba que existen `replicator`, `backfiller` y `reconciler` y que ningún `Resource` es `*` en las sentencias de S3, Secrets Manager, DynamoDB Streams y SQS.
- **Scripts SQL e instalador:** `validate.ps1` ejecuta `oracle-install.ps1` dos veces para comprobar la idempotencia (Requerimiento 17.16), verifica con `QUERY_PROBE` que `BELENSTAR` es propietario de `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` y `SYNC_ERROR_LOG` (Requerimiento 17.21) y consulta las vistas.
- **Extremo a extremo:** solo `validate.ps1` contra la infraestructura real (Requerimiento 16.5): crea un caso y un hallazgo, espera hasta 60 s la aparición de las filas, verifica valores, borra los datos y verifica el tombstone.
