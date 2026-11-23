# Requirements Document

## Introduction

Esta funcionalidad replica de forma asíncrona los registros de DynamoDB de la plataforma de personas desaparecidas (prefijo `belen-star`) hacia una base de datos Oracle Autonomous Database 26ai Free (carga de trabajo transaccional). La base Oracle sirve como respaldo (backup) y como medio de consulta de casos mediante SQL.

Alcance de replicación, verificado en el código existente:

- **Nuevo Caso**: tabla DynamoDB `<prefijo>-cases` (clave `caseId`; la crea `lambdas/cases` con `status` inicial `ACTIVO`; estados `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, `CERRADO`; documento anidado con `person`, `physical`, `disappearance`, `medical`, `legal`, `complainant`, `media`, `publishResults`).
- **Posible Hallazgo**: tabla DynamoDB `<prefijo>-sightings` (clave `sightingId`, índice por `caseId`; la crea `lambdas/sightings` con `location`, `description`, `seenAt`, `reporter`, `mediaKeys`, `matchScore`, `matchDetails`, `likelyMatch`).
- **Historial del caso**: tabla `<prefijo>-history` (clave `caseId` + `ts`), replicada como tabla hija de auditoría del caso.

Mecanismo: DynamoDB Streams con una Lambda replicadora (Node.js 20, `node-oracledb` en modo thin) conectada a Oracle por mTLS con Wallet almacenado en S3. La base de datos Oracle ya existe y es accesible desde Internet, por lo que la Lambda se ejecuta fuera de una VPC. El despliegue se integra en los scripts existentes de `install/` (`deploy.ps1`, `destroy.ps1`, `validate.ps1`, `iam-policy.json`, `config.example.ps1`) y reutiliza el prefijo de recursos (`lib/prefix.js`, marcador `__PREFIX__`).

## Glossary

- **Sync_System**: Conjunto de componentes de esta funcionalidad (streams, Lambda replicadora, DLQ, scripts, esquema Oracle).
- **Replicator**: Función Lambda `<prefijo>-replicator` que procesa registros de DynamoDB Streams y los aplica en Oracle.
- **Backfiller**: Función Lambda `<prefijo>-backfiller` (o modo de la Replicator) que carga en Oracle los registros ya existentes en DynamoDB.
- **Reconciler**: Función Lambda `<prefijo>-reconciler` que compara DynamoDB con Oracle y reporta diferencias.
- **Oracle_DB**: Instancia de Oracle Autonomous Database 26ai Free (Transaction Processing) ya creada y accesible desde Internet.
- **Oracle_Schema**: Esquema (usuario) de Oracle_DB de nombre fijo `BELENSTAR`, propietario de todos los objetos de base de datos creados por Sync_System (tablas, índices, vistas, secuencias, paquetes, procedimientos y demás).
- **Oracle_Reader**: Usuario de solo lectura `BELENSTAR_READER` de Oracle_DB para analistas.
- **Oracle_Install_Script**: Script `install/oracle-install.ps1` que aprovisiona los usuarios `BELENSTAR` y `BELENSTAR_READER` y los objetos del Oracle_Schema en Oracle_DB.
- **Schema_Password**: Contraseña del usuario `BELENSTAR`, recibida como argumento (`-SchemaPassword`) del Oracle_Install_Script.
- **Wallet**: Archivo ZIP de credenciales del cliente de Oracle_DB (mTLS) descargado desde la consola de Oracle Cloud.
- **Wallet_PEM**: Archivo `ewallet.pem` contenido en el Wallet, que usa `node-oracledb` en modo thin junto con `tnsnames.ora`.
- **Wallet_Bucket**: Bucket S3 privado de Sync_System donde se almacena el Wallet (puede ser distinto del bucket de multimedia `<prefijo>-media-<cuenta>`).
- **Secrets_Store**: AWS Secrets Manager.
- **Stream_Record**: Registro de DynamoDB Streams con `eventName` (`INSERT`, `MODIFY`, `REMOVE`), `Keys`, `NewImage`, `OldImage` y `SequenceNumber`.
- **Sequence_Number**: Valor numérico de `SequenceNumber` de un Stream_Record, que crece de forma monótona por clave de ítem.
- **DLQ**: Cola SQS `<prefijo>-sync-dlq` que recibe lotes o registros que agotaron los reintentos.
- **Event_Source_Mapping**: Asociación entre un stream de DynamoDB y la Replicator.
- **Raw_Document**: Documento DynamoDB completo, deserializado a JSON, almacenado en una columna `JSON` de Oracle_DB.
- **Tombstone**: Marca de borrado lógico (`IS_DELETED = 'Y'` y `DELETED_AT`) que conserva la fila en Oracle_DB tras un `REMOVE` en DynamoDB.
- **Sync_Control**: Tabla de Oracle_Schema que registra, por entidad, el último Sequence_Number aplicado y el estado de sincronización.
- **Sync_Error_Log**: Tabla de Oracle_Schema que registra los fallos de replicación por registro.
- **Case_Views**: Vistas SQL de Oracle_Schema orientadas a consulta de casos y hallazgos.
- **Config_File**: Archivo `install/config.ps1` (plantilla `install/config.example.ps1`).
- **PII**: Datos personales de personas desaparecidas, denunciantes y reportantes (nombre, teléfono, correo, datos médicos, ubicación, fotografías).

## Requirements

### Requirement 1: Captura de cambios en DynamoDB

**User Story:** Como administrador de la plataforma, quiero que cada operación de creación, modificación o borrado sobre casos y hallazgos genere un evento de cambio, para que Oracle_DB se actualice sin modificar la lógica de las Lambdas existentes.

#### Acceptance Criteria

1. THE Sync_System SHALL habilitar DynamoDB Streams con `StreamViewType` igual a `NEW_AND_OLD_IMAGES` en las tablas `<prefijo>-cases`, `<prefijo>-sightings` y `<prefijo>-history`.
2. WHEN `deploy.ps1` se ejecuta sobre tablas que ya tienen un stream habilitado con el mismo `StreamViewType`, THE Sync_System SHALL conservar el stream existente sin error y sin recrear la tabla.
3. WHEN `deploy.ps1` crea las tablas desde `database/*.table.json`, THE Sync_System SHALL incluir la `StreamSpecification` de las tres tablas replicadas en el JSON de definición.
4. THE Sync_System SHALL crear un Event_Source_Mapping por cada tabla replicada hacia la Replicator.
5. THE Sync_System SHALL ejecutar la replicación sin cambiar el código de `lambdas/cases` ni de `lambdas/sightings` y sin aumentar la latencia de sus respuestas HTTP.
6. WHEN una operación `PutItem`, `UpdateItem`, `DeleteItem` o `TransactWriteItems` modifica un ítem de las tablas replicadas, THE Sync_System SHALL entregar el cambio a la Replicator mediante el stream.

### Requirement 2: Función Replicadora

**User Story:** Como administrador, quiero una Lambda replicadora que aplique los cambios en Oracle_DB, para mantener un respaldo consultable por SQL.

#### Acceptance Criteria

1. WHEN la Replicator recibe un Stream_Record `INSERT` o `MODIFY`, THE Replicator SHALL insertar o actualizar (upsert) la fila correspondiente en Oracle_DB usando la clave primaria del ítem.
2. WHEN la Replicator recibe un Stream_Record `REMOVE`, THE Replicator SHALL aplicar el Tombstone a la fila correspondiente conforme al Requerimiento 6.
3. THE Replicator SHALL deserializar `NewImage` y `OldImage` desde el formato de atributos de DynamoDB a JSON antes de aplicarlos.
4. THE Replicator SHALL aplicar todos los registros de un lote dentro de una transacción Oracle por lote, con `COMMIT` solo cuando todos los registros del lote se aplicaron.
5. WHEN la Replicator procesa un lote de hasta 100 registros, THE Replicator SHALL finalizar el lote dentro del tiempo límite configurado de la función (60 s como valor inicial, alineado con la Lambda `sightings`).
6. THE Replicator SHALL usar Node.js 20 (`nodejs20.x`), `node-oracledb` en modo thin y sentencias SQL con variables de enlace (bind variables).
7. THE Replicator SHALL reutilizar la conexión o el pool de Oracle entre invocaciones del mismo entorno de ejecución.
8. WHEN un Stream_Record pertenece a una tabla distinta de las tres replicadas, THE Replicator SHALL descartarlo, registrar un evento de advertencia y continuar con el siguiente registro.
9. THE Replicator SHALL recibir los nombres de tablas y recursos mediante variables de entorno con el mismo formato de las Lambdas existentes (`TABLE_CASES`, `TABLE_SIGHTINGS`, `TABLE_HISTORY`).

### Requirement 3: Idempotencia y orden

**User Story:** Como administrador, quiero que reintentos y eventos desordenados no corrompan los datos de respaldo, para confiar en que Oracle_DB refleja el último estado de DynamoDB.

#### Acceptance Criteria

1. THE Replicator SHALL almacenar en cada fila replicada de casos y hallazgos el Sequence_Number del último Stream_Record aplicado, como valor numérico comparable.
2. WHEN la Replicator aplica un Stream_Record cuyo Sequence_Number es menor o igual al almacenado en la fila destino, THE Replicator SHALL omitir la escritura y contar el registro como aplicado.
3. WHEN la Replicator aplica el mismo Stream_Record dos veces, THE Replicator SHALL dejar Oracle_DB en el mismo estado que tras aplicarlo una sola vez (idempotencia).
4. THE Replicator SHALL implementar el upsert con una única sentencia `MERGE` que incluya la condición de Sequence_Number en la cláusula de actualización.
5. WHEN un Stream_Record `MODIFY` llega para una fila que no existe en Oracle_DB, THE Replicator SHALL insertar la fila completa a partir de `NewImage`.
6. WHEN un Stream_Record `REMOVE` llega para una fila que no existe en Oracle_DB, THE Replicator SHALL crear una fila con Tombstone usando `Keys` y `OldImage` si está disponible.
7. THE Event_Source_Mapping SHALL conservar el orden por clave de ítem de DynamoDB Streams (un shard procesa un solo lote a la vez por clave) usando `ParallelizationFactor` igual a 1.
8. FOR ALL secuencias de Stream_Record de un mismo ítem aplicadas en cualquier orden o con duplicados, THE Replicator SHALL dejar en Oracle_DB el estado del Stream_Record con mayor Sequence_Number (propiedad de convergencia).
9. THE Replicator SHALL derivar la columna de fecha de origen a partir de `ApproximateCreationDateTime` del Stream_Record para trazabilidad de la última sincronización.

### Requirement 4: Lotes, reintentos, DLQ y manejo de fallos

**User Story:** Como administrador, quiero que los fallos transitorios se reintenten y los permanentes se aíslen, para no perder cambios ni bloquear la replicación.

#### Acceptance Criteria

1. THE Event_Source_Mapping SHALL usar `BatchSize` igual a 100, `MaximumBatchingWindowInSeconds` igual a 5 y `StartingPosition` igual a `TRIM_HORIZON` como valores iniciales configurables.
2. THE Event_Source_Mapping SHALL habilitar `ReportBatchItemFailures` y `BisectBatchOnFunctionError` para aislar registros fallidos.
3. THE Event_Source_Mapping SHALL configurar `MaximumRetryAttempts` igual a 5 y `MaximumRecordAgeInSeconds` igual a 86400 como valores iniciales configurables.
4. THE Event_Source_Mapping SHALL configurar la DLQ como destino `OnFailure`.
5. IF Oracle_DB no responde, rechaza la conexión o agota el tiempo de espera, THEN THE Replicator SHALL devolver el primer registro fallido en `batchItemFailures` para que DynamoDB Streams reintente desde ese registro.
6. IF un Stream_Record no se puede transformar por datos inválidos (error permanente), THEN THE Replicator SHALL registrar el error en Sync_Error_Log, enviar el registro a la DLQ y continuar con los registros siguientes del lote.
7. IF un error es de tipo transitorio (por ejemplo `ORA-12170`, `ORA-12541`, `ORA-03113`, `NJS-040`, tiempo de espera de conexión), THEN THE Replicator SHALL reintentar la conexión hasta 3 veces con espera exponencial y jitter antes de reportar el fallo.
8. THE DLQ SHALL tener retención de mensajes de 14 días y cifrado en reposo.
9. THE Sync_System SHALL incluir en cada mensaje de la DLQ la tabla de origen, las claves del ítem, el Sequence_Number y el motivo del fallo, sin incluir `NewImage` ni `OldImage` con PII.
10. WHEN un operador invoca la función de reproceso con mensajes de la DLQ, THE Replicator SHALL aplicar esos registros con las mismas reglas de idempotencia del Requerimiento 3 y eliminar de la DLQ los mensajes aplicados.
11. THE Replicator SHALL configurar concurrencia reservada con valor inicial 2 para limitar las sesiones abiertas contra Oracle_DB Free.

### Requirement 5: Esquema relacional en Oracle

**User Story:** Como analista, quiero tablas relacionales normalizadas con el documento original conservado, para consultar casos con SQL y restaurar datos si hace falta.

#### Acceptance Criteria

1. THE Oracle_Schema SHALL contener la tabla `CASES` con clave primaria `CASE_ID` y columnas relacionales para estado (`STATUS`), propietario (`OWNER_SUB`), fechas de creación y actualización, datos de la persona, descripción física, datos de la desaparición (fecha, latitud, longitud, dirección, vestimenta, circunstancias), datos médicos, estado legal y datos del denunciante.
2. THE Oracle_Schema SHALL contener la tabla `SIGHTINGS` con clave primaria `SIGHTING_ID`, clave foránea lógica a `CASES(CASE_ID)`, ubicación, descripción, fecha de avistamiento, reportante, `MATCH_SCORE`, `MATCH_THRESHOLD` y `LIKELY_MATCH`.
3. THE Oracle_Schema SHALL contener tablas hijas normalizadas para los arreglos del documento: `CASE_MEDIA` (foto principal y secundarias por `CASE_ID`), `CASE_PUBLISH_RESULTS` (resultado por canal de publicación) y `SIGHTING_MEDIA` (claves de multimedia por `SIGHTING_ID`).
4. THE Oracle_Schema SHALL contener la tabla `CASE_HISTORY` con clave primaria compuesta `CASE_ID` y `TS`, que replica `<prefijo>-history`.
5. THE Oracle_Schema SHALL almacenar en `CASES`, `SIGHTINGS` y `CASE_HISTORY` una columna `RAW_DOC` de tipo `JSON` con el Raw_Document completo.
6. THE Oracle_Schema SHALL incluir en `CASES` y `SIGHTINGS` las columnas `LAST_SEQ` (numérica), `SOURCE_EVENT_AT`, `SYNCED_AT`, `IS_DELETED` y `DELETED_AT`.
7. THE Oracle_Schema SHALL definir las columnas con tipos y longitudes que admitan los límites de validación de `lambdas/shared/validate.js` (por ejemplo `fullName` hasta 200, `email` hasta 254, `description` hasta 3000 caracteres).
8. THE Oracle_Schema SHALL definir restricciones `CHECK` para `STATUS` con los valores `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO` y `CERRADO`, y para `IS_DELETED` con los valores `Y` y `N`.
9. THE Oracle_Schema SHALL crear índices sobre `CASES(STATUS, CREATED_AT)`, `CASES(OWNER_SUB, CREATED_AT)`, `SIGHTINGS(CASE_ID, CREATED_AT)` y sobre las columnas de ubicación necesarias para búsquedas por coordenadas.
10. THE Oracle_Schema SHALL contener la tabla Sync_Control con una fila por entidad replicada (nombre de tabla de origen, último `SequenceNumber` aplicado, fecha de última sincronización, conteo de filas aplicadas y de errores).
11. THE Oracle_Schema SHALL contener la tabla Sync_Error_Log con tabla de origen, claves, Sequence_Number, código de error, mensaje, número de intentos, fecha y estado (`PENDIENTE`, `REPROCESADO`, `DESCARTADO`).
12. THE Oracle_Schema SHALL no declarar claves foráneas físicas entre `SIGHTINGS`/`CASE_HISTORY` y `CASES`, para admitir la llegada de eventos fuera de orden entre tablas.
13. THE Sync_System SHALL entregar el esquema como scripts SQL versionados e idempotentes en `database/oracle/` (por ejemplo `001_schema.sql`, `002_indexes.sql`, `003_views.sql`) que se pueden ejecutar más de una vez sin error.
14. THE Oracle_Schema SHALL excluir las tablas `users`, `verifications`, `phone-claims` y `activity` de la replicación.
15. THE Sync_System SHALL crear todos los objetos de base de datos de esta funcionalidad (tablas, índices, vistas, secuencias, paquetes, procedimientos, disparadores y restricciones) dentro del esquema `BELENSTAR`, y ningún objeto en los esquemas `ADMIN`, `SYS` u otros.
16. THE Sync_System SHALL referenciar los objetos en los scripts SQL de `database/oracle/` sin calificar el nombre del propietario, de modo que su propietario sea el usuario conectado (`BELENSTAR`).
17. THE Sync_System SHALL usar el nombre fijo `BELENSTAR` para el esquema, sin parámetro ni variable de configuración que lo modifique.

### Requirement 6: Borrado lógico y retención

**User Story:** Como responsable de datos, quiero conservar en Oracle los casos borrados en DynamoDB, para que el respaldo sirva de recuperación y auditoría.

#### Acceptance Criteria

1. WHEN la Replicator aplica un Stream_Record `REMOVE`, THE Replicator SHALL actualizar `IS_DELETED` a `Y`, fijar `DELETED_AT` y conservar `RAW_DOC` con el último documento conocido.
2. WHEN la Replicator aplica un Stream_Record `INSERT` o `MODIFY` sobre una fila con Tombstone y un Sequence_Number mayor, THE Replicator SHALL restablecer `IS_DELETED` a `N` y limpiar `DELETED_AT`.
3. WHEN un caso recibe Tombstone, THE Replicator SHALL aplicar Tombstone también a las filas hijas de `CASE_MEDIA` y `CASE_PUBLISH_RESULTS` de ese caso.
4. WHEN la Replicator actualiza un caso, THE Replicator SHALL reemplazar el conjunto de filas hijas de ese caso por el contenido de `NewImage` dentro de la misma transacción.
5. WHERE la variable `ORACLE_PURGE_DAYS` es mayor que cero, THE Sync_System SHALL ofrecer un script SQL de purga física de filas con Tombstone anteriores a ese número de días, que un operador ejecuta de forma manual.
6. THE Case_Views SHALL excluir por defecto las filas con `IS_DELETED = 'Y'`.

### Requirement 7: Vistas para consulta de casos

**User Story:** Como analista, quiero vistas SQL listas para usar, para consultar casos y hallazgos sin conocer la estructura interna de las tablas.

#### Acceptance Criteria

1. THE Oracle_Schema SHALL proveer la vista `V_CASES_ACTIVE` con los casos no borrados y sus datos principales de persona, desaparición y denunciante.
2. THE Oracle_Schema SHALL proveer la vista `V_CASE_SIGHTINGS` que une cada caso con sus hallazgos, ordenados por `CREATED_AT` descendente.
3. THE Oracle_Schema SHALL proveer la vista `V_CASE_SUMMARY` con conteo de hallazgos, conteo de hallazgos con `LIKELY_MATCH` verdadero y fecha del último hallazgo por caso.
4. THE Oracle_Schema SHALL proveer la vista `V_CASE_TIMELINE` con el historial de estados de cada caso ordenado por `TS`.
5. THE Oracle_Schema SHALL proveer la vista `V_SYNC_STATUS` con el último Sequence_Number, la fecha de última sincronización y la cantidad de errores pendientes por entidad.
6. THE Sync_System SHALL entregar un archivo de consultas de ejemplo `database/oracle/queries.example.sql` con al menos cinco consultas (casos por estado, casos por rango de fechas, hallazgos probables, casos sin hallazgos, casos eliminados en DynamoDB).
7. THE Oracle_Schema SHALL contener un usuario de solo lectura Oracle_Reader (`BELENSTAR_READER`) con privilegio `SELECT` únicamente sobre las vistas, para analistas.

### Requirement 8: Conexión a Oracle mediante Wallet en S3

**User Story:** Como administrador de seguridad, quiero que la conexión use el Wallet almacenado de forma privada en S3, para proteger las credenciales de acceso a la base de datos.

#### Acceptance Criteria

1. THE Sync_System SHALL almacenar el Wallet en el Wallet_Bucket bajo una clave configurable (`wallet/Wallet_<nombre>.zip` como valor inicial).
2. THE Wallet_Bucket SHALL bloquear todo acceso público, cifrar los objetos con SSE-KMS o AES256, habilitar versionado y denegar peticiones sin TLS mediante política de bucket.
3. WHEN la Replicator inicia un entorno de ejecución en frío, THE Replicator SHALL descargar el Wallet desde S3 a `/tmp`, extraerlo y reutilizarlo en las invocaciones siguientes del mismo entorno.
4. WHEN el ETag del objeto Wallet en S3 cambia, THE Replicator SHALL volver a descargar el Wallet en la siguiente invocación en frío.
5. THE Replicator SHALL obtener la contraseña del Wallet y las credenciales del usuario de Oracle_Schema desde el Secrets_Store y no desde variables de entorno ni código.
6. THE Replicator SHALL conectarse con `node-oracledb` en modo thin usando `configDir`, `walletLocation` (directorio con Wallet_PEM), `walletPassword` y el alias de servicio de `tnsnames.ora`.
7. THE Replicator SHALL seleccionar el alias de servicio (`_high`, `_medium`, `_low` o `_tp`) según la variable `ORACLE_SERVICE_NAME`, con valor inicial `<base>_low` para limitar el consumo de recursos.
8. THE Sync_System SHALL configurar el rol IAM de la Replicator con `s3:GetObject` solo sobre la clave del Wallet, `secretsmanager:GetSecretValue` solo sobre los secretos de Sync_System, permisos de lectura de DynamoDB Streams solo sobre los tres streams y `sqs:SendMessage` solo sobre la DLQ.
9. IF el Wallet no existe en S3, no se puede extraer o no contiene Wallet_PEM, THEN THE Replicator SHALL registrar un error que identifica la causa y devolver todos los registros del lote como fallidos.
10. THE Replicator SHALL borrar el Wallet y los archivos temporales de `/tmp` cuando el entorno de ejecución se reciclan solo por el ciclo de vida de Lambda, y no escribir la contraseña del Wallet en ningún archivo.
11. IF la autenticación en Oracle_DB falla por credenciales inválidas, THEN THE Replicator SHALL no reintentar más de una vez, registrar el error y emitir una alarma conforme al Requerimiento 13.
12. WHERE `$OracleSyncEnabled` es `'true'`, THE `deploy.ps1` SHALL verificar, antes de cualquier llamada a AWS, que el archivo ZIP indicado en `$OracleWalletZipPath` contenga `ewallet.pem` y `tnsnames.ora`.
13. IF el ZIP del Wallet no contiene `ewallet.pem` o `tnsnames.ora`, THEN THE `deploy.ps1` SHALL detenerse con un mensaje en español que indique cuál de los dos archivos falta, sin llamar a AWS.
14. THE Sync_System SHALL usar como contraseña del Wallet (`$OracleWalletPassword`) la definida al descargar el Wallet desde la consola de Oracle Cloud, distinta de la contraseña del usuario `ADMIN`, y SHALL documentar esa distinción en `install/config.example.ps1`.

### Requirement 9: Configuración inicial y despliegue

**User Story:** Como administrador, quiero que `deploy.ps1` y los scripts asociados preparen todo lo necesario, para tener la replicación operativa con un solo comando sobre una base de datos ya creada.

#### Acceptance Criteria

1. THE Sync_System SHALL ampliar `install/config.example.ps1` con las variables `$OracleSyncEnabled`, `$OracleWalletZipPath`, `$OracleWalletPassword`, `$OracleServiceName`, `$OracleAdminUser`, `$OracleAdminPassword`, `$OracleAppUser` (valor fijo `BELENSTAR`, no configurable), `$OracleAppPassword` (Schema_Password), `$OracleReaderPassword`, `$OracleResetSchemaPassword`, `$OraclePurgeDays`, `$SyncBatchSize`, `$SyncBatchWindowSeconds` y `$SyncReservedConcurrency`, cada una con comentario en español.
2. WHERE `$OracleSyncEnabled` es `'true'`, THE `deploy.ps1` SHALL validar localmente, antes de cualquier llamada a AWS, que las variables obligatorias de Oracle no estén vacías y que `$OracleWalletZipPath` apunte a un archivo existente.
3. WHERE `$OracleSyncEnabled` es `'false'` o no está definido, THE `deploy.ps1` SHALL omitir todos los pasos de sincronización con Oracle y mantener el comportamiento actual.
4. WHEN `deploy.ps1` se ejecuta con la sincronización habilitada, THE `deploy.ps1` SHALL crear el Wallet_Bucket con la configuración del Requerimiento 8 y subir el Wallet al bucket.
5. WHEN `deploy.ps1` se ejecuta con la sincronización habilitada, THE `deploy.ps1` SHALL crear o actualizar los secretos del Secrets_Store (`<prefijo>/oracle/wallet-password`, `<prefijo>/oracle/app-credentials`, este último con usuario `BELENSTAR` y el Schema_Password) sin imprimir sus valores en consola.
6. WHEN `deploy.ps1` se ejecuta con la sincronización habilitada, THE `deploy.ps1` SHALL crear la DLQ, habilitar los streams, crear el rol IAM de la Replicator, empaquetar y desplegar la Replicator, y crear o actualizar los Event_Source_Mapping.
7. WHEN `deploy.ps1` se ejecuta con la sincronización habilitada, THE `deploy.ps1` SHALL invocar el Oracle_Install_Script (paso de aprovisionamiento `INIT_SCHEMA`) pasándole el Schema_Password como argumento `-SchemaPassword`, para que cree los usuarios `BELENSTAR` y `BELENSTAR_READER`, las cuotas de tablespace y ejecute los scripts SQL de `database/oracle/` en orden, conforme al Requerimiento 17.
8. THE `deploy.ps1` SHALL ser idempotente: una segunda ejecución con los mismos valores SHALL conservar los recursos existentes y los datos de Oracle_DB sin error.
9. THE `install/iam-policy.json` SHALL incluir un documento para `replicator`, uno para `backfiller` y uno para `reconciler`, con el formato de los documentos existentes y los marcadores `__REGION__`, `__ACCOUNT__`, `__PREFIX__` y marcadores nuevos para el bucket del Wallet y la DLQ.
10. THE `install/destroy.ps1` SHALL eliminar los recursos creados por Sync_System (Lambdas, Event_Source_Mapping, DLQ, secretos, Wallet_Bucket con sus versiones) y SHALL conservar íntegros los datos de Oracle_DB.
11. THE `install/validate.ps1` SHALL incluir una verificación de extremo a extremo de la sincronización: crear un caso y un hallazgo de prueba, esperar la aparición de las filas en Oracle_DB hasta 60 s, verificar sus valores y eliminar los datos de prueba.
12. THE `install/.outputs.json` SHALL registrar el nombre del Wallet_Bucket, la URL de la DLQ y los ARN de los secretos.
13. THE Sync_System SHALL no versionar `config.ps1`, el Wallet ni credenciales y SHALL agregar sus rutas locales a `.gitignore`.
14. IF el Wallet o la contraseña del administrador están ausentes cuando la sincronización está habilitada, THEN THE `deploy.ps1` SHALL detenerse con un mensaje en español antes de llamar a AWS.

### Requirement 10: Carga inicial (backfill)

**User Story:** Como administrador, quiero cargar en Oracle los casos y hallazgos que ya existen en DynamoDB, para que el respaldo esté completo desde el primer día.

#### Acceptance Criteria

1. WHEN un operador invoca el Backfiller, THE Backfiller SHALL recorrer con `Scan` paginado las tablas `cases`, `sightings` y `history` y aplicar cada ítem en Oracle_DB.
2. THE Backfiller SHALL asignar a los ítems cargados un Sequence_Number igual a 0 para que cualquier Stream_Record posterior prevalezca sobre la carga inicial.
3. THE Backfiller SHALL usar las mismas funciones de transformación y upsert que la Replicator.
4. THE Backfiller SHALL procesar en lotes de 100 ítems y registrar el avance (tabla, última clave evaluada, filas aplicadas) en Sync_Control.
5. WHEN el Backfiller agota el tiempo disponible de la invocación, THE Backfiller SHALL devolver la última clave evaluada (`LastEvaluatedKey`) para que el operador continúe desde ese punto.
6. THE Backfiller SHALL limitar su lectura de DynamoDB a un máximo configurable de unidades de lectura por segundo, con valor inicial de 25 páginas por segundo, para no afectar la API.
7. WHEN `deploy.ps1` completa el aprovisionamiento con la sincronización habilitada, THE `deploy.ps1` SHALL ejecutar el Backfiller hasta completar las tres tablas, salvo que `$OracleSkipBackfill` sea `'true'`.
8. WHEN el Backfiller se ejecuta una segunda vez sobre los mismos datos, THE Backfiller SHALL dejar Oracle_DB sin cambios en las filas con Sequence_Number mayor que 0.
9. FOR ALL ítems de las tablas de origen, THE Backfiller SHALL producir en Oracle_DB una fila cuyo `RAW_DOC` es equivalente al documento original (propiedad de ida y vuelta).

### Requirement 11: Transformación y serialización de documentos

**User Story:** Como desarrollador, quiero una transformación verificable entre documento DynamoDB y filas Oracle, para garantizar que el respaldo no pierde información.

#### Acceptance Criteria

1. THE Replicator SHALL transformar un ítem de DynamoDB en un conjunto de filas (fila principal, filas hijas y `RAW_DOC`) mediante una función pura sin llamadas a AWS ni a Oracle.
2. THE Sync_System SHALL proveer una función inversa que reconstruye el documento de DynamoDB a partir de `RAW_DOC`.
3. FOR ALL ítems válidos de `cases` y `sightings`, la secuencia transformar, serializar a `RAW_DOC` y reconstruir SHALL producir un documento equivalente al original (propiedad de ida y vuelta).
4. THE Replicator SHALL convertir los tipos numéricos de DynamoDB (`N`) a `NUMBER` de Oracle sin pérdida de precisión, las fechas ISO 8601 a `TIMESTAMP WITH TIME ZONE` en UTC y los booleanos a `'Y'`/`'N'` o `NUMBER(1)` de forma consistente.
5. WHEN un atributo opcional está ausente en el ítem, THE Replicator SHALL almacenar `NULL` en la columna correspondiente.
6. WHEN un ítem contiene atributos no previstos por el esquema, THE Replicator SHALL conservarlos en `RAW_DOC` y continuar sin error.
7. IF un ítem carece de la clave primaria (`caseId` o `sightingId`), THEN THE Replicator SHALL tratar el registro como error permanente conforme al Requerimiento 4.

### Requirement 12: Conciliación y verificación

**User Story:** Como administrador, quiero comparar DynamoDB con Oracle, para detectar y corregir diferencias del respaldo.

#### Acceptance Criteria

1. WHEN un operador invoca el Reconciler, THE Reconciler SHALL comparar por tabla el conteo de ítems de DynamoDB con el conteo de filas no borradas en Oracle_DB.
2. THE Reconciler SHALL comparar, por cada clave, un hash del documento (`SHA-256` del documento normalizado) entre DynamoDB y `RAW_DOC` en Oracle_DB.
3. THE Reconciler SHALL devolver la lista de claves ausentes en Oracle_DB, claves con diferencias y claves presentes en Oracle_DB sin Tombstone y ausentes en DynamoDB.
4. WHERE el parámetro `repair` es verdadero, THE Reconciler SHALL aplicar en Oracle_DB los ítems ausentes o distintos usando el upsert del Requerimiento 3 con el Sequence_Number 0 solo para filas inexistentes.
5. WHEN el Reconciler termina, THE Reconciler SHALL registrar el resultado (conteos y diferencias) en Sync_Control y emitir las métricas del Requerimiento 13.
6. WHERE `$OracleReconcileSchedule` está definido, THE `deploy.ps1` SHALL crear una regla de Amazon EventBridge Scheduler que invoque al Reconciler con esa expresión (valor inicial: diario).
7. THE Reconciler SHALL reportar el informe sin incluir valores de PII, solo claves e identificadores.

### Requirement 13: Observabilidad

**User Story:** Como operador, quiero métricas, registros y alarmas, para saber si la replicación está al día y actuar ante fallos.

#### Acceptance Criteria

1. THE Replicator SHALL escribir registros estructurados JSON en CloudWatch Logs mediante `lambdas/shared/log.js` (`safeLog`) sin incluir PII ni credenciales.
2. THE Replicator SHALL publicar las métricas personalizadas `RecordsApplied`, `RecordsSkippedStale`, `RecordsFailed`, `BatchDurationMs` y `ReplicationLagSeconds` en un espacio de nombres `<prefijo>/OracleSync`.
3. THE Sync_System SHALL crear una alarma de CloudWatch sobre `IteratorAge` del Event_Source_Mapping con umbral de 300 segundos.
4. THE Sync_System SHALL crear una alarma sobre `ApproximateNumberOfMessagesVisible` de la DLQ con umbral mayor que 0.
5. THE Sync_System SHALL crear una alarma sobre la métrica `Errors` de la Replicator con umbral mayor que 0 en 5 minutos.
6. WHERE `$SyncAlarmEmail` está definido, THE `deploy.ps1` SHALL crear un tema SNS `<prefijo>-sync-alarms` y suscribir ese correo como destino de las alarmas.
7. THE Sync_System SHALL configurar la retención de los grupos de registros de las Lambdas de sincronización en 30 días.
8. THE Replicator SHALL actualizar Sync_Control con el último Sequence_Number y la fecha de sincronización al terminar cada lote correcto.

### Requirement 14: Seguridad y protección de PII

**User Story:** Como responsable de protección de datos, quiero que el respaldo proteja los datos personales de personas desaparecidas, para cumplir con los controles de seguridad de la plataforma.

#### Acceptance Criteria

1. THE Replicator SHALL conectarse a Oracle_DB únicamente por mTLS con el Wallet, sin permitir conexiones no cifradas.
2. THE Sync_System SHALL crear el usuario `BELENSTAR` con los privilegios del Requerimiento 17 (incluido el rol `DBA`, decisión explícita del propietario); el usuario administrador `ADMIN` SHALL usarse únicamente en el paso de aprovisionamiento.
3. THE Sync_System SHALL almacenar el secreto del usuario administrador solo en la configuración local de `deploy.ps1` y no en el Secrets_Store ni en variables de entorno de las Lambdas.
4. THE Sync_System SHALL excluir de `RAW_DOC` y de las columnas relacionales los tokens y valores secretos (por ejemplo `caseToken`, `codeHash`, `tokenHash`), y SHALL almacenar solo las claves S3 de la multimedia, no su contenido.
5. THE Sync_System SHALL registrar en CloudWatch, SQS y Sync_Error_Log únicamente claves e identificadores, sin valores de PII.
6. THE `iam-policy.json` SHALL conceder a cada Lambda de sincronización únicamente las acciones y recursos indicados en el Requerimiento 8, sin comodines sobre recursos.
7. WHERE Oracle_DB lo permite, THE Oracle_Schema SHALL activar Oracle Data Redaction o vistas de enmascaramiento para las columnas `COMPLAINANT_PHONE`, `COMPLAINANT_EMAIL` y datos médicos en las vistas del Oracle_Reader (`BELENSTAR_READER`).
8. THE Sync_System SHALL documentar la rotación del secreto de Oracle_DB y del Wallet (volver a subir el Wallet a S3 y actualizar el secreto sin redeployar código).
9. THE Sync_System SHALL documentar que la sincronización traslada PII fuera de la región AWS y requiere la autorización de la organización responsable del dato.
10. THE Sync_System SHALL documentar que, como Oracle_DB no restringe el acceso por IP, el Wallet, su contraseña y las credenciales de la aplicación son la única barrera de acceso, y que por tanto deben protegerse y rotarse conforme al criterio 8.

### Requirement 15: Red, disponibilidad y costos

**User Story:** Como administrador, quiero que la solución funcione con la base accesible desde Internet y con costo controlado, para operarla sin infraestructura de red adicional.

#### Acceptance Criteria

1. THE Replicator SHALL ejecutarse sin configuración de VPC y acceder a Oracle_DB por su punto de acceso público con mTLS.
2. THE Sync_System SHALL documentar que las Lambdas fuera de VPC no tienen IP de salida fija y que Oracle_DB no usa lista de control de acceso (ACL) por IP, por lo que la conexión depende solo de mTLS con el Wallet.
3. IF la conexión a Oracle_DB falla porque la instancia Free está detenida o inactiva, THEN THE Replicator SHALL devolver el lote como fallido para que DynamoDB Streams conserve los registros hasta la reconexión, dentro de la retención de 24 horas del stream.
4. THE Sync_System SHALL documentar que una indisponibilidad de Oracle_DB mayor que 24 horas requiere ejecutar el Reconciler con `repair` o el Backfiller para recuperar los cambios perdidos del stream.
5. THE Sync_System SHALL documentar los costos: facturación por solicitud de DynamoDB Streams y de Lambda, almacenamiento de S3, secretos y alarmas, y las restricciones de la edición Free de Oracle_DB (almacenamiento y sesiones máximas).
6. THE Replicator SHALL usar un tamaño de pool máximo de 1 conexión por entorno de ejecución.
7. THE Replicator SHALL cerrar la conexión Oracle al finalizar cada invocación cuando `ORACLE_KEEP_CONNECTION` es `'false'`.

### Requirement 16: Pruebas

**User Story:** Como desarrollador, quiero pruebas automatizadas de la lógica de replicación, para evitar regresiones sin depender de AWS ni de Oracle.

#### Acceptance Criteria

1. THE Sync_System SHALL incluir pruebas unitarias de la función de transformación del Requerimiento 11 y del criterio de comparación de Sequence_Number del Requerimiento 3, ejecutables con el mismo marco de pruebas del repositorio y sin red.
2. THE Sync_System SHALL incluir una prueba basada en propiedades de ida y vuelta para la transformación del Requerimiento 11.
3. THE Sync_System SHALL incluir una prueba basada en propiedades de idempotencia y convergencia con secuencias de eventos duplicadas y desordenadas para el Requerimiento 3.
4. THE Sync_System SHALL incluir pruebas con dobles (mocks) de `oracledb`, S3 y Secrets Manager para el flujo de conexión del Requerimiento 8 y el manejo de `batchItemFailures` del Requerimiento 4.
5. THE Sync_System SHALL ejecutar la verificación de extremo a extremo contra la infraestructura real solo mediante `validate.ps1`.

### Requirement 17: Script de instalación del esquema BELENSTAR en Oracle

**User Story:** Como administrador, quiero un script de instalación de Oracle que reciba la contraseña del esquema como argumento, para crear el usuario `BELENSTAR` y sus objetos sin guardar la contraseña en archivos ni en el repositorio.

#### Acceptance Criteria

1. THE Sync_System SHALL entregar el Oracle_Install_Script en `install/oracle-install.ps1`, ejecutable de forma independiente y también invocable desde `deploy.ps1`.
2. THE Oracle_Install_Script SHALL exigir el parámetro obligatorio `-SchemaPassword` y SHALL aceptarlo como `SecureString` o como texto plano, convirtiéndolo internamente a `SecureString`.
3. IF `-SchemaPassword` no se proporciona, THEN THE Oracle_Install_Script SHALL detenerse con un mensaje en español sin conectarse a Oracle_DB y sin usar un valor por defecto.
4. THE Oracle_Install_Script SHALL validar el Schema_Password antes de conectarse a Oracle_DB: entre 12 y 30 caracteres, al menos una letra mayúscula, una minúscula y un dígito, sin comillas dobles, sin espacios y sin contener el texto `BELENSTAR` (ignorando mayúsculas y minúsculas).
5. IF el Schema_Password no cumple las reglas del criterio 4, THEN THE Oracle_Install_Script SHALL detenerse con un mensaje en español que indique la regla incumplida, sin incluir el valor de la contraseña.
6. THE Oracle_Install_Script SHALL no escribir el Schema_Password en consola, en registros, en archivos temporales, en el historial de comandos ni en la salida de errores, y SHALL no leerlo desde ningún archivo del repositorio.
7. THE Oracle_Install_Script SHALL recibir el Wallet (`-WalletZipPath`), el alias de servicio, el usuario administrador y su contraseña (`SecureString` o texto plano sin registro) como parámetros y SHALL usar el usuario administrador únicamente para crear usuarios y otorgar privilegios.
8. WHEN el usuario `BELENSTAR` no existe en Oracle_DB, THE Oracle_Install_Script SHALL crearlo con el Schema_Password, tablespace por defecto `DATA` y cuota en ese tablespace.
9. WHEN el usuario `BELENSTAR` ya existe en Oracle_DB, THE Oracle_Install_Script SHALL conservar el usuario y todos sus datos sin ejecutar `DROP USER` ni borrar objetos.
10. WHERE el interruptor `-ResetPassword` está presente y el usuario `BELENSTAR` ya existe, THE Oracle_Install_Script SHALL cambiar la contraseña de `BELENSTAR` al Schema_Password recibido.
11. WHEN el usuario `BELENSTAR` ya existe y el interruptor `-ResetPassword` no está presente, THE Oracle_Install_Script SHALL conservar la contraseña vigente de `BELENSTAR`.
12. THE Oracle_Install_Script SHALL otorgar a `BELENSTAR` los privilegios `CREATE SESSION`, `CREATE TABLE`, `CREATE VIEW`, `CREATE SEQUENCE`, `CREATE PROCEDURE` y `CREATE TYPE`, la cuota de tablespace y el rol `DBA` (`GRANT DBA TO BELENSTAR`), ejecutando el otorgamiento del rol `DBA` en cada ejecución, también cuando el usuario ya existía.
13. THE Oracle_Install_Script SHALL ejecutar los scripts SQL de `database/oracle/` en orden numérico conectado como `BELENSTAR` (no como `ADMIN` ni mediante `ALTER SESSION SET CURRENT_SCHEMA`), de modo que `BELENSTAR` sea propietario de todos los objetos creados.
14. WHEN los scripts SQL terminan, THE Oracle_Install_Script SHALL verificar mediante `ALL_OBJECTS` que los objetos de esta funcionalidad pertenecen a `BELENSTAR` y SHALL fallar con un mensaje en español si existe alguno con otro propietario.
15. THE Oracle_Install_Script SHALL crear el usuario `BELENSTAR_READER` de forma idempotente con `CREATE SESSION` y otorgarle `SELECT` únicamente sobre las vistas de `BELENSTAR`, recibiendo su contraseña como parámetro `-ReaderPassword` con las mismas reglas de los criterios 4 a 6.
16. THE Oracle_Install_Script SHALL ser idempotente: una segunda ejecución con los mismos valores SHALL terminar sin error y sin modificar los datos de `BELENSTAR`.
17. IF la conexión a Oracle_DB falla o un script SQL devuelve un error, THEN THE Oracle_Install_Script SHALL detenerse con código de salida distinto de cero y un mensaje en español que identifique el script fallido, sin incluir credenciales.
18. WHEN `deploy.ps1` ejecuta el aprovisionamiento con la sincronización habilitada, THE `deploy.ps1` SHALL invocar el Oracle_Install_Script pasando `$OracleAppPassword` como `-SchemaPassword`, antes de crear los secretos, la Replicator y los Event_Source_Mapping.
19. WHEN `deploy.ps1` invoca el Oracle_Install_Script, THE `deploy.ps1` SHALL pasar `-ResetPassword` solo si `$OracleResetSchemaPassword` es `'true'`.
20. THE `install/config.example.ps1` SHALL documentar, con comentarios en español, que `$OracleAppUser` es fijo (`BELENSTAR`), que `$OracleAppPassword` es el Schema_Password, las reglas de complejidad del criterio 4 y que `config.ps1` no se versiona.
21. THE `install/validate.ps1` SHALL verificar que `BELENSTAR` es propietario de las tablas `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` y `SYNC_ERROR_LOG`.
22. FOR ALL valores de Schema_Password que incumplen alguna regla del criterio 4, THE Oracle_Install_Script SHALL rechazarlos antes de conectarse a Oracle_DB (propiedad de validación).
23. THE Oracle_Install_Script SHALL otorgar a `BELENSTAR_READER` únicamente el privilegio `CREATE SESSION` más `SELECT` sobre las vistas de `BELENSTAR`.
24. THE Oracle_Install_Script SHALL limitar las sentencias ejecutadas como `ADMIN` a `CREATE USER`, `ALTER USER` y `GRANT`, sin emitir `DROP USER`.
25. THE Sync_System SHALL documentar que el rol `DBA` de `BELENSTAR` es una decisión explícita del propietario, que amplía los privilegios de `BELENSTAR` más allá de su propio esquema y que, por tanto, las credenciales de `BELENSTAR` deben protegerse; el secreto de credenciales de la aplicación en Secrets_Store es el único lugar de AWS donde residen.

## Out of Scope (Fuera de alcance)

- Replicación de `users`, `verifications`, `phone-claims` y `activity`, y de la multimedia de S3 (solo se guardan las claves).
- Replicación de Oracle hacia DynamoDB (flujo inverso) y conmutación por error de la API hacia Oracle.
- Creación de la instancia Oracle_DB, administración de su ACL, de VPC, NAT Gateway, PrivateLink o IP fija de salida.
- Interfaz de usuario o API REST para consultar Oracle (la consulta es por SQL directo).
- Replicación entre regiones de AWS, DynamoDB Global Tables y copias de seguridad nativas de DynamoDB (PITR).
- Cifrado a nivel de columna con Oracle Transparent Data Encryption administrado por el cliente (se usa el cifrado por defecto de Autonomous Database).

## Confirmed Assumptions (Supuestos confirmados)

1. Oracle_DB no restringe el acceso por IP (sin ACL); la seguridad de la conexión depende del Wallet (mTLS).
2. Oracle_DB ya usa mTLS y el administrador dispone del Wallet (ZIP) que contiene `ewallet.pem`; por tanto `node-oracledb` en modo thin queda confirmado y no se usan el modo thick ni Instant Client.

## Open Assumptions (Supuestos abiertos)

1. Oracle_DB ya está creada, es de tipo Transaction Processing y se puede acceder a ella desde Internet; el Wallet regional o de instancia ya fue descargado por el administrador.
2. El usuario administrador (`ADMIN`) y su contraseña están disponibles durante la configuración inicial.
3. Se acepta que la edición Free limita el almacenamiento y las sesiones simultáneas; los valores iniciales de concurrencia y pool son conservadores y se ajustan en el diseño.
4. Se acepta una latencia de replicación objetivo de pocos segundos en operación normal, sin garantía de tiempo real.
5. La propiedad `StreamViewType NEW_AND_OLD_IMAGES` implica que los ítems con PII viajan por el stream; se asume que esto es aceptable dentro de la cuenta AWS.
6. La región AWS es la definida en `$Region` (valor de ejemplo `us-east-1`).
7. Los nombres de tablas y columnas de Oracle y los nombres exactos de parámetros se confirman en el diseño.
