# Implementation Plan: Home Profile Carousel

## Overview

Implementation languages: Node.js for the backend (`lambdas/`, `tests/`, existing `node --test` and `fast-check` setup) and Dart/Flutter for the client (`flutter_client/`, existing `glados`, `fake_async` and `bloc_test` setup). The plan starts with the `GET /cases` backend changes (presigned `mainPhotoUrl` and sighting summary), then the client domain and model changes, the extraction of the shared carousel, the pure Home logic and bloc, localization, and finally the widgets and screen wiring. Redeploying the `cases` Lambda and checking its `TABLE_SIGHTINGS` variable and sightings read permission are operations outside this plan.

## Tasks

- [x] 1. Add backend list helpers
  - [x] 1.1 Create `lambdas/shared/caseList.js`
    - Export `listScope(user)` returning `'all'` for Administrador, Policia or Reportador and `'own'` otherwise, using `isStaff` and `GROUPS` from `./auth`
    - Export `attachPhotoUrls(items, presign)` that adds `mainPhotoUrl` (presigned URL when `media.mainPhotoKey` exists, otherwise null, and null when presigning throws)
    - Export `summarizeSightings(sightings)` returning `{ sightingCount, likelyMatchCount }` where the second counts items with `likelyMatch === true`
    - Export `attachSightingSummaries(items, fetchSightings)` that adds both counts per item and returns the item unchanged when the fetch throws
    - Export the constant `SIGHTING_SCAN_BOUND = 20`
    - _Requirements: 5.1, 6.1, 6.2, 6.4, 6.5, 7.2, 7.3, 7.5_

  - [ ]* 1.2 Write property test for photo URL attachment
    - **Property 7: Photo URL attachment**
    - **Validates: Requirements 6.1, 6.2, 6.4, 6.5**

  - [ ]* 1.3 Write property test for sighting summary counts
    - **Property 8: Sighting summary counts**
    - **Validates: Requirements 7.2, 7.3**

  - [ ]* 1.4 Write property test for the server list scope
    - **Property 2: Client all-cases modes match the server grant** (server half: `listScope(user) === 'all'` iff the groups contain Administrador, Policia or Reportador)
    - **Validates: Requirements 1.6, 5.1**

- [x] 2. Wire the helpers into `GET /cases`
  - [x] 2.1 Update the `GET /cases` handler in `lambdas/cases/index.js`
    - Replace the `ownOnly` computation with `listScope(user) === 'own'`, keeping the `ownerSub-createdAt-index` query
    - After `items.slice(0, limit)`, call `attachPhotoUrls(items, (k) => presignGet(k))`
    - For staff callers, call `attachSightingSummaries` with a fetcher that queries `caseId-createdAt-index` newest first with `Limit: SIGHTING_SCAN_BOUND` and `ProjectionExpression: 'likelyMatch'`, run in parallel with `Promise.all`
    - Keep ordering, `limit` and `status` semantics, and ignore any other query parameter
    - _Requirements: 5.1, 5.5, 6.1, 6.2, 6.3, 6.4, 6.5, 7.1, 7.2, 7.3, 7.4, 7.5, 7.6_

  - [ ]* 2.2 Write handler tests for `GET /cases`
    - Mock the DynamoDB client and presigner; cover `mainPhotoUrl` present for every item and non-null exactly when `media.mainPhotoKey` exists
    - Cover the sighting summary present only for Administrador and Policia and absent for Reportador and Denunciante
    - Cover one sighting query per listed item, error isolation for one failing sighting query, and a Denunciante request with extra owner-like query parameters returning only own cases
    - _Requirements: 5.1, 5.5, 6.1, 6.2, 6.4, 7.1, 7.4, 7.5, 7.6, 12.4_

