# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Presigned PUT URL Rejected by S3
  - **CRITICAL**: This test MUST FAIL on unfixed code - failure confirms the bug exists
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: This test encodes the expected behavior - it will validate the fix when it passes after implementation
  - **GOAL**: Confirm or refute root cause 1 (checksum params in presigned URL) before changing code
  - **Scoped PBT Approach**: Scope the property to the concrete failing cases: `presignUpload` for `image/jpeg` and `image/png`, with and without `contentLength`, for sighting and case media keys
  - Add a Node test in `lambdas/shared` (or the `cases` package test folder) that calls `presignUpload` with the installed SDK and asserts the URL has `X-Amz-Signature`, a signed `content-type`, and NO `x-amz-checksum-crc32` or `x-amz-sdk-checksum-algorithm` query params (Expected Behavior from design)
  - Also reproduce in the browser on `/cases/{id}/sightings/new` and `/cases/{id}/media`: record the `media-upload-url` response and the S3 PUT status/body (a checksum-related 400 confirms the cause)
  - Check the page origin against `CORS_ORIGIN` and the bucket CORS rule to rule out root cause 2
  - Pump `MediaUploadSection` under a plain `MaterialApp` after `FilesSelected` to confirm root cause 3 is only a test-host issue
  - Run on UNFIXED code
  - **EXPECTED OUTCOME**: Test FAILS (this is correct - it proves the bug exists)
  - Document counterexamples (e.g., "presigned URL contains `x-amz-checksum-crc32=AAAAAA==`; S3 PUT returns 400")
  - If the hypothesis is refuted, re-hypothesize from the captured request/response before editing code
  - _Requirements: 1.1, 1.2, 1.3_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Non-Buggy Media Behavior Unchanged
  - **IMPORTANT**: Follow observation-first methodology
  - Observe on UNFIXED code: the validator returns the same `ImageError` for non-JPEG/PNG, empty and over-10 MiB files, and selections above 10 files are limited for sighting and secondary kinds while main keeps one file
  - Observe on UNFIXED code: a failing PUT leaves phase `failed`, shows Retry, and retry skips already uploaded files
  - Observe on UNFIXED code: the S3 `Dio` request carries no `Authorization` header
  - Write property-based tests (Dart, random name/type/size/count combinations; random failure positions) asserting the observed outputs, using a fake S3 adapter for the bloc
  - Keep the existing 15 media and sighting tests green
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests PASS (this confirms baseline behavior to preserve)
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_

- [x] 3. Fix for sighting and case media image upload failing

  - [x] 3.1 Implement the fix
    - In `lambdas/shared/media.js`, construct `new S3Client({ requestChecksumCalculation: 'WHEN_REQUIRED', responseChecksumValidation: 'WHEN_REQUIRED' })` so presigned PUT URLs carry no checksum params
    - Keep `ContentType` signed, and `ContentLength` signed for case media only
    - Change `@aws-sdk/client-s3` from `^3.600.0` to `^3.729.0` in `lambdas/cases/package.json` and `lambdas/sightings/package.json`
    - In `flutter_client/lib/features/media/presentation/media_upload_section.dart`, replace `theme.extension<AppTokens>()!` in `_Preview.build` with `appTokensOf(context)` from `core/theme/tokens_fallback.dart`
    - In `flutter_client/lib/features/media/data/media_uploader.dart`, keep the HTTP status of a failed PUT in the thrown `Failure` and log the failing step through the redacting logger; the user-facing message stays `mediaUploadFailed`
    - If task 1 shows root cause 2 or 3 instead, apply only the matching change (CORS origin in `config.ps1` and redeploy, or the `appTokensOf` change)
    - Redeploy the `cases` and `sightings` Lambdas (shared helper is copied into each package)
    - _Bug_Condition: isBugCondition(input) where input.route IN {"/cases/:id/sightings/new", "/cases/:id/media"} AND input.role IN {reportador, denunciante} AND all selected files are valid JPEG/PNG within size limits AND NOT (previewsShown AND uploadedKeys.length = selectedFiles.length AND phase = done)_
    - _Expected_Behavior: expectedBehavior(result) from design: previews for every file, S3-accepted presigned PUT, phase done with one key per file, keys passed to SightingFormBloc, confirm succeeds for case media_
    - _Preservation: Preservation Requirements from design (validation, limits, main-photo replacement, failure/retry, no-face, sighting submission, no Authorization to S3)_
    - _Requirements: 2.1, 2.2, 2.3, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_

  - [x] 3.2 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - Select and Upload Completes for Both Roles
    - **IMPORTANT**: Re-run the SAME test from task 1 - do NOT write a new test
    - The test from task 1 encodes the expected behavior
    - Also add the unit tests from the design: `MediaUploadSection` widget test under a plain `MaterialApp` and under the app theme (previews render, no exception), and a `MediaUploader` test that a PUT failure keeps the HTTP status
    - Re-run the browser check on both routes after redeploy: PUT returns 200 and the object exists
    - **EXPECTED OUTCOME**: Test PASSES (confirms bug is fixed)
    - _Requirements: 2.1, 2.2, 2.3_

  - [x] 3.3 Verify preservation tests still pass
    - **Property 2: Preservation** - Non-Buggy Media Behavior Unchanged
    - **IMPORTANT**: Re-run the SAME tests from task 2 - do NOT write new tests
    - Run preservation property tests from task 2 and the existing media and sighting tests
    - **EXPECTED OUTCOME**: Tests PASS (confirms no regressions)
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.
