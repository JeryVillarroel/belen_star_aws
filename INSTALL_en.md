# Belen Star installation and deployment guide

This guide takes you from an unconfigured machine to the platform running on AWS: prerequisites, configuration, backend deployment, frontend deployment, user creation and validation. All commands are PowerShell and are run from the repository root unless another folder is indicated.

Related documents:
- `install/README-oracle-sync_en.md`: optional DynamoDB → Oracle synchronization (full operations guide).
- `flutter_client/README.md`: `--dart-define` variables, CSP and client notes.
- `design/architecture_en.md`: architecture and flows.

## Process summary

| Step | What is done | Main command |
|---|---|---|
| 1 | Install prerequisites and AWS credentials | (sections 1 and 2) |
| 2 | Prepare external services (SES, Kapso) | (section 3) |
| 3 | Install the repository dependencies | `npm install` |
| 4 | Create `install\config.ps1` | (section 5) |
| 5 | Deploy the backend | `.\install\deploy.ps1` |
| 6 | Deploy the frontend | `.\install\deploy-web.ps1` |
| 7 | Adjust CORS and the portal with the CloudFront URL | edit `config.ps1` and repeat step 5 |
| 8 | Create users and assign profiles | `.\cognito\assign-group.ps1` |
| 9 | Validate | `.\install\validate.ps1` |

The scripts are idempotent: they can be run several times and they reuse existing resources.

## 1. Prerequisites

### 1.1 Local software

