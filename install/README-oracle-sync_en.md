# DynamoDB → Oracle Autonomous Database synchronization: operations guide

This guide complements `config.example.ps1`, `deploy.ps1`, `oracle-install.ps1` and `validate.ps1`. In the examples, `<prefix>` is the resource prefix (default `belen-star`), `<account>` is the AWS account id and `<region>` is `$Region`.

Replication copies the `cases`, `sightings` and `history` tables to the `BELENSTAR` schema of Oracle ADB 26ai Free through DynamoDB Streams and the `<prefix>-replicator` Lambda. There is no VPC: the Lambda connects to Oracle's public access point with mTLS (Wallet).

## 0. Deployment and validation with synchronization enabled

### 0.1 Requirements

- A first pass of `deploy.ps1` and `validate.ps1` without Oracle (`$OracleSyncEnabled = 'false'`) finished with no failures.
- The database Wallet, downloaded from the Oracle Cloud console (*Database connection* > *Download wallet*). The ZIP must contain `ewallet.pem` and `tnsnames.ora`. Keep it outside the repository.
- `npm install oracledb` run in the repository root (the local installer `install/lib/oracle-install.js` uses it).
- The passwords from section 0.2.

### 0.2 Oracle parameters

`deploy.ps1` and `validate.ps1` accept the Oracle data as arguments. The logic is in `install/lib/oracle-settings.ps1`, which both scripts use.

| Argument | Environment variable / `config.ps1` | If missing |
|---|---|---|
| `-OracleSyncEnabled` | `$OracleSyncEnabled` (`config.ps1`) | `'false'`: synchronization is neither deployed nor validated |
| `-OracleWalletZipPath` | `$OracleWalletZipPath` (`config.ps1`) | Prompted on the console |
| `-OracleWalletPassword` | `ORACLE_WALLET_PASSWORD` | Prompted, hidden |
| `-OracleServiceName` | `$OracleServiceName` (`config.ps1`) | Prompted; Enter accepts `belenstardb_medium` |
| `-OracleAdminUser` | `$OracleAdminUser` (`config.ps1`) | Prompted; Enter accepts `ADMIN` |
| `-OracleAdminPassword` | `ORACLE_ADMIN_PASSWORD` | Prompted, hidden |
| `-OracleAppPassword` | `ORACLE_APP_PASSWORD` | Prompted, hidden and twice |
| `-OracleReaderPassword` | `ORACLE_READER_PASSWORD` | Prompted, hidden and twice |

- **Priority:** first the argument in the call, then the environment variable (or the non-sensitive value in `config.ps1`) and finally the console.
- **Console:** it only asks if synchronization is enabled and the session is interactive. In a non-interactive run it does not ask, and `deploy.ps1` stops before calling AWS and lists the missing values.
- **Passwords:** they are not written to `config.ps1` (the file is versioned and the validator `install/lib/check-config-secrets.ps1` rejects them). Pass them as a `SecureString` parameter, as a session environment variable, or type them when the script asks. Do not pass them as plain-text arguments (section 1, PSReadLine warning).

What each password is:

| Password | Who defines it | Use |
|---|---|---|
| Wallet (`-OracleWalletPassword`) | You, when downloading the Wallet | Opens the Wallet for the mTLS connection. Stored in the secret `<prefix>/oracle/wallet-password`. |
| `ADMIN` (`-OracleAdminPassword`) | You, when creating the database | Used only by the installer to create users and grant privileges. Not stored in AWS. |
| `BELENSTAR` (`-OracleAppPassword`) | You, new | Owner of tables and views. The synchronization Lambdas connect with this user. Stored in the secret `<prefix>/oracle/app-credentials`. |
| `BELENSTAR_READER` (`-OracleReaderPassword`) | You, new | Read-only on the masked `VR_*` views, for queries and reports. Not stored in AWS. |

The passwords for `BELENSTAR` and `BELENSTAR_READER` follow the rules in section 1. If the user already exists, the installer keeps its password (section 2.1 to change it).

### 0.3 Deploy

```powershell
.\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\path\Wallet_MYDB.zip
```

The script asks for any missing data and then runs, in this order:

