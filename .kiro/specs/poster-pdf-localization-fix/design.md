# Poster and PDF Localization Bugfix Design

## Overview

The case poster (PNG, built in `lambdas/poster/index.js`) and the case report (PDF, built by `lambdas/report/index.js`, `lambdas/shared/reportData.js` and the Java `lambdas/jasper-renderer`) are always generated in Spanish. Labels, composed values, date formats and error messages are hard-coded in Spanish, and the Flutter app never tells the server which language the user selected.

The fix adds a `lang` parameter (`es` or `en`) that travels from the app to both Lambdas, and a small shared localization module that supplies every fixed text, composed value and date locale. The Java renderer receives the language inside the report payload and selects localized static labels. Spanish output stays byte-for-byte equivalent to today. A missing or unsupported language falls back to Spanish, so internal callers such as the publisher keep working unchanged.

## Glossary

- **Bug_Condition (C)**: A poster or report request whose language is English (`lang = "en"`). The current code ignores the language and emits Spanish.
- **Property (P)**: The generated document contains only English fixed texts, English composed values and English-locale dates, with the configured time zone kept.
- **Preservation**: Spanish output, case data, layout, authorization, response shape, storage keys, activity events and QR payload, which must not change.
- **lang**: Document language code, `es` or `en`. Default is `es`.
- **resolveLang(raw)**: New shared function that maps any input to `es` or `en`, returning `es` for missing or unsupported values.
- **messages(lang)**: New shared dictionary of fixed texts, status and police-status texts, and message templates, keyed by language.
- **Poster Lambda**: `lambdas/poster/index.js`. Builds the SVG poster, renders it to PNG and returns `posterUrl`.
- **Report Lambda**: `lambdas/report/index.js`. Builds the payload with `buildReportPayload` and invokes the Java renderer.
- **buildReportPayload**: Function in `lambdas/shared/reportData.js` that builds the `record` consumed by Jasper. It holds Spanish values and `es-GT` date formatting.
- **jasper-renderer**: Java Lambda (`lambdas/jasper-renderer`). Its templates `ficha_caso.jrxml` and `avistamientos.jrxml` contain static Spanish labels.
- **Publisher**: `lambdas/publisher/index.js`. Invokes the Poster Lambda internally with no app language.

## Bug Details

### Bug Condition

The bug manifests when a user whose app language is English requests a poster or a PDF report. The Poster Lambda and `buildReportPayload` write Spanish literals and call `toLocaleString('es-GT', ...)` regardless of the user's language, the Jasper templates hold Spanish static text, error messages are Spanish literals, and the Flutter client sends no language, so the server has no way to choose.

**Formal Specification:**
```
FUNCTION isBugCondition(X)
  INPUT: X of type DocumentRequest { kind: "poster" | "report", lang: "es" | "en" | missing }
  OUTPUT: boolean

  RETURN X.lang = "en"
END FUNCTION
```

**Expected behavior specification:**
```
FUNCTION expectedBehavior(result)
  INPUT: result of type GeneratedDocument or ErrorResponse
  OUTPUT: boolean

  RETURN allFixedTexts(result) are in English
         AND allFormattedValues(result) are in English
         AND dates and times use the English locale in the configured time zone
         AND no Spanish fixed label appears in result
         AND userEnteredText(result) is unchanged
END FUNCTION
```

### Examples

- App language English, poster for case with age 34: header shows "SE BUSCA", row "Edad 34". Expected: header "MISSING" and "Age 34".
- App language English, PDF for a case in investigation: status "En investigación", age "34 años", gender fallback "No disponible". Expected: "Under investigation", "34 years", "Not available".
- App language English, PDF with no sightings: page shows "Sin avistamientos reportados". Expected: "No sightings reported".
- App language English, last seen date: `15 de marzo de 2025, 14:30`. Expected: English long date in the same time zone, for example `March 15, 2025 at 2:30 PM`.
- App language English, case does not exist: error body message in Spanish. Expected: the English message with the same status code (404).
- App language English, sighting with 5 images: note "1 imagen más no incluida". Expected: "1 more image not included".
- Edge case: app language Spanish. Output is identical to today.
- Edge case: `lang=fr` or no `lang` (publisher call). Output is Spanish and the request succeeds.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Spanish requests produce the same content, layout and `es-GT` date format as today.
- The same case data, QR code, photos and layout appear in every language.
- User-entered free text (names, address, clothing, circumstances, descriptions, notes) is never translated.
- Authorization: 404 for unknown case, 403 for users who are neither staff nor owner. Response shape and storage keys (`posters/{caseId}.png`, `reports/{caseId}.pdf`) are unchanged, and the same activity events are recorded.
- The QR payload is identical regardless of language.
- Publisher invocations without a language still succeed, in the default language.
- App language persistence and switching in the UI are unchanged.

**Scope:**
All inputs where `lang` is `es`, missing or unsupported (isBugCondition false) must produce the same output as the original code. This includes:
- Spanish app users requesting posters or reports
- Internal publisher invocations
- Requests with an unrecognized `lang` value

