# Implementation Plan: Missing Persons Carousel Home

## Overview

Implementation language: Dart (Flutter), in `flutter_client/`, as used in the design. The plan first simplifies `PortalBloc` and the wiring, then updates localization, builds the `CarouselView` widgets, rewires `PortalPage`, and finally replaces the old tests. Property tests use `glados`, already a dev dependency.

## Tasks

- [x] 1. Simplify PortalBloc
  - [x] 1.1 Remove location and limit handling from `bloc/portal_bloc.dart`
    - Delete the `PortalLimitChanged` and `PortalLocationResolved` events and the `location` constructor parameter
    - Remove `limit` and `hasDistance` from every state; keep `PortalOpened` and `PortalRefreshed`
    - On open and refresh, emit `PortalLoading` and call `repository.fetch(lat: null, lon: null, limit: 50)`, then emit `PortalEmpty`, `PortalLoaded(cases)` or `PortalError`
    - _Requirements: 3.1, 3.2, 3.3, 3.8, 5.4_

  - [x] 1.2 Write unit tests for PortalBloc
    - Assert the repository is called with `limit` 50 and no `lat`/`lon` on open and on refresh
    - Cover the empty result, the failure state, and a retry after failure
    - _Requirements: 3.1, 3.2, 3.8, 10.4_

- [x] 2. Update dependency wiring
  - In `app_wiring/route_builders.dart`, build `PortalBloc(repository: deps.portal)` in every Portal route and stop passing `locationProvider`
  - Keep `AppDependencies.locationProvider` unchanged
  - _Requirements: 3.2, 3.3_

- [x] 3. Update localization files
  - Change `portalTitle` in `app_es.arb` and `app_en.arb` to wording that does not refer to proximity
  - Rewrite `infoHowItWorksPortalBody` in both files to describe newest-first ordering without distance
  - Search the repo, then remove `portalLimitLabel` and `portalNoLocationNote` if nothing references them once the page is updated (finish this removal after task 5.1)
  - Regenerate the localization classes
  - _Requirements: 5.5, 7.1, 7.2, 7.6, 7.7_

- [x] 4. Build the carousel widgets in `presentation/portal_widgets.dart`
  - [x] 4.1 Implement `PortalCarouselItem`
    - Show `CasePhoto` with the no-photo placeholder, full name, age, last seen date in local time, last seen address and the localized status label
    - Reuse `CaseFacts` with `showDistance: false`
    - Wrap in `Semantics(label: fullName, button: true)` and keep the layout free of overflow at the Shrink_Extent and text scale up to 1.5
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 8.2, 9.3_

  - [x] 4.2 Implement `PortalCarouselView`
    - Build a horizontal `CarouselView` (`Key('portal-carousel')`) with one `PortalCarouselItem` per case, in API order, and `onTap` calling `onSelect(cases[i])`
    - Use `LayoutBuilder` and `Breakpoint` for extents: below 600 px, `itemExtent` is about 85% of the width and `shrinkExtent` is about 60% of `itemExtent`. At 600 px or more, show at least two items and use a `shrinkExtent` of about 70%
    - Set `shrinkExtent = itemExtent` when `reduceMotion(context)` is true
    - Use a fixed height, a `Semantics` container labeled `portalCarouselLabel`, mouse-drag and wheel scrolling on web, and no auto-advance
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 4.1, 4.3, 8.1, 8.3, 8.4, 8.5, 9.1, 9.2, 9.3, 9.4_

  - [x] 4.3 Write property test for item count
    - **Property 1: Carousel item count matches the returned case list**
    - **Validates: Requirements 3.5**

  - [x] 4.4 Write property test for order preservation
    - **Property 2: Carousel order preserves API order**
    - **Validates: Requirements 4.1, 4.4**

  - [x] 4.5 Write property test for item content
    - **Property 3: Carousel_Item renders every present fact**
    - **Validates: Requirements 2.3, 2.4, 2.5, 2.6, 2.7**

  - [x] 4.6 Write property test for navigation target
    - **Property 4: Selecting an item navigates to that item's own detail path**
    - **Validates: Requirements 6.1**

  - [x] 4.7 Write property test for semantic label
    - **Property 5: Carousel_Item semantic label matches the case's full name**
    - **Validates: Requirements 8.2**

  - [x] 4.8 Write property test for overflow
    - **Property 6: No layout overflow across text scale and content length**
    - **Validates: Requirements 2.8, 9.3**

