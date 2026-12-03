# Sincronización DynamoDB → Oracle Autonomous Database: guía operativa

Esta guía complementa `config.example.ps1`, `deploy.ps1`, `oracle-install.ps1` y `validate.ps1`. En los ejemplos, `<prefijo>` es el prefijo de recursos (por defecto `belen-star`), `<cuenta>` es el id de la cuenta AWS y `<region>` es `$Region`.

La replicación copia las tablas `cases`, `sightings` y `history` hacia el esquema `BELENSTAR` de Oracle ADB 26ai Free mediante DynamoDB Streams y la Lambda `<prefijo>-replicator`. No hay VPC: la Lambda se conecta al punto de acceso público de Oracle con mTLS (Wallet).

## 0. Despliegue y validación con la sincronización activa

### 0.1 Requisitos

- Una primera pasada de `deploy.ps1` y `validate.ps1` sin Oracle (`$OracleSyncEnabled = 'false'`) terminada sin fallas.
- El Wallet de la base, descargado desde la consola de Oracle Cloud (*Database connection* > *Download wallet*). El ZIP debe contener `ewallet.pem` y `tnsnames.ora`. Guárdelo fuera del repositorio.
- `npm install oracledb` ejecutado en la raíz del repositorio (lo usa el instalador local `install/lib/oracle-install.js`).
- Las contraseñas de la sección 0.2.

### 0.2 Parámetros de Oracle

`deploy.ps1` y `validate.ps1` aceptan los datos de Oracle como argumentos. La lógica está en `install/lib/oracle-settings.ps1`, que usan los dos scripts.

| Argumento | Variable de entorno / `config.ps1` | Si falta |
|---|---|---|
| `-OracleSyncEnabled` | `$OracleSyncEnabled` (`config.ps1`) | `'false'`: no se despliega ni valida la sincronización |
| `-OracleWalletZipPath` | `$OracleWalletZipPath` (`config.ps1`) | Se pide por consola |
| `-OracleWalletPassword` | `ORACLE_WALLET_PASSWORD` | Se pide oculta |
| `-OracleServiceName` | `$OracleServiceName` (`config.ps1`) | Se pide; Enter acepta `belenstardb_medium` |
| `-OracleAdminUser` | `$OracleAdminUser` (`config.ps1`) | Se pide; Enter acepta `ADMIN` |
| `-OracleAdminPassword` | `ORACLE_ADMIN_PASSWORD` | Se pide oculta |
| `-OracleAppPassword` | `ORACLE_APP_PASSWORD` | Se pide oculta y dos veces |
| `-OracleReaderPassword` | `ORACLE_READER_PASSWORD` | Se pide oculta y dos veces |

- **Prioridad:** primero el argumento de la llamada, después la variable de entorno (o el valor no sensible de `config.ps1`) y por último la consola.
- **Consola:** solo se pregunta si la sincronización está activa y la sesión es interactiva. En una ejecución no interactiva no se pregunta, y `deploy.ps1` se detiene antes de llamar a AWS indicando los valores que faltan.
- **Contraseñas:** no se escriben en `config.ps1` (el archivo se versiona y el validador `install/lib/check-config-secrets.ps1` lo rechaza). Páselas por parámetro como `SecureString`, por variable de entorno de la sesión o escríbalas cuando el script las pida. No las pase como argumento en texto plano (sección 1, aviso sobre PSReadLine).

Qué es cada contraseña:

| Contraseña | Quién la define | Uso |
|---|---|---|
| Wallet (`-OracleWalletPassword`) | Usted, al descargar el Wallet | Abre el Wallet para la conexión mTLS. Se guarda en el secreto `<prefijo>/oracle/wallet-password`. |
| `ADMIN` (`-OracleAdminPassword`) | Usted, al crear la base | Solo la usa el instalador para crear usuarios y otorgar privilegios. No se guarda en AWS. |
| `BELENSTAR` (`-OracleAppPassword`) | Usted, nueva | Dueño de tablas y vistas. Las Lambdas de sincronización se conectan con este usuario. Se guarda en el secreto `<prefijo>/oracle/app-credentials`. |
| `BELENSTAR_READER` (`-OracleReaderPassword`) | Usted, nueva | Solo lectura sobre las vistas enmascaradas `VR_*`, para consultas e informes. No se guarda en AWS. |