## Hypothesized Root Cause

1. **Hard-coded Spanish literals**: The Poster Lambda SVG template (around lines 60 to 80 of `lambdas/poster/index.js`) and `reportData.js` (`NOT_AVAILABLE`, `STATUS_TEXT`, `POLICE_TEXT`, `physicalText`, `medicalText`, `legalText`, the media notes and `ageText`) hold Spanish strings directly in code.
2. **Fixed date locale**: `toLocaleString('es-GT', ...)` is used in the poster and in `fmtDate` and `fmtShort`, so dates can never follow another language.
3. **Static labels in Jasper templates**: `ficha_caso.jrxml` and `avistamientos.jrxml` contain `staticText` elements in Spanish and no language switch or resource bundle.
4. **No language channel**: The Flutter client calls `GET /cases/{id}/poster` and `GET /cases/{id}/report` without a language, and the Lambdas read none. Error messages in `PosterError` and `ReportError` are Spanish literals.

## Correctness Properties

Property 1: Bug Condition - Documents follow the English app language

_For any_ poster or report request where the bug condition holds (isBugCondition returns true, `lang = "en"`), the fixed Poster Lambda, Report Lambda and renderer SHALL produce a document whose fixed texts, composed values and date/time formats are in English (time zone preserved), and SHALL return any generation error message in English, with user-entered text unchanged.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5, 2.6**

Property 2: Preservation - Spanish, default and unsupported language behavior

_For any_ poster or report request where the bug condition does NOT hold (isBugCondition returns false: `lang = "es"`, missing or unsupported), the fixed code SHALL produce the same result as the original code, preserving Spanish content, layout and date format, the case data and QR payload, authorization, response shape, storage keys, activity events and the publisher flow.

**Validates: Requirements 2.7, 2.8, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8**

## Fix Implementation

### Changes Required

Assuming our root cause analysis is correct:

**File**: `lambdas/shared/i18n.js` (new)

**Functions**: `resolveLang(raw)`, `messages(lang)`, `dateLocale(lang)`
1. **Language resolution**: `resolveLang` returns `en` for `en` (case-insensitive, accepts `en-US` style prefixes) and `es` for everything else.
2. **Dictionary**: `messages` holds every fixed text now written in code: poster labels, statuses, police statuses, "not available", age/height/unit templates, plural-aware media notes, physical/medical/legal prefixes and error messages. The `es` entries copy the current strings exactly.
3. **Date locale**: `dateLocale` returns `es-GT` for `es` and `en-US` for `en`.

**File**: `lambdas/poster/index.js`

**Function**: handler and SVG builder
1. **Read language**: Take `lang` from `queryStringParameters.lang`, falling back to the `Accept-Language` header's first tag, then to a `lang` field on direct (publisher) invocation, then `es`.
2. **Localize SVG text**: Replace literals ("SE BUSCA", "Edad", "Género", "Estatura", "Señas", "Visto por última vez", "Vestimenta", "REQUIERE MEDICACIÓN URGENTE", "Escanee el QR con los datos del caso", "Sin fotografía", "N/D") with `messages(lang)` lookups.
3. **Localize date**: Use `dateLocale(lang)` with the existing `TZ_NAME` time zone.
4. **Localize errors**: `PosterError` messages come from `messages(lang)`.
5. **Layout check**: English strings are shorter or similar in length. Verify wrapping and font sizes for the English header and labels so the layout does not change.

**File**: `lambdas/shared/reportData.js`

**Function**: `buildReportPayload` and helpers
1. **Add `lang` parameter**: `buildReportPayload({ ..., lang })` resolves the language and passes it to every helper. Default `es` keeps existing callers and tests working.
2. **Localize values**: Replace `NOT_AVAILABLE`, `STATUS_TEXT`, `POLICE_TEXT`, `ageText`, `physicalText`, `medicalText`, `legalText`, `matchText` fallback and media notes with dictionary lookups. Keep the exported `NOT_AVAILABLE` equal to the Spanish value for compatibility.
3. **Localize dates**: `fmtDate` and `fmtShort` take the locale from `dateLocale(lang)`.
4. **Pass language to renderer**: Add `lang` to the returned payload (`record.lang` or top level) so Java can pick labels.

**File**: `lambdas/report/index.js`

**Function**: handler
1. **Read language** the same way as the Poster Lambda and pass it to `buildReportPayload`.
2. **Localize errors**: `ReportError` messages use `messages(lang)`. Error `step` codes stay unchanged.

**Files**: `lambdas/jasper-renderer/src/main/reports/ficha_caso.jrxml`, `avistamientos.jrxml`, and the Java `ReportService`
1. **Label bundle**: Move static labels into `ReportLabels_es.properties` and `ReportLabels_en.properties` (resource bundle) and reference them with `$R{key}`, or pass a `labels` map as a report parameter.
2. **Locale selection**: `ReportService` reads the payload `lang`, defaults to `es` when missing or unsupported, and sets `REPORT_LOCALE` and the resource bundle accordingly.
3. **Spanish parity**: The `es` bundle holds the current texts verbatim, including "Sin avistamientos reportados".
4. **Compiled reports**: `.jrxml` files still compile to `.jasper` in `process-classes`.