| Tool | Version | Used for |
|---|---|---|
| Windows PowerShell 5.1 or PowerShell 7 | 5.1 or later | Running the scripts in `install\` |
| AWS CLI | v2 | Creating and updating all resources |
| Node.js and npm | 20 or later | Packaging the Lambdas, generating the OpenAPI and running the tests |
| JDK | 17 or later | Building the Java reports Lambda (`jasper-renderer`) |
| Apache Maven | 3.9 or later | Building and packaging `jasper-renderer` |
| `tar` | included in Windows 10+ | Creating the Lambda ZIP files |
| Flutter SDK (stable channel, Dart `^3.14`) | stable | Building the web client (`flutter config --enable-web`) |
| Git | any | Cloning the repository |

Pester is optional: it is only needed for the tests in `flutter_client\tool\tests` and `install\deploy-web.Tests.ps1`.

Check the versions:

```powershell
$PSVersionTable.PSVersion
aws --version
node --version; npm --version
java -version
mvn --version
flutter --version
```

`deploy.ps1` stops before calling AWS if `aws`, `node` or `mvn` is missing, or if the JDK is older than 17. The JDK is taken from `$JavaHome` in `config.ps1` or, if empty, from the `JAVA_HOME` environment variable.

### 1.2 AWS account and permissions

- An AWS account and a region where Cognito, Rekognition and SES are available. The default is `us-east-1`.
- A user or role with permissions to create and modify: S3, DynamoDB, Cognito, IAM (roles and inline policies), Lambda, API Gateway, Rekognition, CloudFront, CloudWatch Logs and STS. With Oracle synchronization enabled, also: Secrets Manager, SQS, SNS, CloudWatch (alarms) and EventBridge Scheduler.
- `deploy.ps1` creates one role per Lambda with the policies in `install\iam-policy.json` and `install\trust-policy.json`.

### 1.3 External services

| Service | Required | What is needed |
|---|---|---|
| Amazon SES | Yes, for email | Verified sender (`$SesFrom`). In the SES sandbox, each recipient (`$PoliceEmails`) must also be verified. |
| Kapso (WhatsApp) | Yes | API key and phone number id. `sandbox` mode (test number) or `production` (Meta account connected in Kapso). |
| Facebook (Page) | No | `$FbPageId` and `$FbPageToken`, needed to publish posters on Facebook. The ID is given by `-FbPageId`, `FB_PAGE_ID` or `$FbPageId` in `config.ps1`; the token by `-FbPageToken`, `FB_PAGE_TOKEN` or a hidden prompt. Without them `publisher` responds `not_configured` and `deploy.ps1` shows a warning naming what is missing. |
| Map tile provider | No | Without a key, CARTO tiles are used. |
| Oracle Autonomous Database | No | Only with Oracle synchronization. See `install/README-oracle-sync_en.md`. |

TikTok is removed from this stage. The `$TiktokAccessToken` and `$TiktokPostMode` variables in `config.example.ps1` can stay as they are.

## 2. AWS credentials

Configure the AWS CLI with a profile or environment variables. Do not store credentials in the repository.

```powershell
aws configure --profile belen-star
aws sts get-caller-identity --profile belen-star
```

If you use a named profile, write that name in `$Profile` of `install\config.ps1`. With an empty profile the default one is used.

## 3. Prepare SES and Kapso

1. **SES:** in the SES console of the chosen region, verify the address or domain of `$SesFrom`. If the account is in the sandbox, also verify each email in `$PoliceEmails` or request to leave the sandbox.
2. **Kapso:** create the account and get the API key and the phone number id.
   - In `sandbox` mode, each number that will receive messages must first join the Kapso sandbox and message the number. Free-text messages are only delivered within 24 hours of the recipient's last message.
   - In `production` mode, connect the Meta WhatsApp Business account in Kapso.
3. **Internal HMAC key:** generate a secret of at least 32 characters. It does not come from AWS or Kapso. Do not write it in `config.ps1`; pass it with `-VerificationHmacSecret`, `VERIFICATION_HMAC_SECRET`, or type it when `deploy.ps1` asks (that menu can also generate it):

```powershell
[Convert]::ToBase64String((1..48 | % { Get-Random -Max 256 }))
```

## 4. Get the code and install dependencies

```powershell
git clone <repository-url> belen_star_aws
cd belen_star_aws
npm install
cd flutter_client
flutter pub get
cd ..
```

`npm install` in the root installs `oracledb`, `fast-check`, `jsqr` and `qrcode`. The tests and the Oracle installer use them. `deploy.ps1` installs each Lambda's dependencies on its own when packaging them.

## 5. Configure `install\config.ps1`

Copy the template. `install\config.ps1` is versioned, so it only holds non-sensitive values. Secrets and personal data are not written to the file: they are resolved at run time (see "Secrets and personal data at run time" below).

```powershell
Copy-Item install\config.example.ps1 install\config.ps1
```

Edit `install\config.ps1`. These are the values to review (rows marked "at run time" are not written to the file):

| Variable | Required | Description |
|---|---|---|
| `$Region` | Yes | AWS region. |
| `$Prefix` | Yes | Prefix for all resources. Lowercase letters, numbers and hyphens only (`^[a-z0-9][a-z0-9-]*$`). |
| `$Profile` | No | AWS CLI profile. |
| `$CorsOrigin` | Yes | Allowed frontend origin. On the first deployment leave `'*'`; in step 7 it is changed to the CloudFront URL. |
| `$PortalUrl` | No | Public URL of the portal. Updated the same way as `$CorsOrigin`. |
| `$PublicContact` | No | Public phone number shown on the poster. |
| `$SesFrom`, `$PoliceEmails`, `$PolicePhones` | Depending on use | Personal data, at run time: SES sender and alert recipients (phones in E.164 format). In the file they are only empty or placeholders. |
| `$KapsoMode` | Yes | `'sandbox'` or `'production'`. |
| `$KapsoSandboxPhoneNumberId` | With `sandbox` | If empty, `deploy.ps1` asks for it on the console. The API key is supplied at run time (`KAPSO_SANDBOX_API_KEY`). |
| `$KapsoProductionPhoneNumberId` | With `production` | Same. The API key is supplied at run time (`KAPSO_PRODUCTION_API_KEY`). |
| `$VerificationHmacSecret` | Yes, at run time | Secret from section 3 (32 characters or more). See the table below. |
| `$ValidationWhatsappPhone` | Yes, at run time | E.164 test phone used by `validate.ps1` (`VALIDATION_WHATSAPP_PHONE` or prompt). |
| `$JavaHome` | Depending on environment | Path of JDK 17+ (empty = `JAVA_HOME`). |
| `$ReportTimeZone` | No | Time zone for the PDF dates. Default `America/Guatemala`. |
| `$AutoPublish` | No | `'true'` publishes each new case automatically. |
| `$MatchThreshold` | No | Threshold (%) to mark a face match as likely. Default `80`. |
| `$TileUrlLight`, `$TileUrlDark`, `$TileAttribution` | No | Map. The `$TileApiKey` key is supplied at run time (`-TileApiKey` or `TILE_API_KEY`). |
| `$OracleSyncEnabled` | No | `'false'` by default. See `install/README-oracle-sync_en.md`. |

### Secrets and personal data at run time

`install\config.ps1` is versioned and must not contain secrets or personal data. Each sensitive value is resolved in this order: script parameter, environment variable and hidden console prompt (or an empty value if optional). Values are not written to disk, to `.outputs.json` or to logs.

| Variable | Parameter | Environment variable | Rotation |
|---|---|---|---|
| `$FbPageToken` | `-FbPageToken` | `FB_PAGE_TOKEN` | Manual, in Meta (see below). |
| `$VerificationHmacSecret` | `-VerificationHmacSecret` | `VERIFICATION_HMAC_SECRET` | Manual: new secret and redeploy. |
| `$KapsoSandboxApiKey` | `-KapsoApiKey` | `KAPSO_SANDBOX_API_KEY` | New key in Kapso and redeploy. |
| `$KapsoProductionApiKey` | `-KapsoApiKey` | `KAPSO_PRODUCTION_API_KEY` | New key in Kapso and redeploy. |
| `$TiktokAccessToken` | `-TiktokAccessToken` | `TIKTOK_ACCESS_TOKEN` | Unused at this stage (TikTok removed). |
| `$TileApiKey` | `-TileApiKey` (`deploy-web.ps1`) | `TILE_API_KEY` | New key at the provider and `deploy-web.ps1`. |
| `$OracleWalletPassword` | `-OracleWalletPassword` | `ORACLE_WALLET_PASSWORD` | `install/README-oracle-sync_en.md`, section 2.2. |
| `$OracleAdminPassword` | `-OracleAdminPassword` | `ORACLE_ADMIN_PASSWORD` | Changed in the Oracle Cloud console. |
| `$OracleAppPassword` | `-OracleAppPassword` | `ORACLE_APP_PASSWORD` | `install/README-oracle-sync_en.md`, section 2.1. |
| `$OracleReaderPassword` | `-OracleReaderPassword` | `ORACLE_READER_PASSWORD` | Same as the previous one, with `-ResetPassword`. |

**Facebook and redeployments.** `$FbPageId` is not a secret: parameter `-FbPageId` > variable `FB_PAGE_ID` > `config.ps1` > optional prompt. `update-function-configuration` replaces the Lambda's entire environment, so `deploy.ps1` reads in memory the `FB_PAGE_ID` and `FB_PAGE_TOKEN` that `publisher` already has (without showing or saving them) and keeps them if they are not provided again (Enter at the prompt). If either is still empty after the merge, `deploy.ps1` emits a warning that names the variable and how to provide it, including in non-interactive sessions. The query uses `lambda:GetFunctionConfiguration` with the deployer's credentials; `install/iam-policy.json` defines only the Lambdas' execution roles and does not change.

Personal data (`$PoliceEmails`, `$PolicePhones`, `$WhatsappBroadcastTo`, `$ValidationWhatsappPhone`, `$SesFrom`, `$SyncAlarmEmail`) follow the same rule: parameter, environment variable or prompt.

**Allowed placeholders (`ALLOWED_PLACEHOLDERS`).** In versioned files a secret can only be empty. Personal data can be empty or carry a placeholder: `@example.invalid` emails (for example `policia1@example.invalid`) and `+1555555xxxx` phones (for example `+15555550001`).

**Session-only environment variable.** To set a variable, write `$env:KAPSO_SANDBOX_API_KEY = '<value>'` only in the PowerShell window that runs the deployment. Do not put it in a profile file or in repository files. The validator rejects `$env:` and `Set-Variable` assignments of these names in versioned configuration files.

**Internal HMAC key (`Resolve-VerificationHmacSecret`).** With `-VerificationHmacSecret` or `VERIFICATION_HMAC_SECRET` already present, `deploy.ps1` shows no menu. If it is missing, `deploy.ps1` offers a menu:

1. Type the hidden value (default option: just press Enter).
2. Generate a new one. This option must be chosen explicitly and confirmed, and the warning says that pending verification codes and `caseToken`s become invalid. The generated value is not printed unless explicitly requested.

When the value is resolved by prompt or generation, it stays in `$env:VERIFICATION_HMAC_SECRET` only for that PowerShell session, so `validate.ps1` can reuse it. If it came by parameter, it is not written to the environment. `validate.ps1` never generates the secret.

**`$FbPageToken` and `$VerificationHmacSecret` are considered exposed.** They were in a local `config.ps1` and cannot be assumed private. Rotate them even if there is no evidence of a leak.

**Rotation (manual, done by the user; no script runs it):**

1. `$FbPageToken`: generate a new Page token in Meta, revoke the old one and redeploy `deploy.ps1` with the new value.
2. `$VerificationHmacSecret`: generate a new secret (command in section 3), run `deploy.ps1` with it and then `validate.ps1` **with the same value**. Pending verification codes and `caseToken`s become invalid and users must request them again.
3. Kapso: create a new API key in Kapso, revoke the old one and redeploy (`KAPSO_SANDBOX_API_KEY` or `KAPSO_PRODUCTION_API_KEY` depending on `$KapsoMode`).
4. `$TileApiKey`: issue a new key at the map provider, revoke the old one and run `deploy-web.ps1`.
5. Oracle: follow `install/README-oracle-sync_en.md`, section 2.

**Before the first push: look for secrets in the history.** Review the entire git history, not just the current tree. The commands list commits and paths without printing the values (do not add `-p`):

```powershell
git log --all --oneline -G "(FbPageToken|VerificationHmacSecret|ApiKey|Password)\s*=\s*'[^']+'" -- install/config.ps1
git log --all --oneline -G "(FbPageToken|VerificationHmacSecret|ApiKey|Password)\s*=\s*'[^']+'" -- install/config.example.ps1
git log --all --name-only --pretty=format: | Sort-Object -Unique | Select-String 'config\.ps1|\.outputs\.json|\.env|Wallet_|\.pem$|\.key$'
```

If a secret appears in the history, rotate it first. Cleaning the history with `git filter-repo` is **destructive**: it rewrites all commits, changes their hashes and forces a `push --force` and every collaborator to clone again. It requires explicit confirmation from the team and a backup of the repository. This guide does not run it, and rotating the secret remains mandatory even if the history is rewritten.

**Pre-commit hook (optional).** To detect secrets before each commit, create `.git/hooks/pre-commit` (it is not versioned):

```sh
#!/bin/sh
pwsh -NoProfile -File install/lib/check-config-secrets.ps1 || exit 1
```

The script exits with code 1 if it finds a violation and only prints variable and file names, never values. You can also run it by hand before each push: `.\install\lib\check-config-secrets.ps1`.

`deploy.ps1` stops before calling AWS if any required value is missing and names the missing ones. The poster fonts (`$FontRegularUrl`, `$FontBoldUrl`) are downloaded once to `lambdas\poster\fonts`, so the machine needs Internet access on the first packaging.

## 6. Deploy the backend

```powershell
.\install\deploy.ps1
```

The script runs these steps in order:

| Step | Resource |
|---|---|
| 0 | Local validation of `config.ps1`, tools and JDK. It does not call AWS. |
| 1 | Verifies the AWS account. |
| 2 | Media S3 bucket `<prefix>-media-<account>` (private, encrypted, with CORS). |
| 3 | Eight DynamoDB tables, TTL on `verifications` and initial load of `site-content` if the table is empty. |
| 4 | Rekognition collection `<prefix>-faces`. |
| 5 | Cognito: user pool, app client, custom attributes and the four groups. |
| 6 | One IAM role per Lambda. |
| 7 | Lambda packaging (Node.js with `npm install`, Java with `mvn package`). |
| 8 | Creation or update of the Lambdas. |
| 9 | Cognito triggers (`auth_trigger`). |
| 10 | API Gateway from `api_gateway\routes.json`, stage `prod`, with a limit of 50 req/s and a burst of 100. |

When it finishes it prints the API URL, the User Pool, the App Client and the bucket. It also writes `install\.outputs.json`, which `deploy-web.ps1`, `assign-group.ps1` and `validate.ps1` use. That file is not versioned.

If a step fails, the script ends with the message `ERROR en el paso '...'`. Fix the cause and run it again.

## 7. Deploy the frontend

```powershell
.\install\deploy-web.ps1
```

The script reads `Region`, `Profile` and `Prefix` from `config.ps1`, and `apiUrl`, `userPoolId` and `appClientId` from `.outputs.json`. Anything it does not find it asks for on the console. To pass values by hand:

```powershell
.\install\deploy-web.ps1 -Region us-east-1 -Prefix belen-star -UrlStrategy path
```

With a tile key (use the environment variable so it does not stay in the history):

```powershell
$env:TILE_API_KEY = '<your key>'
.\install\deploy-web.ps1 `
  -TileUrlLight 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey=<your key>' `
  -TileUrlDark  'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey=<your key>' `
  -TileAttribution '© Thunderforest, © OpenStreetMap contributors'
```

