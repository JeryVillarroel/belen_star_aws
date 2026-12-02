# Design Document

## Overview

`install\deploy-web.ps1` is a new, standalone PowerShell script that builds the Flutter web app (`flutter_client`) in release mode and publishes it behind a private S3 bucket fronted by a CloudFront distribution using Origin Access Control (OAC). It follows the conventions already established by `install\deploy.ps1` and `install\config.ps1`: Spanish console messages, AWS CLI invoked directly (no CDK/CloudFormation), idempotent steps, a `Fail` helper that prints an error and exits non-zero, and numbered `[n/total]` step output.

The script is deliberately independent of `flutter_client\deploy.ps1` (the Legacy_Client_Deploy_Script): it does not call it, does not modify it, and does not reuse its parameter set, because the legacy script assumes the bucket/distribution already exist and does not provision a private-bucket-plus-OAC origin. `deploy-web.ps1` owns bucket/distribution creation; a future iteration could refactor the legacy script to call the sync/invalidate logic here, but that refactor is out of scope.

Because `CorsOrigin` and `PortalUrl` in `install\config.ps1` must equal the CloudFront URL, and that URL is only known after the distribution is created, the script never writes to `config.ps1`. It prints the resolved Distribution_URL and a reminder to update `config.ps1` and re-run `install\deploy.ps1`.

## Architecture

```mermaid
flowchart TD
    A[Parse params] --> B[Resolve interactive inputs
    Region, Profile, Prefix, BucketName,
    API_BASE_URL, COGNITO_POOL_ID,
    COGNITO_CLIENT_ID, UrlStrategy, TileApiKey]
    B --> C[Validate: Prefix pattern, UrlStrategy,
    aws/flutter present, pubspec.yaml present]
    C --> D[STS get-caller-identity]
    D --> E[flutter build web --release]
    E --> F{index.html present?}
    F -- no --> FAIL1[Fail]
    F -- yes --> G[Ensure Web_Bucket:
    create if missing, Block Public Access,
    SSE-AES256]
    G --> H[Ensure Distribution + OAC:
    find-or-create, wait Deployed]
    H --> I[Put bucket policy:
    allow cloudfront.amazonaws.com
    when SourceArn = Distribution ARN]
    I --> J[aws s3 sync --delete
    with per-file Cache-Control]
    J --> K[CloudFront create-invalidation /*]
    K --> L[Print Distribution_URL +
    CorsOrigin/PortalUrl reminder]
```

Each stage is wrapped in the same `Step`/`Fail` pattern used by `install\deploy.ps1`: a label is printed, the body runs, and any thrown error (including a non-zero `$LASTEXITCODE` from `aws`) causes the script to print the step name and the AWS CLI message, then `exit <code>` with a non-zero code (Requirement 11.5).

Resource identification for idempotency (Requirement 9) does not use a state file. Instead, on every run the script:
1. Derives `$Bucket` deterministically as `<prefix>-web-<account-id>` (or the explicit `-BucketName`), and probes it with `aws s3api head-bucket`.
2. Finds the Distribution by listing distributions and matching a `Comment` of the form `belen-star-web:<bucket>` (Requirement 7.8), rather than persisting a distribution ID anywhere. This avoids adding a new output file and keeps the script resilient to a lost local state file — rerunning always rediscovers the same resources from AWS itself.

## Components and Interfaces

### Parameters and parameter resolution

```powershell
param(
  [string]$Region,
  [string]$Profile,
  [string]$Prefix,
  [string]$BucketName,
  [string]$ApiBaseUrl,
  [string]$CognitoPoolId,
  [string]$CognitoClientId,
  [ValidateSet('path', 'hash', '')]
  [string]$UrlStrategy,
  [object]$TileApiKey   # SecureString or plain text; never echoed or logged
)
```

