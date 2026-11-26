# Design Document: Home Profile Carousel

## Overview

The authenticated Home (`flutter_client/lib/features/auth/presentation/home_screen.dart`) shows only a text line per Profile_Group. This design adds a carousel of cases whose content and actions depend on a single Home_Mode derived from the viewer's groups.

Main decisions:

1. **One carousel implementation.** The auto-advance, pause rules, fixed photo width and extents now in `PortalCarouselView` move into a generic `CaseCarousel<T>` in `lib/core/widgets/case_carousel.dart`. `PortalCarouselView` becomes a thin wrapper, so existing Portal tests and behavior stay unchanged. The Home uses the same widget.
2. **Mode precedence mirrors the server.** `GET /cases` gives all cases to Administrador, Policia and Reportador, and own cases to everyone else. The Client uses the order staff > reporter > complainant > none. The server stays authoritative; the Client only adds a defensive ownership filter.
3. **Backend additions to `GET /cases`.** Each item gains a presigned `mainPhotoUrl`. Administrador and Policia callers also get `sightingCount` and `likelyMatchCount` per item.
4. **Cheap sighting summary.** One bounded DynamoDB query per listed case on the Sightings_Index, run in parallel, only for staff callers. The cost analysis is in the Backend section.
5. **Scope switch.** A `SegmentedButton` selects `HomeScope.defaultView` or `HomeScope.allCases`. The scope lives only in `HomeState` (not persisted). It changes the request plan but never the Home_Mode, so mode precedence is unaffected.
6. **Privacy by projection.** A Denunciante in All_Cases_View reads only `GET /public/cases` (the existing public projection) and the items are mapped into a read-only `HomeCardItem` that carries no owner, contact or medical data.
7. **Pure logic separated from widgets.** Mode selection, status projection, merging and ownership filtering are pure Dart functions, so they are covered by property tests.

Research notes (from the existing code base): `GET /cases/{caseId}` already builds `mainPhotoUrl` with `presignGet(media.mainPhotoKey)`; `lambdas/sightings/index.js` already queries `caseId-createdAt-index` newest first and stores a boolean `likelyMatch` per sighting (threshold 80 in `lambdas/shared/match.js`); `GET /cases` accepts one `status` per call, so multi-status views need several calls. `CasesRepository.list({status, limit})` already wraps the route.

## Architecture

```mermaid
flowchart TD
    A[HomeScreen] --> B[homeModeFor groups]
    A --> C[HomeBloc]
    C --> D[CasesRepository.list]
    D --> E[GET /cases]
    E --> F[cases Lambda]
    F --> G[(cases table)]
    F --> H[(sightings table, staff only)]
    F --> I[presignGet]
    A --> J[HomeCarousel]
    J --> K[CaseCarousel generic]
    L[PortalCarouselView] --> K
    J --> M[HomeCard]
```

```mermaid
stateDiagram-v2
    [*] --> loading : HomeStarted
    loading --> loaded : all requests succeed
    loading --> failure : any request fails
    loaded --> loading : HomeStatusToggled (staff)
    failure --> loading : HomeRetried
    loaded --> loading : HomeRetried
```

Request plan per mode:

| Home_Mode | Requests | Client-side projection |
|---|---|---|
| complainant | one `GET /cases?limit=20` | keep only `ownerSub == viewer.sub` |
| staff | one `GET /cases?status=S&limit=20` per selected status S | none (server filters) |
| reporter | `GET /cases?status=ACTIVO` and `GET /cases?status=EN_INVESTIGACION`, limit 20 | keep only the two open statuses |
| none | no request | none |

The Home limit is the constant `homeCaseLimit = 20`. Results of several calls are merged by `createdAt` descending and are not truncated again, because each call is already bounded.

Request plan when `HomeScope.allCases` is selected (Home_Mode is not changed by the scope):