1. **`[Oracle 1/2]`** enables the Streams (`NEW_AND_OLD_IMAGES`) of `cases`, `sightings` and `history`, or keeps the existing ones. It stops if a stream has a different view type.
2. **`[Oracle 2/2]`** runs `oracle-install.ps1`: creates `BELENSTAR` and `BELENSTAR_READER`, runs `database/oracle/001` to `004` and verifies object ownership. If it fails, no synchronization resource is created.
3. **`[Oracle 3/3]`** creates the Wallet bucket, uploads the ZIP (only if it changed), creates or updates the two secrets and creates the DLQ.
4. Deploys the `replicator`, `backfiller` and `reconciler` Lambdas along with the others.
5. **`[Oracle ESM]`, `[Oracle SNS]`, `[Oracle Alarmas]`** create the event mappings, the alarm topic and the CloudWatch alarms.
6. **`[Oracle Backfill]`** copies the current state of the three tables to Oracle (skipped with `$OracleSkipBackfill = 'true'`).
7. **`[Oracle Scheduler]`** creates the scheduled reconciliation if `$OracleReconcileSchedule` has a value.

The deployment can be repeated: it reuses existing resources and does not change the `BELENSTAR` password unless `$OracleResetSchemaPassword = 'true'`.

### 0.4 Validate

```powershell
.\install\validate.ps1 -OwnerEmail ... -Password ... -OtherEmail ... -PoliceEmail ... `
  -AdminEmail ... -UnverifiedEmail ... -DisableEmail ... `
  -OracleWalletZipPath C:\path\Wallet_MYDB.zip
```

- If `install/.outputs.json` records the Wallet bucket, `validate.ps1` includes the Oracle validation without being told. To skip it, use `-OracleSyncEnabled false`.
- It asks for the same passwords as the deployment, because it runs the installer.
- **Oracle checks:**
  - Runs the installer twice and expects exit code 0 both times (idempotency).
  - With the Replicator's `QUERY_PROBE` action, checks that `CASES`, `SIGHTINGS`, `CASE_HISTORY`, `SYNC_CONTROL` and `SYNC_ERROR_LOG` belong to `BELENSTAR`.
  - Writes a case and a sighting in DynamoDB, waits up to 60 s for them to reach Oracle with the expected values, deletes them and waits up to 60 s for the `IS_DELETED = 'Y'` mark.
- **Preparation and cleanup:**
  - At the start it releases the test phone (`$ValidationWhatsappPhone`) if the unverified user left it verified from a previous run. If another user holds it, it does not touch it and reports a failure.
  - At the end it deletes the fixed case and all the owner's "Persona de Prueba" cases, with their history, poster and PDF.
  - In Oracle those cases remain with a soft-delete mark. They are removed with `900_purge.sql` (section 3).
- It exits with a non-zero code if any check fails.

### 0.5 Check in Oracle

Connected as `ADMIN` or `BELENSTAR`:

```sql
select 'CASES' t, count(*) total, sum(case when is_deleted = 'N' then 1 else 0 end) activos from BELENSTAR.CASES
union all select 'SIGHTINGS', count(*), sum(case when is_deleted = 'N' then 1 else 0 end) from BELENSTAR.SIGHTINGS
union all select 'CASE_HISTORY', count(*), sum(case when is_deleted = 'N' then 1 else 0 end) from BELENSTAR.CASE_HISTORY;

select entity, last_seq, rows_applied, rows_errored, last_sync_at from BELENSTAR.SYNC_CONTROL;
select * from BELENSTAR.SYNC_ERROR_LOG order by created_at desc fetch first 20 rows only;
select * from BELENSTAR.V_SYNC_STATUS;
```

The `activos` column (active rows) must match `aws dynamodb scan --table-name <prefix>-cases --select COUNT` (and the same for `sightings` and `history`). The difference between `total` and `activos` is the rows deleted in DynamoDB, which Oracle keeps with `IS_DELETED = 'Y'`.

## 1. Standalone use of the installer (`oracle-install.ps1`)

`deploy.ps1` invokes the installer when `$OracleSyncEnabled = 'true'`. It can also be run on its own, for example to prepare the database before deploying or to change the `BELENSTAR` password.

```powershell
.\install\oracle-install.ps1 `
  -SchemaPassword  (Read-Host 'BELENSTAR password' -AsSecureString) `
  -ReaderPassword  (Read-Host 'BELENSTAR_READER password' -AsSecureString) `
  -AdminUser       ADMIN `
  -AdminPassword   (Read-Host 'ADMIN password' -AsSecureString) `
  -WalletZipPath   'C:\path\Wallet_MYDB.zip' `
  -WalletPassword  (Read-Host 'Wallet password' -AsSecureString) `
  -ServiceName     mydb_low
