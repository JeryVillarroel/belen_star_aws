# Implementation Plan: Portal Country Filter and Autoplay

## Overview

Implementation languages: Node.js for the backend (`lambdas/`, `tests/`, `aux_files/tools/`, matching the existing `node --test` + `fast-check` setup) and Dart/Flutter for the client (`flutter_client/`, matching the existing `glados`/`fake_async`/`bloc_test` setup). The plan starts with the backend `country` field and filter (smallest blast radius, independently testable), then the client data/model layer, then the Country_Filter and Portal_Bloc wiring, then Auto_Advance, then the photo presentation and Case_Form changes, then localization, then the seed/translation scripts, finishing with the existing-test updates and a final checkpoint.

## Tasks

- [x] 1. Add `country` to Shared_Validation and the Public_Projection
  - [x] 1.1 Add the Country_Code check to `lambdas/shared/validate.js`
    - Add `COUNTRY_RE = /^[A-Z]{2}$/` and an exported `isCountryCode(v)` helper
    - In `validateCase`, validate an optional top-level `country` field, pushing an error that names the field `country` when present and invalid
    - Include `country` in the returned object only when the input value is a valid Country_Code
    - Export `isCountryCode` from `module.exports`
    - _Requirements: 1.1, 1.3, 1.4_

  - [ ]* 1.2 Write unit tests for `country` validation in `validateCase`
    - Cover valid uppercase, lowercase (rejected), empty string, too long, numeric, non-string, and absent values
    - _Requirements: 1.1, 1.3, 1.4, 11.3_

  - [x] 1.3 Add `country` to the Public_Projection in `lambdas/shared/geo.js`
    - In `publicProjection`, include `item.country = c.country` only when the case has a `country`
    - _Requirements: 1.7, 1.8, 1.9_

  - [ ]* 1.4 Write property test for the country round trip
    - **Property 1: Country round trip through storage and projection**
    - **Validates: Requirements 1.10**

- [x] 2. Filter `GET /public/cases` by `country` in `lambdas/shared/geo.js`
  - [x] 2.1 Add a `country` parameter to `orderPublic`
    - Filter the status-filtered list by `c.country === country` when `country` is provided, before the `ref`/no-`ref` ordering branch and before the `limit` slice
    - Keep the existing ordering and projection behavior unchanged when `country` is not provided
    - _Requirements: 2.2, 2.5, 2.6, 2.7, 2.8_

  - [ ]* 2.2 Write property test for the filter invariant
    - **Property 2: Country filter invariant**
    - **Validates: Requirements 2.9**

  - [ ]* 2.3 Write property test for the metamorphic size relation
    - **Property 3: Country filter is metamorphically no larger than unfiltered**
    - **Validates: Requirements 2.10**

- [x] 3. Wire `country` into the Cases_Lambda routes in `lambdas/cases/index.js`
  - [x] 3.1 Parse and validate the `country` query parameter on `GET /public/cases`
    - When present, uppercase it and validate with `isCountryCode`; on failure, throw `HttpError(400, 'country inválido', [...])` naming the parameter `country`
    - Pass the validated, uppercased `country` (or `undefined`) into `orderPublic`
    - _Requirements: 2.1, 2.3, 2.4_

  - [x] 3.2 Preserve `country` on case update in `PUT /cases/{caseId}`
    - After `validateCase(parseBody(e))`, when the validated data has no `country`, set it to the currently stored case's `country` before calling `mergeCaseUpdate`
    - _Requirements: 1.5, 1.6_

  - [ ]* 3.3 Write unit tests for the `country` query parameter and for update preservation
    - Cover valid uppercase, valid lowercase (accepted after uppercasing), invalid shape (400 naming `country`), and absent (unfiltered, Legacy_Cases included) on `GET /public/cases`
    - Cover: update with a new `country` replaces the stored value; update without `country` keeps the stored value unchanged; create without `country` stores no `country` field
    - _Requirements: 1.2, 1.5, 1.6, 2.1, 2.3, 2.4, 2.5, 7.1, 11.3_