Steps it runs:

1. Verifies `aws`, `flutter` and the account identity.
2. Builds `flutter build web --release` with the `--dart-define` values (API, Cognito, region, URL strategy, tiles).
3. Creates the private web bucket `<prefix>-web-<account>` (Block Public Access and encryption).
4. Creates or reuses the CloudFront distribution with OAC, HTTP→HTTPS redirect and 403/404 → `/index.html` (200) responses.
5. Applies the bucket policy: only CloudFront can read.
6. Syncs `build\web` to S3. Hashed files carry `Cache-Control: immutable`. Entry files (`index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`, `version.json`, `manifest.json`) and `legal/*` carry `no-cache`.
7. Invalidates `/*` in CloudFront.
8. Prints `Distribution_URL: https://<domain>.cloudfront.net`.

The first time, CloudFront takes several minutes to deploy and the script waits.

`flutter_client\deploy.ps1` is an alternative deployment that requires a bucket and a distribution that already exist (`-BucketName`, `-DistributionId`, `-Region`). For a new installation use `install\deploy-web.ps1`.

### Mandatory step after the first web deployment: CORS and portal

The backend was deployed with `$CorsOrigin = '*'`, and the CloudFront URL only exists after this step. Adjust the configuration and deploy the backend again:

1. Copy the `Distribution_URL` value.
2. In `install\config.ps1` set:

```powershell
$CorsOrigin = 'https://<domain>.cloudfront.net'
$PortalUrl  = 'https://<domain>.cloudfront.net'
```

3. Run `.\install\deploy.ps1` again. This updates the CORS of the media bucket and the `CORS_ORIGIN` variable of the Lambdas.

Without this step, photo uploads with a presigned URL and API calls from the browser may be blocked by CORS.

### Security headers (recommended)

Add a CloudFront *response headers policy* with the Content-Security-Policy documented in `flutter_client/README.md` (section *Content-Security-Policy*). In it, adjust the API, Cognito, S3 and tile provider hosts to those of your deployment.

### Custom domain

The script creates the distribution with the default CloudFront certificate and domain. To use a custom domain you must add the alias and an ACM certificate (region `us-east-1`) to the distribution, and use that URL in `$CorsOrigin` and `$PortalUrl`.

## 8. Create users and assign profiles

The Cognito groups are `Administrador`, `Policia`, `Denunciante` and `Reportador`. Users register from the application (the `PostConfirmation` trigger creates their profile in DynamoDB). Then:

1. Open the `Distribution_URL` and register an account with email and password.
2. Assign the profile with the script. For the first administrator:

```powershell
.\cognito\assign-group.ps1 -Email admin@mydomain.org -Group Administrador
.\cognito\assign-group.ps1 -Email police@mydomain.org -Group Policia
```

