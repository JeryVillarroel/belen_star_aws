# Sighting Image Upload Bugfix Design

## Overview

Reporters cannot select and upload images on `/cases/{caseId}/sightings/new`, and the same shared flow (`MediaUploadSection` → `MediaUploadBloc` → `MediaUploader` → presigned S3 PUT) is reported as not completing for the complainant on the case media page.

Static investigation of the Flutter client found no defect in the select step. `pickImages`, the bloc, the uploader and the sighting wiring are consistent, the 15 existing media and sighting tests pass, and `file_picker` 13.4.1 with `file_picker_web` 4.2.2 opens the browser dialog synchronously inside the click handler. The most likely cause is on the server: both roles get their upload URL from the same helper, `presignUpload` in `lambdas/shared/media.js`, and that helper creates an `S3Client` without pinning checksum behavior while the Lambda packages declare `@aws-sdk/client-s3: ^3.600.0`, which installs the latest 3.x at deploy time. Recent 3.x releases add a default CRC32 checksum to `PutObject`, and for presigned URLs this puts `x-amz-checksum-crc32` and `x-amz-sdk-checksum-algorithm` in the signed query string. S3 then rejects any real body, because the signed checksum is the checksum of an empty body.

The fix has two parts:

1. Primary: configure the shared `S3Client` so presigned PUT URLs carry no checksum parameters, add a regression test on the generated URL, and redeploy the `cases` and `sightings` Lambdas.
2. Hardening in the client: make the redesigned `_Preview` independent of a registered `AppTokens` extension, and report which step failed (pick, request URL, S3 PUT) so the next failure is diagnosable.

The root cause is a hypothesis. The first task of the implementation is to confirm it in the browser (see Exploratory Bug Condition Checking) before changing code.

## Glossary

- **Bug_Condition (C)**: A select-and-upload interaction by a reporter (sighting form) or complainant (case media page) with valid JPEG/PNG files that does not end in previews, uploaded keys and phase `done`.
- **Property (P)**: For C inputs, every selected file gets a preview, is uploaded through its presigned URL, and the bloc reaches `done` with one key per file.
- **Preservation**: Validation, limits, failure/retry, no-face handling, sighting submission and the no-`Authorization`-to-S3 rule, all unchanged.
- **presignUpload**: Function in `lambdas/shared/media.js` that builds a presigned S3 PUT URL (`sightings/pending/{sub}` or `cases/{caseId}/{kind}`).
- **S3Client**: Shared AWS SDK v3 client in `lambdas/shared/media.js` used for presigning and `HeadObject`.
- **MediaUploader / MediaUploadBloc**: Client classes in `flutter_client/lib/features/media/` that request the URL, PUT bytes through the auth-free `createS3Dio`, and track per-file state.
- **MediaUploadSection**: Shared widget in `flutter_client/lib/features/media/presentation/media_upload_section.dart`, used by `SightingFormScreen` and `CaseMediaPage`. It has uncommitted redesign edits (card previews using `AppTokens`).
- **Checksum params**: `x-amz-checksum-crc32` and `x-amz-sdk-checksum-algorithm` query parameters in a presigned URL.

## Bug Details

### Bug Condition

The bug manifests when a reporter or complainant selects valid images and presses Upload. The select step reaches the bloc, but the request to S3 does not succeed, so no file reaches `uploaded` and the phase ends in `failed` (after the single built-in retry) instead of `done`. For the reporter the failure also blocks sighting submission, because no media keys are produced.

**Formal Specification:**
```
FUNCTION isBugCondition(input)
  INPUT: input of type MediaUploadInteraction
         (route, role, pressedSelect, selectedFiles, pressedUpload)
  OUTPUT: boolean

  RETURN input.route IN {"/cases/:id/sightings/new", "/cases/:id/media"}
         AND input.role IN {reportador, denunciante}
         AND (input.pressedSelect OR input.pressedUpload)
         AND ALL f IN input.selectedFiles: isValidJpegOrPng(f) AND sizeWithinLimit(f)
         AND NOT (previewsShown(input) = input.selectedFiles
                  AND uploadedKeys(input).length = input.selectedFiles.length
                  AND phase(input) = done)
END FUNCTION
```

### Examples

- Reporter selects 2 PNGs on the sighting form and presses Upload. Expected: 2 previews, progress to 100, "done", 2 keys passed to `SightingFormBloc`. Actual: the PUT to the presigned URL is rejected by S3 (HTTP 400), the file shows failed, Retry appears, and the form keeps "media required".
- Complainant selects one main photo on the case media page and presses Upload. Expected: PUT succeeds, then `POST /cases/{id}/media` confirms. Actual: the PUT is rejected before confirmation.
- Complainant selects 3 secondary photos. Expected: all three uploaded and confirmed. Actual: first file fails, remaining files never start (the bloc stops at the first failure).
- Edge case, not in C: a `.gif` is selected. Expected and unchanged: rejected with an error naming the file, no network call.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Files that are not JPEG/PNG, are empty, or exceed 10 MiB are rejected with an error naming the file (3.1).
- More than 10 files are rejected with the "too many" error on the sighting form and the secondary section (3.2).
- The main case photo accepts one file and replaces the previous selection (3.3).
- A failed upload shows the failure message and Retry; retry skips already uploaded files (3.4).
- A main photo with no detectable face (HTTP 422 on confirm) shows the no-face message and disables Upload (3.5).
- A valid sighting form with uploaded keys creates the sighting and shows the confirmation (3.6).
- Submitting without media shows the "media required" error (3.7).
- Requests to the presigned URL carry no `Authorization` header (3.8).

