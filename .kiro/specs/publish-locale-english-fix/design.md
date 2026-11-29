# Publish Locale English Fix Bugfix Design

## Overview

When a user publishes a case from the site in English, the posts sent to Facebook, WhatsApp and TikTok are still in Spanish. The poster image is Spanish and the caption is the fixed Spanish text. The cause is that the app language never reaches the publish flow. The client sends no language on `POST /cases`, `POST /cases/{caseId}/publish` or `POST /cases/{caseId}/publish/{channel}/retry`. The publisher Lambda (`lambdas/publisher/index.js`) hardcodes the Spanish caption and TikTok title, and `generatePoster` calls the poster Lambda without a `lang` field.

The poster Lambda already localizes: `langFromEvent` reads `event.lang` on internal invocation, and `lambdas/shared/i18n.js` has `resolveLang`, `messages` and English text for the poster. The fix is therefore small and targeted:

1. The Flutter client sends the app language on the three calls.
2. `POST /cases` accepts an optional `lang`, uses it only for the automatic publication, and does not store it.
3. The publisher resolves the language once per request, passes it to the poster Lambda, and builds the caption and TikTok title from `messages(lang)`.
4. English posters are stored under a separate S3 key so a Spanish and an English poster no longer overwrite each other (see Design Decisions).

## Glossary

- **Bug_Condition (C)**: A publish, retry or create-case flow runs for an English app language and produces Spanish poster or caption.
- **Property (P)**: The poster, caption and TikTok title follow the resolved app language for every channel.
- **Preservation**: Spanish and no-language behavior, authorization and state rules, per-channel timeout, result storage, QR content and the `lang` behavior of `GET /cases/{caseId}/poster` and `/report` stay unchanged.
- **resolveLang**: Function in `lambdas/shared/i18n.js`. Returns `en` for English values (`en`, `en-US`, `en_GB`) and `es` for everything else, including non-strings.
- **messages(lang)**: Function in `lambdas/shared/i18n.js` returning the dictionary for a language.
- **runPublish / generatePoster**: Functions in `lambdas/publisher/index.js` that generate the poster and publish the requested channels.
- **caption(c)**: Function in `lambdas/publisher/index.js` that builds the Spanish caption used by all three channels.
- **internalHandler**: Publisher entry point for the asynchronous invocation started by `POST /cases` when `AUTO_PUBLISH=true`.
- **Poster_Key**: The S3 key where the generated PNG is stored (`posters/{caseId}.png` today).

## Bug Details

### Bug Condition

The bug manifests when the app language is English and the user publishes a case, retries a failed channel, or creates a case that triggers automatic publication. The client omits the language, the publisher does not pass any language to the poster Lambda (which then defaults to `es`), and `caption`/`tiktok` use Spanish literals.

**Formal Specification:**
```
FUNCTION isBugCondition(input)
  INPUT: input of type PublishFlowRequest
         (kind IN ['publish', 'retry', 'create_case_auto_publish'], appLang)
  OUTPUT: boolean

  RETURN input.kind IN ['publish', 'retry', 'create_case_auto_publish']
         AND resolveLang(input.appLang) = 'en'
         AND (posterLanguage(input) = 'es' OR captionLanguage(input) = 'es')
END FUNCTION
```

### Examples

- English user publishes case "David Wilson, 45" to Facebook. Actual caption: "SE BUSCA: David Wilson, 45 años. Visto por última vez el 2026-11-25 en ... Más información: ... #PersonaDesaparecida #AyudaACompartir". Expected: "MISSING: David Wilson, 45 years old. Last seen on 2026-11-25 at ... More info: ... #MissingPerson #HelpShare".
- English user publishes to TikTok. Actual title "SE BUSCA: David Wilson" and Spanish description. Expected "MISSING: David Wilson" and the English caption as description.
- English user retries a failed WhatsApp channel. Actual: Spanish poster and caption regenerated. Expected: English.
- English user creates a case, `AUTO_PUBLISH=true`. Actual: all three channels get the Spanish poster and caption. Expected: English.
- Edge case: a request with `lang=fr` or no language publishes in Spanish and succeeds (not a bug condition).

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Spanish or no-language publishes produce the same Spanish poster and caption as today, with `#PersonaDesaparecida #AyudaACompartir`.
- Case data in the caption (name, age, last seen date, address, link) is the same in every language. Free text is never translated.
- Authorization and state rules: owner only, 404 unknown case, 403 non-owner, 409 found/closed, 400 invalid channels. Response shape unchanged.
- 30 s per-channel timeout, `not_configured` results, `publishResults.<channel>` storage and `PUBLISH_ATTEMPT` events.
- QR payload is identical regardless of language.
- `GET /cases/{caseId}/poster` and `/report` keep their current `lang` handling.
- `POST /cases` stores the same case data (no language field) and returns 201 even if automatic publication fails.
- The app's language persistence and switching.