| Home_Mode | Requests | Client-side projection |
|---|---|---|
| staff | `GET /cases?status=S&limit=20` for each of the four statuses; all four chips shown as selected | none |
| reporter | `GET /cases?status=S&limit=20` for each of the four statuses | none (all statuses kept) |
| complainant | one `GET /public/cases?limit=50` through `PortalRepository`, no `country` | keep status `ACTIVO` or `EN_INVESTIGACION`, keep server order, map to read-only `HomeCardItem` |
| none | no request, and the switch is hidden | none |

Mode precedence: `homeModeFor` is unchanged and does not read the scope. The scope only selects between two plans inside the same mode. Property 2 (the client requests all cases only when the server grants them) still holds, because the complainant All_Cases_View uses the public route, not `GET /cases`.

## Components and Interfaces

### Backend: `lambdas/cases/index.js` and `lambdas/shared/caseList.js`

New pure helpers in `lambdas/shared/caseList.js` (unit-testable without AWS):

```js
// 'all' for Administrador, Policia, Reportador; 'own' otherwise (mirrors the existing ownOnly rule).
listScope(user) -> 'all' | 'own'

// Adds mainPhotoUrl to each item; never throws.
attachPhotoUrls(items, presign) -> Promise<Item[]>
//   item.mainPhotoUrl = key ? await presign(key) : null; on presign error: null

// Counts over an already bounded list of sightings (projection of likelyMatch only).
summarizeSightings(sightings) -> { sightingCount, likelyMatchCount }

// Adds sightingCount and likelyMatchCount; on a fetch error the item is returned unchanged.
attachSightingSummaries(items, fetchSightings) -> Promise<Item[]>
```

Changes in the `GET /cases` handler, after `items.slice(0, limit)`:

```js
items = await attachPhotoUrls(items, (k) => presignGet(k));
if (isStaff(user)) items = await attachSightingSummaries(items, fetchRecentSightings);
```

`fetchRecentSightings(caseId)` runs:

```js
QueryCommand({
  TableName: T.sightings, IndexName: 'caseId-createdAt-index',
  KeyConditionExpression: 'caseId = :c', ExpressionAttributeValues: { ':c': caseId },
  ProjectionExpression: 'likelyMatch', ScanIndexForward: false, Limit: SIGHTING_SCAN_BOUND /* 20 */,
})
```

Ownership: the existing `ownOnly` computation is replaced by `listScope(user) === 'own'`, with the same query on `ownerSub-createdAt-index`. The handler ignores any client-supplied owner parameter, because only `limit` and `status` are read from the query string.

#### Cost trade-off for the sighting summary

| Option | Reads per Home load | Write change | Freshness | Decision |
|---|---|---|---|---|
| A. One bounded query per listed case (chosen) | up to 20 queries per selected status (about 40 with the default chips, 80 with all four) | none | exact within the bound | Chosen |
| B. Separate aggregate endpoint | same number of queries, plus one extra HTTP round trip | none | exact | Rejected: no saving, more client code |
| C. Counters on the case item (`likelyMatchCount` updated by the sightings Lambda) | zero extra reads | sightings Lambda must update the case item; backfill of existing sightings | eventually exact | Possible later optimization |
| D. Scan sightings table | full table read | none | exact | Rejected: cost grows with table size |

Why A: each query uses `Limit: 20` and `ProjectionExpression: 'likelyMatch'`, so it consumes at most one eventually consistent read unit (about 0.5 RCU for items under 4 KB). Forty queries are roughly 20 RCU per Home load, and no table schema or write path changes. The count is a lower bound when `sightingCount` equals the bound (20), and the UI shows the count as is. The existing `GET /cases` list screen also receives the summary for staff; its cost is bounded by `limit <= 100` queries.