- [x] 4. Document the new query parameter
  - Add `"query": ["lat", "lon", "limit", "country"]` to the existing `GET /public/cases` entry in `api_gateway/routes.json`
  - _Requirements: 2.11_

- [x] 5. Checkpoint - Ensure all backend tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 6. Add `country` to the Client's case models
  - [x] 6.1 Add `country` to `PublicCase` in `flutter_client/lib/core/models/case_models.dart`
    - Add `final String? country`, parse with `strOrNull(json['country'])`, include it in `toJson()` via the existing `compact({...})` call, and add it to `props`
    - _Requirements: 1.7, 1.8, 7.3, 7.6_

  - [x] 6.2 Add `country` to `CaseData` in `flutter_client/lib/core/models/case_models.dart`
    - Add `final String? country`, parse it from the top-level case JSON, include it in `toJson()`, add it to `props` and to the constructor with a `null` default
    - _Requirements: 1.2, 5.5_

  - [ ]* 6.3 Write unit tests for `PublicCase`/`CaseData` parsing and serialization of `country`
    - Cover present, absent, and round trip through `fromJson`/`toJson`
    - _Requirements: 1.7, 1.8, 7.3_

- [x] 7. Add the Client country list
  - [x] 7.1 Create `flutter_client/lib/core/models/countries.dart`
    - Define `defaultCountryCode = 'US'`, a `CountryOption` class, and a `const countryOptions` list covering at least `US` and the countries already supported by the Info_Content_API (`lambdas/shared/siteContent.js`)
    - Add a `countryDisplayName(AppLocalizations, String code)` function that returns the localized name for a known code and the raw code otherwise
    - _Requirements: 7.7_

  - [ ]* 7.2 Write unit test for `countryDisplayName`
    - Cover a known code and an unknown code
    - _Requirements: 7.7_

- [x] 8. Add `country` to the Portal query and repository
  - [x] 8.1 Add `country` to `buildPortalQuery` in `flutter_client/lib/core/util/query_builders.dart`
    - Add an optional `String? country` parameter; include `q['country']` only when non-null and non-empty
    - _Requirements: 4.3, 4.4_

  - [ ]* 8.2 Write unit tests for `buildPortalQuery` with `country`
    - Cover present, absent, and combined with `lat`/`lon`/`limit`
    - _Requirements: 4.3, 4.4_

  - [x] 8.3 Add `country` to `PortalRepository.fetch` in `flutter_client/lib/features/portal/data/portal_repository.dart`
    - Add an optional named `String? country` parameter to the abstract method and to `ApiPortalRepository.fetch`, forwarding it into `buildPortalQuery`
    - _Requirements: 4.3, 4.4, 12.3_

  - [ ]* 8.4 Update `ApiPortalRepository` tests for the `country` query parameter
    - Assert the request includes `country` when passed and omits it otherwise
    - _Requirements: 4.3, 4.4_

- [x] 9. Add Selected_Country to `PortalBloc`
  - [x] 9.1 Add `PortalCountrySelected` and `selectedCountry` to `flutter_client/lib/features/portal/bloc/portal_bloc.dart`
    - Add the `PortalCountrySelected(country)` event
    - Add a `selectedCountry` field to every state, defaulting to `defaultCountryCode` on `PortalInitial`
    - On `PortalOpened`/`PortalRefreshed`, load using `state.selectedCountry`
    - On `PortalCountrySelected`, no-op when the country equals `state.selectedCountry`; otherwise emit `PortalLoading` with the new `selectedCountry` and load
    - In `_load`, capture the requested country before awaiting `fetch`, and discard the result without emitting if `state.selectedCountry` no longer matches the requested country when the response arrives
    - _Requirements: 4.2, 4.3, 4.4, 4.5, 4.6, 4.9, 4.10, 4.12_

  - [ ]* 9.2 Write unit tests for `PortalBloc` country behavior
    - Cover the default `US` request on `PortalOpened`, a country-change request, the repeated-selection no-op, the discard of a stale response, and that loading/empty/error states each carry `selectedCountry`
    - _Requirements: 4.2, 4.3, 4.4, 4.5, 4.6, 4.9, 4.10, 4.12, 11.8_