- [x] 5. Rewire the Portal screens
  - [x] 5.1 Update `presentation/portal_page.dart`
    - Remove the `portal-limit` selector and label, `portalLimitOptions`, the `portal-refresh` button, the `RefreshIndicator` and `_refresh()`, and the no-location note
    - Render `PortalCarouselView(cases: state.cases, onSelect: ...)` in the loaded state, navigating to `/cases/public/{caseId}`
    - Keep the skeleton for loading, the empty message, the failure message with a retry button that dispatches `PortalRefreshed`, the login and register buttons gated on session, and the Guide_Link
    - _Requirements: 1.7, 3.4, 3.5, 3.6, 3.7, 3.8, 5.1, 5.2, 5.3, 5.6, 6.1, 7.1, 7.3, 7.4, 7.5, 7.6_

  - [x] 5.2 Remove obsolete widgets and fix the detail page
    - Delete `PortalCarousel` and `PortalCaseCard` from `portal_widgets.dart`
    - In `PortalCaseDetailPage`, pass `showDistance: false` instead of reading `hasDistance`
    - Keep the load-on-direct-open behavior, the not-available message, the "Report a sighting" action and the back link
    - _Requirements: 1.7, 6.2, 6.3, 6.4, 6.5_

- [x] 6. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 7. Update the test suite
  - [x] 7.1 Remove obsolete tests
    - In `test/features/portal/portal_widget_test.dart` and `portal_test.dart`, remove or replace tests for `portal-limit`, `portal-refresh`, pull-to-refresh, the rotating `PortalCarousel`, and the `PortalCaseCard` grid
    - Fix any test that builds `PortalBloc` with `location`
    - _Requirements: 10.1_

  - [x] 7.2 Write widget tests for Home_Page states
    - Cover loading skeleton, empty message, failure with retry, and absence of the limit selector, refresh button, pull-to-refresh and distance note
    - Cover a `CarouselView` with one item per case
    - Cover login and register visibility with and without a session, and the Guide_Link
    - _Requirements: 3.4, 3.6, 3.7, 3.8, 5.1, 5.2, 5.3, 7.3, 7.4, 7.5, 7.6, 10.2, 10.6_

  - [x] 7.3 Write navigation and detail tests
    - Selecting an item navigates to `/cases/public/{caseId}`
    - The detail shows the case without a second repository call, loads when opened directly, and shows the not-available message for an unknown id
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 10.3_

  - [x] 7.4 Write accessibility and responsive tests
    - Cover the container label, Enter and Space activation of a focused item, reduced motion giving equal extents, no auto-advance, wide and narrow viewports, and resize without errors
    - _Requirements: 8.1, 8.3, 8.4, 8.5, 9.1, 9.2, 9.4_

- [x] 8. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Property tests use `glados` with at least 100 iterations, each in its own file
- Unit tests validate specific examples and edge cases

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "3"] },
    { "id": 1, "tasks": ["1.2", "2", "4.1"] },
    { "id": 2, "tasks": ["4.2"] },
    { "id": 3, "tasks": ["4.3", "4.4", "4.5", "4.6", "4.7", "4.8", "5.1"] },
    { "id": 4, "tasks": ["5.2"] },
    { "id": 5, "tasks": ["6"] },
    { "id": 6, "tasks": ["7.1"] },
    { "id": 7, "tasks": ["7.2", "7.3", "7.4"] },
    { "id": 8, "tasks": ["8"] }
  ]
}
```