Deployment prerequisites (not code): the `cases` Lambda needs `TABLE_SIGHTINGS` in its environment and `dynamodb:Query` permission on the sightings table and `index/caseId-createdAt-index`. If either is missing, every summary fetch fails and items are returned without the summary (Requirement 7.5), so the Home still works. The redeploy patches the `cases` Lambda zip with the changed files (`lambdas/cases/index.js`, `lambdas/shared/caseList.js`, and the copy under `shared/`) using `update-function-code`, as done before.

### Client domain: `lib/core/domain/home_mode.dart`

```dart
enum HomeMode { staff, reporter, complainant, none }

HomeMode homeModeFor(Set<ProfileGroup> groups) {
  if (groups.any((g) => g.isStaff)) return HomeMode.staff;
  if (groups.contains(ProfileGroup.reportador)) return HomeMode.reporter;
  if (groups.contains(ProfileGroup.denunciante)) return HomeMode.complainant;
  return HomeMode.none;
}

/// True when GET /cases returns all cases for these groups (server rule).
bool serverGrantsAllCases(Set<ProfileGroup> groups) =>
    groups.any((g) => g.isStaff || g == ProfileGroup.reportador);
```

`serverGrantsAllCases` exists only as the test oracle for Property 2 and is kept next to `homeModeFor` so both change together.

### Client logic: `lib/features/home/bloc/home_logic.dart`

```dart
const int homeCaseLimit = 20;
const Set<String> homeDefaultStatuses = {'ACTIVO', 'EN_INVESTIGACION'};
const List<String> homeStatusOrder = ['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];

enum HomeScope { defaultView, allCases }

/// Request plan: null = no status filter; empty = no request.
/// allCases: staff and reporter -> all four statuses in homeStatusOrder; complainant -> [] (public route is used instead).
List<String?> statusesToRequest(HomeMode mode, Set<String> selected, {HomeScope scope = HomeScope.defaultView});
bool usesPublicRoute(HomeMode mode, HomeScope scope) => mode == HomeMode.complainant && scope == HomeScope.allCases;
List<CaseRecord> mergeNewestFirst(Iterable<List<CaseRecord>> lists);   // stable, createdAt desc
List<CaseRecord> projectForMode(HomeMode mode, List<CaseRecord> cases, {required String viewerSub, required Set<String> selected, HomeScope scope = HomeScope.defaultView});
List<HomeCardItem> projectPublicCases(List<PublicCase> cases); // open statuses only, server order, read-only
bool showLikelyMatch(int? likelyMatchCount) => (likelyMatchCount ?? 0) > 0;

const int homePublicCaseLimit = 50;
const Set<String> homeOpenStatuses = {'ACTIVO', 'EN_INVESTIGACION'};

/// Common card model. Built from a CaseRecord (own/staff/reporter) or a PublicCase (read-only).
class HomeCardItem extends Equatable {
  final String caseId, fullName;
  final String? status, photoUrl;
  final int? likelyMatchCount;   // null for public items
  final bool isPublicReadOnly;   // true: tap opens AppRoute.publicCase, no owner actions
  factory HomeCardItem.fromRecord(CaseRecord r);
  factory HomeCardItem.fromPublic(PublicCase p); // copies only caseId, fullName, status, photoUrl
}
```

`projectForMode` implements: complainant in defaultView keeps `ownerSub == viewerSub`; staff in defaultView keeps statuses in `selected`; reporter in defaultView keeps `ACTIVO` or `EN_INVESTIGACION`; in allCases staff and reporter keep every case; none returns an empty list. The ownership filter applies only to `CaseRecord` lists from `GET /cases` (defaultView); the public list has no owner field and is limited by construction to the public projection.

### Client bloc: `lib/features/home/bloc/home_bloc.dart`

```dart
sealed class HomeEvent { }
class HomeStarted(Viewer viewer);
class HomeStatusToggled(String status);   // staff and defaultView only; ignored otherwise
class HomeScopeChanged(HomeScope scope);  // ignored in mode none; same scope = no reload
class HomeRetried();

enum HomeStatus { loading, loaded, failure }

class HomeState {
  HomeMode mode; HomeStatus status; Set<String> selected; // starts as homeDefaultStatuses
  HomeScope scope;                // starts as defaultView, never persisted
  List<HomeCardItem> items; Failure? failure;
}
```

