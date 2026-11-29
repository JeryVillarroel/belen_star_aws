# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - English publish, retry and auto-publish produce Spanish output
  - **CRITICAL**: This test MUST FAIL on unfixed code - failure confirms the bug exists
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: This test encodes the expected behavior - it will validate the fix when it passes after implementation
  - **GOAL**: Surface counterexamples that demonstrate the bug exists
  - **Scoped PBT Approach**: Scope the property to the concrete failing cases: `resolveLang(appLang) = 'en'` for kind in `publish`, `retry`, `create_case_auto_publish`
  - Create `tests/publish-locale.test.js` using `node:test`, `fast-check` and the stubs from `tests/localization-preservation.test.js` (mock `fetch`, `invokeSync`, DynamoDB, S3 `PutObject`)
  - Publish with `queryStringParameters: { lang: 'en' }` on Facebook, WhatsApp (Kapso) and TikTok. Assert the `FN_POSTER` payload has `lang: 'en'`, the caption equals the English caption with the same name, age, date, address and link, and no Spanish fixed text appears ("SE BUSCA", "años", "Visto por última vez", "Más información", "#PersonaDesaparecida", "#AyudaACompartir")
  - TikTok: assert the title starts with "MISSING: " and the description is the English caption
  - Retry a failed channel with `?lang=en` and assert the same
  - Auto-publish: call the cases handler with body `lang: 'en'` and `AUTO_PUBLISH=true`. Assert the `FN_PUBLISHER` payload carries `lang: 'en'`, then call the publisher `internalHandler` with that payload and assert English output
  - Poster Lambda: with `lang: 'en'` assert the stored key is `posters/{caseId}.en.png` and `posterKey` in the result has the `.en` suffix
  - Generate user text from an alphabet that cannot form Spanish words, as in `tests/poster.test.js`
  - Run test on UNFIXED code
  - **EXPECTED OUTCOME**: Test FAILS (this is correct - it proves the bug exists)
  - Document counterexamples found (e.g., "caption is 'SE BUSCA: David Wilson, 45 años...' and `FN_POSTER` receives no `lang`")
  - Mark task complete when test is written, run, and failure is documented
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Spanish, default and unsupported language behavior
  - **IMPORTANT**: Follow observation-first methodology
  - Observe on UNFIXED code, for `lang` in `es`, missing, `fr`, `''`, non-string: the caption string, the TikTok title and description, the `FN_POSTER` result, the stored key `posters/{caseId}.png`
  - Observe on UNFIXED code: 404, 403, 409 and 400 responses and the response shape of publish and retry, `publishResults.<channel>` storage, `PUBLISH_ATTEMPT` events, `not_configured` results and the 30 s timeout
  - Observe on UNFIXED code: `POST /cases` stores the case item without a `lang` field, returns 201, and still returns 201 when the publisher invocation fails
  - Write property-based tests (fast-check, in `tests/publish-locale.test.js` or a separate `tests/publish-locale-preservation.test.js`) asserting the observed values for all non-bug-condition inputs, including generated cases and generated non-English language values
  - Assert the QR payload is identical for `es`, missing, `fr` and `en`
  - Assert `GET /poster` and `/report` without `lang` and with `lang=es` behave as before
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests PASS (this confirms baseline behavior to preserve)
  - Mark task complete when tests are written, run, and passing on unfixed code
  - _Requirements: 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7_