**File**: `flutter_client/lib/features/publish/data/publish_repository.dart` (and the repository calling the report endpoint)

1. **Send language**: Add `lang` (`es` or `en`) as a query parameter on the poster and report requests, taken from the app's current locale provider without changing how that locale is persisted or switched.
2. **Cache**: If a poster or report URL is cached per case in the client, include the language in the cache key so a language switch refetches.

**File**: `design/report-contract.md`

1. Document the `lang` request parameter and the payload field.

## Testing Strategy

### Validation Approach

The testing strategy follows a two-phase approach: first, surface counterexamples that demonstrate the bug on unfixed code, then verify the fix works correctly and preserves existing behavior.

### Exploratory Bug Condition Checking

**Goal**: Surface counterexamples that demonstrate the bug BEFORE implementing the fix. Confirm or refute the root cause analysis. If we refute, we will need to re-hypothesize.

**Test Plan**: Write tests that build a poster SVG and a report payload for a fixed case with `lang = "en"` and assert that no Spanish fixed text or `es-GT` date appears. Extend `tests/report.test.js` and add a poster test. Run them on the UNFIXED code to observe failures.

**Test Cases**:
1. **Poster Labels Test**: Request a poster with `lang=en` and assert the SVG has no "SE BUSCA" or "Visto por última vez" (will fail on unfixed code)
2. **Report Values Test**: Call `buildReportPayload` with `lang: 'en'` and assert `statusText`, `ageText`, `gender` fallback and notes are English (will fail on unfixed code)
3. **Date Locale Test**: Assert `lastSeenText` uses English month names with the Guatemala time zone (will fail on unfixed code)
4. **Error Message Test**: Request a missing case with `lang=en` and assert an English message (will fail on unfixed code)
5. **PDF Label Test**: Render a PDF with `lang=en` and assert "Sin avistamientos reportados" is absent (may fail on unfixed code, depends on how the Java test extracts text)

**Expected Counterexamples**:
- English requests return Spanish labels, values, dates and errors.
- Possible causes: hard-coded literals, fixed `es-GT` locale, static Jasper labels, no language parameter.

### Fix Checking

**Goal**: Verify that for all inputs where the bug condition holds, the fixed function produces the expected behavior.

**Pseudocode:**
```
FOR ALL X WHERE isBugCondition(X) DO
  result := generateDocument'(X)
  ASSERT expectedBehavior(result)
END FOR
```

### Preservation Checking

**Goal**: Verify that for all inputs where the bug condition does NOT hold, the fixed function produces the same result as the original function.

**Pseudocode:**
```
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT generateDocument(X) = generateDocument'(X)
END FOR
```

**Testing Approach**: Property-based testing is recommended for preservation checking because:
- It generates many test cases automatically across the input domain
- It catches edge cases that manual unit tests might miss
- It provides strong guarantees that behavior is unchanged for all non-buggy inputs

**Test Plan**: Observe behavior on UNFIXED code first for Spanish, missing and unsupported language requests, then write property-based tests capturing that behavior (snapshot of the report payload and poster SVG text).

**Test Cases**:
1. **Spanish Payload Preservation**: Observe that `buildReportPayload` output for random cases is identical with `lang: 'es'`, missing, or `'fr'`, compared with the pre-fix output
2. **Poster Spanish Preservation**: Observe that the poster SVG for `es` and for the publisher call is unchanged
3. **Authorization and Shape Preservation**: Observe 403/404 behavior, response keys, storage keys and activity events are the same in both languages
4. **QR Preservation**: Verify the QR payload is identical for `es` and `en`

### Unit Tests

- `resolveLang` for `es`, `en`, `EN`, `en-US`, `fr`, empty and undefined
- Dictionary completeness: every key exists in both `es` and `en`, and `es` values equal the previous literals
- Plural-aware media notes in both languages
- Date formatting in both locales with the configured time zone
- English error messages and unchanged `step` codes

### Property-Based Tests

- Generate random cases and sightings; with `lang = 'en'` assert no Spanish fixed text appears and user-entered text is unchanged
- Generate random cases; assert `es`, missing and unsupported `lang` produce identical payloads equal to the original output
- Assert the QR payload does not depend on `lang`

### Integration Tests

- Java `ReportServiceTest`: render with `lang=en` and with `es`; check English labels appear in one and "Sin avistamientos reportados" in the other, with the same page count
- Report handler: end to end with `lang=en` returns the same response shape and key, and records the same activity events
- Poster handler: PNG renders for `en` with no layout overflow, and the publisher invocation with no language still succeeds
- Flutter: switching the app language sends the new `lang` on the next poster and report requests