- [x] 10. Checkpoint - Ensure backend and Portal_Bloc tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 11. Add the Country_Filter widget
  - [x] 11.1 Implement `CountryFilter` in `flutter_client/lib/features/portal/presentation/portal_widgets.dart`
    - A `DropdownButtonFormField<String>` over `countryOptions`, labeled with `l10n.portalCountryLabel` as both the visible label and a wrapping `Semantics` label
    - _Requirements: 4.1, 9.1, 9.2, 9.3, 9.4, 9.5_

  - [x] 11.2 Wire `CountryFilter` into `flutter_client/lib/features/portal/presentation/portal_page.dart`
    - Place it above the loading skeleton, the error box, the empty message, and `PortalCarouselView`, so it stays visible and enabled in every `PortalState`
    - On change, dispatch `PortalCountrySelected`
    - Update the empty message to `l10n.portalEmptyForCountry(countryDisplayName(l10n, state.selectedCountry))`
    - Add a polite live region that announces `l10n.portalCasesShown(count)` when the shown case count changes after a country change
    - Keep the Country_Filter reachable by keyboard focus before `PortalCarouselView` in the widget tree
    - _Requirements: 4.1, 4.7, 4.8, 4.9, 9.4, 9.6_

  - [ ]* 11.3 Write widget tests for `CountryFilter`
    - Cover the localized label, the default `US` value, keyboard open-and-select, and that the label and value survive a locale change
    - _Requirements: 9.1, 9.2, 9.3, 9.5, 10.6, 11.9_

- [x] 12. Add the client-side country filter used by `PortalCaseDetailPage` and the deployment fallback
  - [x] 12.1 Add a pure filter function (e.g. `filterByCountry` in `portal_bloc.dart` or `core/util/`) that selects `PublicCase` items whose `country` equals a given code, preserving order
  - Use it when rendering `PortalCarouselView`'s cases from `PortalLoaded.cases` so the Client narrows results even if the backend does not yet filter (Requirement 12.3), and in `PortalCaseDetailPage` when locating a case by id within the Selected_Country's list
    - _Requirements: 4.11, 4.13, 12.3_

  - [ ]* 12.2 Write property test for the client-side filter
    - **Property 4: Client-side country filter matches and preserves order**
    - **Validates: Requirements 4.13**

- [x] 13. Implement Auto_Advance
  - [x] 13.1 Create `flutter_client/lib/core/util/auto_advance_controller.dart`
    - A pure `AutoAdvanceController` class with `itemCount`, `reduceMotion`, `hovering`, `focused`, `dragging` fields and a `shouldAdvance` getter per the design's decision rule
    - _Requirements: 3.1, 3.3, 3.4, 3.5, 3.7, 3.8_

  - [ ]* 13.2 Write property test for Auto_Advance index timing
    - **Property 6: Auto_Advance index timing and loop**
    - **Validates: Requirements 3.13**

  - [x] 13.3 Convert `PortalCarouselView` to a `StatefulWidget` with the Auto_Advance timer
    - Hold a `CarouselController`, a `Timer?`, and `_hover`/`_focus`/`_dragging` flags
    - On each tick, when `AutoAdvanceController.shouldAdvance` is true, compute the next index with the existing `nextCarouselIndex` and animate the `CarouselController` to it with a scroll animation shorter than the Auto_Advance_Interval
    - Detect hover with `MouseRegion.onEnter`/`onExit`, keyboard focus with a wrapping `Focus.onFocusChange`, and dragging with `NotificationListener<ScrollNotification>` for `ScrollStartNotification`/`ScrollEndNotification`
    - Restart a full Auto_Advance_Interval only once every pause flag has turned false
    - In `didUpdateWidget`, when the `cases` list changes, jump to index 0 and restart the interval
    - Cancel the timer in `dispose()`
    - Keep manual scroll by mouse drag, scroll wheel, touch, and keyboard working as before
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.9, 3.10, 3.11, 3.12_

  - [ ]* 13.4 Write widget tests for the Auto_Advance guardrails
    - Cover pause on hover, pause on keyboard focus, pause while dragging, no advance with `reduceMotion`, restart after the pause ends, and no pending timer after dispose (using `fake_async`/`tester.pump` with durations)
    - _Requirements: 3.3, 3.4, 3.5, 3.6, 3.7, 3.10, 11.6_