- [x] 3. Fix for English publish, retry and auto-publish producing Spanish output

  - [x] 3.1 Add caption messages and shared `langFromEvent` in `lambdas/shared/i18n.js`
    - Add `captionWanted`, `captionBody(name, age, lastSeen, address)`, `captionMore` and `captionHashtags` to the `es` and `en` dictionaries
    - `es` values must be character-for-character equal to the current literals in `lambdas/publisher/index.js`
    - `en` caption: "MISSING: {name}, {age} years old. Last seen on {date} at {address}. More info: {url} #MissingPerson #HelpShare", address clause optional
    - Move `langFromEvent` here from `lambdas/poster/index.js` and export it. Order: query `lang`, first `Accept-Language` tag, `event.lang`, `es`. No behavior change
    - _Bug_Condition: isBugCondition(input) where resolveLang(input.appLang) = 'en' and captionLanguage(input) = 'es'_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Spanish values unchanged, `langFromEvent` behavior unchanged_
    - _Requirements: 2.2, 2.3, 2.6, 2.8, 3.1_

  - [x] 3.2 Add per-language poster key in `lambdas/poster/index.js`
    - Add `posterKey(caseId, lang)`: `posters/${caseId}.png` for `es`, `posters/${caseId}.en.png` for `en`. Use it in `generate` for the S3 `PutObject` key and the returned `posterKey`
    - Import `langFromEvent` from the shared module and remove the local copy
    - Do not change the QR payload, response shape or IAM
    - _Bug_Condition: isBugCondition(input) where English and Spanish posters of the same case share one key_
    - _Expected_Behavior: result.posterKey = 'posters/{caseId}.en.png' for `en`_
    - _Preservation: Spanish and default key stays `posters/{caseId}.png`, QR payload identical_
    - _Requirements: 2.1, 3.5, 3.6_

  - [x] 3.3 Thread language through `lambdas/publisher/index.js`
    - `caption(c, lang)` builds from `messages(lang)`. Keep date `lastSeenAt.slice(0, 10)`, link `${PORTAL_URL}/case/${caseId}`, user text unchanged
    - TikTok title: `` `${m.captionWanted}: ${c.person.fullName}`.slice(0, 90) ``. Description: `caption(c, lang).slice(0, 4000)`
    - Add a `lang` argument to `facebook`, `whatsapp`, `tiktok`, `attemptChannel`, `runPublish` and `generatePoster`. `generatePoster` invokes `FN_POSTER` with `{caseId, internal: true, actor, lang}`
    - `apiHandler` and `retryHandler` call `langFromEvent(event)` once. `internalHandler` uses `resolveLang(event.lang)`
    - Leave `decidePublish`, `decideRetry`, timeout, `storeResult`, `persist` and `view` unchanged
    - _Bug_Condition: isBugCondition(input) from design_
    - _Expected_Behavior: expectedBehavior(result) from design_
    - _Preservation: Preservation Requirements from design_
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 3.1, 3.2, 3.3, 3.4_

  - [x] 3.4 Accept optional `lang` in `lambdas/cases/index.js`
    - Destructure `lang` with `caseToken` (`const { caseToken, lang, ...payload } = body`) so it never reaches `validateCase`, storage, the response or logs
    - Pass `lang: resolveLang(lang)` in the `FN_PUBLISHER` asynchronous payload, only when `AUTO_PUBLISH === 'true'`
    - A missing, non-string or unsupported `lang` never causes a 400
    - _Bug_Condition: isBugCondition(input) where kind = 'create_case_auto_publish'_
    - _Expected_Behavior: publisher payload carries the resolved language_
    - _Preservation: stored case item unchanged, 201 returned even if publication fails_
    - _Requirements: 2.5, 2.6, 2.8, 3.7_

  - [x] 3.5 Send the app language from the Flutter client
    - `flutter_client/lib/features/publish/data/publish_repository.dart`: `publish(caseId, channels, {lang})` and `retry(caseId, channel, {lang})` send `query: {'lang': _normalizeLang(lang)}`, the same as `poster` and `report`. Update callers to pass the current app language the same way as poster and report
    - `flutter_client/lib/features/case_form/data/case_registration_repository.dart`: `createCase(data, caseToken, {lang})` adds `'lang': 'en'|'es'` to the body. `CaseFormBloc` passes the current app language
    - Keep the language persistence and switching behavior unchanged
    - Add or update Flutter repository tests under `flutter_client/test` asserting `publish`, `retry` and `createCase` send the normalized language
    - _Bug_Condition: isBugCondition(input) where the client omits the language_
    - _Expected_Behavior: request carries `en` or `es`_
    - _Preservation: existing language persistence and switching_
    - _Requirements: 2.6, 3.8_

  - [x] 3.6 Update `install/validate.ps1` cleanup
    - At line 369, delete `posters/$cid.en.png` in addition to `posters/$cid.png` and `reports/$cid.pdf`: `foreach ($k in "posters/$cid.png", "posters/$cid.en.png", "reports/$cid.pdf") { ... }`
    - _Requirements: 3.5_

  - [x] 3.7 Review and update existing tests that assert `posterKey`
    - Searched `tests/`: assertions on `posterKey` and `posters/` exist only in `tests/localization-preservation.test.js` (lines 213, 217, 264). They run for `lang` in `undefined`, `es`, `fr` and for an internal call without `lang`, so they stay valid and must not change
    - Line 228 loops `en` only for the QR payload, which does not depend on the key
    - Add an assertion for `GET /poster?lang=en`: `posterKey` and the S3 `PutObject` key equal `posters/${CASE_ID}.en.png`, the response keys stay `expiresInSeconds`, `posterKey`, `posterUrl`, `qrPayload`
    - Add an assertion that a Spanish and an English poster of the same case write two different keys and neither overwrites the other
    - Re-run a search for `posterKey`, `posters/` and `.png` in `tests/` and `flutter_client/test` before finishing, to confirm no other assertion depends on the English key
    - _Requirements: 3.5, 3.6_

  - [x] 3.8 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - English publish, retry and auto-publish output follows the app language
    - **IMPORTANT**: Re-run the SAME test from task 1 - do NOT write a new test
    - The test from task 1 encodes the expected behavior
    - When this test passes, it confirms the expected behavior is satisfied
    - Run the bug condition exploration test from task 1
    - **EXPECTED OUTCOME**: Test PASSES (confirms bug is fixed)
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6_

  - [x] 3.9 Verify preservation tests still pass
    - **Property 2: Preservation** - Spanish, default and unsupported language behavior
    - **IMPORTANT**: Re-run the SAME tests from task 2 - do NOT write new tests
    - Run the preservation property tests from task 2 and the existing `tests/localization-preservation.test.js`
    - **EXPECTED OUTCOME**: Tests PASS (confirms no regressions)
    - Confirm all tests still pass after the fix (no regressions)
    - _Requirements: 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8_

- [x] 4. Checkpoint - Ensure all tests pass
  - Run the Node test suite (`node --test tests/`) and the Flutter tests for the changed repositories
  - Ensure all tests pass, ask the user if questions arise.