- `$PSScriptRoot` is `install\`; `$Root` (parent) locates `flutter_client`, `install\config.ps1`, and `install\.outputs.json` (Requirement 10.4).
- `Resolve-Param($value, $promptText, $default, $secure)` is a single helper used for every interactively-resolved value: if `$value` is non-empty it's returned as-is (Requirement 1.2); otherwise, if the session is interactive, it prompts with `Read-Host` (optionally `-AsSecureString` for the Tile_Api_Key, Requirement 3.1), showing `$default` when present; if the session is non-interactive and no default resolves the value, it calls `Fail` naming the missing parameter (Requirement 1.9).
- Interactive detection reuses the pattern already in `install\deploy.ps1`: `[Environment]::UserInteractive -and -not [Console]::IsInputRedirected`.
- Defaults sourced from `install\config.ps1` (if present) for `$Region`, `$Profile`, `$Prefix` (Requirement 1.3). The config file is dot-sourced read-only; the script never writes to it (Requirement 11.3).
- `$Prefix` empty and absent from `config.ps1` → `Fail 'El prefijo es obligatorio...'` (Requirement 1.4).
- `$BucketName` empty → computed as `"$Prefix-web-$Account"` after the account id is known (Requirement 1.5); this means bucket-name resolution happens after the STS call, not during the initial prompt phase, and the prompt for an explicit override happens before STS with a visible placeholder like `<prefijo>-web-<cuenta>`.
- `$UrlStrategy` empty → defaults to `path` (Requirement 1.6); any value other than `path`/`hash` → `Fail` before any AWS call (Requirement 1.7).
- `$Prefix` not matching `^[a-z0-9][a-z0-9-]*$` → `Fail` before any AWS call (Requirement 1.8).

### Outputs_File integration

```powershell
function Get-OutputsDefault([hashtable]$Outputs, [string]$Key) {
  if ($Outputs.ContainsKey($Key) -and ([string]$Outputs[$Key]).Trim()) { return [string]$Outputs[$Key] }
  return $null
}
```

- `install\.outputs.json` is read with `ConvertFrom-Json` inside a `try/catch`; a parse failure shows a warning (`Write-Warning`) and falls back to prompting without a default (Requirement 2.5), rather than calling `Fail` — a malformed outputs file should not block the user from typing values manually.
- Keys read: `apiUrl` → `-ApiBaseUrl` default, `userPoolId` → `-CognitoPoolId` default, `appClientId` → `-CognitoClientId` default (Requirement 2.1).
- If the file is missing or lacks a given key, that parameter is prompted with no default (Requirement 2.4).
- After resolution, if `ApiBaseUrl`, `CognitoPoolId`, or `CognitoClientId` is still empty, `Fail` before any AWS call (Requirement 2.6).

### Tile_Api_Key handling

- Prompted with `Read-Host -AsSecureString` when not supplied as an argument (Requirement 3.1); converted to plain text only in memory via `Marshal.SecureStringToBSTR`/`PtrToStringBSTR` (same idiom as the Kapso API key prompt in `install\deploy.ps1`).
- Empty value → `--dart-define=TILE_API_KEY` is omitted entirely from the build command array (Requirement 3.2); non-empty → included (Requirement 3.3).
- The resolved key is stored only in a script-scope variable that is never passed to `Write-Host`, `Write-Error`, or interpolated into any error message. Error messages that wrap AWS CLI output only ever concern bucket/distribution operations, which never include this value, satisfying Requirement 3.4 by construction (no code path concatenates `$TileApiKey` into any printed string outside the build argument array itself, which also isn't printed — build output comes from `flutter`, not from the script echoing its own arguments).

### Pre-flight validation (Requirement 4)

Executed before any AWS or Flutter call that has side effects, but necessarily after resolving `$Region`/`$Profile` since AWS CLI commands need them:
1. `Get-Command aws` → `Fail 'No se encontró AWS CLI (aws).'`
2. `Get-Command flutter` → `Fail 'No se encontró Flutter SDK (flutter).'`
3. `Test-Path "$Root\flutter_client\pubspec.yaml"` → `Fail` naming the expected path.
4. `$env:AWS_DEFAULT_REGION = $Region; if ($Profile) { $env:AWS_PROFILE = $Profile }` applied once, before the first AWS call, exactly like `install\deploy.ps1`.
5. `aws sts get-caller-identity` wrapped in the same `Aws`/`Fail` pattern; AWS CLI's own stderr text is included in the failure message (Requirement 4.5).

### Build (Requirement 5)

```powershell
$defines = @(
  "--dart-define=API_BASE_URL=$ApiBaseUrl"
  "--dart-define=COGNITO_POOL_ID=$CognitoPoolId"
  "--dart-define=COGNITO_CLIENT_ID=$CognitoClientId"
  "--dart-define=AWS_REGION=$Region"
  "--dart-define=URL_STRATEGY=$UrlStrategy"
)
if ($TileApiKey) { $defines += "--dart-define=TILE_API_KEY=$TileApiKey" }
Push-Location "$Root\flutter_client"
try { flutter build web --release @defines } finally { Pop-Location }
if ($LASTEXITCODE -ne 0) { Fail/exit with that code, no upload, no invalidation }
```

`AWS_REGION` is included per Requirement 5.2's literal parameter list; `app_config.dart` reads it as `region` (confirmed at `flutter_client\lib\core\config\app_config.dart:24`). After a successful build, `Test-Path "$Root\flutter_client\build\web\index.html"` gates the rest of the script (Requirement 5.4).

### Web_Bucket (Requirement 6)

Mirrors the S3 step already in `install\deploy.ps1` (`head-bucket` → `create-bucket`, region-conditional `--create-bucket-configuration`):
```powershell
if (-not (AwsTry s3api head-bucket --bucket $Bucket)) {
  if ($Region -eq 'us-east-1') { Aws s3api create-bucket --bucket $Bucket }
  else { Aws s3api create-bucket --bucket $Bucket --create-bucket-configuration "LocationConstraint=$Region" }
}
Aws s3api put-public-access-block --bucket $Bucket --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true'
Aws s3api put-bucket-encryption --bucket $Bucket --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```
The bucket policy (step after the Distribution exists, since it needs the Distribution ARN) is applied unconditionally on every run, not just on creation, satisfying Requirement 9.3:
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowCloudFrontServicePrincipal",
    "Effect": "Allow",
    "Principal": { "Service": "cloudfront.amazonaws.com" },
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::<bucket>/*",
    "Condition": { "StringEquals": { "AWS:SourceArn": "<distribution-arn>" } }
  }]
}
```