- [x] 3. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 4. Add Home mode and list model fields on the client
  - [x] 4.1 Create `flutter_client/lib/core/domain/home_mode.dart`
    - Define `enum HomeMode { staff, reporter, complainant, none }`
    - Implement `homeModeFor(Set<ProfileGroup>)` with the order staff, reporter, complainant, none
    - Implement `serverGrantsAllCases(Set<ProfileGroup>)` as the server-rule oracle
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6_

  - [ ]* 4.2 Write property test for mode precedence
    - **Property 1: Home mode follows the precedence order**
    - **Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5**

  - [ ]* 4.3 Write property test for the server grant match
    - **Property 2: Client all-cases modes match the server grant**
    - **Validates: Requirements 1.6**

  - [x] 4.4 Add summary fields to `CaseRecord` in `flutter_client/lib/core/models/case_models.dart`
    - Add nullable `sightingCount` and `likelyMatchCount`, parsed from JSON (non-integer becomes null), written by `toJson` only when non-null, and included in `props`
    - Confirm `mainPhotoUrl` of a list item reaches `MediaInfo.mainPhotoUrl`
    - _Requirements: 6.6, 7.7_

  - [ ]* 4.5 Write property test for the case record round trip
    - **Property 9: Case record JSON round trip**
    - **Validates: Requirements 6.6**

- [x] 5. Extract the shared carousel
  - [x] 5.1 Create `flutter_client/lib/core/widgets/case_carousel.dart` and refactor `PortalCarouselView`
    - Move the timer, `AutoAdvanceController` use, hover, focus and drag handling, and extents into a generic `CaseCarousel<T>` taking `items`, `itemBuilder`, `onSelect`, `semanticLabel` and an optional carousel key
    - Make `PortalCarouselView` a thin wrapper keeping `Key('portal-carousel')`, `PortalCarouselItem` and the same constants and `portalCarouselExtents` exports
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5_

    - Keep the photo rule of `PortalCarouselItem` in the shared carousel: `BoxFit.contain` and height `min(photoWidth * kPortalPhotoAspect, kPortalPhotoMaxHeight)` with `kPortalPhotoMaxHeight = 200` (already in `portal_widgets.dart`); do not change these constants
    - _Requirements: 14.1, 14.2, 14.3_

  - [ ]* 5.2 Run and update existing Portal carousel tests
    - Run the existing Portal carousel and auto-advance tests unchanged; fix only imports if needed
    - _Requirements: 8.2, 12.5_

  - [x] 5.3 Add a `fake_async` widget test for `CaseCarousel` with a generic item type
    - Verify advance every 5 seconds, loop to the first item, and no advance while hovering or with reduced motion
    - _Requirements: 8.4, 8.5_

  - [x] 5.4 Add widget tests for the card fit in `flutter_client/test/core/widgets/case_carousel_fit_test.dart`
    - Pump `CaseCarousel` with `PortalCarouselItem` inside the fixed carousel height at a viewport width of 1280 and again at text scale 1.5
    - Assert the facts text is visible, its rectangle does not intersect the photo rectangle, the photo uses `BoxFit.contain`, and the photo height equals `min(width * 0.75, 200)`
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5, 14.6_