**Scope:**
All inputs that are not a valid-file select-and-upload on the two routes are unaffected. This includes:
- Rejected files and over-limit selections
- Sighting form fields, location picker and submission
- Every API route other than the two `media-upload-url` routes and every Lambda other than `cases` and `sightings` (the shared helper is copied into each Lambda at deploy time, but only these two call `presignUpload`)

## Hypothesized Root Cause

Ranked by likelihood. Each is checked in the exploratory phase.

1. **Presigned PUT URL carries checksum parameters (most likely, shared by both roles)**
   - `lambdas/shared/media.js` calls `new S3Client({})` and `getSignedUrl(s3, new PutObjectCommand(...))`.
   - `lambdas/*/package.json` declares `^3.600.0`, and `deploy.ps1` runs `npm install --omit=dev` at deploy time, so the deployed SDK is the newest 3.x, which defaults `requestChecksumCalculation` to `WHEN_SUPPORTED`.
   - The presigned URL then includes the checksum params. The browser sends the real file body, S3 computes a different checksum, and rejects the request with HTTP 400.
   - This matches the report that both roles fail and that the client code looks correct.

2. **S3 CORS or API origin mismatch**
   - `deploy.ps1` writes the bucket CORS from `$CorsOrigin` (default `*` in `config.ps1`), with `PUT`/`GET` and all headers. If a real origin was configured and the app is served from another origin (for example a local dev port), the browser blocks the PUT and Dio reports a connection error. The same mismatch would also break API calls through the `CORS_ORIGIN` Lambda environment variable, which makes this less likely when the rest of the app works.

3. **`MediaUploadSection` redesign edits break rendering after selection**
   - The uncommitted `_Preview` reads `theme.extension<AppTokens>()!`. The app theme registers `AppTokens`, so the app is unaffected, but any host without the extension throws on the first selected file, which shows as "selected but no previews" and would explain failures in isolated widget tests. `appTokensOf` and `EnsureAppTokens` already exist in `core/theme/tokens_fallback.dart`.

4. **Browser picker behavior**
   - `pickImages` uses `FileType.any`, so the dialog lists every file type; selection works but is not filtered to images. Cancel handling relies on a 500 ms delayed `focus`/`cancel` path in `file_picker_web`. Neither blocks selection or upload, so this is a usability note and not a cause. It is not changed, because the current behavior is what requirement 3.1 preserves (a non-image is rejected with a named error).

## Correctness Properties

Property 1: Bug Condition - Select and upload completes for both roles

_For any_ interaction where the bug condition holds (a reporter on the sighting form or a complainant on the case media page selects valid JPEG/PNG files and presses Upload), the fixed system SHALL show a preview for each file, request a presigned URL that S3 accepts for the file body, upload every file with per-file progress, reach phase `done` with one key per file, and, for the sighting form, pass those keys to `SightingFormBloc`; for case media, the confirm call SHALL also succeed.

**Validates: Requirements 2.1, 2.2, 2.3**

Property 2: Preservation - Non-buggy media behavior is unchanged

_For any_ input where the bug condition does NOT hold (invalid, empty or oversized files, more than 10 files, main-photo replacement, failed uploads and retry, no-face confirmation, sighting submission with or without media keys, and the `Authorization` rule for S3 requests), the fixed system SHALL produce the same result as the original system.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8**

## Fix Implementation

### Changes Required

Assuming root cause 1 is confirmed:

**File**: `lambdas/shared/media.js`

**Function**: `S3Client` construction (module level) and `presignUpload`

**Specific Changes**:
1. **Disable default checksums on the client**: construct `new S3Client({ requestChecksumCalculation: 'WHEN_REQUIRED', responseChecksumValidation: 'WHEN_REQUIRED' })` so `PutObject` presigned URLs contain no checksum params.
2. **Keep signed headers as they are**: `ContentType` stays signed (the client already sends the same `Content-Type`), and `ContentLength` stays signed for case media only. The sighting URL still has no length (see Testing Strategy for the optional follow-up).
3. **Pin the SDK range**: change `^3.600.0` to a minimum that supports the option (`^3.729.0`) in `lambdas/cases/package.json` and `lambdas/sightings/package.json`, so the setting is honored by every deployed build.
4. **Redeploy**: re-run the Lambda packaging step for `cases` and `sightings` (shared helper is copied into each package).

**File**: `flutter_client/lib/features/media/presentation/media_upload_section.dart`