### Distribution + OAC (Requirement 7)

Find-or-create by scanning `aws cloudfront list-distributions` for an item whose `Comment` equals `belen-star-web:<bucket>` (Requirement 7.8). If none exists:
1. `aws cloudfront create-origin-access-control` with `SigningProtocol=sigv4`, `SigningBehavior=always`, `OriginAccessControlOriginType=s3` (Requirement 7.1).
2. `aws cloudfront create-distribution --distribution-config file://...` with:
   - Origin = bucket's REST endpoint (`<bucket>.s3.<region>.amazonaws.com`), `OriginAccessControlId` set, `S3OriginConfig.OriginAccessIdentity=""` (OAC supersedes legacy OAI).
   - `DefaultRootObject = index.html` (Requirement 7.2).
   - `ViewerProtocolPolicy = redirect-to-https` (Requirement 7.3).
   - `CustomErrorResponses`: 403 → `/index.html`, 200; 404 → `/index.html`, 200 (Requirements 7.4, 7.5) — this is what makes client-side (SPA) routes work under `UrlStrategy = path`.
   - No `Aliases`, no `ViewerCertificate.AcmCertificateArn` → CloudFront's default `*.cloudfront.net` certificate is used (Requirement 7.6).
   - `Comment = "belen-star-web:$Bucket"` for later discovery (Requirement 7.8).
3. `aws cloudfront wait distribution-deployed --id <id>` before printing the URL (Requirement 7.7). This can take several minutes on first creation; the wait is skipped (no-op, returns immediately) when the distribution already existed and is already `Deployed`.
4. Any AWS CLI failure in this block is wrapped by `Fail` with the underlying message (Requirement 7.9).

On reuse (Requirement 9.2), the script only re-applies the bucket policy and confirms the distribution's status; it does not call `update-distribution` unless a future requirement demands drift correction (none does today, so re-applying the full config is explicitly out of scope to avoid unnecessary `ETag`-based update complexity).

### Upload and cache headers (Requirement 8)

