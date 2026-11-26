# Design Document

## Overview

This design extends the `missing-persons-carousel-home` Portal feature with a `country` field on cases, a Country_Filter on the Home_Page, Auto_Advance of the Carousel_View, and a complete-photo presentation inside each Carousel_Item. It touches four areas:

- **Backend** (`lambdas/shared/validate.js`, `lambdas/shared/geo.js`, `lambdas/cases/index.js`, `api_gateway/routes.json`): accept, store, update, and expose an optional `country` field on a case; filter `GET /public/cases` by an optional `country` query parameter.
- **Client data/state** (`flutter_client/lib/core/models/case_models.dart`, `.../core/util/query_builders.dart`, `.../features/portal/bloc/portal_bloc.dart`, `.../features/portal/data/portal_repository.dart`): carry `country` through `PublicCase` and `CaseData`; add a Selected_Country to `PortalBloc` and a request parameter to `PortalRepository`.
- **Client presentation** (`.../features/portal/presentation/portal_page.dart`, `portal_widgets.dart`, `.../features/case_form/presentation/case_form_screen.dart`, `.../features/cases/presentation/case_edit_screen.dart`): add the Country_Filter combo box, the Auto_Advance timer with its guardrails on `PortalCarouselView`, the complete-photo presentation on `PortalCarouselItem`/`CasePhoto`, and the country combo box on the Case_Form.
- **Localization and seed data** (`lib/l10n/app_es.arb`, `app_en.arb`, `aux_files/tools/seed-test-cases.js`, `aux_files/tools/translate-test-cases-en.js`): add the new localized strings and update the seeded USA cases to English with `country: "US"`.

The backend already has a vetted ISO 3166-1 alpha-2 validator pattern in `lambdas/shared/siteContent.js` (`ISO_COUNTRY_CODES`, used by the Info_Content_API). This design reuses the same `^[A-Z]{2}$` shape check in `validate.js` but, per the requirements' scope assumption, does **not** import `siteContent.js`'s fixed country set — `Shared_Validation` accepts any syntactically valid Country_Code, it does not maintain its own list.

## Architecture

```mermaid
flowchart TD
    subgraph Client
        CF[Country_Filter] -- CountrySelected --> PB[PortalBloc]
        PB -- fetch(country, limit=50) --> PR[PortalRepository]
        PP[PortalPage] -- reads --> PB
        PP --> PCV[PortalCarouselView]
        PCV -- Auto_Advance_Timer --> PCV
        PCV --> PCI[PortalCarouselItem]
        CFm[Case_Form] -- country combo --> CD[CaseData]
    end
    subgraph Backend
        API["GET /public/cases?country="] --> CL[Cases_Lambda]
        CL --> GEO[geo.js orderPublic/publicProjection]
        CL --> VAL[validate.js validateCase]
        CL --> DB[(DynamoDB belen-star-cases)]
    end
    PR -- HTTP --> API
    CFm -- "POST/PUT /cases {country}" --> CL
```

Key architectural decisions:

1. **Country filtering happens server-side, after status filtering and before `limit`.** `GET /public/cases` already loads all `ACTIVO`/`EN_INVESTIGACION` items via `queryAll` per status (`lambdas/cases/index.js`, route `GET /public/cases`) and hands them to `orderPublic` (`lambdas/shared/geo.js`) for ordering, projection, and the `limit` slice. The design adds a `country` parameter to `orderPublic` that filters the already-status-filtered list before ordering/slicing, satisfying Requirement 2.7 (filter before limit) with a single extra `Array#filter`. This keeps `geo.js` as the single place that owns the public listing projection, consistent with its existing header comment ("Pure geographic helpers and the public listing projection").
2. **Case-insensitive, normalized-at-the-edge.** The handler uppercases the `country` query parameter once, at the `GET /public/cases` route, before calling `orderPublic`. `orderPublic` and `validateCase` therefore only ever see an already-uppercased `Country_Code` or `undefined`. This avoids duplicating the uppercase/regex logic in two places (Requirement 2.3).
3. **`country` is optional and untyped-absent, never defaulted.** Both `validateCase` (create/update) and the public projection treat a missing `country` exactly like today's code treats any other optional field: `optClean`-style absence, no default value written to storage. This directly implements the Legacy_Case behavior in the requirements' scope assumptions and keeps Requirement 7 (backward compatibility) true by construction — no new write path invents a `country` value.
4. **No new DynamoDB index.** `country` filtering happens in application code (`Array#filter`) over the data already fetched by the existing `status-createdAt-index` query, exactly like the existing `PUBLIC_STATUSES` filter in `orderPublic`. The existing access pattern already scans all Active_Cases into memory for ordering by distance or `createdAt`; adding one more in-memory filter has the same cost profile. This satisfies Requirement 7.4/7.5 — no database change is proposed, and consequently no new index is documented.
5. **`PortalBloc` gains a `selectedCountry` concept without changing its event/state shape philosophy.** Mirroring the existing `PortalOpened`/`PortalRefreshed` design, a new `PortalCountrySelected(country)` event is added; `PortalLoaded`/`PortalError`/`PortalEmpty` all gain a `country` field so the UI can render the Country_Filter and the country-aware empty message from one state object, and so a stale response (Requirement 4.10) can be detected by comparing the response's requested country against the bloc's current `_selectedCountry` before emitting.
6. **Auto_Advance is a `Timer.periodic` owned by a `StatefulWidget`, paused by boolean flags, not by cancel/recreate.** `PortalCarouselView` becomes a `StatefulWidget` holding a `CarouselController` (Flutter's `CarouselView` exposes one for programmatic scrolling) and an internal `_AutoAdvanceController` helper (`core/util/auto_advance_controller.dart`, pure Dart, no Flutter imports) that decides, on every timer tick, whether to advance based on `itemCount`, `reduceMotion`, and three pause flags (`hover`, `focus`, `dragging`). Keeping the decision logic in a pure class (parallel to the already-existing pure `core/util/countdown_carousel.dart` helper used by `nextCarouselIndex`) makes Requirement 3.13 testable as a fast, dependency-free property test, consistent with how Requirement 8.8 of the prior spec was tested in `test/core/util/carousel_index_property_test.dart`. `nextCarouselIndex` from `countdown_carousel.dart` is reused unchanged as the index-advance function; the new helper only decides the pause/resume boolean, not the index arithmetic.
7. **Hover/focus/drag detection via existing Flutter primitives.** `MouseRegion.onEnter`/`onExit` for hover (Requirement 3.3), `FocusNode`/`Focus.onFocusChange` wrapping the `CarouselView` for keyboard focus (Requirement 3.4), and `CarouselView` already reports scroll activity through its `ScrollController`-like notifications — the design listens to the underlying `ScrollNotification` (`NotificationListener<ScrollNotification>`) to detect `ScrollStartNotification`/`ScrollEndNotification` as the drag pause/resume signal (Requirement 3.5), since `CarouselView` does not expose a dedicated `onDragStart` callback. Reference: [`CarouselView` class](https://api.flutter.dev/flutter/material/CarouselView-class.html), [`ScrollNotification` class](https://api.flutter.dev/flutter/widgets/ScrollNotification-class.html).
8. **Country list lives in the Client only, not fetched from the backend.** Requirement 7.3's scope assumption fixes this: a `const` list of `(code, nameKey)` pairs in `core/models/countries.dart`, consumed by both the Country_Filter and the Case_Form combo box (Requirement 5.6), each entry's localized name resolved through a generated `AppLocalizations` getter keyed by code (e.g. `l10n.countryName('US')` dispatching to `countryNameUS` style keys, or a `Map<String, String Function(AppLocalizations)>` inside `countries.dart` — the design picks the latter to avoid one ARB key per code times reflection, see Data Models).
9. **Complete-photo presentation reuses `CasePhoto` with a new `fit`/background parameter rather than a new widget.** `CasePhoto` (`portal_widgets.dart`) currently hardcodes `BoxFit.cover`. The design adds a `BoxFit fit = BoxFit.cover` constructor parameter (default preserves current behavior for the detail page, which still wants to fill) and a `backgroundColor` parameter; `PortalCarouselItem` passes `fit: BoxFit.contain, backgroundColor: scheme.surfaceContainerHighest` (the same tone already used by the no-photo placeholder, keeping Requirement 6.5's contrast guarantee uniform whether or not a photo is present).

## Components and Interfaces

### Backend: `lambdas/shared/validate.js` (modified)

```js
const COUNTRY_RE = /^[A-Z]{2}$/;
const isCountryCode = (v) => isStr(v) && COUNTRY_RE.test(v);

function checkCountry(v, path, e) {
  if (absent(v)) return;
  if (!isCountryCode(v)) e.push(`${path} debe ser un código de país de 2 letras mayúsculas (ISO 3166-1 alpha-2)`);
}
```

- `validateCase(b)` gains `checkCountry(body.country, 'country', e)` alongside the existing top-level checks, and the returned object gains `country: isCountryCode(body.country) ? body.country : undefined` (Requirement 1.1, 1.3, 1.4).
- No change to `validateSighting` or `validateStatusChange`.
- `module.exports` additionally exports `isCountryCode` so `lambdas/cases/index.js` can reuse it for the `GET /public/cases` query parameter (Requirement 2.1–2.4), avoiding a second regex definition.

### Backend: `lambdas/shared/geo.js` (modified)

```js
// cases: Case items; ref: {lat, lon} or null; limit: max items; country: Country_Code or undefined.
function orderPublic(cases, ref, limit, country) { /* ... */ }
```

- `publicProjection(c, distanceKm)` adds `if (c.country) item.country = c.country;` right after the existing conditional-field pattern used for `distanceKm` (Requirement 1.7, 1.8, 1.9 unaffected — contact/medical/case-number fields stay excluded).
- `orderPublic` filters `open` by `country` (when provided) immediately after the existing `PUBLIC_STATUSES` filter and before the `ref`/no-`ref` branch, so the country filter always runs before ordering and before the `limit` slice (Requirement 2.7, 2.8 unaffected — ordering rules unchanged).

```js
function orderPublic(cases, ref, limit, country) {
  let open = (cases || []).filter((c) => PUBLIC_STATUSES.includes(c.status));
  if (country) open = open.filter((c) => c.country === country);
  // ...unchanged ordering/projection/limit logic below
}
```

### Backend: `lambdas/cases/index.js` (modified)

- `POST /cases` and `PUT /cases/{caseId}`: no code change beyond what `validateCase` already returns — `data.country` flows into `item`/`merged` the same way every other `validateCase` key does today (object spread), which already satisfies Requirement 1.2, 1.5, 1.6 (an update payload replaces `country` when present and, via `mergeCaseUpdate`'s existing merge-by-spread-of-`v`-then-protected-field-restore pattern, leaves it unset in `merged` when absent from the new `validateCase` output — because `validateCase`'s returned object never has a `country` key if the payload omitted it, `{...v}` simply has no such key, equivalent to "keep unchanged" only when `mergeCaseUpdate` is also told to preserve it; see note below).
- **`mergeCaseUpdate` interaction (Requirement 1.6):** today, `mergeCaseUpdate(stored, validated)` starts from `{...validated}` and then restores a fixed list of protected fields (`caseId`, `ownerSub`, `status`, `createdAt`, `media`, `publishResults`, `updatedAt`) from `stored`. `country` is **not** one of those protected fields, and it must not become one — Requirement 1.5 requires a *present* `country` in the update payload to replace the stored value, which the default spread already does. For Requirement 1.6 ("no `country` in the payload keeps the stored value unchanged"), `PUT /cases/{caseId}`'s handler is changed to pass `country: body.country ?? item.country` into `validateCase`'s input *before* validation is too narrow (validation would then reject an invalid incoming value that should have been ignored) — instead, the handler merges `country` after validation, mirroring how `legal.complainantWhatsappVerified` is handled: after `const data = validateCase(parseBody(e))`, when `data.country === undefined`, set `data.country = item.country` before calling `mergeCaseUpdate`. This is a 2-line addition in the `PUT /cases/{caseId}` route only.
- `GET /public/cases`: parse `q.country` the same way `q.status` is already parsed (presence check, then validity check), uppercase it, validate with the shared `isCountryCode`, pass it through to `orderPublic(lists.flat(), ref, limit, country)`.

```js
let country;
if (q.country !== undefined) {
  country = String(q.country).toUpperCase();
  if (!isCountryCode(country)) throw new HttpError(400, 'country inválido', ['country debe ser un código de país de 2 letras (ISO 3166-1 alpha-2)']);
}
```

### Backend: `api_gateway/routes.json` (modified)

- The existing `GET /public/cases` entry gains a `"query": ["lat", "lon", "limit", "country"]` array, matching the style already used by the `GET /public/info-content` entry (`"query": ["country", "lang"]`).

### Client: `core/models/case_models.dart` (modified)

- `PublicCase`: add `final String? country;`, parse via `strOrNull(json['country'])`, include in `toJson()` via `compact({...})` (both already null-tolerant), add to `props`. (Requirement 1.7/1.8 round trip on the client side, Requirement 7.3/7.6.)
- `CaseData`: add `final String? country;`, parsed from `strOrNull(json['country'])` at the top level (not nested — `country` sits alongside `person`/`physical`/etc. in the case payload, matching the backend shape), included in `toJson()`, added to `props`, added to the constructor with a default of `null` for existing call sites that don't pass it to keep `case_edit_screen.dart` compiling without a cascading edit beyond the one place `CaseData(...)` is built there.

### Client: `core/models/countries.dart` (new)

```dart
/// Fixed country list offered by the Country_Filter and the Case_Form
/// (Requirement 4 scope assumption "Country list"). The Cases_Lambda does
/// not own or validate against this list; it only checks the ISO shape.
class CountryOption {
  const CountryOption(this.code, this.nameOf);
  final String code; // ISO 3166-1 alpha-2, e.g. "US"
  final String Function(AppLocalizations) nameOf;
}

const String defaultCountryCode = 'US';

const List<CountryOption> countryOptions = <CountryOption>[
  CountryOption('US', (l10n) => l10n.countryNameUS),
  // ...one entry per code already supported by the Info_Content_API
  // (read from lambdas/shared/siteContent.js's documented contact
  // countries at implementation time) plus any additional codes agreed
  // with the user during task execution.
];

/// Requirement 7.7: a code outside [countryOptions] is shown by its own code.
String countryDisplayName(AppLocalizations l10n, String code) {
  for (final o in countryOptions) {
    if (o.code == code) return o.nameOf(l10n);
  }
  return code;
}
```

### Client: `core/util/query_builders.dart` (modified)

```dart
/// Adds `country` to the Portal query when non-null (Requirement 4.3/4.4).
Map<String, String> buildPortalQuery({
  double? lat,
  double? lon,
  int limit = portalDefaultLimit,
  String? country,
}) {
  final Map<String, String> q = <String, String>{ /* existing limit/lat/lon logic */ };
  if (country != null && country.isNotEmpty) q['country'] = country;
  return q;
}
```

### Client: `features/portal/data/portal_repository.dart` (modified)

```dart
abstract class PortalRepository {
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country});
}
```

- `ApiPortalRepository.fetch` forwards `country` into `buildPortalQuery`. This is a backward-compatible signature change (new named parameter with default-via-nullability), so every existing fake `implements PortalRepository` in the test suite keeps compiling (Requirement 12.3's fallback path also depends on the Client tolerating a backend that ignores `country`: the backend simply returns the unfiltered list, and Requirement 4.13's client-side filter — described below — then still narrows it, which is why that property is required even once the backend ships the real filter).

### Client: `features/portal/bloc/portal_bloc.dart` (modified)

```dart
sealed class PortalEvent { }
class PortalOpened extends PortalEvent { const PortalOpened(); }
class PortalRefreshed extends PortalEvent { const PortalRefreshed(); }
class PortalCountrySelected extends PortalEvent {
  const PortalCountrySelected(this.country);
  final String country;
}

sealed class PortalState {
  final String selectedCountry; // always defaultCountryCode on PortalInitial
}
class PortalInitial extends PortalState { }
class PortalLoading extends PortalState { }
class PortalLoaded extends PortalState { final List<PublicCase> cases; }
class PortalEmpty extends PortalState { }
class PortalError extends PortalState { final Failure failure; }

class PortalBloc extends Bloc<PortalEvent, PortalState> {
  PortalBloc({required PortalRepository repository});
  // PortalOpened/PortalRefreshed -> _load(selectedCountry: state.selectedCountry)
  // PortalCountrySelected(country):
  //   if country == state.selectedCountry -> no-op, no new state (Req 4.6)
  //   else -> emit PortalLoading(selectedCountry: country), then _load(country)
}
```

- `_load` captures the requested country in a local variable before `await`ing `_repo.fetch(...)`; on completion, if `country != state.selectedCountry` (a newer `PortalCountrySelected` arrived meanwhile), the result is discarded without emitting (Requirement 4.10). This mirrors a standard "stale response" guard and needs no new dependency (no debounce library), since the bloc's own `state.selectedCountry` is the single source of truth for "the latest requested country."
- `PortalOpened`'s default `_load` call uses `defaultCountryCode` ('US') the first time (`PortalInitial.selectedCountry == defaultCountryCode`), satisfying Requirement 4.2/4.3/4.12.
- Every state keeps `selectedCountry` so `PortalPage` can render the Country_Filter's current value and the country-aware empty/error messages purely from `state`, without a second provider.

### Client: `features/portal/presentation/portal_widgets.dart` (modified)

- `CasePhoto` gains `BoxFit fit = BoxFit.cover` and `Color? backgroundColor` parameters; the placeholder `Container`'s `color` and the `Image.network`'s wrapping `Container`/`ColoredBox` both use `backgroundColor ?? scheme.surfaceContainerHighest` (Requirement 6.4, 6.6).
- `PortalCarouselItem`: `CasePhoto(photoUrl: item.photoUrl, fit: BoxFit.contain, backgroundColor: scheme.surfaceContainerHighest)`; the photo `Container`/`ColoredBox` is now sized to a fixed width (Requirement 6.2) equal to the carousel's current `itemExtent` (passed down from `PortalCarouselView` as a new `double photoWidth` constructor parameter on `PortalCarouselItem`, since `CarouselView` children do not receive their own extent via `BoxConstraints` reliably at every shrink state — passing it explicitly guarantees Requirement 6.2/6.8 regardless of shrink animation frame).
- `PortalCarouselView` becomes a `StatefulWidget`:

```dart
class PortalCarouselView extends StatefulWidget {
  const PortalCarouselView({
    super.key,
    required this.cases,
    required this.onSelect,
    this.onCountChanged, // test seam, optional
  });
  final List<PublicCase> cases;
  final ValueChanged<PublicCase> onSelect;
}

class _PortalCarouselViewState extends State<PortalCarouselView> {
  late final CarouselController _controller;
  late AutoAdvanceController _auto; // pure helper, core/util/auto_advance_controller.dart
  Timer? _timer;
  bool _hover = false, _focus = false, _dragging = false;

  @override
  void initState() { /* start timer if eligible; see decision 6 */ }
  @override
  void didUpdateWidget(PortalCarouselView old) {
    // Req 3.9: when `cases` identity/content changes (country change reload),
    // jump back to index 0 and restart the interval.
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  // MouseRegion.onEnter/onExit -> _hover; Focus.onFocusChange -> _focus;
  // NotificationListener<ScrollNotification> -> _dragging;
  // any pause-flag change re-evaluates _auto and resets the timer's full
  // interval only when every flag has just turned false (Req 3.6).
}
```

- `core/util/auto_advance_controller.dart` (new, pure Dart):

```dart
/// Pure decision helper for Requirement 3's Auto_Advance guardrails.
/// No Flutter import; testable with plain Dart `test`/property tests.
class AutoAdvanceController {
  const AutoAdvanceController({
    required this.itemCount,
    required this.reduceMotion,
    required this.hovering,
    required this.focused,
    required this.dragging,
  });
  final int itemCount;
  final bool reduceMotion, hovering, focused, dragging;

  /// Requirement 3.1, 3.3-3.5, 3.7, 3.8: false when any guardrail applies.
  bool get shouldAdvance =>
      itemCount >= 2 && !reduceMotion && !hovering && !focused && !dragging;
}
```

- `nextCarouselIndex` (existing, `core/util/countdown_carousel.dart`) is called on every timer tick when `shouldAdvance` is true, exactly as it is already tested (`index stays in [0,n), advances by one mod n per tick, frozen when paused`); the `CarouselView`'s `CarouselController.animateToItem` (or `jumpTo`, chosen so the duration is strictly less than `Auto_Advance_Interval` per Requirement 3.12) scrolls to the new index.

### Client: `features/portal/presentation/portal_page.dart` (modified)

- Adds a `CountryFilter` widget (new, `portal_widgets.dart`) above `PortalCarouselView`/the loading skeleton/the empty and error states, so it stays visible and enabled in every `PortalState` (Requirement 4.1, 4.7):

```dart
class CountryFilter extends StatelessWidget {
  const CountryFilter({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
}
```

  Implemented with `DropdownButtonFormField<String>` (same widget family already used by `case-policeReportStatus` in `case_form_screen.dart`, so keyboard open-on-Enter/Space/arrow and highlighted-item-select-on-Enter come from the existing Flutter/Material implementation, not new code — Requirement 9.2/9.3), labelled with `l10n.portalCountryLabel` both as `InputDecoration.labelText` and via a wrapping `Semantics(label: ...)` (Requirement 9.1), placed before the `PortalCarouselView` in the `ListView`'s children and widget tree so it is reachable by Tab before the carousel (Requirement 9.4); Flutter's `DropdownButtonFormField` already shows Material's standard focus highlight (Requirement 9.5).
- A `Semantics(liveRegion: true, child: Text(l10n.portalCasesShown(count)))` (visually hidden via `ExcludeSemantics`-free but zero-size, or `Semantics.liveRegion` wrapping an off-screen `SizedBox.shrink()` carrying the label) announces the shown-count change whenever `PortalLoaded.cases.length` changes following a country change (Requirement 9.6).
- `PortalOpened`/`PortalRefreshed`/`PortalCountrySelected` dispatch unchanged except the new event on `CountryFilter.onChanged`.
- Empty state message becomes `l10n.portalEmptyForCountry(countryDisplayName(l10n, state.selectedCountry))` (Requirement 4.8); error state's retry button keeps dispatching `PortalRefreshed`, which now also carries the bloc's own remembered `selectedCountry` (Requirement 4.9).
- `PortalCaseDetailPage`: when `PortalBloc`'s state is `PortalInitial`, dispatch `PortalOpened` exactly as today — this already requests `defaultCountryCode` by construction of `PortalBloc`'s default state (Requirement 4.12), no separate code path needed.

### Client: `features/case_form/presentation/case_form_screen.dart` (modified)

- Adds a `country` entry to `_textKeys`-equivalent state: since `country` is a single-select combo rather than a free-text field, it is tracked the same way `_police` (policeReportStatus) already is — a `String _country = defaultCountryCode` field on `_CaseRegistrationViewState`, initialized to `defaultCountryCode` for create (Requirement 5.2) and, in `case_edit_screen.dart`, to `widget.record.data.country ?? defaultCountryCode` for edit (Requirement 5.3, 5.4).
- Renders a `DropdownButtonFormField<String>(key: const Key('case-country'), ...)` next to/near the existing identification fields, using `countryOptions` and `l10n.caseFormCountryLabel` (Requirement 5.1, 5.6).
- On submit, `CaseData(..., country: _country, ...)` is included in the built payload (Requirement 5.5); `case_edit_screen.dart`'s `CaseEditScreen` mirrors the same field and defaulting rule.

### Localization (`app_es.arb` / `app_en.arb`)

New keys (added to both files, same placeholders, Requirement 10.8):

- `portalCountryLabel` (Requirement 4.1, 9.1, 10.1)
- `countryName<CODE>` for every code in `countryOptions` (Requirement 10.2) — e.g. `countryNameUS`
- `portalEmptyForCountry` with a `country` string placeholder (Requirement 4.8, 10.3)
- `portalCasesShown` with a `count` int placeholder (Requirement 9.6, 10.4)
- `caseFormCountryLabel` (Requirement 5.6, 10.5)

## Data Models

```mermaid
erDiagram
    CASE {
        string caseId
        string status
        string country "optional, ISO alpha-2, NEW"
        object person
        object physical
        object disappearance
        object medical
        object legal
        object complainant
        object media
    }
```

- **Stored case (`belen-star-cases` table):** adds one optional top-level scalar attribute, `country`. No schema migration: DynamoDB is schemaless, and Requirement 7.4 forbids a new key/index, so this is purely an application-level addition, consistent with decision 4.
- **Public projection (wire, `GET /public/cases` item):** adds one optional field, `country`, following the same conditional-inclusion pattern already used for `distanceKm` in `publicProjection`.
- **Client `PublicCase`/`CaseData`:** adds one optional `String? country` field each, as detailed in Components and Interfaces.
- **`CountryOption` (Client-only, not persisted):** `{ code, nameOf }`, a compile-time constant list, not a data model instance that flows over the wire.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Country round trip through storage and projection

For any case payload that passes `Shared_Validation` and contains a Country_Code, storing the resulting case object and then reading it through `publicProjection` SHALL yield the same Country_Code.

**Validates: Requirements 1.10**

### Property 2: Country filter invariant

For any list of stored cases (with mixed, missing, or varied-case `country` values and varied statuses) and for any Country_Code X, every item `orderPublic` returns for that X SHALL have `country` equal to X and a status of `ACTIVO` or `EN_INVESTIGACION`.

**Validates: Requirements 2.9**

### Property 3: Country filter is metamorphically no larger than unfiltered

For any list of stored cases and for any Country_Code X, the number of items `orderPublic` returns for `country = X` SHALL be less than or equal to the number of items it returns for the same list with no `country` argument.

**Validates: Requirements 2.10**

### Property 4: Client-side country filter matches and preserves order

For any list of `PublicCase` values with mixed Country_Codes and for any Selected_Country X, the Carousel_Items shown for X SHALL be exactly the items of the list whose `country` equals X, in their original relative order.

**Validates: Requirements 4.13**

### Property 5: Country list round-trips through Shared_Validation

For any Country_Code in the Client's `countryOptions`, a case payload built with that code as `country` SHALL pass `Shared_Validation`'s `country` check.

**Validates: Requirements 5.7**

### Property 6: Auto_Advance index timing and loop

For any item count of two or more and any number of elapsed Auto_Advance_Intervals N with no pause condition active, the index of the first visible Carousel_Item SHALL equal N modulo the item count.

**Validates: Requirements 3.13**

### Reflection on property redundancy

- Property 2 (filter invariant) and Property 3 (metamorphic size relation) are not redundant: Property 2 fixes *which* items are correct for a filtered call in isolation, while Property 3 relates two different calls (filtered vs. unfiltered) against each other; neither implies the other (a filter could return the correct subset-content for `country=X` while still, by a different bug, returning more items than the unfiltered call only if the unfiltered call itself under-counts — an independently useful check against double-counting/duplication bugs introduced by the new filter step).
- Property 4 (Client-side filter) is analogous to Property 2 but exercises a separate implementation (Dart list filtering in the fallback path, Requirement 12.3) against a separate data shape (`PublicCase`, not the stored case item); it is kept distinct because it validates Requirement 4.13 specifically, including the fallback behavior when the backend has not yet deployed the `country` filter.
- Property 1 (storage round trip) is intentionally not merged with Property 2 (filter invariant): Property 1 is about a *single* case's data fidelity through write/read, Property 2 is about *selection* correctness across a *set* of cases; a bug in one would not be caught by the other (e.g., `publicProjection` could project `country` correctly for one case while `orderPublic`'s filter still used the wrong comparison, or vice versa).
- Property 6 (Auto_Advance timing) stands alone — it is the only property about the Auto_Advance feature that is testable without driving the Flutter widget tree event by event (pause/resume guardrails in Requirement 3.3–3.6, 3.9–3.10 vary with discrete widget interactions, not with a wide combinatorial input space, so they are covered by example-based widget tests per Requirement 11.6, not a property).
- No property is written for Requirements 2.1–2.6 (parameter presence/case/400 on invalid `country`) or 1.1–1.6 (field-level accept/reject/replace/keep rules) — these are discrete input/output pairs best covered by the unit tests already called for in Requirement 11.3, not a "for all" statement distinct from Properties 1–3.

## Error Handling

- **`validateCase` invalid `country`:** unchanged error shape — `HttpError(400, 'Validación fallida', e)` with `e` containing a message naming the field `country` (Requirement 1.3), exactly like every other field-level validation error already produced by `validate.js`.
- **`GET /public/cases` invalid `country` query parameter:** follows the existing pattern used for `limit`/`status`/`lat`/`lon` in the same handler — `HttpError(400, 'country inválido', ['country debe ser...'])`, thrown before any DynamoDB query runs (Requirement 2.4).
- **`PUT /cases/{caseId}` with a status that forbids edits:** unchanged (`409`, existing `decideUpdate`); the new 2-line `country`-preservation addition runs after that guard, so it never fires when the case is not editable.
- **Case_Form submit with an unreachable Case_Form_Country combo value:** cannot occur by construction — the combo box only ever offers values from `countryOptions`, and `defaultCountryCode` ('US') is always a member of that list.
- **Client parses a public item with no `country` (Legacy_Case) or with a code outside `countryOptions`:** both are explicitly non-error paths — `strOrNull` leaves `PublicCase.country` as `null` for the first (Requirement 7.3), and `countryDisplayName` falls back to the raw code for the second (Requirement 7.7); neither throws.
- **`PortalRepository.fetch` fails (network/HTTP error) after a country change:** unchanged `Failure`-typed exception path already handled by `PortalBloc._load`'s existing `try`/`on Failure`/`catch` — the only change is that the resulting `PortalError` state also carries `selectedCountry` so the retry button (Requirement 4.9) and the still-visible `CountryFilter` (Requirement 4.7) keep working off that state.
- **Stale response after a rapid country change:** not surfaced as an error — `PortalBloc._load`'s discard-if-stale check (Requirement 4.10) silently drops the response; the UI simply continues showing the loading state (or the previous state) until the response for the *current* `selectedCountry` arrives.

## Testing Strategy

**Backend (Node.js, `node --test`, following the existing `tests/*.test.js` convention and the `fast-check` dependency already in `package.json`):**

- Unit tests for `validateCase`'s `country` handling: valid uppercase code, lowercase code (rejected — the validator does not normalize case, only the query parameter does per decision 2), empty string, too long, numeric, non-string, boundary lengths (1 char, 3 chars) (Requirement 11.3).
- Unit tests for the `GET /public/cases` `country` query parameter: valid uppercase, valid lowercase (accepted after uppercasing), invalid shape (400 naming `country`), absent (unfiltered, Legacy_Cases included) (Requirement 11.3, 2.5).
- Property-based test (`fast-check`, ≥100 runs) for Property 1 (storage/projection round trip) (Requirement 11.2).
- Property-based test (`fast-check`, ≥100 runs) generating sets of cases with mixed/missing/varied-case `country` and asserting Properties 2 and 3 together or as two `fc.assert` calls against the same generator (Requirement 11.1).
- Each property test tagged with a comment: `// Feature: portal-country-filter-autoplay, Property N: <property text>`.

**Client (Flutter, `flutter_client/test`, following the existing `glados`/`fake_async`/`bloc_test` conventions already visible in `test/core/util/carousel_index_property_test.dart`, `test/features/case_form/case_form_flow_test.dart`, and `test/features/portal/*`):**

- Property-based test (`glados`, ≥100 runs) for Property 4 (client-side country filter), parallel in structure to the existing `portal_carousel_order_property_test.dart`.
- Property-based test (`glados`, ≥100 runs) for Property 6 (Auto_Advance index timing/loop), extending the existing `nextCarouselIndex`-based generator in `carousel_index_property_test.dart` or a new `auto_advance_controller_property_test.dart` that exercises `AutoAdvanceController.shouldAdvance` across randomized guardrail-flag combinations plus the existing index-mod-n check.
- Unit/example test for Property 5 (country-list-round-trips-through-validator) is a Client-only structural check (no backend call): assert each `countryOptions` code matches the `^[A-Z]{2}$` shape the backend's `isCountryCode` uses — implemented as a plain Dart `test()` against a Dart-side mirror of the regex, not a cross-language call (Requirement 11.3's "with valid... values" complements this from the backend side).
- Widget tests with `fake_async`/`tester.pump(duration)` for every Auto_Advance guardrail: pause on hover (`MouseRegion`), pause on keyboard focus, pause while dragging (`ScrollNotification`), no advance with `reduceMotion`, restart after pause ends, and no pending `Timer` after `dispose()` (checked via `FakeAsync.flushTimers()` throwing nothing, following the existing pattern in `test/features/auth/inactivity_controller_test.dart`) (Requirement 11.6).
- **Updates/removal of existing "no auto-advance" tests (Requirement 11.7):** `test/features/portal/portal_carousel_a11y_responsive_test.dart`'s `'does not auto-advance over time'` test is replaced with an assertion that the carousel *does* advance after `Auto_Advance_Interval` under default (no-pause, no-reduced-motion) conditions, and a second case asserting it does *not* advance when `reduceMotion` is true. Any other existing test that pumps a multi-second/minute duration and asserts no scroll position change (searched for across `test/features/portal/` and `test/core/util/` at implementation time) is updated the same way.
- `PortalBloc` tests (`bloc_test`-style, matching `test/features/portal/portal_bloc_test.dart`'s existing structure): default `US` request on `PortalOpened`, `PortalCountrySelected` triggers a new request with the new country, selecting the already-selected country produces no new emitted state beyond what is already there (Requirement 4.6 — asserted via `emitsInOrder([])`/no additional state), a stale response (second country's response arrives first vs. second) is discarded, loading/empty/error states each carry `selectedCountry` (Requirement 11.8).
- `CountryFilter` widget tests: localized label as visible+semantic label, default `US` shown, keyboard open-and-select (`sendKeyEvent`), label/value survive a locale change (Requirement 11.9).
- `PortalCarouselItem`/`CasePhoto` widget tests: `BoxFit.contain` is passed to the underlying `Image`, every rendered item reports the same photo width regardless of position (Requirement 11.10).
- `Case_Form` widget test: `US` shown by default on create, selecting a different code and submitting includes `country` in the built `CaseData`/request payload (Requirement 11.11).
- All property-based tests configured for a minimum of 100 iterations (`ExploreConfig(numRuns: 100)` for `glados`, `fc.assert(..., { numRuns: 100 })` for `fast-check`) (Requirement 11.12).

**Seed/translation scripts (`aux_files/tools/`):**

- `translate-test-cases-en.js` is refactored to expose a pure mapping function (e.g. `translateCase(caseItem, dictionary)` returning the updated attributes without performing the `UpdateCommand`) so a Node test can assert Requirement 8.5's idempotence (`translateCase(translateCase(x)) deepEquals translateCase(x)`) without AWS access, satisfying Requirement 11.13. The script's `main`/IIFE wraps this pure function with the existing `ScanCommand`/`UpdateCommand` I/O.
- A unit test (`tests/translate-test-cases.test.js`, matching the existing `tests/*.test.js` convention) exercises the pure mapping function for idempotence and for the "unmatched item is skipped and logged" behavior (Requirement 8.7), using an injectable logger rather than `console.log` directly so the skip can be asserted.