Las contraseñas de `BELENSTAR` y `BELENSTAR_READER` siguen las reglas de la sección 1. Si el usuario ya existe, el instalador conserva su contraseña (sección 2.1 para cambiarla).

### 0.3 Desplegar

```powershell
.\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\ruta\Wallet_MIBASE.zip
```

El script pide los datos que falten y después ejecuta, en este orden:

1. **`[Oracle 1/2]`** activa los Streams (`NEW_AND_OLD_IMAGES`) de `cases`, `sightings` y `history`, o conserva los existentes. Se detiene si un stream tiene otro tipo de vista.
2. **`[Oracle 2/2]`** ejecuta `oracle-install.ps1`: crea `BELENSTAR` y `BELENSTAR_READER`, ejecuta `database/oracle/001` a `004` y verifica la propiedad de los objetos. Si falla, no se crea ningún recurso de sincronización.
3. **`[Oracle 3/3]`** crea el bucket del Wallet, sube el ZIP (solo si cambió), crea o actualiza los dos secretos y crea la DLQ.
4. Despliega las Lambdas `replicator`, `backfiller` y `reconciler` junto con las demás.
5. **`[Oracle ESM]`, `[Oracle SNS]`, `[Oracle Alarmas]`** crean los mapeos de eventos, el tema de alarmas y las alarmas de CloudWatch.
6. **`[Oracle Backfill]`** copia a Oracle el estado actual de las tres tablas (se omite con `$OracleSkipBackfill = 'true'`).
7. **`[Oracle Scheduler]`** crea la reconciliación programada si `$OracleReconcileSchedule` tiene valor.

El despliegue se puede repetir: reutiliza los recursos existentes y no cambia la contraseña de `BELENSTAR` salvo con `$OracleResetSchemaPassword = 'true'`.

### 0.4 Validar

```powershell
.\install\validate.ps1 -OwnerEmail ... -Password ... -OtherEmail ... -PoliceEmail ... `
  -AdminEmail ... -UnverifiedEmail ... -DisableEmail ... `
  -OracleWalletZipPath C:\ruta\Wallet_MIBASE.zip
```

- Si `install/.outputs.json` registra el bucket del Wallet, `validate.ps1` incluye la validación de Oracle sin indicarlo. Para omitirla, use `-OracleSyncEnabled false`.
- Pide las mismas contraseñas del despliegue, porque ejecuta el instalador.
- **Comprobaciones de Oracle:**
  - Ejecuta el instalador dos veces y espera código 0 en ambas (idempotencia).
  - Con la acción `QUERY_PROBE` de la Replicator, comprueba que `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` y `SYNC_ERROR_LOG` pertenecen a `BELENSTAR`.
  - Escribe un caso y un hallazgo en DynamoDB, espera hasta 60 s a que lleguen a Oracle con los valores esperados, los borra y espera hasta 60 s la marca `IS_DELETED = 'Y'`.
- **Preparación y limpieza:**
  - Al empezar libera el teléfono de pruebas (`$ValidationWhatsappPhone`) si quedó verificado por el usuario sin verificar de una corrida anterior. Si lo tiene otro usuario no lo toca y lo informa como falla.
  - Al terminar borra el caso fijo y todos los casos "Persona de Prueba" del dueño, con su historial, cartel y PDF.
  - En Oracle esos casos quedan con marca de borrado lógico. Se eliminan con `900_purge.sql` (sección 3).
- Termina con un código distinto de cero si alguna comprobación falla.

### 0.5 Comprobar en Oracle

Conectado como `ADMIN` o `BELENSTAR`:

```sql
select 'CASES' t, count(*) total, sum(case when is_deleted = 'N' then 1 else 0 end) activos from BELENSTAR.CASES
union all select 'SIGHTINGS', count(*), sum(case when is_deleted = 'N' then 1 else 0 end) from BELENSTAR.SIGHTINGS
union all select 'CASE_HISTORY', count(*), sum(case when is_deleted = 'N' then 1 else 0 end) from BELENSTAR.CASE_HISTORY;

select entity, last_seq, rows_applied, rows_errored, last_sync_at from BELENSTAR.SYNC_CONTROL;
select * from BELENSTAR.SYNC_ERROR_LOG order by created_at desc fetch first 20 rows only;
select * from BELENSTAR.V_SYNC_STATUS;
```

