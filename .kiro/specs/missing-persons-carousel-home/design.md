# Design Document

## Overview

This design replaces the Portal Home_Page's manual list (limit selector, refresh button, pull-to-refresh, rotating single-card `PortalCarousel`, and `PortalCaseCard` grid) with a single Flutter `CarouselView` that loads every Active_Case automatically and keeps it ordered exactly as the Public_Cases_API returns it (newest first, since the request carries no `lat`/`lon`).

The change is scoped to the `portal` feature folder (`flutter_client/lib/features/portal/`) and touches:

- `bloc/portal_bloc.dart` — drop location resolution and the limit event; always request `limit: 50` without `lat`/`lon`.
- `data/location_provider.dart` / its wiring in `app_dependencies.dart` and `route_builders.dart` — the Portal no longer needs a `LocationProvider`.
- `presentation/portal_page.dart` — remove the limit selector, refresh button, `RefreshIndicator`; render the new carousel.
- `presentation/portal_widgets.dart` — add a `PortalCarouselView` widget built on `CarouselView`, and a `PortalCarouselItem` (photo + facts) used inside it; remove `PortalCarousel` and `PortalCaseCard` (or keep `PortalCaseCard`'s internals folded into the new item widget, since `CaseFacts`/`CasePhoto` are reused).
- `lib/l10n/app_es.arb`, `app_en.arb` — update `portalTitle`, `infoHowItWorksPortalBody`; drop `portalLimitLabel` and `portalNoLocationNote` once unused.

No backend change is required: `GET /public/cases` already supports `limit` up to 50 and already orders by `createdAt` descending when `lat`/`lon` are absent (Requirement 4.2 is existing API behavior, out of scope for client code changes).

## Architecture

```mermaid
flowchart TD
    subgraph Presentation
        PP[PortalPage] --> PCV[PortalCarouselView]
        PCV --> PCI[PortalCarouselItem]
        PP --> PCD[PortalCaseDetailPage]
    end
    subgraph State
        PB[PortalBloc]
    end
    subgraph Data
        PR[PortalRepository]
    end
    PP -- reads/dispatches --> PB
    PB -- fetch(limit: 50) --> PR
    PR -- GET /public/cases?limit=50 --> API[(Public_Cases_API)]
    PCI -- onSelect(case) --> PP
    PP -- context.go('/cases/public/:id') --> PCD
    PCD -- reads cases from --> PB
```

Key architectural decisions:

1. **No location dependency in the Portal flow.** `PortalBloc` currently takes a `LocationProvider` to decide whether to request `lat`/`lon` and to compute `hasDistance`. Both the location resolution and the `hasDistance`/distance-rendering branch are removed from the Portal's code path. `LocationProvider` stays in the codebase (it may be used elsewhere), but `PortalBloc`'s constructor no longer takes it, and `route_builders.dart`/tests stop wiring it into the Portal's `PortalBloc`. This is a deliberate simplification driven directly by Requirement 3.2–3.3, not a speculative refactor.
2. **Bloc keeps the loaded list for the detail page.** Requirement 6.2–6.3 require the detail page to reuse the already-loaded list. `PortalBloc` keeps `PortalLoaded.cases`; the only state-shape change is removing `limit` and `hasDistance` from every state, since there is no longer a user-settable limit or a distance flag.
3. **`CarouselView` over a custom scroller.** The Flutter `CarouselView` (Material 3) widget directly provides the Item_Extent/Shrink_Extent smooth-resize behavior (Requirement 1), horizontal mouse-drag and scroll-wheel support on web, and built-in semantics/keyboard focus handling (Requirement 8), so no custom gesture or animation code is needed. Reference: [`CarouselView` class — Flutter API docs](https://api.flutter.dev/flutter/material/CarouselView-class.html).
4. **Responsive extents via `LayoutBuilder`.** `PortalCarouselView` wraps the `CarouselView` in a `LayoutBuilder` and derives `itemExtent`/`shrinkExtent` from the available width using the existing `Breakpoint` helper (`core/layout/breakpoints.dart`), satisfying Requirement 9.1–9.2 without introducing a second breakpoint system.
5. **Reduced motion.** `CarouselView` always performs its own size-interpolation animation while scrolling; there is no public flag to disable that interpolation. To satisfy Requirement 8.4, when `reduceMotion(context)` is true the design sets `itemExtent == shrinkExtent`, which makes every item the same size, so there is no size *transition* to animate (the widget still scrolls, but nothing changes size). This is the only mechanism `CarouselView` exposes for this behavior.

## Components and Interfaces

### `PortalBloc` (modified)

```dart
sealed class PortalEvent { }
class PortalOpened extends PortalEvent { const PortalOpened(); }
class PortalRefreshed extends PortalEvent { const PortalRefreshed(); } // kept: used by the retry button (Req 3.8, 5.6)

sealed class PortalState { }
class PortalInitial extends PortalState { }
class PortalLoading extends PortalState { }
class PortalLoaded extends PortalState { final List<PublicCase> cases; }
class PortalEmpty extends PortalState { }
class PortalError extends PortalState { final Failure failure; }

class PortalBloc extends Bloc<PortalEvent, PortalState> {
  PortalBloc({required PortalRepository repository});
  // on PortalOpened/PortalRefreshed: emit PortalLoading, then
  // repository.fetch(lat: null, lon: null, limit: 50), then
  // emit PortalEmpty / PortalLoaded / PortalError.
}
```

- `PortalLimitChanged` and `PortalLocationResolved` events are deleted (Requirement 5.4).
- `limit` and `hasDistance` fields are deleted from every state (Requirement 5.1, 2.*: distance is no longer part of the Carousel_Item per the requirements' glossary — age/last-seen/address/status remain, distance does not).
- The constructor drops the `location` parameter; `PortalRepository.fetch` is still called with `lat`/`lon` as named optional parameters (signature unchanged) but the bloc always passes `null` for both.

### `PortalRepository` (unchanged)

`fetch({double? lat, double? lon, required int limit})` is reused as-is; the bloc is the only caller and now always passes `lat: null, lon: null, limit: 50`.

### `PortalCarouselView` (new, replaces `PortalCarousel`)

```dart
class PortalCarouselView extends StatelessWidget {
  const PortalCarouselView({super.key, required this.cases, required this.onSelect});
  final List<PublicCase> cases;
  final ValueChanged<PublicCase> onSelect;
}
```

- Renders a `CarouselView` (`key: Key('portal-carousel')`) with one child per entry of `cases`, in the same order (Requirement 4.1/4.4).
- Computes `itemExtent`/`shrinkExtent` from `LayoutBuilder`'s `maxWidth` using the existing `Breakpoint.of(width)`:
  - width `< 600`: `itemExtent` ≈ 85% of the available width (one item plus a peek of the next), `shrinkExtent` ≈ 60% of `itemExtent`.
  - width `>= 600`: `itemExtent` sized so at least two items fit (`maxWidth / 2` minus spacing), `shrinkExtent` ≈ 70% of `itemExtent`.
  - When `reduceMotion(context)` is true, `shrinkExtent = itemExtent` (see Architecture decision 5).
- `scrollDirection: Axis.horizontal` (default), `onTap: (i) => onSelect(cases[i])`.
- Sets `Semantics(label: l10n.portalCarouselLabel)` as the container wrapper (Requirement 8.1); `CarouselView` already makes each child focusable and activatable with Enter/Space because its items are wrapped in `InkWell`-like tap targets registered with the focus traversal — the design additionally wraps each item in a `Semantics(label: fullName, button: true)` (Requirement 8.2) and a `FocusableActionDetector`/`Focus` + `onKeyEvent` is not required beyond what `CarouselView`'s own `onTap` + Material focus/activation already provides, since `InkWell`-based taps already respond to Enter/Space when focused; this is verified with a widget test rather than new custom key-handling code.

### `PortalCarouselItem` (new, internal to `portal_widgets.dart`)

```dart
class PortalCarouselItem extends StatelessWidget {
  const PortalCarouselItem({super.key, required this.item});
  final PublicCase item;
}
```

- Column: `CasePhoto(photoUrl: item.photoUrl)` (unchanged widget, already handles the placeholder — Requirement 2.1/2.2) + a trimmed `CaseFacts`-equivalent that renders full name, age (if present), last-seen date in local time (if present, via existing `formatLocalTime`), last-seen address (if present), and the localized status chip (Requirement 2.3–2.7). The `showDistance` branch of `CaseFacts` is not used here (distance is no longer part of the Carousel_Item); the design reuses `CaseFacts` with `showDistance: false` rather than forking it, since `CaseFacts` already treats `showDistance` as optional-off.
- Laid out so the facts column scrolls internally (`SingleChildScrollView` or a `Flexible`/`Expanded` + `FittedBox` is avoided — instead the column uses `mainAxisSize: MainAxisSize.min` inside a fixed-height parent and the text widgets use `Expanded`/`Flexible` with `TextOverflow.ellipsis` for the facts that are a single line) so that content fits and does not overflow at text scale factors 1.0–1.5 at the Shrink_Extent (Requirement 2.8, 9.3).

### `PortalPage` (modified)

- Removes `_Header`'s refresh `IconButton` (`portal-refresh`), the limit `Row`/`DropdownButton` (`portal-limit` + `portalLimitLabel` text), and the `portalLimitOptions` list (now dead and deleted from `portal_page.dart`).
- Removes the `RefreshIndicator` wrapper and `_refresh()` method (Requirement 5.3); pull-to-refresh is gone, but the error state's retry button still dispatches `PortalRefreshed` (Requirement 5.6, 3.8).
- Removes the `!state.hasDistance` note (`portalNoLocationNote`) above the carousel (Requirement 7.6).
- `_Loaded` renders `PortalCarouselView(cases: state.cases, onSelect: onOpen)` instead of `PortalCarousel` + the `Wrap` of `PortalCaseCard`s (Requirement 1.7).
- `_Header` keeps the title, and the login/register buttons gated on `hasSession` (Requirement 7.3–7.4), and the existing `_GuideLink` (Requirement 7.5) is untouched.

### `PortalCaseDetailPage` (unchanged)

No code change: it already reads the case from `PortalBloc`'s `PortalLoaded.cases` list and already shows the not-available message with a back link when the id is absent (Requirement 6.2–6.5). The only indirect effect is that `PortalLoaded` no longer carries `hasDistance`, so the `showDistance: (state as PortalLoaded).hasDistance` argument passed to `CaseFacts` becomes `showDistance: false`.

### `portal_navigation.dart` (unchanged)

`reportSightingLocation` is untouched (Requirement 6.5).

### Dependency wiring (modified)

- `app_wiring/route_builders.dart`: `PortalBloc(repository: deps.portal, location: deps.locationProvider)` → `PortalBloc(repository: deps.portal)` in both places that build a Portal route.
- `app_wiring/app_dependencies.dart`: `AppDependencies.locationProvider` stays (other features may still use it; the requirements only say the Home_Page itself must not request the browser location — Requirement 3.3), but it is no longer threaded into the Portal's `PortalBloc`.

### Localization (`app_es.arb` / `app_en.arb`)

- `portalTitle`: changes from "Missing persons near you" / "Personas desaparecidas cerca de ti" to wording with no proximity reference, e.g. EN "Missing persons" / ES "Personas desaparecidas" (Requirement 7.1).
- `infoHowItWorksPortalBody`: rewritten to describe newest-first ordering without distance, in both languages (Requirement 7.7).
- `portalLimitLabel`: removed once `portal_page.dart` no longer references it (Requirement 5.5).
- `portalNoLocationNote`: removed once `portal_page.dart` no longer references it (Requirement 7.6 implies it is dead code, and the requirements document explicitly lists it among texts that need not survive — confirmed by Requirement 7.6's "SHALL NOT show" wording, which concerns the UI, so the ARB key is removed only if nothing else references it; a repo-wide search is run during implementation to confirm no other screen uses `portalNoLocationNote` before deleting the key).
- `portalCarouselLabel`, `portalStatusActivo`/etc., `portalAgeYears`, `portalLastSeenOn`, `portalLastSeenAt`, `portalNoPhoto`, `portalEmpty`, `portalCaseNotAvailable`, `portalBackToPortal` are all reused unchanged.

## Data Models

No new persisted or wire data model is introduced. The existing `PublicCase` (`lib/core/models/case_models.dart`) is reused as-is:

```dart
class PublicCase extends Equatable {
  final String caseId;
  final String fullName;
  final int? age;
  final String? photoUrl;
  final DateTime? lastSeenAt;
  final String? lastSeenAddress;
  final String? status;
  final String? gender;
  final double? distanceKm; // no longer populated by the Portal's request (lat/lon are always null)
}
```

`distanceKm` remains on the model (it is still used by other callers of the public-cases shape, e.g. if `lat`/`lon` were ever sent elsewhere), but the Portal's own request never sends `lat`/`lon`, so the API will not return a distance for these Portal-sourced items.

`PortalBloc`'s state shape changes from:

```dart
class PortalLoaded extends PortalState {
  final List<PublicCase> cases;
  final bool hasDistance;
  // + limit from PortalState
}
```

to:

```dart
class PortalLoaded extends PortalState {
  final List<PublicCase> cases;
}
```

`PortalState.limit` (the base class field) is deleted; `PortalInitial`, `PortalLoading`, `PortalEmpty`, `PortalError` drop the `limit`/`hasDistance` fields they previously carried.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system—essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Carousel item count matches the returned case list

For any list of Active_Cases returned by the Public_Cases_API (including the empty list, handled by the Empty state rather than the carousel), the number of Carousel_Items rendered by the Carousel_View equals the number of cases in the list.

**Validates: Requirements 3.5**

### Property 2: Carousel order preserves API order

For all lists of Active_Cases returned by the Public_Cases_API, the position of each Active_Case in the Carousel_View equals its position in the returned list.

**Validates: Requirements 4.1, 4.4**

### Property 3: Carousel_Item renders every present fact

For any Active_Case, the rendered Carousel_Item contains the case's full name and localized status label, and additionally contains the age when the case has an age, the last-seen date (formatted in local time) when the case has a last-seen date, and the last-seen address when the case has one.

**Validates: Requirements 2.3, 2.4, 2.5, 2.6, 2.7**

### Property 4: Selecting an item navigates to that item's own detail path

For any Active_Case present in the Carousel_View, selecting its Carousel_Item navigates to `/cases/public/{caseId}` using that same case's `caseId`.

**Validates: Requirements 6.1**

### Property 5: Carousel_Item semantic label matches the case's full name

For any Active_Case rendered as a Carousel_Item, the item's semantic label equals the case's full name.

**Validates: Requirements 8.2**

### Property 6: No layout overflow across text scale and content length

For any Active_Case (including one with the longest realistic combination of name, address, and last-seen text) and any text scale factor between 1.0 and 1.5, rendering the Carousel_Item at the Shrink_Extent width does not throw a layout overflow error.

**Validates: Requirements 2.8, 9.3**

## Error Handling

- **Network/API failure (`Failure` thrown by `PortalRepository.fetch`)**: `PortalBloc` catches `Failure` and unknown exceptions exactly as it does today, emitting `PortalError(failure: ...)`; `PortalPage` renders the existing `_ErrorBox` with the failure message and a retry `FilledButton` that dispatches `PortalRefreshed` (Requirement 3.7, 3.8, 5.6). No behavior change versus the current implementation other than removing the now-unused `limit` field from the emitted state.
- **Empty result**: `PortalBloc` emits `PortalEmpty` when `cases.isEmpty`; `PortalPage` renders the localized `portalEmpty` text with key `portal-empty` (Requirement 3.6), unchanged from today.
- **Requested case missing from the loaded list** (direct deep link to a stale or invalid `caseId`): `PortalCaseDetailPage` already falls through to the `portal-detail-missing` branch, showing `portalCaseNotAvailable` and a back link to `/` (Requirement 6.4); no change needed.
- **Image load failure for a Carousel_Item's photo**: `CasePhoto`'s existing `errorBuilder` already swaps to the placeholder (Requirement 2.2); reused unchanged.
- **Reduced-motion / non-pointer input**: handled structurally (Architecture decision 5), not as an error path.
- **Resize while the Carousel_View is mounted**: `LayoutBuilder` recomputes `itemExtent`/`shrinkExtent` on every build, so a resize simply triggers a rebuild with new extents; `CarouselView` is designed to rebuild with a changed `itemExtent` (Requirement 9.4) without throwing, so no special handling is added beyond passing the recomputed values.

## Testing Strategy

**Why PBT applies here**: the Carousel_Item rendering, item-count/order mapping, and selection-to-navigation mapping are pure functions of a `List<PublicCase>` (and, for Property 6, of a case plus a text-scale factor) with no external I/O, so property-based testing is appropriate for the properties above. The `glados` package (already a dev dependency, used today in `test/core/util/carousel_index_property_test.dart`) is reused rather than introducing a new PBT library.

**Unit / widget / integration tests** (concrete examples, edge cases, and interaction flows — not exhaustively re-run with randomized input):

- `PortalBloc`: request carries `limit: 50` and no `lat`/`lon` on `PortalOpened` and on `PortalRefreshed` (Requirement 3.1–3.3, 10.4); empty result emits `PortalEmpty`; repository failure emits `PortalError`; `PortalRefreshed` re-requests after a failure (Requirement 3.8).
- `PortalPage` widget tests: loading state shows `SkeletonList` in place of the carousel (Requirement 3.4); `portal-limit`, `portalLimitLabel`, and `portal-refresh` are absent; `RefreshIndicator`/pull-to-refresh is absent; the failure state's retry button is present and dispatches `PortalRefreshed`; login/register buttons show only without a session and hide with one (Requirement 7.3–7.4, reusing the existing test pattern); the Guide_Link is present; the "distances are not shown" note is absent (Requirement 7.6).
- `PortalCarouselView` widget test: renders a `CarouselView` with one `PortalCarouselItem` per case for a fixed example list (Requirement 10.2); the first item is positioned at the start when the carousel first appears (Requirement 4.3).
- Navigation widget test: selecting a Carousel_Item navigates to `/cases/public/{caseId}` for a fixed example case (Requirement 10.3); this complements Property 4, which generalizes the same check across many cases.
- `PortalCaseDetailPage`: selecting from the carousel shows the case without an extra repository call (mock call-count assertion, Requirement 6.2); opening the detail route directly with an empty bloc state triggers a load and then shows the case (Requirement 6.3); report-sighting action and back link remain present (Requirement 6.5).
- Accessibility widget tests: the Carousel_View's `Semantics` label equals `portalCarouselLabel` (Requirement 8.1); activating a focused item with Enter or Space navigates to its detail (Requirement 8.3); reduced motion yields `itemExtent == shrinkExtent` so no size transition occurs (Requirement 8.4); no automatic index advance occurs without user input over an elapsed duration (Requirement 8.5).
- Responsive widget tests: at width < 600 the computed `itemExtent` leaves part of a second item visible; at width >= 600 the computed sizing shows at least two items at once (Requirement 9.1–9.2); resizing the test surface rebuilds without a thrown layout error (Requirement 9.4).
- Removed/replaced tests: delete or replace the existing `portal-limit`, `portal-refresh`, pull-to-refresh, `PortalCarousel` rotation/hover/reduced-motion, and `PortalCaseCard` grid tests in `test/features/portal/portal_widget_test.dart` and `test/features/portal/portal_test.dart` (Requirement 10.1).

**Property-based tests** (`glados`, minimum 100 iterations each, tagged with the feature name and property number per test):

- **Feature: missing-persons-carousel-home, Property 1: Carousel item count matches the returned case list** — generate random-length lists of randomly generated `PublicCase` values (varying `caseId`, `fullName`, optional `age`/`photoUrl`/`lastSeenAt`/`lastSeenAddress`/`status`) and assert `find.byType(PortalCarouselItem)` (or the `CarouselView.children` length) equals the generated list's length. Uses `ExploreConfig(numRuns: 100)` or higher, following the pattern in `carousel_index_property_test.dart`.
- **Feature: missing-persons-carousel-home, Property 2: Carousel order preserves API order** — generate random-length lists of `PublicCase` with distinct `caseId`s and assert the `caseId` of the Carousel_Item at index `i` equals the `caseId` of the generated list's element `i`, for every `i`.
- **Feature: missing-persons-carousel-home, Property 3: Carousel_Item renders every present fact** — generate a `PublicCase` with each optional field independently present or absent (age, last-seen date, last-seen address) and assert the rendered item's text contains the full name, the status label, and exactly the optional facts that are non-null.
- **Feature: missing-persons-carousel-home, Property 4: Selecting an item navigates to that item's own detail path** — generate a random-length list of `PublicCase` with distinct `caseId`s and a random index to tap; assert the navigation target is `/cases/public/{caseId}` of the case at that index.
- **Feature: missing-persons-carousel-home, Property 5: Carousel_Item semantic label matches the case's full name** — generate a `PublicCase` with a randomized non-empty `fullName` string and assert `Semantics` data for the item's finder has that exact label.
- **Feature: missing-persons-carousel-home, Property 6: No layout overflow across text scale and content length** — generate a `PublicCase` with randomized-length `fullName`/`lastSeenAddress` strings (including long strings) and a text scale factor in `[1.0, 1.5]`, pump the `PortalCarouselItem` constrained to the Shrink_Extent width, and assert no overflow exception/`FlutterError` is recorded by the test binding.

Both approaches are complementary: the unit/widget tests pin down concrete states (loading/empty/error, specific keys, specific interactions and specific removed controls), and the property tests cover the much larger space of possible case data, list lengths, and ordering/content/text-scale combinations without hand-writing one example per case.