**Scope:**
All inputs where the resolved language is `es` (explicit `es`, missing, or unsupported) are unaffected, except for the English-only Poster_Key described below.

## Design Decisions

### Decision 1: Poster_Key per language

**Problem.** The poster Lambda writes every poster to `posters/{caseId}.png`, so the key is overwritten between languages. This matters for publishing because Facebook, WhatsApp (Kapso) and TikTok receive a pre-signed URL and fetch the image later and asynchronously (TikTok `PULL_FROM_URL`). If an English publish is followed by a Spanish `GET /poster` (or a Spanish publish) before the platform fetches the image, the platform can get the wrong language. The same case can be served in both languages (owner publishes in English, staff downloads the poster in Spanish).

**Options.**

| Option | Description | Pros | Cons |
|---|---|---|---|
| A | Keep one key, last writer wins | No change to 3.5, no infra or cleanup change | The wrong-language race stays. Cannot be detected. |
| B | Key per language: Spanish `posters/{caseId}.png`, English `posters/{caseId}.en.png` | Spanish key and all Spanish tests unchanged. No cross-language overwrite. Small change. | English key differs from 3.5. A second object per case. |
| C | Unique key per request (`posters/{caseId}/{uuid}.png`) | Removes all races | Changes the key for Spanish, breaks 3.5 and existing tests, leaves orphan objects without a lifecycle rule |

**Decision: Option B.** Spanish and default keep `posters/{caseId}.png` exactly, so every Spanish preservation test and the stored key stay valid. English uses `posters/{caseId}.en.png`. Overwrites still happen within one language (same content for the same case data), which is harmless. The IAM policy already grants the poster Lambda `s3:PutObject`/`GetObject` on the whole bucket (`__BUCKET__/*`), so no IAM change is needed.

**Consequences.**
- Requirement 3.5 holds for Spanish. For English the key is `posters/{caseId}.en.png`. This is a deliberate amendment of 3.5 for English only. The QR content is unchanged.
- `GET /cases/{caseId}/poster?lang=en` returns `posterKey` with the `.en` suffix, since the poster Lambda is shared. The response shape is unchanged and only the value of `posterKey` differs for English. This is the only observable change to requirement 3.6.
- `install/validate.ps1` (line 369) deletes `posters/$cid.png` during test cleanup. It must also delete `posters/$cid.en.png`.

The key is built by one helper, `posterKey(caseId, lang)`, in `lambdas/poster/index.js`, so a future language adds one line.

### Decision 2: Optional `lang` field on `POST /cases`

**Problem.** The automatic publication starts inside the create-case handler, which has no language.

**Options.**
- A: Read the language from `Accept-Language`. Needs no client contract change, but browsers send the browser language, not the in-app language, which the user can change independently. Unreliable.
- B: Optional top-level body field `lang` (`"en"` or `"es"`). Explicit and matches the app's language setting.
- C: Store the language on the case and read it in the publisher. Adds persisted data and makes later publishes depend on creation-time language.

**Decision: Option B.** `POST /cases` accepts an optional top-level `lang` string.
- `lambdas/cases/index.js` extracts it next to `caseToken` (`const { caseToken, lang, ...payload } = body`), so it never reaches `validateCase` and is never stored, returned or logged. This keeps requirement 3.7.
- It is resolved with `resolveLang(lang)`. Missing, non-string or unsupported values become `es`. It never causes a 400, which keeps older clients and requirement 2.8 working.
- It is passed as `lang` in the payload of the `FN_PUBLISHER` asynchronous invocation, next to `caseId`, `ownerSub` and `actingSub`.
- It is only used when `AUTO_PUBLISH === 'true'`. It has no effect on the 201 response.

For `publish` and `retry`, the language is sent as a `lang` query parameter, the same mechanism as `GET /poster` and `/report`. The retry route has no body. The publisher reads `queryStringParameters.lang`, then the first `Accept-Language` tag, then `event.lang` (internal invocation), then `es`. This reuses the order already implemented in the poster Lambda's `langFromEvent`. That function moves to `lambdas/shared/i18n.js` (exported as `langFromEvent`) so both Lambdas share it, with no behavior change for the poster.

## Hypothesized Root Cause