`HomeBloc(CasesRepository, PortalRepository)` loads with `Future.wait` over `statusesToRequest`, then `mergeNewestFirst`, `projectForMode` and `HomeCardItem.fromRecord`. When `usesPublicRoute(mode, scope)` is true, it instead calls `PortalRepository` for the public list with `limit: 50` and no country, then `projectPublicCases`. `HomeScopeChanged(allCases)` leaves `selected` unchanged in the state (the chips are not shown, and the staff view uses all four statuses); `HomeScopeChanged(defaultView)` reloads with the kept `selected`. A failure of any request yields `HomeStatus.failure` with an empty list. For mode `none` or an empty selection the bloc emits `loaded` with no cases and calls the repository zero times. Events during a load use `restartable()` semantics (the latest toggle wins), via `bloc_concurrency`'s `restartable()` if already a dependency, otherwise a request token compared before emitting. The repository is provided like `CaseListBloc` in `route_builders.dart`; the Home never passes `country`.

### Client model: `lib/core/models/case_models.dart`

`CaseRecord` gains `int? sightingCount` and `int? likelyMatchCount`, read in `fromJson` from the keys of the same name (non-integer values become null), written by `toJson` only when non-null, and included in `props`. `MediaInfo.mainPhotoUrl` already parses `mainPhotoUrl`, so list items need no other model change.

### Client widgets

- `lib/core/widgets/case_carousel.dart`: `CaseCarousel<T>({required List<T> items, required Widget Function(BuildContext, T, double photoWidth) itemBuilder, required ValueChanged<T> onSelect, required String semanticLabel, Key? carouselKey})`. It contains the logic now in `_PortalCarouselViewState` (timer, `AutoAdvanceController`, hover/focus/drag flags, extents). `portalCarouselExtents`, `kPortalCarouselHeight` and `kPortalAutoAdvanceInterval` stay exported from `portal_widgets.dart` so existing tests compile.
- `PortalCarouselView` calls `CaseCarousel<PublicCase>` with `PortalCarouselItem` and `Key('portal-carousel')`.
- **Card fit (Requirement 14).** The current `PortalCarouselItem` already uses `CasePhoto(fit: BoxFit.contain, height: min(photoWidth * kPortalPhotoAspect, kPortalPhotoMaxHeight))` with `kPortalPhotoMaxHeight = 200`. `CaseCarousel` and `HomeCard` keep that rule (they share the constants from `portal_widgets.dart`), so the facts text below the photo stays inside `kPortalCarouselHeight`. The facts block sits in a `SingleChildScrollView`, so at text scale 1.5 it stays visible in the card and does not overlap the photo.
- `lib/features/home/presentation/home_scope_switch.dart`: `HomeScopeSwitch({scope, onChanged})` using `SegmentedButton<HomeScope>` with `Key('home-scope-switch')`, segment keys `home-scope-default` and `home-scope-all`, `showSelectedIcon: true`, and a `Semantics(label: homeScopeLabel)` wrapper. `SegmentedButton` is keyboard operable by default.
- `lib/features/home/presentation/home_card.dart`: `HomeCard({item, mode, photoWidth})` over `HomeCardItem`. Layout: `CasePhoto(fit: BoxFit.contain, height: min(photoWidth * kPortalPhotoAspect, kPortalPhotoMaxHeight))`, full name, status chip (always shown, required for complainant), a `Chip` with `Icons.star` and `l10n.homeLikelyMatchCount(n)` when `mode == staff && showLikelyMatch(count)`, and a `FilledButton.tonal` `Key('home-report-sighting-<id>')` in reporter mode. When `item.isPublicReadOnly` is true the card shows only photo, name and status, with no indicator and no button. The content sits in a non-scrollable `SingleChildScrollView` like `PortalCarouselItem` to avoid overflow at text scale 2.0.
- `lib/features/home/presentation/home_carousel.dart`: wraps `CaseCarousel<HomeCardItem>`; tap goes to `AppRoute.caseDetail(id)`, or to `AppRoute.publicCase(id)` (`/cases/public/{id}`) when `item.isPublicReadOnly`; the report button goes to `AppRoute.sightingNew(id)` (the viewer has a session, so `reportSightingLocation(hasSession: true, ...)` returns the same location).
- `lib/features/home/presentation/home_status_chips.dart`: four `FilterChip`s `Key('home-chip-<STATUS>')` with `selected` state; each is wrapped so Semantics reports selected state.
- `lib/features/home/presentation/home_skeleton.dart`: a box of `kPortalCarouselHeight` with placeholder blocks; `Semantics(label: l10n.homeLoading)`.
- `HomeScreen`: keeps the app bar with `Key('sign-out')`, the per-group description text, and adds a `TextButton.icon` `Key('home-guide-link')` to `AppRoute.infoGuide`. Below: the `HomeScopeSwitch` (hidden for mode `none`); for complainant a `CreateCaseButton` (existing widget, already hidden when `canCreateCase` is false); for staff in defaultView the chips (in allCases the chips are hidden, since no status restriction applies); then the skeleton, empty message, error with `Key('home-retry')`, or the carousel. The Portal `CountryFilter` is not used.

