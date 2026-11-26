# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - English Requests Produce Spanish Documents
  - **CRITICAL**: This test MUST FAIL on unfixed code - failure confirms the bug exists
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: This test encodes the expected behavior - it will validate the fix when it passes after implementation
  - **GOAL**: Surface counterexamples that demonstrate the bug exists
  - **Scoped PBT Approach**: Scope the property to `lang = "en"` requests for generated cases and sightings (isBugCondition: `X.lang = "en"`)
  - Extend `tests/report.test.js` and add a poster test: call `buildReportPayload({ ..., lang: 'en' })` and build the poster SVG with `lang=en` for generated cases
  - Assert no Spanish fixed text appears ("SE BUSCA", "Visto por última vez", "En investigación", "No disponible", "años", "Sin avistamientos reportados", "imagen más no incluida")
  - Assert `lastSeenText` uses English month names in the configured time zone, not `es-GT`
  - Assert a missing case with `lang=en` returns an English error message with status 404 and unchanged `step` codes
  - Assert user-entered text (names, address, clothing, notes) is unchanged
  - Run test on UNFIXED code
  - **EXPECTED OUTCOME**: Test FAILS (this is correct - it proves the bug exists)
  - Document counterexamples (e.g., "poster SVG for lang=en still contains 'SE BUSCA'", "statusText is 'En investigación'")
  - Mark task complete when test is written, run, and failure is documented
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Spanish, Default and Unsupported Language Behavior
  - **IMPORTANT**: Follow observation-first methodology
  - Observe on UNFIXED code: `buildReportPayload` output for generated cases, the poster SVG text, QR payload, response shape, storage keys (`posters/{caseId}.png`, `reports/{caseId}.pdf`), 403/404 behavior and activity events
  - Write property-based tests (isBugCondition false: `lang` is `es`, missing, or `fr`): payload and poster SVG equal the observed pre-fix output
  - Write property-based test: QR payload does not depend on `lang`
  - Write tests: authorization (404 unknown case, 403 non-staff non-owner), response keys for poster and report, storage keys and activity events are unchanged
  - Write test: publisher-style direct poster invocation without `lang` succeeds in Spanish
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests PASS (this confirms baseline behavior to preserve)
  - Mark task complete when tests are written, run, and passing on unfixed code
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 2.7, 2.8_

- [x] 3. Fix for posters and PDF reports ignoring the app language

  - [x] 3.1 Create shared localization module
    - Create `lambdas/shared/i18n.js` exporting `resolveLang(raw)`, `messages(lang)`, `dateLocale(lang)`
    - `resolveLang` returns `en` for `en`, `EN`, `en-US`; `es` for everything else (missing, empty, `fr`)
    - `messages` holds poster labels, statuses, police statuses, "not available", age/height/unit templates, plural-aware media notes, physical/medical/legal prefixes and error messages; `es` values copy current literals exactly
    - `dateLocale` returns `es-GT` for `es` and `en-US` for `en`
    - Add unit tests: `resolveLang` inputs, key parity between `es` and `en`, plural notes, date formatting with the configured time zone
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.3, 2.4, 2.7, 2.8, 3.1_

  - [x] 3.2 Localize the Poster Lambda
    - In `lambdas/poster/index.js` read `lang` from `queryStringParameters.lang`, then the first `Accept-Language` tag, then a `lang` field on direct invocation, then `es`, via `resolveLang`
    - Replace SVG literals ("SE BUSCA", "Edad", "Género", "Estatura", "Señas", "Visto por última vez", "Vestimenta", "REQUIERE MEDICACIÓN URGENTE", "Escanee el QR con los datos del caso", "Sin fotografía", "N/D") with `messages(lang)` lookups
    - Use `dateLocale(lang)` with the existing `TZ_NAME` for the last seen date
    - Make `PosterError` messages come from `messages(lang)`, keeping status codes
    - Check English header and label wrapping and font sizes so the layout does not change
    - Keep QR payload, storage key and response shape unchanged
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.1, 2.4, 2.5, 2.6, 2.7, 2.8, 3.1, 3.2, 3.4, 3.5, 3.6, 3.7_

  - [x] 3.3 Localize report payload building
    - In `lambdas/shared/reportData.js` add a `lang` parameter to `buildReportPayload` (default `es`) and pass the resolved language to all helpers
    - Replace `NOT_AVAILABLE`, `STATUS_TEXT`, `POLICE_TEXT`, `ageText`, `physicalText`, `medicalText`, `legalText`, `matchText` fallback and media notes with dictionary lookups; keep the exported `NOT_AVAILABLE` equal to the Spanish value
    - Make `fmtDate` and `fmtShort` use `dateLocale(lang)`
    - Add `lang` to the returned payload so the Java renderer can read it
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.3, 2.4, 2.6, 2.7, 2.8, 3.1, 3.2, 3.3_

  - [x] 3.4 Localize the Report Lambda
    - In `lambdas/report/index.js` read `lang` the same way as the Poster Lambda and pass it to `buildReportPayload`
    - Make `ReportError` messages use `messages(lang)`, keeping the `step` codes unchanged
    - Keep response shape, storage key, authorization and activity events unchanged
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.2, 2.5, 2.6, 2.7, 2.8, 3.4, 3.5, 3.6, 3.7_

  - [x] 3.5 Localize the Jasper renderer
    - Create `ReportLabels_es.properties` (current texts verbatim, including "Sin avistamientos reportados") and `ReportLabels_en.properties` for `lambdas/jasper-renderer`
    - Replace static Spanish `staticText` labels in `ficha_caso.jrxml` and `avistamientos.jrxml` with `$R{key}` references
    - In `ReportService` read the payload `lang`, default to `es` when missing or unsupported, and set `REPORT_LOCALE` and the resource bundle
    - Confirm `.jrxml` files still compile to `.jasper` in `process-classes`
    - Extend `ReportServiceTest`: render with `lang=en` and `es`, check English labels in one and "Sin avistamientos reportados" in the other, with the same page count
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.2, 2.3, 2.7, 2.8, 3.1, 3.2_

  - [x] 3.6 Send the app language from the Flutter client
    - In `flutter_client/lib/features/publish/data/publish_repository.dart` and the repository calling the report endpoint, add `lang` (`es` or `en`) as a query parameter on poster and report requests, taken from the app's current locale provider
    - If poster or report URLs are cached per case, include the language in the cache key so a language switch refetches
    - Do not change how the locale is persisted or switched
    - Add a Flutter test that the new `lang` is sent after switching the app language
    - _Bug_Condition: isBugCondition(input) where input.lang = "en"_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.6, 3.8_

  - [x] 3.7 Document the contract
    - Update `design/report-contract.md` with the `lang` request parameter, fallback order, default `es` and the payload `lang` field
    - _Requirements: 2.6, 2.8_

  - [x] 3.8 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - English Requests Produce English Documents
    - **IMPORTANT**: Re-run the SAME test from task 1 - do NOT write a new test
    - The test from task 1 encodes the expected behavior
    - **EXPECTED OUTCOME**: Test PASSES (confirms bug is fixed)
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6_

  - [x] 3.9 Verify preservation tests still pass
    - **Property 2: Preservation** - Spanish, Default and Unsupported Language Behavior
    - **IMPORTANT**: Re-run the SAME tests from task 2 - do NOT write new tests
    - **EXPECTED OUTCOME**: Tests PASS (confirms no regressions)
    - Confirm all tests still pass after fix
    - _Requirements: 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_

- [x] 4. Checkpoint - Ensure all tests pass
  - Run the Node, Java and Flutter test suites and ensure all pass, ask the user if questions arise.