The script reads `userPoolId` and `region` from `install\.outputs.json`. It ends with a non-zero code, without changes, if the user or the group does not exist.

3. Each user completes their profile and verifies their WhatsApp in the onboarding. Without a verified WhatsApp only `GET/PUT /users/me` and the code endpoints work.

## 9. Validate the deployment

`validate.ps1` prepares test data, runs `api_gateway\validate-api.js` and returns its exit code. It requires users who are already registered and confirmed:

| Parameter | Required user |
|---|---|
| `-OwnerEmail` | Denunciante with verified WhatsApp (owner of the test case) |
| `-OtherEmail` | Another Denunciante with verified WhatsApp |
| `-PoliceEmail` | User in the `Policia` group |
| `-AdminEmail` | User in the `Administrador` group (never disabled) |
| `-UnverifiedEmail` | User with `whatsappVerified = false` |
| `-DisableEmail` | User that is disabled and enabled again during the test |
| `-Password` | Common password of those users |

```powershell
.\install\validate.ps1 `
  -OwnerEmail complainant@mydomain.org -OtherEmail other@mydomain.org `
  -PoliceEmail police@mydomain.org -AdminEmail admin@mydomain.org `
  -UnverifiedEmail unverified@mydomain.org -DisableEmail disable@mydomain.org `
  -Password '<password>'
```