1. **Language never sent by the client**: `ApiPublishRepository.publish` sends only `{channels}`, `retry` sends nothing, and `ApiCaseRegistrationRepository.createCase` sends only case data and `caseToken` (`flutter_client/lib/features/publish/data/publish_repository.dart`, `flutter_client/lib/features/case_form/data/case_registration_repository.dart`). `poster` and `report` already send `lang`.
2. **Publisher ignores language**: `generatePoster(caseId, actor)` invokes `FN_POSTER` with `{caseId, internal: true, actor}` and no `lang`, so the poster Lambda resolves `es`.
3. **Hardcoded Spanish text**: `caption(c)` and the TikTok `title` use Spanish literals with Spanish hashtags.
4. **Create-case handler drops the language**: `invokeAsync(FN_PUBLISHER, {...})` has no `lang`, and `internalHandler` forwards nothing to `runPublish`.

## Correctness Properties

Property 1: Bug Condition - Publish output follows the app language

_For any_ publish, retry or create-case automatic publication where the resolved language is English (isBugCondition returns true), the fixed publisher SHALL generate the poster in English, send the caption in English with the same data (name, age, last seen date, address, case link) and English hashtags, and send the TikTok title and description in English, on every channel.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5, 2.6**

Property 2: Preservation - Spanish, default and unsupported language

_For any_ input where the bug condition does NOT hold (resolved language is Spanish, missing or unsupported), the fixed publisher SHALL produce the same poster, caption, TikTok title, Poster_Key (`posters/{caseId}.png`), result storage, activity events and response as the original code, and SHALL NOT fail the request because of the language value.

**Validates: Requirements 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8**

## Fix Implementation

### Changes Required

Assuming our root cause analysis is correct:

**File**: `lambdas/shared/i18n.js`

1. **Caption messages**: Add to both `es` and `en` dictionaries the publish text: `captionWanted` ("SE BUSCA" / "MISSING"), `captionBody(name, age, lastSeen, address)`, `captionMore` and `captionHashtags`.
   - `es` values must be character-for-character equal to the current literals, so Spanish output is identical.
   - `en`: "MISSING: {name}, {age} years old. Last seen on {date} at {address}. More info: {url} #MissingPerson #HelpShare". The address clause stays optional.
2. **Shared language resolution**: Move `langFromEvent` here and export it. Behavior unchanged.

**File**: `lambdas/publisher/index.js`

1. **Caption by language**: `caption(c, lang)` builds from `messages(lang)`. The date stays `lastSeenAt.slice(0, 10)` and the link stays `${PORTAL_URL}/case/${caseId}`. User text is inserted unchanged.
2. **TikTok title**: `title: `${m.captionWanted}: ${c.person.fullName}`.slice(0, 90)`. The description uses `caption(c, lang).slice(0, 4000)`.
3. **Thread the language**: `facebook`, `whatsapp`, `tiktok`, `attemptChannel`, `runPublish` and `generatePoster` take a `lang` argument. `generatePoster` invokes `FN_POSTER` with `{caseId, internal: true, actor, lang}`.
4. **Resolve once per request**: `retryHandler` and `apiHandler` call `langFromEvent(event)`. `internalHandler` uses `resolveLang(event.lang)`. An absent value gives `es`.
5. **Unchanged**: authorization (`decidePublish`/`decideRetry`), timeout, `storeResult`, `persist`, `view` and the response shape.

**File**: `lambdas/poster/index.js`

1. **Key helper**: `posterKey(caseId, lang)` returns `posters/${caseId}.png` for `es` and `posters/${caseId}.en.png` for `en`. `generate` uses it. The language is already resolved by `langFromEvent`.
2. Import `langFromEvent` from the shared module instead of defining it locally.

**File**: `lambdas/cases/index.js`

1. Destructure `lang` from the body with `caseToken`, so it is never validated or stored.
2. Pass `lang: resolveLang(lang)` in the `FN_PUBLISHER` payload.

**File**: `flutter_client/lib/features/publish/data/publish_repository.dart`

1. `publish(caseId, channels, {lang})` and `retry(caseId, channel, {lang})` send `query: {'lang': _normalizeLang(lang)}`, the same as `poster` and `report`. The callers pass the current app language the same way they do for poster and report.

**File**: `flutter_client/lib/features/case_form/data/case_registration_repository.dart`

1. `createCase(data, caseToken, {lang})` adds `'lang': <en|es>` to the body. The `CaseFormBloc` passes the current app language.

**File**: `install/validate.ps1`

1. Delete `posters/$cid.en.png` in the cleanup loop, next to `posters/$cid.png`.

No infrastructure, IAM or environment variable changes are needed.

## Testing Strategy

### Validation Approach

The testing strategy follows a two-phase approach: first, surface counterexamples that demonstrate the bug on unfixed code, then verify the fix works correctly and preserves existing behavior. Publisher tests mock `fetch`, `invokeSync` and DynamoDB, and the poster is checked through the SVG builder and the stubbed S3 `PutObject`, the same approach as `tests/localization-preservation.test.js`.