```

- `-ResetPassword` changes the `BELENSTAR` password only if the user already exists. Without this switch the current password is kept.
- If the `BELENSTAR` user already exists, the installer keeps the user and its data. It never runs `DROP USER`.
- `ADMIN` is used only to create users and grant privileges. All the DDL in `database/oracle/*.sql` is run by `BELENSTAR`.
- `BELENSTAR` receives `CREATE SESSION`, `CREATE TABLE`, `CREATE VIEW`, `CREATE SEQUENCE`, `CREATE PROCEDURE`, `CREATE TYPE`, the tablespace quota and the `DBA` role. The `DBA` role is an explicit decision by the owner and extends the privileges of `BELENSTAR` beyond its schema, so its credentials must be protected with the same care as those of `ADMIN`. `BELENSTAR_READER` receives only `CREATE SESSION` and `SELECT` on the `VR_*` views.
- The installer is idempotent: a second run with the same values finishes without error.
- Rules for `-SchemaPassword` and `-ReaderPassword`: 12 to 30 characters, at least one uppercase letter, one lowercase letter and one digit, no double quotes, no spaces and without the text `BELENSTAR` (in any combination of upper and lower case). They are validated before connecting.
- Exit codes: `0` success, `1` local validation, `2` connection (the message names the user and the `ORA-` code), `3` user, privilege or SQL script (the message names the script) and `4` object ownership. Messages do not include credentials.

### PSReadLine history warning

A password typed in plain text as an argument ends up in the PSReadLine history (`(Get-PSReadLineOption).HistorySavePath`). To avoid it:

- Use `Read-Host -AsSecureString` as in the example, or a `SecureString` you already have in a session variable.
- Do not type literal passwords on the command line.
- If you already did, delete the line from the history file and change that password (section 2).
- To stop PSReadLine from saving lines with passwords during a session: `Set-PSReadLineOption -HistorySaveStyle SaveNothing`.

`config.ps1` is versioned, so it must not contain passwords or other secrets. They are resolved at run time (parameter, environment variable or hidden prompt). An environment variable set with `$env:` lasts only for that PowerShell session.

## 2. Credential rotation

The only access barrier to Oracle is the Wallet, its password and the `BELENSTAR` credentials (section 4). Rotate them periodically and whenever a leak is suspected.

### 2.1 `BELENSTAR` password (`$OracleResetSchemaPassword`)

1. In `config.ps1` set `$OracleResetSchemaPassword = 'true'`. Type the new password when `deploy.ps1` asks for the `BELENSTAR` one (or pass them with `-OracleAppPassword` or `ORACLE_APP_PASSWORD`). It must meet the rules in section 1.
2. Run `.\install\deploy.ps1`. The installer receives `-ResetPassword`, changes the password in Oracle and `deploy.ps1` updates the secret `<prefix>/oracle/app-credentials`.
3. Set `$OracleResetSchemaPassword = 'false'` again so later deployments do not change the password.

Without redeploying, you can do it by hand: run `oracle-install.ps1` with `-ResetPassword` and then update the secret (`aws secretsmanager put-secret-value --secret-id <prefix>/oracle/app-credentials --secret-string '{"user":"BELENSTAR","password":"..."}'`). Avoid leaving that line in the history (section 1).

Lambda execution environments that are already running keep the old secret. When Oracle rejects the old password (`ORA-01017`), the Replicator invalidates its cache, reads the secret again and retries once. Batches that fail in the meantime are delivered again from the stream. To force an immediate reload, update any environment variable of the Lambda (for example with `aws lambda update-function-configuration`).

### 2.2 Wallet and Wallet password

The Wallet is downloaded from the Oracle Cloud console with its own password. That password (`$OracleWalletPassword`) is different from the `ADMIN` one.

1. Download a new Wallet in the Oracle Cloud console and choose a new password.
2. Run `deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath <path of the new ZIP>` and type the new Wallet password when asked (or update `$OracleWalletZipPath` in `config.ps1` and pass the password with `-OracleWalletPassword` or `ORACLE_WALLET_PASSWORD`). It uploads the ZIP to `s3://<prefix>-oracle-wallet-<account>/wallet/wallet.zip` and updates the secret `<prefix>/oracle/wallet-password`. No code change is needed.
3. Manual alternative: upload the ZIP to that key with `aws s3api put-object` and update the secret with `aws secretsmanager put-secret-value --secret-id <prefix>/oracle/wallet-password`.
4. The Replicator compares the object's ETag and downloads the Wallet again on the next cold invocation. An authentication or TLS handshake error also forces the download. To apply the change immediately, update an environment variable of the Lambda.
5. With Oracle certificate rotation, rotate the Wallet and repeat the previous step. Oracle lets you rotate the Wallet from the console, which invalidates the Wallets downloaded earlier.
6. The Wallet bucket is versioned. After rotating, delete the previous versions of the object so the old Wallet does not remain available.

### 2.3 `BELENSTAR_READER` and `ADMIN` passwords

- `BELENSTAR_READER` (analysts, `SELECT` only on the masked `VR_*` views): run `oracle-install.ps1` with a new `-ReaderPassword`.
- `ADMIN` exists only in the local configuration. Change it in the Oracle Cloud console and update `$OracleAdminPassword`. It is not stored in Secrets Manager or in the Lambdas.

## 3. PII outside the AWS region

Synchronization copies to Oracle personal data of missing persons, complainants and reporters: names, phone numbers, emails, medical data, locations and photo keys. Oracle ADB is in the region and with the provider the organization chose, which may differ from `<region>` or be outside AWS.

- Before enabling `$OracleSyncEnabled = 'true'`, obtain authorization from the organization responsible for the data and confirm that the applicable data protection regulation allows that transfer and that location.
- `caseToken`, `codeHash` and `tokenHash` are not copied. For media only the S3 keys are stored, not the files.
- CloudWatch, the DLQ and `SYNC_ERROR_LOG` store only keys and identifiers, with no PII values.
- Analysts use `BELENSTAR_READER`, which sees phone, email and medical data masked.
- Deleting in DynamoDB does not delete in Oracle: the row remains with a soft-delete mark (`IS_DELETED = 'Y'`) and keeps the last document. To remove the data physically, run `database/oracle/900_purge.sql` manually in SQLcl, connected as `BELENSTAR`: `define PURGE_DAYS = 90` and then `@database/oracle/900_purge.sql`. It deletes rows marked more than `PURGE_DAYS` days ago (90 by default; it is advisable to match `$OraclePurgeDays`). With 0 or a negative value it deletes nothing. It ends with `COMMIT` and cannot be undone. Keep this in mind for data erasure requests.

## 4. No IP ACL and no fixed outbound IP

- The Lambdas run outside a VPC, so they have no fixed or predictable outbound IP.
- The Oracle instance does not use an IP access control list. Any Internet client that has the Wallet, its password and the credentials can connect.
- As a result, the Wallet, its password and the `BELENSTAR` credentials are the only access barrier. Protect them like this:
  - Keep `config.ps1` and the Wallet ZIP only on the operator's machine, never in the repository.
  - Keep the Wallet bucket private (it already blocks public access, encrypts, versions and requires TLS) and limit who can read that bucket and the `<prefix>/oracle/*` secrets.
  - Rotate the three items according to section 2.
- If the organization later requires IP restriction, it will need a VPC with a NAT Gateway and an Elastic IP, or PrivateLink. That is outside the scope of this solution.

## 5. Recovery after an outage longer than 24 hours

DynamoDB Streams keeps records for 24 hours, and `MaximumRecordAgeInSeconds` is 86400 s. If Oracle was stopped or unreachable for longer (for example, the Free instance stopped due to inactivity), the oldest changes expire from the stream and cannot be replayed. DynamoDB keeps the data; what is missing is its copy in Oracle.

Steps:

1. Restore Oracle (start the instance from the console) and check that the Replicator applies batches again (`IteratorAge` alarm and `V_SYNC_STATUS`).
2. Replay the DLQ. `RECORD` messages are reapplied by rereading the current item; `BATCH_INFO` messages are resolved only if their range is still within the stream:

   ```powershell
   aws lambda invoke --function-name <prefix>-replicator `
     --cli-binary-format raw-in-base64-out `
     --payload '{"action":"REPLAY_DLQ","max":10}' out.json
   ```

   Repeat until the queue is empty. Messages whose range has already expired stay in the queue and are logged with the recommendation in step 3.
3. For the lost changes, run the Reconciler with repair. Review first without repairing:

   ```powershell
   aws lambda invoke --function-name <prefix>-reconciler `
     --cli-binary-format raw-in-base64-out `
     --payload '{"repair":false}' out.json
   aws lambda invoke --function-name <prefix>-reconciler `
     --cli-binary-format raw-in-base64-out `
     --payload '{"repair":true}' out.json
   ```

   The report lists missing keys (`missing`), different keys (`different`) and orphan keys (`orphans`), with no PII. With `repair: true`, missing and different rows are applied from DynamoDB and orphans receive a soft-delete mark. Repair never lowers a row's sequence number (`LAST_SEQ`).
4. Alternative for a full reload: invoke the Backfiller per table (`cases`, `sightings`, `history`) with `{"table":"cases"}` and, while `done` is false, repeat with `startKey` equal to the returned `lastEvaluatedKey`. It applies with sequence 0, so it does not overwrite rows already updated by the stream.
5. With `$OracleReconcileSchedule` defined (for example `rate(1 day)`), a scheduled Reconciler detects differences daily without repairing. Review its metrics `ReconcileMissing`, `ReconcileDifferent` and `ReconcileOrphans`.

## 6. Risk of finite retries (`$SyncMaxRetryAttempts`)

The initial value of `$SyncMaxRetryAttempts` is `5`. Lambda waits longer between successive retries on the same shard (up to about 5 minutes), so an Oracle outage of about 30 minutes can exhaust the retries. In that case the batch is sent to the DLQ as metadata only (`shardId`, start and end sequences, stream ARN), and Oracle is out of date relative to DynamoDB. No data is lost in DynamoDB.

Options:

| Option | Effect | Cost |
|---|---|---|
| Keep `5` (initial value) | The shard is not blocked by a faulty batch. Lost batches are recovered with `REPLAY_DLQ` or with the Reconciler (section 5). | Requires operator intervention after a long outage. |
| `$SyncMaxRetryAttempts = '-1'` | Infinite retries within the stream's 24 h retention. An Oracle outage that does not exceed 24 h recovers on its own. | A record that always fails blocks its shard until it expires or is fixed, and later records are delayed. Watch the `IteratorAge` alarm. |

Permanent data errors do not enter this cycle: the Replicator isolates them, logs them in `SYNC_ERROR_LOG`, sends them to the DLQ and continues with the rest of the batch. After changing the value, run `deploy.ps1` to update the Event_Source_Mapping.

Related alarms: `IteratorAge` greater than 300 s, visible messages in the DLQ greater than 0 and Replicator errors. Define `$SyncAlarmEmail` to receive them by email.

## 7. Costs and limits of the Free edition

### AWS costs

Prices vary by region; check each service's pricing page.

- **DynamoDB Streams:** billed per stream read request. Reads by a Lambda subscribed through an Event_Source_Mapping are not charged, but the Backfiller's `GetRecords` requests do not apply (it uses `Scan` on the table, which consumes read units).
- **Lambda:** requests and GB-seconds of `replicator`, `backfiller` and `reconciler`. The Replicator with a 5 s window and batches of 100 generates few invocations in normal operation. Reserved concurrency (`$SyncReservedConcurrency`) limits spending and sessions.
- **Amazon S3:** storage of the Wallet (a few KB) and its versions.
- **Secrets Manager:** monthly cost per secret (there are 2) and per 10,000 API calls.
- **SQS:** DLQ requests (normally close to zero).
- **CloudWatch:** alarms, custom metrics in the `<prefix>/OracleSync` namespace, and logs with 30-day retention.
- **SNS** (only if you define `$SyncAlarmEmail`) and **EventBridge Scheduler** (only if you define `$OracleReconcileSchedule`): minimal cost.
- **Outbound Internet traffic:** the Lambda sends data to Oracle outside AWS. Outbound data transfer is billed.

### Oracle Autonomous Database Free limits

The exact limits depend on the current offer. Check them in Oracle's documentation before sizing.

- **Storage** is reduced (on the order of 20 GB). With `RAW_DOC` and the child tables, a large number of cases can reach the limit. Monitor `V_SYNC_STATUS` and the `BELENSTAR` quota (`-TablespaceQuota`, default `1G`).
- **Concurrent sessions and ECPU** are limited. That is why the Replicator uses a pool of at most 1 connection and low reserved concurrency. The installer proposes the alias `belenstardb_medium`; to consume less ECPU you can specify the `_low` alias from your `tnsnames.ora`, which the Lambdas will also use. With `$OracleKeepConnection = 'false'` the connection is closed at the end of each invocation, which reduces open sessions at the cost of reconnecting.
- **Inactivity:** a Free instance can stop after a period without activity. While it is stopped, the Replicator returns the batches as failed and the stream keeps them for up to 24 h (section 5).
- **Shared resources:** the Free edition offers no performance or availability guarantees. If replication must be a formal backup, consider a paid instance.
- **Features not guaranteed:** Oracle Data Redaction is not used because it is not guaranteed in Free. Masking is done with the `VR_*` views.

## 8. Known issues and solutions

| Symptom | Cause | Solution |
|---|---|---|
| `No se pudo conectar a Oracle como ADMIN (ORA-01017)`, code 2 | Wrong `ADMIN` password. It is not the Wallet one. | Confirm it (it is the one from your SQLcl connection as `ADMIN`) or reset it in the Oracle Cloud console (*More actions* > *Administrator password*). Type it carefully: the console does not display it. |
| `ORA-01727` when running `001_schema.sql` | Oracle limits `NUMBER` to 38 digits. | Fixed: `LAST_SEQ` and `SEQUENCE_NUMBER` are `NUMBER(38,0)`. A `SequenceNumber` longer than 38 digits (normally it has about 21) gives `ORA-01438` and goes to the DLQ. |
| `NJS-044` in the Replicator or Backfiller logs | `node-oracledb` does not accept an untyped object as a bind value. | Fixed in `lambdas/shared/oracleSync/sql.js`: documents (`RAW_DOC`) travel as JSON text and Oracle converts them to the `JSON` column. If the DLQ received batches before the fix, redeploy: the initial load restores the data. Then empty the DLQ (below). |
| `El Backfiller falló en la tabla <table>: Unhandled` | Error inside the Lambda. | Check its log (below). |
| The alarm `<prefix>-sync-dlq-visible` stays in `ALARM` with the DLQ empty | The alarm keeps the last data point until it receives a new one. | It returns to `OK` on its own in a few minutes. Check with `aws cloudwatch describe-alarms --alarm-names <prefix>-sync-dlq-visible`. |
| `el teléfono de pruebas ... está verificado por otro usuario` in `validate.ps1` | A user other than the test user verified that phone. | Use another `$ValidationWhatsappPhone` or delete the claim by hand (below) if that user is also a test user. |

Useful commands:

```powershell
# Recent log of a Lambda (replicator, backfiller or reconciler)
$since = [DateTimeOffset]::UtcNow.AddMinutes(-30).ToUnixTimeMilliseconds()
aws logs filter-log-events --log-group-name /aws/lambda/<prefix>-backfiller --start-time $since --query "events[].message" --output text

# DLQ status and purge (only if its batches were already restored with the Backfiller or the Reconciler)
$q = (aws sqs get-queue-url --queue-name <prefix>-sync-dlq --query QueueUrl --output text).Trim()
aws sqs get-queue-attributes --queue-url $q --attribute-names ApproximateNumberOfMessages
aws sqs purge-queue --queue-url $q

# Event mapping status
aws lambda list-event-source-mappings --function-name <prefix>-replicator --query "EventSourceMappings[].[State,LastProcessingResult,EventSourceArn]" --output table

# Release a claimed phone by hand (the JSON goes through a file; see section 9)
[IO.File]::WriteAllText("$env:TEMP\claim.json", '{"phone":{"S":"+59170000000"}}')
aws dynamodb delete-item --table-name <prefix>-phone-claims --key "file://$env:TEMP\claim.json"
```

## 9. Compatibility with Windows PowerShell 5.1

The scripts run with Windows PowerShell 5.1 and with PowerShell 7.

- **Calls to `aws`:** `deploy.ps1` and `destroy.ps1` define an `Aws` function and call `aws.exe` by its full path. PowerShell is case-insensitive and prefers functions over programs, so calling `aws` inside that function made it invoke itself (`call depth overflow`).
- **JSON in arguments:** Windows PowerShell 5.1 strips double quotes when passing arguments to an external program. `deploy.ps1` and `destroy.ps1` escape them before calling `aws.exe`. In manual commands, pass the JSON through a file (`file://`), as in section 8, instead of typing it on the command line.
- **Encoding:** `.ps1` scripts with accents are saved as UTF-8 with BOM. Without the mark, Windows PowerShell 5.1 reads them with a different encoding and corrupts the text (for example, the test case data in `validate.ps1`).