Reuses the exact Cache-Control split already implemented in `flutter_client\deploy.ps1` (`Get-CacheControl`, `$EntryFiles`), duplicated here (not imported, to keep the two scripts independent per Requirement 10.2/10.3) rather than dot-sourced, since `flutter_client\deploy.ps1`'s functions are guarded behind `$MyInvocation.InvocationName -ne '.'` and are not meant to be a shared library:
```powershell
$EntryFiles = @('index.html', 'flutter_service_worker.js', 'flutter_bootstrap.js', 'version.json', 'manifest.json')
$ImmutableCacheControl = 'public, max-age=31536000, immutable'
$NoCacheControl = 'no-cache, no-store, must-revalidate'
```
1. `aws s3 sync $BuildOutput "s3://$Bucket" --delete --exclude <each EntryFile> --cache-control $ImmutableCacheControl` (Requirements 8.1, 8.2).
2. Per-file `aws s3 cp` for each Entry_File with `--cache-control $NoCacheControl` (Requirements 8.3, 8.4) — `index.html` and the other four entry files all get the same no-cache header; Requirement 8.3 singles out `index.html` only because it's the one every visitor loads first, but the resulting header is identical to 8.4's, so one code path handles both.
3. `aws cloudfront create-invalidation --distribution-id <id> --paths '/*'` on every run, unconditionally (Requirement 8.5) — simpler and safer than diffing changed keys, at the cost of a slightly more expensive invalidation (CloudFront's first 1,000 paths/month are free; `/*` counts as one path).
4. Any failure in sync, per-file upload, or invalidation → `Fail` with the AWS CLI message and non-zero exit (Requirement 8.6).

### Idempotency (Requirement 9)

Property 9.5 ("same parameters → same resources and same Distribution_URL") is an emergent property of the find-or-create logic above rather than a separate code path: bucket name is a pure function of `$Prefix`/`$Account`/override, and the distribution is discovered by the deterministic `Comment` tag. See Testing Strategy for how this is verified.

### Final output (Requirement 11)

```powershell
Write-Host "Distribution_URL: https://$domainName"
if ($CorsOrigin -and $CorsOrigin -ne "https://$domainName") {
  Write-Host "ADVERTENCIA: install\config.ps1 tiene CorsOrigin='$CorsOrigin', distinto de la URL publicada." -ForegroundColor Yellow
}
# same check for $PortalUrl
Write-Host "Actualice \$CorsOrigin y \$PortalUrl en install\config.ps1 a https://$domainName y vuelva a ejecutar install\deploy.ps1."
```
`$CorsOrigin`/`$PortalUrl` are read from the already-dot-sourced `config.ps1` (Requirement 11.1–11.4); the script never writes them back.

## Data Models

The script is stateless between runs; it has no persisted schema of its own. It reads two existing files and writes none:

| Source | Fields read | Used for |
|---|---|---|
| `install\config.ps1` | `$Region`, `$Profile`, `$Prefix`, `$CorsOrigin`, `$PortalUrl` | defaults and the final mismatch warning |
| `install\.outputs.json` | `apiUrl`, `userPoolId`, `appClientId` | defaults for dart-defines |

Runtime-only values (never persisted): `$Account`, `$Bucket`, `$DistributionId`, `$DistributionArn`, `$DomainName`, `$TileApiKey`.

AWS-side state that the script treats as the source of truth (no local mirror):
- S3 bucket existence/config, discovered via `head-bucket` / `get-*` calls.
- CloudFront distribution, discovered by `Comment` tag via `list-distributions`.

This design intentionally does not introduce a `.outputs-web.json` file; the Config_File reference in Requirement 11 already gives the user a single manual step (edit `config.ps1`, rerun `deploy.ps1`) and adding a second output file would create a second, possibly stale source of truth without a corresponding requirement to keep it in sync.

## Error Handling

All failures funnel through a single `Fail($msg)` helper (prints `ERROR: $msg` in red, `exit 1`) and a `Step($label, $body)` wrapper (prints `[n/total] $label`, runs `$body` in a try/catch, and on exception prints `ERROR en el paso '$label': <message>` before exiting with a non-zero code) — identical in shape to `install\deploy.ps1`'s `Fail`/`Step` functions. This directly satisfies Requirement 11.5 (name the failing step, exit non-zero) and every other `IF ... THEN ... SHALL terminar con un mensaje de error` acceptance criterion (1.4, 1.7, 1.8, 1.9, 2.6, 4.1–4.3, 4.5, 5.3, 5.4, 6.5, 7.9, 8.6).

Two deliberate exceptions to "fail fast":
- Requirement 2.5 (malformed `.outputs.json`) degrades to a warning + manual prompt instead of `Fail`, because the file being stale or corrupt shouldn't block a developer who already knows the right values.
- Requirement 11.4 (Config_File origin mismatch) is a warning printed alongside a successful result, not a failure — the deployment itself succeeded; only the backend's CORS/portal configuration is still pointing elsewhere.

The Tile_Api_Key is the one value explicitly excluded from all error-path string interpolation (Requirement 3.4); every other value resolved by the script (region, prefix, bucket name, pool id, client id, API URL) is safe to print and does appear in step output for traceability, matching `install\deploy.ps1`'s existing behavior of echoing resolved identifiers like account id and prefix.

## Testing Strategy

**Property-based testing does not apply to this feature.** `deploy-web.ps1` is an orchestration script over AWS CLI side effects (bucket creation, distribution creation, file sync, cache invalidation) and interactive console prompts — there is no pure function with a meaningful "for all inputs X" statement to test. The few spots with real input-dependent logic (prefix pattern validation, URL-strategy validation, bucket name derivation, Cache-Control selection per file name) are small enough, and few-valued enough, to cover completely with example-based unit tests rather than generators. This mirrors the existing test posture for `install\deploy.ps1` and `flutter_client\deploy.ps1`, neither of which uses PBT.

**Unit tests** (Pester, dot-sourcing the script the same way `flutter_client\deploy.ps1` supports `$MyInvocation.InvocationName -eq '.'`): refactor the script so pure helper functions (`Get-CacheControl`, `Get-ContentType`, prefix/URL-strategy validators, bucket-name derivation, the Entry_File vs Hashed_File classification) are defined before the `if ($MyInvocation.InvocationName -ne '.')` guard, exactly like `flutter_client\deploy.ps1` already does, so they can be unit tested without invoking AWS.

Representative unit test cases:
- `Get-CacheControl 'main.<hash>.js'` → immutable; `Get-CacheControl 'index.html'` → no-cache; `Get-CacheControl 'flutter_service_worker.js'` → no-cache (case-sensitive exact match, matching the legacy script's `-ccontains`).
- Prefix validator: accepts `belen-star`, `a1`; rejects `Belen-Star`, `-belen`, empty string.
- URL-strategy validator: accepts `path`, `hash`, empty (defaults to `path`); rejects `other`.
- Bucket-name derivation: `<prefix>-web-<account>` when `$BucketName` is empty; explicit value passed through unchanged otherwise.
- Tile_Api_Key define array: present and well-formed when non-empty; array has no `TILE_API_KEY` entry when empty.

**Integration tests** (manual or a dedicated test AWS account/profile, run sparingly since each exercises real AWS calls):
1. Fresh run with no existing bucket/distribution → bucket, OAC, and distribution are created; final `Distribution_URL` loads `index.html` over HTTPS after the `wait distribution-deployed` completes.
2. Second run with identical parameters (Requirement 9.5) → no new bucket or distribution created (verify via `aws s3api list-buckets` / `aws cloudfront list-distributions` counts before/after); `Distribution_URL` printed is unchanged; bucket policy and public-access-block settings are re-applied and verified unchanged in content.
3. A route other than `/` (e.g. `/some/deep/path` under `UrlStrategy=path`) returns `index.html` content with HTTP 200 (validates the 403/404 → `/index.html` custom error responses).
4. `flutter build web` forced to fail (e.g. temporarily broken Dart source) → script exits with that build's exit code and makes no S3 or CloudFront calls (verified by absence of new S3 object timestamps / invalidation IDs).
5. `install\.outputs.json` missing one key → script prompts only for that key with no default, while using defaults for the others present.
6. `install\.outputs.json` containing invalid JSON → script prints a warning and prompts for all three values with no defaults, without exiting.
7. Empty Tile_Api_Key end to end → built `main.dart.js` contains `TILE_API_KEY` resolving to an empty string default (i.e. the define was indeed omitted, not passed as `TILE_API_KEY=`).
8. Non-interactive invocation (e.g. piped input / CI) missing a required parameter → script exits non-zero with a message naming the specific missing parameter, without prompting.

**Smoke test**: run the script once end-to-end against a disposable AWS account/profile as part of pre-release verification; confirm exit code 0 and that the printed `Distribution_URL` serves the app.