- [x] 6. Add Home logic and bloc
  - [x] 6.1 Create `flutter_client/lib/features/home/bloc/home_logic.dart`
    - Define `homeCaseLimit = 20`, `homeDefaultStatuses`, `homeStatusOrder`
    - Implement `statusesToRequest` (with the `scope` parameter), `usesPublicRoute`, `mergeNewestFirst`, `projectForMode`, `projectPublicCases` and `showLikelyMatch`
    - Define `enum HomeScope { defaultView, allCases }`, `homePublicCaseLimit = 50`, `homeOpenStatuses`, and `HomeCardItem` with `fromRecord` and `fromPublic` (copies only caseId, fullName, status, photoUrl; read-only and public)
    - _Requirements: 2.1, 3.4, 3.5, 4.1, 4.2, 5.3, 5.4, 5.6, 3.6, 3.7, 7.7, 13.5, 13.7, 13.8, 13.9, 13.11, 13.12_

  - [ ]* 6.2 Write property test for mode projection
    - **Property 3: Mode projection keeps only allowed statuses**
    - **Validates: Requirements 3.3, 4.2**

  - [ ]* 6.3 Write property test for merge ordering
    - **Property 4: Merge is newest first and preserves cases**
    - **Validates: Requirements 3.5, 4.1**

  - [ ]* 6.4 Write property test for the ownership filter
    - **Property 5: A complainant never sees another owner's case**
    - **Validates: Requirements 5.3, 5.4**

  - [ ]* 6.5 Write property test for the likely-match predicate
    - **Property 6: Likely-match indicator iff count is positive**
    - **Validates: Requirements 3.6, 3.7, 7.7**

  - [ ]* 6.6 Write property tests for the scope logic
    - **Property 10: All-cases request plan**
    - **Property 11: Public projection keeps only open cases in server order**
    - **Property 12: Public case mapping is read-only and leaks nothing**
    - Write each property as its own test
    - **Validates: Requirements 5.6, 13.5, 13.7, 13.8, 13.9, 13.11, 13.12**

  - [x] 6.7 Create `flutter_client/lib/features/home/bloc/home_bloc.dart`
    - Implement events `HomeStarted(viewer)`, `HomeStatusToggled(status)`, `HomeScopeChanged(scope)`, `HomeRetried`, and state with mode, status, scope (default `defaultView`, not persisted), selected set, items (`HomeCardItem`) and failure
    - Inject `CasesRepository` and `PortalRepository`; load with `Future.wait` over `statusesToRequest`, merge and project; for a complainant in `allCases` call only the public list with `limit: 50` and no `country`, then `projectPublicCases`; any failure gives the failure state with no partial list; mode `none` and empty selection make zero calls; the latest toggle or scope change wins; never pass `country` or an owner parameter
    - Ignore `HomeScopeChanged` in mode `none` and when the scope is unchanged; returning to `defaultView` reloads with the kept selection
    - _Requirements: 1.4, 2.1, 3.2, 3.3, 3.4, 3.5, 4.1, 5.2, 5.3, 8.8, 9.6, 9.7, 13.2, 13.3, 13.4, 13.5, 13.7, 13.8, 13.9, 13.12, 13.13, 13.14, 13.17_

  - [ ]* 6.8 Write property test for the scope round trip
    - **Property 13: Scope round trip restores the default view**
    - **Validates: Requirements 13.4, 13.13**

  - [ ]* 6.9 Write bloc tests for `HomeBloc`
    - Cover loading, success, empty, failure, retry, chip toggle call counts, empty selection, mode `none`, partial failure, foreign case dropped, and repository arguments without owner or country
    - Cover the scope switch per mode: default scope, four `GET /cases` calls for staff and reporter, one public call with limit 50 and zero `GET /cases` calls for complainant, failure state, latest selection wins, and a new bloc starts at `defaultView`
    - _Requirements: 5.2, 5.3, 9.5, 9.6, 9.7, 12.1, 12.6, 13.2, 13.3, 13.5, 13.7, 13.8, 13.14, 13.17_

- [x] 7. Add localization
  - [x] 7.1 Add the new Home keys to `app_es.arb` and `app_en.arb` and regenerate localizations
    - Keys: `homeLoading`, `homeEmptyComplainant`, `homeEmptyStaff`, `homeEmptyReporter`, `homeLoadFailed`, `homeRetry`, `homeCarouselLabel`, `homeLikelyMatchCount`, `homeReportSighting`, `homeCardSemantics`, `homeCardSemanticsLikely`, `homeGuideLink`, `homeStatusFilterLabel`, `homeScopeLabel`, `homeScopeDefault`, `homeScopeAll`, `homeEmptyAll`
    - _Requirements: 11.1, 9.2, 9.3, 9.4, 9.5, 13.15, 13.16_

  - [ ]* 7.2 Write a test that both ARB files contain the same Home keys
    - _Requirements: 11.1_