**Function**: `_Preview.build`

**Specific Changes**:
5. **Tolerate a missing token extension**: replace `theme.extension<AppTokens>()!` with `appTokensOf(context)` from `core/theme/tokens_fallback.dart`. No visual change under the app theme.

**File**: `flutter_client/lib/features/media/data/media_uploader.dart`

**Function**: `upload` / `_put`

**Specific Changes**:
6. **Preserve the failure cause**: when the PUT fails, keep the HTTP status (S3 400/403) in the `Failure` instead of collapsing to `UnknownFailure`, and log the failing step through the existing redacting logger. The user-facing message stays `mediaUploadFailed`, so requirement 3.4 is unchanged. If confirmation in the browser shows root cause 2 or 3 instead, apply only the matching change (CORS origin in `config.ps1` and redeploy; or item 5).

If the exploratory step refutes root cause 1, re-hypothesize with the captured request/response before editing.

## Testing Strategy

### Validation Approach

First surface counterexamples on the unfixed code (browser and unit level), then verify the fix for the bug condition and preservation for everything else.

### Exploratory Bug Condition Checking

**Goal**: Confirm or refute root cause 1 before changing code.

**Test Plan**: Run the web app, open DevTools Network, and reproduce on both routes. In parallel, generate a presigned URL with the deployed SDK version and inspect it.

**Test Cases**:
1. **Browser reproduction, sighting form**: select a PNG, press Upload. Record the `media-upload-url` response and the PUT status and body. An S3 XML error mentioning the checksum confirms cause 1 (will fail on unfixed code).
2. **Browser reproduction, case media**: same on `/cases/{id}/media` for main and secondary (will fail on unfixed code).
3. **Presigned URL inspection**: call `presignUpload` in Node with the installed SDK and assert the query string has no `x-amz-checksum-crc32` or `x-amz-sdk-checksum-algorithm` (will fail on unfixed code if cause 1 holds).
4. **Origin check**: compare the page origin with `CORS_ORIGIN` and the bucket CORS rule. A blocked-by-CORS console error confirms cause 2.
5. **Preview without tokens**: pump `MediaUploadSection` under a plain `MaterialApp` after `FilesSelected` (will throw on unfixed code; confirms cause 3 is a test-host issue only).

**Expected Counterexamples**:
- PUT to S3 answers 400 with a checksum error although file type and size are valid.
- Possible causes: SDK default checksum in the presigned URL, origin mismatch, or missing `AppTokens` extension.

### Fix Checking

**Goal**: For all inputs where the bug condition holds, the fixed system completes select and upload.

**Pseudocode:**
```
FOR ALL input WHERE isBugCondition(input) DO
  result := mediaUpload_fixed(input)
  ASSERT result.previewsShown = input.selectedFiles
         AND result.uploadedKeys.length = input.selectedFiles.length
         AND result.phase = done
END FOR
```

### Preservation Checking

**Goal**: For all inputs where the bug condition does not hold, results equal the original system's.

**Pseudocode:**
```
FOR ALL input WHERE NOT isBugCondition(input) DO
  ASSERT mediaUpload_original(input) = mediaUpload_fixed(input)
END FOR
```

**Testing Approach**: Property-based testing fits preservation because the input space (file names, MIME types, sizes, counts) is large and the validator and bloc are pure.

**Test Plan**: Observe current behavior of the validator and bloc first, then keep the existing tests green and add generated cases.

**Test Cases**:
1. **Validation preservation**: random name/type/size combinations produce the same `ImageError` code before and after.
2. **Limit preservation**: selections above 10 files are limited identically for sighting and secondary kinds; main kind keeps one file.
3. **Failure and retry preservation**: a failing PUT leaves `failed` phase, shows Retry, and retry skips uploaded files.
4. **No-auth preservation**: the S3 `Dio` request has no `Authorization` header.

### Unit Tests

- Node test for `presignUpload`: URL has `X-Amz-Signature`, signed `content-type`, and no checksum params, for image/jpeg and image/png, with and without `contentLength`.
- `MediaUploadSection` widget test under a plain `MaterialApp` and under the app theme: select files, previews render, no exception.
- `MediaUploader` test: PUT failure keeps the HTTP status in the thrown `Failure`; request has no `Authorization`.

### Property-Based Tests

- Random valid file sets (1 to 10 files, JPEG/PNG, 1 byte to 10 MiB): the bloc ends in `done` with one key per file against a fake S3 adapter.
- Random invalid files and counts: errors and item lists match the original behavior.
- Random failure positions: retry uploads only files not yet uploaded.

### Integration Tests

- Sighting form: select, upload, fill fields, submit; the API receives the keys and the confirmation shows (covers 2.1, 2.2, 3.6).
- Case media page: main photo upload then confirm, and secondary upload then confirm (covers 2.3, 3.3, 3.5).
- Post-deploy smoke check against the real bucket from a browser origin, for both roles, confirming the PUT returns 200 and the object exists (`HeadObject` succeeds on sighting submit).
