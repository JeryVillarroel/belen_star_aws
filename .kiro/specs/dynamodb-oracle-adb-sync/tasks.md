# Implementation Plan: Sincronización DynamoDB → Oracle Autonomous Database

## Overview

El diseño usa JavaScript (Node.js 20, `node-oracledb` thin) para las Lambdas y el ayudante del instalador, y PowerShell para `install/`. Las pruebas usan `node:test` y `fast-check`, sin red. El plan avanza así: esquema Oracle `BELENSTAR`, módulos puros, núcleo de la Replicator, Backfiller, Reconciler, instalador `install/oracle-install.ps1` (con `-SchemaPassword` obligatorio), integración en `deploy.ps1`/`destroy.ps1`/`validate.ps1` y documentación. No se modifica `lambdas/cases` ni `lambdas/sightings`.

## Tasks

- [x] 1. Esquema Oracle `BELENSTAR` (scripts SQL)
  - [x] 1.1 Crear `database/oracle/001_schema.sql` y `002_indexes.sql`
    - Tablas `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `CASE_MEDIA`, `CASE_PUBLISH_RESULTS`, `SIGHTING_MEDIA`, `SYNC_CONTROL`, `SYNC_ERROR_LOG` con `IF NOT EXISTS`, columna `RAW_DOC JSON`, `DOC_HASH`, `LAST_SEQ NUMBER(40,0)`, `IS_DELETED`, `DELETED_AT` y `CHECK` de `STATUS` e `IS_DELETED`
    - Sin claves foráneas físicas entre `SIGHTINGS`/`CASE_HISTORY` y `CASES`
    - Nombres sin calificar propietario, sin `ALTER SESSION SET CURRENT_SCHEMA`, longitudes acordes a `lambdas/shared/validate.js`
    - Índices de `CASES(STATUS, CREATED_AT)`, `CASES(OWNER_SUB, CREATED_AT)`, `CASES(DISAPP_LAT, DISAPP_LON)`, `SIGHTINGS(CASE_ID, CREATED_AT)`, `SIGHTINGS(LOC_LAT, LOC_LON)` y `SYNC_ERROR_LOG(STATE, CREATED_AT)`
    - Separar sentencias con una línea `/`
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6, 5.7, 5.8, 5.9, 5.10, 5.11, 5.12, 5.13, 5.14, 5.15, 5.16, 5.17_

  - [x] 1.2 Crear `003_views.sql`, `004_reader_grants.sql`, `900_purge.sql` y `queries.example.sql`
    - Vistas `V_CASES_ACTIVE`, `V_CASE_SIGHTINGS`, `V_CASE_SUMMARY`, `V_CASE_TIMELINE`, `V_SYNC_STATUS` con `CREATE OR REPLACE VIEW`, excluyendo filas con `IS_DELETED='Y'`
    - Vistas enmascaradas `VR_*` (teléfono, correo, sin `MED_*` ni `RAW_DOC`) y `GRANT SELECT` solo sobre `VR_*` a `BELENSTAR_READER`
    - `900_purge.sql` manual (no se ejecuta en la instalación) y al menos cinco consultas de ejemplo
    - _Requirements: 6.5, 6.6, 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 7.7, 14.7_

  - [ ]* 1.3 Escribir pruebas estáticas del esquema y los scripts
    - Crear `tests/oracle-install-static.test.js`
    - Verificar que `database/oracle/*.sql` no contiene `ALTER SESSION SET CURRENT_SCHEMA`, `DROP USER` ni identificadores calificados con `BELENSTAR.`, `ADMIN.` o `SYS.`
    - Verificar que `.gitignore` cubre `install/config.ps1` y los Wallet
    - _Requirements: 5.15, 5.16, 5.17, 9.13, 17.13_

- [x] 2. Módulos puros de transformación, secuencia y errores
  - [x] 2.1 Implementar `lambdas/shared/oracleSync/transform.js`
    - Funciones `toRows(table, item, opts)`, `fromRawDoc`, `sanitizeItem`, `normalize` y `docHash` (SHA-256) como funciones puras
    - Eliminar `caseToken`, `codeHash`, `tokenHash` en cualquier nivel; `PermanentDataError` sin clave primaria; `null` para opcionales ausentes; atributos desconocidos solo en `rawDoc`
    - Conversión de números a cadena decimal, fechas ISO a UTC y booleanos a `'Y'`/`'N'`
    - _Requirements: 2.3, 11.1, 11.2, 11.4, 11.5, 11.6, 11.7, 14.4_

  - [x] 2.2 Implementar `sequence.js` y `errors.js` en `lambdas/shared/oracleSync/`
    - `compareSeq`, `shouldApply` y `foldFinalState` con `BigInt`
    - `classify(err)` con las clases `TRANSIENT`, `AUTH`, `PERMANENT_DATA`, `PERMANENT_DB` y error desconocido tratado como `TRANSIENT`
    - _Requirements: 3.1, 3.2, 4.5, 4.6, 4.7, 8.11_

  - [ ]* 2.3 Escribir prueba de propiedad de ida y vuelta de la transformación
    - Crear `tests/oracle-sync-transform.test.js` con generadores de `cases`, `sightings` e `history` (mínimo 100 iteraciones)
    - **Property 1: Ida y vuelta de la transformación**
    - **Validates: Requirements 2.3, 10.9, 11.1, 11.2, 11.3, 11.6**

  - [ ]* 2.4 Escribir prueba de propiedad de conversión de tipos y atributos ausentes
    - Crear `tests/oracle-sync-types.test.js`
    - **Property 5: Conversión de tipos y atributos ausentes**
    - **Validates: Requirements 11.4, 11.5**

  - [ ]* 2.5 Escribir prueba de propiedad de ítems sin clave primaria
    - Crear `tests/oracle-sync-keys.test.js`
    - **Property 6: Ítems sin clave primaria son errores permanentes**
    - **Validates: Requirements 11.7, 4.6**

  - [ ]* 2.6 Escribir prueba de propiedad de exclusión de secretos
    - Crear `tests/oracle-sync-secrets.test.js`
    - **Property 7: Exclusión de secretos**
    - **Validates: Requirements 14.4**

  - [ ]* 2.7 Escribir prueba de propiedad de longitudes de columna
    - Crear `tests/oracle-sync-columns.test.js` usando `validateCase` y `validateSighting` de `lambdas/shared/validate.js`
    - **Property 10: Las columnas admiten todos los casos válidos**
    - **Validates: Requirements 5.7, 5.8**

- [x] 3. Núcleo de la Replicator
  - [x] 3.1 Implementar `sql.js` y el doble `tests/helpers/fakeOracle.js`
    - Sentencias con identificador (`MERGE_CASES`, `DELETE_CASE_MEDIA`, etc.), bind variables y `MERGE` con `WHERE t.LAST_SEQ < s.LAST_SEQ`; modo `FORCE` con `GREATEST`
    - `FakeOracle` interpreta los identificadores: `MERGE` condicional, reemplazo de hijas y tombstone
    - _Requirements: 2.6, 3.4, 6.1, 6.2, 6.3, 6.4_

  - [x] 3.2 Implementar `wallet.js`
    - Descarga de S3 a `/tmp/wallet`, extracción solo de `ewallet.pem`, `tnsnames.ora` y `sqlnet.ora` con nombres fijos (sin zip-slip), caché por ETag e `invalidateWallet()`
    - `WalletError` si falta el objeto, el ZIP es inválido o faltan archivos; sin escribir la contraseña del Wallet
    - _Requirements: 8.1, 8.3, 8.4, 8.9, 8.10_

  - [ ]* 3.3 Escribir pruebas unitarias de `wallet.js`
    - Crear `tests/oracle-sync-wallet.test.js` con dobles de S3 y sistema de archivos en memoria
    - Cubrir extracción correcta, ZIP sin `ewallet.pem`, entrada `../../x`, reutilización por ETag e invalidación tras `AUTH`
    - _Requirements: 8.3, 8.4, 8.9, 8.10_

  - [x] 3.4 Implementar `connection.js`
    - Lectura de secretos con Secrets Manager, pool `poolMax: 1`, `configDir`, `walletLocation`, `walletPassword`, alias `ORACLE_SERVICE_NAME`, solo mTLS
    - 3 reintentos de conexión con espera exponencial y jitter para `TRANSIENT`; un reintento para `AUTH`; `closeIfNeeded()` según `ORACLE_KEEP_CONNECTION`
    - _Requirements: 2.7, 4.7, 8.5, 8.6, 8.7, 8.11, 14.1, 15.1, 15.6, 15.7_

  - [x] 3.5 Implementar `apply.js`
    - `applyRow`, `applyBatch` (transacción única) y `applyOne` (ruta lenta por registro), hijas solo si el `MERGE` modificó la fila, tombstone de hijas en `REMOVE`
    - _Requirements: 2.1, 2.2, 2.4, 3.2, 3.3, 3.5, 3.6, 6.1, 6.2, 6.3, 6.4_

  - [ ]* 3.6 Escribir prueba de propiedad de convergencia
    - Crear `tests/oracle-sync-convergence.test.js` con `FakeOracle`, permutaciones y duplicados, secuencias de 40 dígitos
    - **Property 2: Convergencia al evento de mayor secuencia**
    - **Validates: Requirements 2.1, 2.2, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.8, 3.9, 4.10, 6.1, 6.2**

  - [ ]* 3.7 Escribir prueba de propiedad de filas hijas
    - Crear `tests/oracle-sync-children.test.js`
    - **Property 3: Las filas hijas reflejan solo la última imagen aplicada**
    - **Validates: Requirements 6.3, 6.4**

  - [x] 3.8 Implementar `dlq.js` y `metrics.js`
    - Mensajes de DLQ solo con `type`, `sourceTable`, `keys`, `sequenceNumber`, `reasonCode`, `attempts`, `failedAt`
    - Métricas EMF en `<prefijo>/OracleSync` (`RecordsApplied`, `RecordsSkippedStale`, `RecordsFailed`, `BatchDurationMs`, `ReplicationLagSeconds`, `AuthFailures`, métricas de reconciliación)
    - _Requirements: 4.8, 4.9, 13.1, 13.2, 14.5_

  - [ ]* 3.9 Escribir prueba de propiedad de DLQ sin PII
    - Crear `tests/oracle-sync-dlq.test.js`
    - **Property 9: Los mensajes de la DLQ no contienen datos personales**
    - **Validates: Requirements 4.9, 14.5**

  - [x] 3.10 Implementar la Lambda `lambdas/replicator/index.js` y `package.json`
    - Dependencias `oracledb`, `fflate`, `@aws-sdk/*`; sin scripts SQL en el paquete
    - Flujo de lote: tabla por `eventSourceARN`, descarte de origen desconocido, transformación, DLQ de errores permanentes, transacción, actualización de `SYNC_CONTROL`, `batchItemFailures`
    - Acciones `REPLAY_DLQ` (mensajes `RECORD` y `BATCH_INFO`) y `QUERY_PROBE` (solo lectura, con `ownership`); sin acción `INIT_SCHEMA`
    - _Requirements: 2.1, 2.2, 2.4, 2.5, 2.8, 2.9, 4.5, 4.6, 4.10, 8.9, 8.11, 13.1, 13.2, 13.8, 15.3_

  - [ ]* 3.11 Escribir prueba de propiedad de informe de fallos del lote
    - Crear `tests/oracle-sync-handler.test.js` con dobles de `oracledb`, S3, Secrets Manager y SQS
    - **Property 8: Informe de fallos del lote según la clase de error**
    - **Validates: Requirements 4.5, 4.6, 8.9, 8.11, 15.3, 2.4**

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 5. Backfiller
  - [x] 5.1 Implementar `lambdas/backfiller/index.js` y `package.json`
    - `Scan` paginado de 100 ítems, aplicación con `seq = '0'` reutilizando `transform.js` y `apply.js`, limitación de ritmo (25 páginas/s), avance en `SYNC_CONTROL`
    - Devolver `lastEvaluatedKey` si quedan menos de 20 s
    - _Requirements: 10.1, 10.2, 10.3, 10.4, 10.5, 10.6_

  - [ ]* 5.2 Escribir prueba de propiedad de la carga inicial
    - Crear `tests/oracle-sync-backfill-property.test.js` con `FakeOracle`
    - **Property 4: La carga inicial no sobrescribe datos replicados**
    - **Validates: Requirements 10.2, 10.8**

  - [ ]* 5.3 Escribir pruebas unitarias del Backfiller
    - Crear `tests/oracle-sync-backfill.test.js` con paginación, corte por tiempo restante y reloj inyectado
    - _Requirements: 10.4, 10.5, 10.6_

- [x] 6. Reconciler
  - [x] 6.1 Implementar `lambdas/reconciler/index.js` y `package.json`
    - Función pura `diff` (`missing`, `different`, `orphans`), comparación de conteos y de `DOC_HASH`, `repair` en modo `FORCE` sin retroceder `LAST_SEQ`
    - Registro en `SYNC_CONTROL`, métricas y informe solo con claves
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.7_

  - [ ]* 6.2 Escribir prueba de propiedad de diferencias del Reconciler
    - Crear `tests/oracle-sync-reconcile.test.js`
    - **Property 11: Clasificación de diferencias del Reconciler**
    - **Validates: Requirements 12.1, 12.2, 12.3, 12.4, 12.7**

- [x] 7. Instalador del esquema BELENSTAR (`install/oracle-install.ps1`)
  - [x] 7.1 Implementar módulos puros `install/lib/password-policy.js` y `install/lib/ownership.js`
    - `validatePassword` (12 a 30 caracteres, mayúscula, minúscula, dígito, sin `"`, sin espacios, sin `BELENSTAR` en cualquier combinación; devuelve la primera regla incumplida)
    - `redact(text, secrets[])` y `verifyOwnership(rows, expected)`
    - _Requirements: 17.4, 17.5, 17.6, 17.14_

  - [ ]* 7.2 Escribir prueba de propiedad de la política de contraseña
    - Crear `tests/oracle-install-password.test.js`; incluir que el orquestador sale con código 1 sin llamar a `getConnection` del doble
    - **Property 12: Validación de la contraseña del esquema antes de conectar**
    - **Validates: Requirements 17.4, 17.5, 17.22**

  - [ ]* 7.3 Escribir prueba de propiedad de no filtración de la contraseña
    - Crear `tests/oracle-install-redact.test.js` con errores del driver que incluyen `CREATE USER … IDENTIFIED BY "…"`
    - **Property 13: La contraseña nunca aparece en la salida**
    - **Validates: Requirements 17.5, 17.6**

  - [ ]* 7.4 Escribir prueba de propiedad de propiedad de objetos
    - Crear `tests/oracle-install-ownership.test.js`
    - **Property 14: Verificación de propiedad de los objetos**
    - **Validates: Requirements 17.14, 5.15**

  - [x] 7.5 Implementar el ayudante `install/lib/oracle-install.js`
    - `node-oracledb` thin, lectura de credenciales como JSON por entrada estándar, módulo `oracledb` inyectable
    - Conexión 1 como `ADMIN` solo para `CREATE USER`/`ALTER USER`/`GRANT` (seis privilegios mínimos, sin `DBA`, `RESOURCE` ni `ANY`, sin `DROP USER`), tabla de decisión de `-ResetPassword`, creación idempotente de `BELENSTAR_READER`
    - Conexión 2 como `BELENSTAR` para ejecutar `database/oracle/*.sql` en orden numérico (sin `900_purge.sql`), verificación con `ALL_OBJECTS` y `verifyOwnership`
    - Mensajes de error construidos desde `err.code` y la etapa, con `redact`; códigos de salida 0 a 4
    - _Requirements: 17.7, 17.8, 17.9, 17.10, 17.11, 17.12, 17.13, 17.14, 17.15, 17.16, 17.17, 14.2, 14.3_

  - [x] 7.6 Implementar `install/oracle-install.ps1`
    - Parámetros `-SchemaPassword` (comprobado manualmente, sin solicitud interactiva ni valor por defecto), `-ReaderPassword`, `-WalletZipPath`, `-WalletPassword`, `-ServiceName`, `-AdminUser`, `-AdminPassword`, `-TablespaceQuota`, `-ResetPassword`; sin parámetro de nombre de esquema
    - Conversión a `SecureString`, validación local antes de conectar (política, ZIP con `ewallet.pem` y `tnsnames.ora`, cuota), Wallet temporal con ACL restringida eliminado en `finally`, entrega de secretos al ayudante por entrada estándar y mensajes en español
    - Sin `Write-Host`, `Out-File`, `Set-Content` ni `Start-Transcript` con la contraseña
    - _Requirements: 17.1, 17.2, 17.3, 17.4, 17.5, 17.6, 17.7, 17.17, 8.12, 8.13_

  - [ ]* 7.7 Escribir pruebas del flujo del instalador con doble de `oracledb`
    - Crear `tests/helpers/fakeOracleAdmin.js` y `tests/oracle-install-flow.test.js`
    - Cubrir: ausencia de `-SchemaPassword`, usuario nuevo y existente con y sin `-ResetPassword`, lista exacta de `GRANT`, DDL como `BELENSTAR` en orden, códigos de salida 2, 3 y 4, limpieza del Wallet temporal y ausencia de la contraseña en stdout, stderr y archivos temporales
    - Ampliar `tests/oracle-install-static.test.js` (nuevo archivo `tests/oracle-install-static-ps.test.js`) para comprobar que `oracle-install.ps1` no declara parámetro de esquema ni escribe la contraseña
    - _Requirements: 17.3, 17.8, 17.9, 17.10, 17.11, 17.12, 17.13, 17.15, 17.17_

- [x] 8. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 9. Integración en `install/`
  - [x] 9.1 Habilitar DynamoDB Streams en `database/*.table.json`
    - Agregar `StreamSpecification` con `NEW_AND_OLD_IMAGES` a `cases`, `sightings` e `history`
    - _Requirements: 1.1, 1.3_

  - [x] 9.2 Actualizar `install/config.example.ps1` y `.gitignore`
    - Variables `$OracleSyncEnabled`, `$OracleWalletZipPath`, `$OracleWalletPassword`, `$OracleServiceName`, `$OracleAdminUser`, `$OracleAdminPassword`, `$OracleAppUser` (fijo `BELENSTAR`), `$OracleAppPassword`, `$OracleReaderPassword`, `$OracleResetSchemaPassword`, `$OraclePurgeDays`, `$SyncBatchSize`, `$SyncBatchWindowSeconds`, `$SyncReservedConcurrency`, `$OracleSkipBackfill`, `$OracleReconcileSchedule`, `$SyncAlarmEmail`, `$SyncMaxRetryAttempts`, `$OracleKeepConnection`, con comentarios en español (reglas de contraseña, distinción entre contraseña del Wallet y de `ADMIN`)
    - Agregar `install/config.ps1`, `*.wallet.zip`, `Wallet_*.zip` y `wallet/` a `.gitignore`
    - _Requirements: 8.14, 9.1, 9.13, 17.20_

  - [x] 9.3 Agregar documentos `replicator`, `backfiller` y `reconciler` a `install/iam-policy.json`
    - Marcadores `__WALLET_BUCKET__`, `__DLQ_ARN__`, `__WALLET_KEY__`; sin comodines en recursos de S3, Secrets Manager, DynamoDB Streams y SQS
    - _Requirements: 8.8, 9.9, 14.6_

  - [ ]* 9.4 Escribir prueba unitaria de la política IAM
    - Crear `tests/oracle-sync-iam.test.js`: existen los tres documentos y ningún `Resource` es `*` en las sentencias indicadas
    - _Requirements: 8.8, 9.9, 14.6_

  - [x] 9.5 Modificar `install/deploy.ps1`: validación local e invocación del instalador
    - Bloque condicional por `$OracleSyncEnabled`; validación local previa a cualquier llamada a AWS (variables obligatorias, ZIP existente con `ewallet.pem` y `tnsnames.ora`, mensajes en español); sin cambios si está deshabilitado
    - Habilitar o conservar streams en tablas existentes (detenerse si el `StreamViewType` es distinto)
    - Invocar `oracle-install.ps1` con `-SchemaPassword $OracleAppPassword`, `-ResetPassword` solo si `$OracleResetSchemaPassword` es `'true'`, antes de crear secretos, Lambdas y ESM; detenerse si `$LASTEXITCODE` es distinto de cero
    - _Requirements: 1.2, 8.12, 8.13, 9.2, 9.3, 9.7, 9.8, 9.14, 17.18, 17.19_

  - [x] 9.6 Modificar `install/deploy.ps1`: recursos AWS de sincronización
    - Wallet_Bucket (acceso público bloqueado, cifrado, versionado, política TLS) y subida del Wallet; secretos `<prefijo>/oracle/wallet-password` y `<prefijo>/oracle/app-credentials` sin imprimir valores; DLQ con cifrado y retención de 14 días
    - Roles IAM, empaquetado y despliegue de Replicator (nodejs20.x, 60 s, concurrencia reservada), Backfiller y Reconciler; retención de logs de 30 días
    - Escribir `walletBucket`, `syncDlqUrl` y ARN de secretos en `.outputs.json`
    - _Requirements: 8.1, 8.2, 9.4, 9.5, 9.6, 9.12, 4.8, 4.11, 13.7, 14.3_

  - [x] 9.7 Modificar `install/deploy.ps1`: ESM, alarmas, backfill y Scheduler
    - Tres Event_Source_Mapping (`BatchSize`, ventana, `TRIM_HORIZON`, `ParallelizationFactor=1`, `ReportBatchItemFailures`, `BisectBatchOnFunctionError`, reintentos y edad máxima, `OnFailure` a la DLQ), creación o actualización idempotente
    - Alarmas de `IteratorAge`, DLQ, `Errors` y `AuthFailures`, tema SNS con `$SyncAlarmEmail`, ejecución del Backfiller en bucle salvo `$OracleSkipBackfill`, regla de EventBridge Scheduler para el Reconciler
    - _Requirements: 1.4, 4.1, 4.2, 4.3, 4.4, 9.6, 9.8, 10.7, 12.6, 13.3, 13.4, 13.5, 13.6_

  - [x] 9.8 Modificar `install/destroy.ps1`
    - Eliminar Lambdas, ESM, DLQ, secretos, SNS, alarmas, regla de Scheduler y Wallet_Bucket con sus versiones; no tocar Oracle_DB
    - _Requirements: 9.10_

  - [x] 9.9 Modificar `install/validate.ps1`
    - Ejecutar `oracle-install.ps1` dos veces (idempotencia), verificar con `QUERY_PROBE` la propiedad de `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` y `SYNC_ERROR_LOG` por `BELENSTAR`
    - Prueba de extremo a extremo: crear caso y hallazgo, esperar hasta 60 s, verificar valores, borrar y comprobar el tombstone
    - _Requirements: 9.11, 16.5, 17.16, 17.21_

  - [ ]* 9.10 Escribir pruebas de ejemplo de `deploy.ps1` con `aws` e instalador simulados
    - Crear `tests/oracle-sync-deploy.test.js`: validación local sin llamadas a `aws`, el instalador se invoca antes de secretos, Replicator y ESM, `-ResetPassword` solo con `'true'`, y una salida distinta de cero detiene el despliegue
    - _Requirements: 8.12, 8.13, 9.2, 9.14, 17.18, 17.19_

- [x] 10. Documentación operativa
  - [x] 10.1 Crear `install/README-oracle-sync.md`
    - Uso independiente del instalador y aviso del historial de PSReadLine; rotación del secreto y del Wallet y de la contraseña de `BELENSTAR` (`$OracleResetSchemaPassword`)
    - PII fuera de la región AWS, ausencia de ACL por IP y de IP de salida fija, recuperación tras caída mayor de 24 h, riesgo de reintentos finitos, costos y límites de la edición Free
    - _Requirements: 14.8, 14.9, 14.10, 15.2, 15.4, 15.5_

- [x] 11. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Las sub-tareas marcadas con `*` son opcionales y pueden omitirse para un MVP más rápido.
- Cada tarea referencia requisitos específicos para trazabilidad.
- Las pruebas de propiedades usan `fast-check` con al menos 100 iteraciones y la etiqueta `Feature: dynamodb-oracle-adb-sync, Property N`.
- Las pruebas no usan red, AWS ni Oracle; la verificación contra infraestructura real es solo `validate.ps1`.
- Este flujo solo crea artefactos de planificación; no implementa la funcionalidad.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "2.1", "2.2"] },
    { "id": 1, "tasks": ["1.2", "2.3", "3.1", "3.2"] },
    { "id": 2, "tasks": ["1.3", "2.4", "3.3", "3.4", "3.8"] },
    { "id": 3, "tasks": ["2.5", "3.5", "3.9"] },
    { "id": 4, "tasks": ["2.6", "3.6", "3.10"] },
    { "id": 5, "tasks": ["2.7", "3.7", "3.11"] },
    { "id": 6, "tasks": ["4"] },
    { "id": 7, "tasks": ["5.1", "6.1", "7.1"] },
    { "id": 8, "tasks": ["5.2", "6.2", "7.2", "7.5"] },
    { "id": 9, "tasks": ["5.3", "7.3", "7.6"] },
    { "id": 10, "tasks": ["7.4", "7.7"] },
    { "id": 11, "tasks": ["8"] },
    { "id": 12, "tasks": ["9.1", "9.2", "9.3"] },
    { "id": 13, "tasks": ["9.4", "9.5"] },
    { "id": 14, "tasks": ["9.6", "9.8", "9.9"] },
    { "id": 15, "tasks": ["9.7"] },
    { "id": 16, "tasks": ["9.10", "10.1"] },
    { "id": 17, "tasks": ["11"] }
  ]
}
```