### Localization

New keys in `app_es.arb` and `app_en.arb` (same keys in both): `homeLoading`, `homeEmptyComplainant`, `homeEmptyStaff`, `homeEmptyReporter`, `homeLoadFailed`, `homeRetry`, `homeCarouselLabel`, `homeLikelyMatchCount` (placeholder `count`), `homeReportSighting`, `homeCardSemantics` (placeholders `name`, `status`), `homeCardSemanticsLikely` (placeholders `name`, `status`, `count`), `homeGuideLink`, `homeStatusFilterLabel`, `homeScopeLabel`, `homeScopeDefault`, `homeScopeAll`, `homeEmptyAll`. Existing keys reused: `portalStatus*` via `portalStatusLabel`, `caseFormCreateAction`, `portalReportSighting` text for the button (a new `homeReportSighting` key is added only if the wording differs), `sightingsLikelyMatch`.

## Data Models

`GET /cases` item (additions only; all other fields unchanged):

```json
{
  "caseId": "…", "ownerSub": "…", "status": "ACTIVO", "createdAt": "…",
  "media": { "mainPhotoKey": "cases/…/main/…", "secondaryKeys": [] },
  "mainPhotoUrl": "https://…presigned…" ,
  "sightingCount": 3,
  "likelyMatchCount": 1
}
```

- `mainPhotoUrl`: string or `null`; always present.
- `sightingCount`, `likelyMatchCount`: integers; present only for Administrador or Policia callers and only when the sighting query succeeded.

`GET /public/cases` item (unchanged, existing `PublicCase`): the Home reads only `caseId`, `fullName`, `status` and `photoUrl`. `HomeCardItem.fromPublic` drops every other field, so nothing beyond the public projection reaches the card.

Client `HomeState.scope`: `HomeScope`, initially `defaultView`, kept only in the bloc state.

Client `HomeState.selected`: `Set<String>` of Case_Status values, initially `{'ACTIVO','EN_INVESTIGACION'}`.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Home mode follows the precedence order

*For any* set of Profile_Group values, `homeModeFor` returns `staff` if the set contains Administrador or Policia, otherwise `reporter` if it contains Reportador, otherwise `complainant` if it contains Denunciante, otherwise `none`.

**Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.5**

### Property 2: Client all-cases modes match the server grant