- [x] 14. Checkpoint - Ensure Flutter tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 15. Implement the complete-photo presentation
  - [x] 15.1 Add `fit` and `backgroundColor` parameters to `CasePhoto` in `portal_widgets.dart`
    - Default `fit` to `BoxFit.cover` (detail page keeps its current look) and `backgroundColor` to the current `scheme.surfaceContainerHighest`
    - Apply `backgroundColor` to both the placeholder container and the photo's background
    - _Requirements: 6.4, 6.5, 6.6_

  - [x] 15.2 Update `PortalCarouselItem` to use `BoxFit.contain` and a fixed photo width
    - Pass `fit: BoxFit.contain` and `backgroundColor: scheme.surfaceContainerHighest`
    - Add a `photoWidth` parameter to `PortalCarouselItem`, supplied by `PortalCarouselView` from the current `itemExtent`, so every item uses the same photo width regardless of shrink state
    - Keep the content free of overflow errors at the Shrink_Extent
    - _Requirements: 6.1, 6.2, 6.3, 6.8_

  - [ ]* 15.3 Write widget tests for the photo presentation
    - Assert `BoxFit.contain` is used, the background is the neutral surface color, every item reports the same photo width, and the placeholder appears on the same background when there is no photo
    - _Requirements: 6.1, 6.2, 6.4, 6.5, 6.6, 11.10_

- [x] 16. Add the country combo box to the Case_Form
  - [x] 16.1 Add the country field to `flutter_client/lib/features/case_form/presentation/case_form_screen.dart`
    - Add a `String _country` field defaulting to `defaultCountryCode`
    - Render a `DropdownButtonFormField<String>(key: const Key('case-country'), ...)` over `countryOptions`, labeled with `l10n.caseFormCountryLabel`
    - Include `country: _country` in the submitted `CaseData`
    - _Requirements: 5.1, 5.2, 5.5, 5.6_

  - [x] 16.2 Add the country field to `flutter_client/lib/features/cases/presentation/case_edit_screen.dart`
    - Initialize the combo box from `widget.record.data.country ?? defaultCountryCode`
    - Include `country` in the built `CaseData` on save
    - _Requirements: 5.3, 5.4, 5.5_

  - [ ]* 16.3 Write widget tests for the Case_Form country field
    - Cover `US` shown by default on create, the saved Country_Code shown on edit of a case that has one, `US` shown on edit of a Legacy_Case, and `country` present in the submitted payload
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 11.11_

  - [ ]* 16.4 Write property test for the country list round trip
    - **Property 5: Country list round-trips through Shared_Validation**
    - **Validates: Requirements 5.7**

- [x] 17. Add the new localization keys
  - [x] 17.1 Add keys to `flutter_client/lib/l10n/app_es.arb` and `app_en.arb`
    - Add `portalCountryLabel`, one `countryName<CODE>` key per entry in `countryOptions`, `portalEmptyForCountry` (with a `country` placeholder), `portalCasesShown` (with a `count` placeholder), and `caseFormCountryLabel`
    - Keep the same key set and placeholders in both files
    - Regenerate the localization classes
    - _Requirements: 10.1, 10.2, 10.3, 10.4, 10.5, 10.7, 10.8_

  - [ ]* 17.2 Write a unit test asserting key parity between the two ARB files for the new keys
    - _Requirements: 10.8_

