# Implementation Plan: flutter-web-deploy-script

## Overview

Implement `install\deploy-web.ps1` (PowerShell) incrementally in a single file: first the skeleton and pure helper functions, then parameter resolution, pre-flight checks, build, S3 bucket, CloudFront distribution with OAC, upload with cache headers, invalidation, and the final output. Pure helpers are defined before the `$MyInvocation.InvocationName -ne '.'` guard so Pester can dot-source them without calling AWS. The existing `flutter_client\deploy.ps1`, `install\deploy.ps1` and `install\config.ps1` are not modified. The design has no Correctness Properties section, so only unit and integration tests are planned.

## Tasks

- [x] 1. Create script skeleton, helpers and pure functions
  - [x] 1.1 Create `install\deploy-web.ps1` with params, `Fail`, `Step` and pure helpers
    - Declare the `param()` block (Region, Profile, Prefix, BucketName, ApiBaseUrl, CognitoPoolId, CognitoClientId, UrlStrategy with ValidateSet, TileApiKey)
    - Define `Fail`, `Step` (numbered `[n/total]`, Spanish messages), `Aws`/`AwsTry` wrappers that check `$LASTEXITCODE`
    - Define pure helpers before the dot-source guard: `Get-CacheControl`, entry-file list and cache constants, prefix validator, URL-strategy validator, bucket-name derivation, `Get-OutputsDefault`, dart-define array builder (omits TILE_API_KEY when empty)
    - Compute `$Root` and paths to `flutter_client`, `config.ps1`, `.outputs.json` from `$PSScriptRoot`
    - _Requirements: 1.5, 1.6, 1.7, 1.8, 3.2, 3.3, 8.2, 8.3, 8.4, 10.1, 10.4, 11.5_

  - [x] 1.2 Write Pester unit tests for pure helpers
    - Create `install\deploy-web.Tests.ps1` dot-sourcing the script
    - Cover Cache-Control per file name, prefix and URL-strategy validators, bucket-name derivation, TILE_API_KEY define present or absent
    - _Requirements: 1.5, 1.6, 1.7, 1.8, 3.2, 3.3, 8.2, 8.3, 8.4_

- [x] 2. Implement parameter resolution
  - [x] 2.1 Add `Resolve-Param`, config and outputs loading
    - Dot-source `config.ps1` read-only for Region, Profile, Prefix defaults; read `.outputs.json` in try/catch (warning on malformed JSON, no default when missing keys)
    - Prompt via `Read-Host` for missing values, `-AsSecureString` for Tile_Api_Key; use arguments without prompting
    - Fail in non-interactive sessions naming the missing parameter; Fail on empty prefix, invalid prefix or URL strategy, and empty API/Cognito values before any AWS call
    - Never print the Tile_Api_Key
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.6, 1.7, 1.8, 1.9, 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 3.1, 3.4, 11.3_

  - [x] 2.2 Write unit tests for parameter resolution
    - Test outputs defaults, missing keys, malformed JSON warning, non-interactive failure, and that the key is never echoed
    - _Requirements: 1.9, 2.1, 2.4, 2.5, 2.6, 3.4_

- [x] 3. Implement pre-flight validation and build
  - [x] 3.1 Add pre-flight checks and account lookup
    - Check `aws` and `flutter` commands and `flutter_client\pubspec.yaml`
    - Set `AWS_DEFAULT_REGION` and `AWS_PROFILE`, run `aws sts get-caller-identity` and include the AWS error text on failure
    - Derive the bucket name from the account id when not supplied
    - _Requirements: 1.5, 4.1, 4.2, 4.3, 4.4, 4.5_

  - [x] 3.2 Add the Flutter build step
    - Run `flutter build web --release` in `flutter_client` with the dart-define array (API_BASE_URL, COGNITO_POOL_ID, COGNITO_CLIENT_ID, AWS_REGION, URL_STRATEGY, optional TILE_API_KEY)
    - Exit with the build's exit code on failure without uploading; Fail if `build\web\index.html` is missing
    - _Requirements: 3.2, 3.3, 5.1, 5.2, 5.3, 5.4_

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 5. Implement AWS resources
  - [x] 5.1 Add the Web_Bucket step
    - `head-bucket`, then `create-bucket` (with `LocationConstraint` when not us-east-1) if missing
    - Re-apply Block Public Access (four options) and AES256 encryption on every run
    - _Requirements: 6.1, 6.2, 6.3, 6.5, 9.1, 9.3, 9.4_

  - [x] 5.2 Add the CloudFront distribution and OAC step
    - Find the distribution by Comment `belen-star-web:<bucket>`; if missing, create the OAC (sigv4, always, s3) and the distribution from a temp config file
    - Config: DefaultRootObject `index.html`, `redirect-to-https`, 403 and 404 mapped to `/index.html` with 200, default CloudFront certificate, no aliases
    - Wait for `distribution-deployed` after creation; capture id, ARN and domain name; wrap failures with the AWS CLI message
    - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 7.7, 7.8, 7.9, 9.2, 9.5_

  - [x] 5.3 Add the bucket policy step
    - Apply on every run a policy allowing `s3:GetObject` to `cloudfront.amazonaws.com` with `AWS:SourceArn` equal to the distribution ARN
    - _Requirements: 6.4, 9.3_

- [x] 6. Implement upload and invalidation
  - [x] 6.1 Add sync, entry-file upload and invalidation
    - `aws s3 sync build\web s3://<bucket> --delete` excluding entry files, with immutable Cache-Control
    - `aws s3 cp` each entry file with the no-cache header
    - `aws cloudfront create-invalidation --paths '/*'` on every run; Fail with a non-zero exit on any error
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5, 8.6_

- [x] 7. Implement final output and wiring
  - [x] 7.1 Print the result and config reminder
    - Print the Distribution_URL, the instruction to set `$CorsOrigin` and `$PortalUrl` in `install\config.ps1` and rerun `install\deploy.ps1`, and a warning when either differs from the URL
    - Ensure all steps are wired in order under `Step` with correct `[n/total]` numbering and that `config.ps1` and `flutter_client\deploy.ps1` are not modified or invoked
    - _Requirements: 9.5, 10.2, 10.3, 11.1, 11.2, 11.3, 11.4, 11.5_

  - [x] 7.2 Write integration test checklist as Pester tests with mocked `aws` and `flutter`
    - Mock the CLIs to verify step order, no S3 or CloudFront calls after a build failure, and re-run reuses bucket and distribution
    - _Requirements: 5.3, 8.6, 9.1, 9.2, 9.5, 11.5_

- [x] 8. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation
- No property tests: the design states PBT does not apply to this script
- All implementation tasks edit the same file, so they run in separate waves

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["1.2", "2.1"] },
    { "id": 2, "tasks": ["2.2", "3.1"] },
    { "id": 3, "tasks": ["3.2"] },
    { "id": 4, "tasks": ["4"] },
    { "id": 5, "tasks": ["5.1"] },
    { "id": 6, "tasks": ["5.2"] },
    { "id": 7, "tasks": ["5.3"] },
    { "id": 8, "tasks": ["6.1"] },
    { "id": 9, "tasks": ["7.1"] },
    { "id": 10, "tasks": ["7.2"] },
    { "id": 11, "tasks": ["8"] }
  ]
}
```