*For any* set of Profile_Group values, `homeModeFor(groups)` is `staff` or `reporter` if and only if the server rule grants all cases to that set (the set contains Administrador, Policia or Reportador). The same predicate is checked in Node against `listScope(user) === 'all'`.

**Validates: Requirements 1.6, 5.1**

### Property 3: Mode projection keeps only allowed statuses

*For any* list of cases, any selected status set and any staff or reporter mode, every case in `projectForMode` has a status in the selected set (staff) or in `{ACTIVO, EN_INVESTIGACION}` (reporter), and every input case with such a status is present in the output.

**Validates: Requirements 3.3, 4.2**

### Property 4: Merge is newest first and preserves cases

*For any* collection of case lists, `mergeNewestFirst` returns a list sorted by `createdAt` descending that contains exactly the cases of all input lists (same multiset of `caseId` values).

**Validates: Requirements 3.5, 4.1**

### Property 5: A complainant never sees another owner's case

*For any* list of cases and any viewer sub, `projectForMode(complainant, …)` returns only cases whose `ownerSub` equals the viewer sub, and keeps their relative order.

**Validates: Requirements 5.3, 5.4**

### Property 6: Likely-match indicator iff count is positive

*For any* nullable integer count, `showLikelyMatch(count)` is true if and only if the count is not null and greater than zero.

**Validates: Requirements 3.6, 3.7, 7.7**

### Property 7: Photo URL attachment

*For any* list of case items and a presigner that may fail for some keys, `attachPhotoUrls` returns items equal to the input plus `mainPhotoUrl`, where `mainPhotoUrl` is non-null exactly when the item has `media.mainPhotoKey` and the presigner succeeded for it, and is null otherwise.

**Validates: Requirements 6.1, 6.2, 6.4, 6.5**

### Property 8: Sighting summary counts

*For any* list of sightings of length at most the Sighting_Scan_Bound with arbitrary `likelyMatch` values, `summarizeSightings` returns `sightingCount` equal to the list length and `likelyMatchCount` equal to the number of sightings whose `likelyMatch` is `true`, and `likelyMatchCount <= sightingCount`.

**Validates: Requirements 7.2, 7.3**

### Property 9: Case record JSON round trip

*For any* valid `CaseRecord`, including a main photo URL and optional summary counts, `CaseRecord.fromJson(record.toJson())` equals the original record.

**Validates: Requirements 6.6**

### Property 10: All-cases request plan

*For any* Home_Mode, selected status set and scope `allCases`, `statusesToRequest` returns all four statuses in `homeStatusOrder` for staff and reporter, returns an empty list for complainant and none, and does not depend on the selected set. `usesPublicRoute` is true if and only if the mode is complainant and the scope is `allCases`.

**Validates: Requirements 13.5, 13.7, 13.8**

### Property 11: Public projection keeps only open cases in server order

*For any* list of public cases, `projectPublicCases` returns exactly the cases with status `ACTIVO` or `EN_INVESTIGACION`, in their original relative order.

**Validates: Requirements 13.9**

### Property 12: Public case mapping is read-only and leaks nothing

*For any* `PublicCase`, `HomeCardItem.fromPublic` returns an item with `isPublicReadOnly` true, a null `likelyMatchCount`, and the same `caseId`, `fullName`, `status` and `photoUrl`; the item carries no other field of the public case.

**Validates: Requirements 5.6, 13.11, 13.12**

### Property 13: Scope round trip restores the default view

*For any* Home_Mode other than none and any selected status set, switching the scope to `allCases` and back to `defaultView` yields the same request plan and the same selected set as before the switch.

**Validates: Requirements 13.4, 13.13**

## Error Handling