### Exploratory Bug Condition Checking

**Goal**: Surface counterexamples that demonstrate the bug BEFORE implementing the fix. Confirm or refute the root cause analysis. If we refute, we will need to re-hypothesize.

**Test Plan**: Call the publisher with an English language signal, capture the `FN_POSTER` payload and the body sent to Facebook, Kapso and TikTok, and assert no Spanish fixed text appears. Run on the UNFIXED code to observe failures.

**Test Cases**:
1. **Facebook caption test**: Publish with `?lang=en`, assert the caption has no "SE BUSCA", "años", "Visto por última vez", "#PersonaDesaparecida" (will fail on unfixed code)
2. **TikTok title test**: Assert title and description are English (will fail on unfixed code)
3. **Poster language test**: Assert the `FN_POSTER` payload carries `lang: 'en'` (will fail on unfixed code)
4. **Retry test**: Retry a failed channel with `?lang=en` and assert the same (will fail on unfixed code)
5. **Auto-publish test**: Create a case with `lang: 'en'` and assert the `FN_PUBLISHER` payload carries `lang` and the publisher publishes in English (will fail on unfixed code)
6. **Unsupported language test**: `lang=fr` publishes in Spanish without error (may already pass)

**Expected Counterexamples**:
- Caption is "SE BUSCA: ..." for an English request, and `FN_POSTER` receives no `lang`.
- Possible causes: client does not send the language, publisher does not forward it, hardcoded Spanish literals.

### Fix Checking

**Goal**: Verify that for all inputs where the bug condition holds, the fixed function produces the expected behavior.

**Pseudocode:**
```
FOR ALL input WHERE isBugCondition(input) DO
  result := publisher_fixed(input)
  ASSERT expectedBehavior(result)
END FOR

FUNCTION expectedBehavior(result)
  RETURN result.posterLang = 'en'
         AND result.caption = englishCaption(case)
         AND result.tiktokTitle STARTS WITH 'MISSING: '
         AND NOT containsSpanishFixedText(result)
         AND result.posterKey = 'posters/{caseId}.en.png'
END FUNCTION
```

### Preservation Checking

**Goal**: Verify that for all inputs where the bug condition does NOT hold, the fixed function produces the same result as the original function.

**Pseudocode:**
```
FOR ALL input WHERE NOT isBugCondition(input) DO
  ASSERT originalFunction(input) = fixedFunction(input)
END FOR
```

**Testing Approach**: Property-based testing is recommended for preservation checking because:
- It generates many test cases automatically across the input domain
- It catches edge cases that manual unit tests might miss
- It provides strong guarantees that behavior is unchanged for all non-buggy inputs

**Test Plan**: Observe behavior on UNFIXED code first for Spanish, missing and unsupported languages, then write property-based tests capturing that behavior.

**Test Cases**:
1. **Spanish caption preservation**: For generated cases and `lang` in `es`, missing, `fr`, `''`, non-string, the caption and TikTok title equal the observed pre-fix strings
2. **Spanish key preservation**: The poster is stored at `posters/{caseId}.png`
3. **Authorization and state preservation**: 404, 403, 409 and 400 responses and the response shape are unchanged for any `lang`
4. **Storage and events preservation**: `publishResults.<channel>`, `PUBLISH_ATTEMPT`, 30 s timeout and `not_configured` are unchanged
5. **Create-case preservation**: The stored case item has no `lang` field, the response is 201, and a failing publisher invocation still returns 201
6. **QR and report preservation**: QR payload is the same for `es` and `en`. `GET /poster` and `/report` without `lang` behave as before.

### Unit Tests

- `caption(c, lang)` for `es`, `en`, optional address present and absent, and user text with accents or special characters kept as entered
- `langFromEvent` order: query, `Accept-Language`, `event.lang`, default
- `posterKey` for `es`, `en`, unsupported values
- `POST /cases` strips `lang` before validation and passes the resolved value to the publisher payload

### Property-Based Tests

- For any generated case and any language value, the caption contains the same name, age, date, address and link in every language
- For any language value in the non-bug set, publisher output equals the pre-fix output
- For `en`, no Spanish fixed text appears in the caption, TikTok title or description (user text built from an alphabet that cannot form Spanish words, as in `tests/poster.test.js`)

### Integration Tests

- Full publish with `lang=en` across all three channels with stubbed network, checking poster payload, caption and stored results
- Retry of a failed channel in English
- Create case with `lang: 'en'` and `AUTO_PUBLISH=true`, checking the whole path to the channel calls
- Publish in English, then `GET /poster?lang=es`, then confirm both S3 keys exist and neither overwrote the other
- Flutter repository tests: `publish`, `retry` and `createCase` send the normalized language (`en` or `es`)