La columna `activos` debe coincidir con `aws dynamodb scan --table-name <prefijo>-cases --select COUNT` (y lo mismo para `sightings` e `history`). La diferencia entre `total` y `activos` son las filas borradas en DynamoDB, que Oracle conserva con `IS_DELETED = 'Y'`.

## 1. Uso independiente del instalador (`oracle-install.ps1`)

`deploy.ps1` invoca el instalador cuando `$OracleSyncEnabled = 'true'`. También se puede ejecutar solo, por ejemplo para preparar la base antes de desplegar o para cambiar la contraseña de `BELENSTAR`.

```powershell
.\install\oracle-install.ps1 `
  -SchemaPassword  (Read-Host 'Contraseña de BELENSTAR' -AsSecureString) `
  -ReaderPassword  (Read-Host 'Contraseña de BELENSTAR_READER' -AsSecureString) `
  -AdminUser       ADMIN `
  -AdminPassword   (Read-Host 'Contraseña de ADMIN' -AsSecureString) `
  -WalletZipPath   'C:\ruta\Wallet_MIBASE.zip' `
  -WalletPassword  (Read-Host 'Contraseña del Wallet' -AsSecureString) `
  -ServiceName     mibase_low
```

- `-ResetPassword` cambia la contraseña de `BELENSTAR` solo si el usuario ya existe. Sin ese interruptor se conserva la contraseña vigente.
- Si el usuario `BELENSTAR` ya existe, el instalador conserva usuario y datos. Nunca ejecuta `DROP USER`.
- `ADMIN` se usa solo para crear usuarios y otorgar privilegios. Todo el DDL de `database/oracle/*.sql` lo ejecuta `BELENSTAR`.
- `BELENSTAR` recibe `CREATE SESSION`, `CREATE TABLE`, `CREATE VIEW`, `CREATE SEQUENCE`, `CREATE PROCEDURE`, `CREATE TYPE`, la cuota de tablespace y el rol `DBA`. El rol `DBA` es una decisión explícita del propietario y amplía los privilegios de `BELENSTAR` más allá de su esquema, así que sus credenciales deben protegerse con el mismo cuidado que las de `ADMIN`. `BELENSTAR_READER` solo recibe `CREATE SESSION` y `SELECT` sobre las vistas `VR_*`.
- El instalador es idempotente: una segunda ejecución con los mismos valores termina sin error.
- Reglas de `-SchemaPassword` y `-ReaderPassword`: de 12 a 30 caracteres, al menos una mayúscula, una minúscula y un dígito, sin comillas dobles, sin espacios y sin el texto `BELENSTAR` (en cualquier combinación de mayúsculas y minúsculas). Se validan antes de conectarse.
- Códigos de salida: `0` correcto, `1` validación local, `2` conexión (el mensaje nombra el usuario y el código `ORA-`), `3` usuario, privilegio o script SQL (el mensaje nombra el script) y `4` propiedad de objetos. Los mensajes no incluyen credenciales.

### Aviso sobre el historial de PSReadLine

Una contraseña escrita en texto plano como argumento queda en el historial de PSReadLine (`(Get-PSReadLineOption).HistorySavePath`). Para evitarlo:

- Use `Read-Host -AsSecureString` como en el ejemplo, o un `SecureString` que ya tenga en una variable de sesión.
- No escriba contraseñas literales en la línea de comandos.
- Si ya lo hizo, borre la línea del archivo de historial y cambie esa contraseña (sección 2).
- Para impedir que PSReadLine guarde líneas con contraseñas durante una sesión: `Set-PSReadLineOption -HistorySaveStyle SaveNothing`.

`config.ps1` se versiona, así que no debe contener contraseñas ni otros secretos. Se resuelven en ejecución (parámetro, variable de entorno o solicitud oculta). Una variable de entorno fijada con `$env:` dura solo esa sesión de PowerShell.

## 2. Rotación de credenciales

La única barrera de acceso a Oracle es el Wallet, su contraseña y las credenciales de `BELENSTAR` (sección 4). Rótelos de forma periódica y ante cualquier sospecha de filtración.

### 2.1 Contraseña de `BELENSTAR` (`$OracleResetSchemaPassword`)

1. En `config.ps1` ponga `$OracleResetSchemaPassword = 'true'`. Escriba la nueva contraseña cuando `deploy.ps1` pida la de `BELENSTAR` (o páselas con `-OracleAppPassword` o `ORACLE_APP_PASSWORD`). Debe cumplir las reglas de la sección 1.
2. Ejecute `.\install\deploy.ps1`. El instalador recibe `-ResetPassword`, cambia la contraseña en Oracle y `deploy.ps1` actualiza el secreto `<prefijo>/oracle/app-credentials`.
3. Vuelva a poner `$OracleResetSchemaPassword = 'false'` para que los despliegues siguientes no cambien la contraseña.

Sin redesplegar, puede hacerlo a mano: ejecute `oracle-install.ps1` con `-ResetPassword` y luego actualice el secreto (`aws secretsmanager put-secret-value --secret-id <prefijo>/oracle/app-credentials --secret-string '{"user":"BELENSTAR","password":"..."}'`). Evite dejar esa línea en el historial (sección 1).

Los entornos de ejecución de la Lambda ya iniciados conservan el secreto anterior. Cuando Oracle rechaza la contraseña antigua (`ORA-01017`), la Replicator invalida su caché, lee el secreto otra vez y reintenta una vez. Los lotes que fallen mientras tanto vuelven a entregarse desde el stream. Para forzar la recarga de inmediato, actualice cualquier variable de entorno de la Lambda (por ejemplo con `aws lambda update-function-configuration`).

### 2.2 Wallet y contraseña del Wallet

El Wallet se descarga de la consola de Oracle Cloud con una contraseña propia. Esa contraseña (`$OracleWalletPassword`) es distinta de la de `ADMIN`.

1. Descargue un Wallet nuevo en la consola de Oracle Cloud y elija una contraseña nueva.
2. Ejecute `deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath <ruta del ZIP nuevo>` y escriba la contraseña nueva del Wallet cuando la pida (o actualice `$OracleWalletZipPath` en `config.ps1` y pase la contraseña con `-OracleWalletPassword` o `ORACLE_WALLET_PASSWORD`). Sube el ZIP a `s3://<prefijo>-oracle-wallet-<cuenta>/wallet/wallet.zip` y actualiza el secreto `<prefijo>/oracle/wallet-password`. No hace falta cambiar el código.
3. Alternativa manual: suba el ZIP a esa clave con `aws s3api put-object` y actualice el secreto con `aws secretsmanager put-secret-value --secret-id <prefijo>/oracle/wallet-password`.
4. La Replicator compara el ETag del objeto y descarga el Wallet de nuevo en la siguiente invocación en frío. Un error de autenticación o de handshake TLS también fuerza la descarga. Para aplicar el cambio de inmediato, actualice una variable de entorno de la Lambda.
5. Con la rotación de certificados de Oracle, rote el Wallet y vuelva a ejecutar el paso anterior. Oracle permite rotar el Wallet desde la consola, lo que invalida los Wallets descargados antes.
6. El bucket del Wallet tiene versionado. Después de rotar, elimine las versiones anteriores del objeto para que el Wallet viejo no quede disponible.

### 2.3 Contraseña de `BELENSTAR_READER` y de `ADMIN`

- `BELENSTAR_READER` (analistas, solo `SELECT` sobre las vistas `VR_*` enmascaradas): ejecute `oracle-install.ps1` con una `-ReaderPassword` nueva.
- `ADMIN` solo existe en la configuración local. Cámbiela en la consola de Oracle Cloud y actualice `$OracleAdminPassword`. No se guarda en Secrets Manager ni en las Lambdas.

## 3. PII fuera de la región AWS

La sincronización copia a Oracle datos personales de personas desaparecidas, denunciantes y reportantes: nombres, teléfonos, correos, datos médicos, ubicaciones y claves de fotografías. Oracle ADB está en la región y el proveedor que eligió la organización, que puede ser distinta de `<region>` o estar fuera de AWS.

- Antes de activar `$OracleSyncEnabled = 'true'`, obtenga la autorización de la organización responsable del dato y confirme que la normativa de protección de datos aplicable permite ese traslado y esa ubicación.
- No se copian `caseToken`, `codeHash` ni `tokenHash`. De la multimedia solo se guardan las claves S3, no los archivos.
- CloudWatch, la DLQ y `SYNC_ERROR_LOG` guardan únicamente claves e identificadores, sin valores de PII.
- Los analistas usan `BELENSTAR_READER`, que ve teléfono, correo y datos médicos enmascarados.
- El borrado en DynamoDB no borra en Oracle: la fila queda con marca de borrado lógico (`IS_DELETED = 'Y'`) y conserva el último documento. Para eliminar los datos físicamente, ejecute `database/oracle/900_purge.sql` de forma manual en SQLcl, conectado como `BELENSTAR`: `define PURGE_DAYS = 90` y luego `@database/oracle/900_purge.sql`. Borra las filas marcadas hace más de `PURGE_DAYS` días (90 por defecto, conviene que coincida con `$OraclePurgeDays`). Con 0 o un valor negativo no borra nada. Termina con `COMMIT` y no se puede deshacer. Tenga esto en cuenta ante solicitudes de supresión de datos.

## 4. Sin ACL por IP ni IP de salida fija

- Las Lambdas se ejecutan fuera de VPC, por lo que no tienen IP de salida fija ni predecible.
- La instancia Oracle no usa lista de control de acceso por IP. Cualquier cliente de Internet que tenga el Wallet, su contraseña y las credenciales puede conectarse.
- En consecuencia, el Wallet, su contraseña y las credenciales de `BELENSTAR` son la única barrera de acceso. Protéjalos así:
  - Guarde `config.ps1` y el ZIP del Wallet solo en la máquina del operador, nunca en el repositorio.
  - Mantenga el Wallet bucket privado (ya bloquea el acceso público, cifra, versiona y exige TLS) y limite quién puede leer ese bucket y los secretos `<prefijo>/oracle/*`.
  - Rote los tres elementos conforme a la sección 2.
- Si más adelante la organización exige restringir por IP, requerirá una VPC con NAT Gateway e IP elástica, o PrivateLink. Eso está fuera del alcance de esta solución.

## 5. Recuperación tras una caída mayor de 24 horas

DynamoDB Streams conserva los registros 24 horas, y `MaximumRecordAgeInSeconds` es 86400 s. Si Oracle estuvo detenido o inaccesible más tiempo (por ejemplo, la instancia Free se detuvo por inactividad), los cambios más antiguos expiran del stream y no se pueden reproducir. DynamoDB conserva los datos; lo que falta es su copia en Oracle.

Pasos:

1. Restablezca Oracle (inicie la instancia desde la consola) y compruebe que la Replicator vuelve a aplicar lotes (alarma `IteratorAge` y `V_SYNC_STATUS`).
2. Reproduzca la DLQ. Los mensajes `RECORD` se reaplican releyendo el ítem actual; los mensajes `BATCH_INFO` se resuelven solo si su rango sigue dentro del stream:

   ```powershell
   aws lambda invoke --function-name <prefijo>-replicator `
     --cli-binary-format raw-in-base64-out `
     --payload '{"action":"REPLAY_DLQ","max":10}' out.json
   ```

   Repita hasta que la cola quede vacía. Los mensajes cuyo rango ya expiró permanecen en la cola y se registran con la recomendación del paso 3.
3. Para los cambios perdidos, ejecute el Reconciler con reparación. Primero revise sin reparar:

   ```powershell
   aws lambda invoke --function-name <prefijo>-reconciler `
     --cli-binary-format raw-in-base64-out `
     --payload '{"repair":false}' out.json
   aws lambda invoke --function-name <prefijo>-reconciler `
     --cli-binary-format raw-in-base64-out `
     --payload '{"repair":true}' out.json
   ```

   El informe lista claves ausentes (`missing`), distintas (`different`) y huérfanas (`orphans`), sin PII. Con `repair: true`, las ausentes y distintas se aplican desde DynamoDB y las huérfanas reciben marca de borrado lógico. La reparación nunca baja el número de secuencia (`LAST_SEQ`) de una fila.
4. Alternativa para una recarga completa: invoque el Backfiller por tabla (`cases`, `sightings`, `history`) con `{"table":"cases"}` y, mientras `done` sea falso, repita con `startKey` igual al `lastEvaluatedKey` devuelto. Aplica con secuencia 0, así que no pisa filas ya actualizadas por el stream.
5. Con `$OracleReconcileSchedule` definido (por ejemplo `rate(1 day)`), un Reconciler programado detecta diferencias a diario sin reparar. Revise sus métricas `ReconcileMissing`, `ReconcileDifferent` y `ReconcileOrphans`.

## 6. Riesgo de reintentos finitos (`$SyncMaxRetryAttempts`)

El valor inicial de `$SyncMaxRetryAttempts` es `5`. Lambda espera más entre reintentos sucesivos sobre el mismo shard (hasta unos 5 minutos), por lo que una caída de Oracle de unos 30 minutos puede agotar los reintentos. En ese caso el lote se envía a la DLQ solo como metadatos (`shardId`, secuencias inicial y final, ARN del stream), y Oracle queda desactualizado respecto de DynamoDB. No se pierden datos en DynamoDB.

Opciones:

| Opción | Efecto | Costo |
|---|---|---|
| Mantener `5` (valor inicial) | El shard no se bloquea por un lote defectuoso. Los lotes perdidos se recuperan con `REPLAY_DLQ` o con el Reconciler (sección 5). | Requiere intervención del operador tras una caída larga. |
| `$SyncMaxRetryAttempts = '-1'` | Reintentos infinitos dentro de las 24 h de retención del stream. Una caída de Oracle sin pasar de 24 h se recupera sola. | Un registro que falle siempre bloquea su shard hasta que expire o se corrija, y los registros posteriores se retrasan. Vigile la alarma `IteratorAge`. |

Los errores permanentes de datos no entran en este ciclo: la Replicator los aísla, los registra en `SYNC_ERROR_LOG`, los envía a la DLQ y sigue con el resto del lote. Después de cambiar el valor, ejecute `deploy.ps1` para actualizar los Event_Source_Mapping.

Alarmas relacionadas: `IteratorAge` mayor que 300 s, mensajes visibles en la DLQ mayores que 0 y errores de la Replicator. Defina `$SyncAlarmEmail` para recibirlas por correo.

## 7. Costos y límites de la edición Free

### Costos en AWS

Los precios cambian por región; consulte la página de precios de cada servicio.

- **DynamoDB Streams:** se factura por solicitudes de lectura del stream. Las lecturas de una Lambda suscrita mediante Event_Source_Mapping no se cobran, pero las solicitudes `GetRecords` del Backfiller no aplican (usa `Scan` sobre la tabla, que consume unidades de lectura).
- **Lambda:** solicitudes y GB-segundo de `replicator`, `backfiller` y `reconciler`. La Replicator con ventana de 5 s y lotes de 100 genera pocas invocaciones en operación normal. La concurrencia reservada (`$SyncReservedConcurrency`) limita el gasto y las sesiones.
- **Amazon S3:** almacenamiento del Wallet (unos KB) y de sus versiones.
- **Secrets Manager:** costo mensual por secreto (hay 2) y por cada 10 000 llamadas a la API.
- **SQS:** solicitudes de la DLQ (normalmente casi cero).
- **CloudWatch:** alarmas, métricas personalizadas del espacio `<prefijo>/OracleSync`, y registros con retención de 30 días.
- **SNS** (solo si define `$SyncAlarmEmail`) y **EventBridge Scheduler** (solo si define `$OracleReconcileSchedule`): costo mínimo.
- **Tráfico saliente hacia Internet:** la Lambda envía datos a Oracle fuera de AWS. Se factura la transferencia de salida de datos.

### Límites de Oracle Autonomous Database Free

Los límites exactos dependen de la oferta vigente. Revíselos en la documentación de Oracle antes de dimensionar.

- **Almacenamiento** reducido (del orden de 20 GB). Con `RAW_DOC` y las tablas hijas, una cantidad grande de casos puede llegar al límite. Controle `V_SYNC_STATUS` y la cuota de `BELENSTAR` (`-TablespaceQuota`, por defecto `1G`).
- **Sesiones simultáneas y ECPU** limitadas. Por eso la Replicator usa un pool de máximo 1 conexión y concurrencia reservada baja. El instalador propone el alias `belenstardb_medium`; para consumir menos ECPU puede indicar el alias `_low` de su `tnsnames.ora`, que usarán también las Lambdas. Con `$OracleKeepConnection = 'false'` se cierra la conexión al final de cada invocación, lo que reduce las sesiones abiertas a costa de reconectar.
- **Inactividad:** una instancia Free puede detenerse tras un periodo sin actividad. Mientras esté detenida, la Replicator devuelve los lotes como fallidos y el stream los conserva hasta 24 h (sección 5).
- **Recursos compartidos:** la edición Free no ofrece garantías de rendimiento ni de disponibilidad. Si la replicación debe ser un respaldo formal, considere una instancia de pago.
- **Funciones no garantizadas:** no se usa Oracle Data Redaction porque no está garantizado en Free. El enmascaramiento se hace con las vistas `VR_*`.

## 8. Problemas conocidos y soluciones

| Síntoma | Causa | Solución |
|---|---|---|
| `No se pudo conectar a Oracle como ADMIN (ORA-01017)`, código 2 | Contraseña de `ADMIN` incorrecta. No es la del Wallet. | Confírmela (es la de su conexión de SQLcl como `ADMIN`) o restablézcala en la consola de Oracle Cloud (*More actions* > *Administrator password*). Escríbala con cuidado: la consola no la muestra. |
| `ORA-01727` al ejecutar `001_schema.sql` | Oracle limita `NUMBER` a 38 dígitos. | Corregido: `LAST_SEQ` y `SEQUENCE_NUMBER` son `NUMBER(38,0)`. Un `SequenceNumber` de más de 38 dígitos (normalmente tiene unos 21) da `ORA-01438` y va a la DLQ. |
| `NJS-044` en los registros de la Replicator o del Backfiller | `node-oracledb` no acepta un objeto sin tipo como valor de enlace. | Corregido en `lambdas/shared/oracleSync/sql.js`: los documentos (`RAW_DOC`) viajan como texto JSON y Oracle los convierte a la columna `JSON`. Si la DLQ recibió lotes antes de la corrección, redespliegue: la carga inicial repone los datos. Después vacíe la DLQ (abajo). |
| `El Backfiller falló en la tabla <tabla>: Unhandled` | Error dentro de la Lambda. | Revise su registro (abajo). |
| La alarma `<prefijo>-sync-dlq-visible` sigue en `ALARM` con la DLQ vacía | La alarma conserva el último dato hasta recibir uno nuevo. | Vuelve a `OK` sola en unos minutos. Compruebe con `aws cloudwatch describe-alarms --alarm-names <prefijo>-sync-dlq-visible`. |
| `el teléfono de pruebas ... está verificado por otro usuario` en `validate.ps1` | Un usuario distinto del de pruebas verificó ese teléfono. | Use otro `$ValidationWhatsappPhone` o borre el reclamo a mano (abajo) si el usuario también es de prueba. |

Comandos útiles:

```powershell
# Registro reciente de una Lambda (replicator, backfiller o reconciler)
$since = [DateTimeOffset]::UtcNow.AddMinutes(-30).ToUnixTimeMilliseconds()
aws logs filter-log-events --log-group-name /aws/lambda/<prefijo>-backfiller --start-time $since --query "events[].message" --output text

# Estado de la DLQ y vaciado (solo si sus lotes ya se repusieron con el Backfiller o el Reconciler)
$q = (aws sqs get-queue-url --queue-name <prefijo>-sync-dlq --query QueueUrl --output text).Trim()
aws sqs get-queue-attributes --queue-url $q --attribute-names ApproximateNumberOfMessages
aws sqs purge-queue --queue-url $q

# Estado de los mapeos de eventos
aws lambda list-event-source-mappings --function-name <prefijo>-replicator --query "EventSourceMappings[].[State,LastProcessingResult,EventSourceArn]" --output table

# Liberar a mano un teléfono reclamado (el JSON va por archivo; ver sección 9)
[IO.File]::WriteAllText("$env:TEMP\claim.json", '{"phone":{"S":"+59170000000"}}')
aws dynamodb delete-item --table-name <prefijo>-phone-claims --key "file://$env:TEMP\claim.json"
```

## 9. Compatibilidad con Windows PowerShell 5.1

Los scripts se ejecutan con Windows PowerShell 5.1 y con PowerShell 7.

- **Llamadas a `aws`:** `deploy.ps1` y `destroy.ps1` definen una función `Aws` y llaman a `aws.exe` por su ruta completa. PowerShell no distingue mayúsculas y prefiere las funciones a los programas, así que llamar a `aws` dentro de esa función la invocaba a sí misma (`call depth overflow`).
- **JSON en argumentos:** Windows PowerShell 5.1 elimina las comillas dobles al pasar argumentos a un programa externo. `deploy.ps1` y `destroy.ps1` las escapan antes de llamar a `aws.exe`. En comandos manuales, pase el JSON por archivo (`file://`), como en la sección 8, en lugar de escribirlo en la línea.
- **Codificación:** los scripts `.ps1` con acentos se guardan en UTF-8 con BOM. Sin la marca, Windows PowerShell 5.1 los lee con otra codificación y altera los textos (por ejemplo, los datos del caso de prueba de `validate.ps1`).