| Situation | Behavior |
|---|---|
| Any `GET /cases` call fails (network, 401, 403, 5xx) | `HomeStatus.failure`, empty list, localized message and `Retry`; no partial list |
| Retry | Repeats the load for the current mode and selected statuses |
| Presign fails for one item | Server returns that item with `mainPhotoUrl: null`; client shows the photo placeholder |
| Sighting query fails for one case | Server returns the item without summary; client shows no indicator |
| Photo URL expired or image load error | `CasePhoto` `errorBuilder` shows the placeholder |
| Complainant response contains a foreign case | Dropped by `projectForMode`; never rendered |
| Viewer has no recognized group | Message `authHomeNoGroup`, no request, guide and sign-out still shown |
| All status chips deselected (staff) | Empty message, no request |
| Rapid chip toggles or scope changes | Only the latest request result is applied |
| Any request of the All_Cases_View fails (including the public route) | Same failure state and Retry; no partial list |
| All_Cases_View returns no cases | Message `homeEmptyAll` |
| Public list contains a status other than the open ones | Dropped by `projectPublicCases` |

## Testing Strategy

**Property-based tests (Dart, `glados`, minimum 100 iterations each; Node, `fast-check`, minimum 100 runs).** Each test carries the tag `Feature: home-profile-carousel, Property N: <text>`, and each property is a single test.

- Dart: Properties 1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13 in `flutter_client/test/features/home/` and `test/core/`.
- Node: Properties 2 (the `listScope` half), 7, 8 in `tests/` next to the existing `cases` tests, using a fake presigner and a fake sighting fetcher.

**Unit and widget tests.**

- `HomeBloc` with `bloc_test` and a fake `CasesRepository`: loading, success, empty, failure, retry, chip toggle (call count per status), empty selection (zero calls), mode `none` (zero calls), partial failure (one of two calls throws), foreign case dropped, `country` never passed.
- Widget tests, one per mode: complainant (status label, tap goes to case detail, New case visible for verified and hidden for unverified viewer), staff (four chips with two selected, indicator shown for count 2 and hidden for 0 or missing, toggle triggers a new load), reporter (report button navigates to `/cases/:id/sightings/new`, card tap navigates to detail). All modes: guide link navigates to `/info/guide`, sign-out dispatches `SignedOut`, no `CountryFilter`, skeleton while loading, empty message per mode, error with retry, semantic labels, keyboard focus on chips and buttons, and no overflow at text scale 2.0.
- Scope switch bloc tests: for each mode, default scope is `defaultView`; `HomeScopeChanged(allCases)` makes the expected calls (four `GET /cases` calls for staff and reporter, one public call with `limit: 50` and no country for complainant, and zero `GET /cases` calls for complainant); a failing call gives the failure state; an in-flight load is superseded by the latest scope; the scope is not persisted (a new bloc starts at `defaultView`).
- Scope switch widget tests: the segmented button is visible for every mode except none, has ES and EN labels, selected semantics and keyboard activation; for a Denunciante in All cases the card shows no owner action, no likely-match indicator, and a tap navigates to `/cases/public/{id}`.
- Card fit widget tests (Requirement 14): pump `CaseCarousel` and `PortalCarouselItem` at a viewport width of 1280 and again at text scale 1.5, with the fixed carousel height; assert the facts text is found, its rectangle does not intersect the photo rectangle, and the photo height equals `min(width * 0.75, 200)` with `BoxFit.contain`.
- One `fake_async` widget test confirms that the Home carousel advances every 5 seconds and pauses on hover. The pause rules themselves remain covered by `AutoAdvanceController` tests.
- Existing Portal carousel tests run unchanged after the extraction.
- Localization: a test that the new keys exist in both ARB files.
- Backend: handler tests with a mocked `doc` client for `GET /cases` covering `mainPhotoUrl` presence, summary only for Administrador and Policia, one sighting query per item, extra query parameters ignored for a Denunciante, and error isolation.

PBT is applicable because the core logic (mode selection, projection, merge, counting, JSON mapping) is pure. Widget layout, navigation and AWS wiring are covered by example, widget and integration-style tests instead.