Missing test data counts as a failure and the script exits with a non-zero code. Use test accounts: `validate.ps1` creates data and uses real resources.

You can also run the local tests, which do not touch AWS:

```powershell
npm test
cd flutter_client; flutter analyze; flutter test
```

## 10. Optional Oracle synchronization

First do a complete pass without Oracle (sections 6 to 9). Then follow `install/README-oracle-sync_en.md`, section 0. In short:

```powershell
.\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\path\Wallet_MYDB.zip
```

It asks on the console for any missing passwords. When `.outputs.json` records the Wallet bucket, `validate.ps1` also validates Oracle.

## 11. Update an existing installation

| Change | What to run |
|---|---|
| Lambda code, `routes.json` routes, `config.ps1` variables | `.\install\deploy.ps1` |
| Flutter client code or configuration | `.\install\deploy-web.ps1` |
| New users with another profile | `.\cognito\assign-group.ps1` |

## 12. Remove the installation

```powershell
.\install\destroy.ps1
```

It is destructive: it deletes tables (data), the media bucket, Lambdas, Cognito and the API of the configured prefix. It asks you to type `destruir-<prefix>` to continue. It does not touch Oracle. The web bucket and the CloudFront distribution created by `deploy-web.ps1` must be reviewed and deleted separately.

## 13. Common problems

The quoted messages are the scripts' actual output, which is in Spanish.

| Symptom | Cause and solution |
|---|---|
| `Falta install\config.ps1` | Copy `config.example.ps1` to `config.ps1`. |
| `Valores obligatorios vacíos en install\config.ps1` | Fill in the non-sensitive values the message lists. Secrets (`$VerificationHmacSecret`, Kapso keys) and `$ValidationWhatsappPhone` are passed by parameter, environment variable or prompt. |
| `No se encontró Apache Maven (mvn)` or a JDK error | Install Maven and a JDK 17+, and set `$JavaHome` or `JAVA_HOME`. |
| `No hay fuentes .ttf` | The font could not be downloaded. Copy a `.ttf` to `lambdas\poster\fonts`. |
| The browser blocks API calls or photo uploads | The CORS step in section 7 is missing. |
| Deep routes return an error on reload | The 403/404 → `/index.html` rule is missing. `deploy-web.ps1` creates it. If you use another distribution, add it or build with `-UrlStrategy hash`. |
| The WhatsApp code does not arrive | In the Kapso sandbox the number must join the sandbox and message the number. Check the 24-hour window. |
| Emails do not arrive | Sender or recipient not verified in SES, or the account is in the sandbox. |
| `aws ... falló` due to permissions | The user lacks some of the permissions in section 1.2. |
| `deploy-web.ps1` asks for `API_BASE_URL` | `install\.outputs.json` is missing: run `deploy.ps1` first or pass `-ApiBaseUrl`, `-CognitoPoolId` and `-CognitoClientId`. |

The default values in `flutter_client/lib/core/config/app_config.dart` point to a specific deployment. In your own installation, `deploy-web.ps1` overrides them with `--dart-define`. If you run `flutter run` locally, pass your own `API_BASE_URL`, `COGNITO_POOL_ID` and `COGNITO_CLIENT_ID`.