- [x] 18. Update the seed and translation scripts
  - [x] 18.1 Extract a pure mapping function from `aux_files/tools/translate-test-cases-en.js`
    - Add a `translateCase(caseItem, dictionary)` function that returns the updated `person`/`physical`/`disappearance`/`medical` fields and `country: 'US'` without performing any AWS call
    - Keep the existing script body as a thin wrapper that scans, calls `translateCase`, and issues the `UpdateCommand`s (now also setting `country`)
    - Add a `translateSighting`-equivalent pure function for the sighting description/reporter-name update, used the same way
    - When an item's full name or address is not found in the dictionary, log the skipped item and continue without throwing
    - _Requirements: 8.2, 8.3, 8.6, 8.7_

  - [x] 18.2 Update `aux_files/tools/seed-test-cases.js` to create cases with English text and `country: 'US'`
    - Update the `CASES` fixture data (and sighting descriptions) to English text, matching the content already produced by the translation script
    - Add `country: 'US'` to each created case item
    - _Requirements: 8.1, 8.4_

  - [ ]* 18.3 Write unit tests for the pure translation mapping functions
    - Assert `translateCase`/`translateSighting` applied twice produce the same result as applied once (idempotence), and that an unmatched item is reported through an injectable logger rather than thrown
    - _Requirements: 8.5, 8.7, 11.13_

- [x] 19. Update existing tests that assert no auto-advance
  - [x] 19.1 Replace the `'does not auto-advance over time'` test in `flutter_client/test/features/portal/portal_carousel_a11y_responsive_test.dart`
    - Replace it with a test asserting the Carousel_View does advance after the Auto_Advance_Interval under default conditions (no pause, no reduced motion)
    - Add a test asserting the Carousel_View does not advance when `reduceMotion` is true
    - _Requirements: 3.1, 3.7, 11.7_

  - [x] 19.2 Search and update any other existing test asserting no auto-advance
    - Search `flutter_client/test/features/portal/` and `flutter_client/test/core/util/` for tests that pump a multi-second or multi-minute duration and assert no scroll position change, and update each to match Requirement 3's Auto_Advance behavior
    - _Requirements: 11.7_

- [x] 20. Final checkpoint - Ensure all tests pass
  - Ensure all backend (`node --test`) and Flutter (`flutter test`) tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP.
- Each task references specific requirements for traceability.
- Checkpoints ensure incremental validation after the backend, after the Portal_Bloc, after the Flutter widgets, and at the end.
- Property tests validate universal correctness properties from the design document; each must run at least 100 iterations.
- Unit and widget tests validate specific examples, edge cases, and the existing-test updates called for by Requirement 11.7.
- Deployment of the Lambda `cases`/shared code and the Client release (Requirement 12) is an operational step outside the scope of this coding task list.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.3"] },
    { "id": 1, "tasks": ["1.2", "1.4", "2.1"] },
    { "id": 2, "tasks": ["2.2", "2.3", "3.1", "3.2"] },
    { "id": 3, "tasks": ["3.3", "4"] },
    { "id": 4, "tasks": ["5"] },
    { "id": 5, "tasks": ["6.1", "6.2", "7.1"] },
    { "id": 6, "tasks": ["6.3", "7.2", "8.1"] },
    { "id": 7, "tasks": ["8.2", "8.3"] },
    { "id": 8, "tasks": ["8.4", "9.1"] },
    { "id": 9, "tasks": ["9.2"] },
    { "id": 10, "tasks": ["10"] },
    { "id": 11, "tasks": ["11.1", "12.1", "13.1"] },
    { "id": 12, "tasks": ["11.2", "12.2", "13.2", "13.3", "16.1", "16.2"] },
    { "id": 13, "tasks": ["11.3", "13.4", "16.3", "16.4"] },
    { "id": 14, "tasks": ["14"] },
    { "id": 15, "tasks": ["15.1"] },
    { "id": 16, "tasks": ["15.2"] },
    { "id": 17, "tasks": ["15.3"] },
    { "id": 18, "tasks": ["17.1", "18.1"] },
    { "id": 19, "tasks": ["17.2", "18.2"] },
    { "id": 20, "tasks": ["18.3", "19.1"] },
    { "id": 21, "tasks": ["19.2"] },
    { "id": 22, "tasks": ["20"] }
  ]
}
```