- [x] 8. Build the Home widgets and wire the screen
  - [x] 8.1 Create the Home widgets under `flutter_client/lib/features/home/presentation/`
    - `home_scope_switch.dart`: `SegmentedButton<HomeScope>` with `Key('home-scope-switch')`, segment keys `home-scope-default` and `home-scope-all`, localized labels, semantics and keyboard operation
    - `home_card.dart` (over `HomeCardItem`; read-only public items show only photo, name and status): complete photo with `BoxFit.contain`, fixed width and height `min(width * 0.75, 200)`, name, status label, likely-match chip in staff mode, `Key('home-report-sighting-<id>')` button in reporter mode, semantic label, no overflow at text scale 2.0
    - `home_carousel.dart`: `CaseCarousel<HomeCardItem>` with taps to `AppRoute.caseDetail` (or `AppRoute.publicCase` for read-only public items) and the report button to `AppRoute.sightingNew`
    - `home_status_chips.dart`: four `FilterChip`s with selected semantics and keyboard operation
    - `home_skeleton.dart`: skeleton with the carousel height
    - _Requirements: 2.2, 2.3, 2.4, 3.1, 3.2, 3.6, 3.7, 3.8, 4.3, 4.4, 4.5, 8.3, 8.6, 8.7, 9.1, 11.2, 11.3, 11.4, 11.5, 11.6, 13.1, 13.10, 13.11, 13.16, 14.1, 14.2, 14.3_

  - [x] 8.2 Update `HomeScreen` and its route builder wiring
    - Provide `HomeBloc` with the existing `CasesRepository` as `CaseListBloc` is provided in `route_builders.dart` and with the existing `PortalRepository`, and start it with the viewer
    - Show the scope switch above the carousel for every mode except `none`; hide the status chips in `allCases`; show `homeEmptyAll` for an empty All cases result
    - Keep the app bar `Key('sign-out')` and the per-group description text; add `Key('home-guide-link')` to `AppRoute.infoGuide`
    - Show `CreateCaseButton` for complainant mode, chips for staff mode, and the skeleton, per-mode empty message, error with `Key('home-retry')`, or carousel by state
    - Do not use `CountryFilter`
    - _Requirements: 2.5, 2.6, 8.8, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 10.1, 10.2, 10.3, 10.4, 10.5, 13.1, 13.6, 13.14, 13.15_

  - [ ]* 8.3 Write widget tests per Home mode
    - Complainant: status label, tap to case detail, New case visible for a verified viewer and hidden otherwise
    - Staff: four chips with two selected, indicator for count above zero and absent for zero or missing, toggle reloads
    - Reporter: report button navigates to the sighting route, card tap navigates to detail
    - All modes: guide link, sign-out, no `CountryFilter`, skeleton, empty message, error and retry, semantics, keyboard focus, text scale 2.0
    - _Requirements: 2.4, 2.5, 2.6, 3.1, 3.2, 3.6, 3.7, 4.3, 4.4, 4.5, 8.8, 9.1, 9.2, 9.3, 9.4, 9.5, 10.1, 10.3, 11.2, 11.4, 11.5, 11.6, 12.2_

  - [ ]* 8.4 Write widget tests for the scope switch
    - The switch is visible for every mode except `none`, with ES and EN labels, selected semantics and keyboard activation
    - Staff and reporter in All cases show cases of all four statuses; staff chips are hidden in All cases
    - A Denunciante in All cases sees public cards with no owner action, no likely-match indicator, and a tap navigates to `/cases/public/{id}`
    - _Requirements: 12.7, 13.1, 13.6, 13.10, 13.11, 13.16_

- [x] 9. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation
- Property tests validate universal correctness properties; Dart properties use `glados` and Node properties use `fast-check`, each with at least 100 iterations and the tag `Feature: home-profile-carousel, Property N`
- The `cases` Lambda must be redeployed by patching its zip with the changed files via `update-function-code`; it also needs `TABLE_SIGHTINGS` and `dynamodb:Query` on the sightings table index `caseId-createdAt-index`. Without them the Home still works but shows no likely-match indicator

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["1.2", "1.3", "1.4", "2.1"] },
    { "id": 2, "tasks": ["2.2"] },
    { "id": 3, "tasks": ["3"] },
    { "id": 4, "tasks": ["4.1", "4.4", "5.1", "7.1"] },
    { "id": 5, "tasks": ["4.2", "4.3", "4.5", "5.2", "5.3", "5.4", "6.1", "7.2"] },
    { "id": 6, "tasks": ["6.2", "6.3", "6.4", "6.5", "6.6", "6.7"] },
    { "id": 7, "tasks": ["6.8", "6.9", "8.1"] },
    { "id": 8, "tasks": ["8.2"] },
    { "id": 9, "tasks": ["8.3", "8.4"] },
    { "id": 10, "tasks": ["9"] }
  ]
}
```
