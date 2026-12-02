# Design Document

## Overview

This feature adds a `SightingDetailPanel` widget to the follow-up screen (`CaseFollowUpScreen` → `CaseMapSection`). The panel renders below the `CaseMapView`/`CaseMapSightingList` area and shows the full detail of the Selected_Sighting: sighting facts, who reported it, contact information, and the uploaded media. It is driven entirely by the existing `CaseMapBloc`/`CaseMapState.selectedId`, the same state that already drives the Summary_Popup (`CaseMapView._popup`) and the selected marks on the marker and the Sighting_List item.

No new network calls, repository methods, or bloc events are needed: `Sighting.reporter` and `Sighting.media` are already loaded by `CaseMapRepository.sightings()` and held in `CaseMapState.sightings`/`visible`. The panel is a pure, stateless rendering of `state.visible.firstWhere((s) => s.sightingId == state.selectedId)`, plus a "close" action that dispatches a new, minimal `SelectionCleared` event to `CaseMapBloc`.

## Architecture

```mermaid
flowchart TB
    subgraph CaseMapSection["_Ready (case_map_section.dart)"]
        direction TB
        Map["CaseMapView<br/>(marker tap → MarkerSelected)"]
        List["CaseMapSightingList<br/>(item tap → ListItemSelected)"]
        Panel["SightingDetailPanel<br/>(close → SelectionCleared)"]
    end
    Bloc[["CaseMapBloc<br/>CaseMapState.selectedId"]]
    Map -- "selectedId" --> Bloc
    List -- "selectedId" --> Bloc
    Bloc -- "selectedId" --> Map
    Bloc -- "selectedId" --> List
    Bloc -- "selectedId" --> Panel
    Panel -- "SelectionCleared" --> Bloc
```

Layout placement (`_Ready` in `case_map_section.dart`):

- **Wide_Layout** (`Breakpoint.mapBesideList == true`): the map column (`flex: 3`) becomes a `Column` of `[CaseMapView, SightingDetailPanel?]`; the Sighting_List stays in its own column (`flex: 2`), unchanged. This satisfies Requirement 2.3 without touching the map's rendered height (Requirement 2.2) or the list's column.
- **Narrow_Layout**: the panel is inserted as a `Column` child between `map` and `list`: `[map, panel?, list]`. This satisfies Requirement 2.4 and keeps today's `[map, list]` order when no sighting is selected.

The panel itself is a new stateless widget, `SightingDetailPanel`, placed in `lib/features/case_map/presentation/sighting_detail_panel.dart`, alongside the other `case_map` presentation widgets it is composed with. It takes a `Sighting` and callbacks; it holds no bloc dependency itself, keeping it trivially testable in isolation (unit/widget tests pass a `Sighting` directly, no `CaseMapBloc` needed).

`_Ready` (or a small new wrapper widget) reads `CaseMapState` with a `BlocBuilder`/`BlocSelector` keyed on `(selectedId, visible)` and resolves the `Sighting?` to pass to `SightingDetailPanel`. When the resolved sighting is `null`, no space is reserved (`SizedBox.shrink()` is omitted from the children list), so the map keeps its full height and position (Requirement 2.2, 2.5): removing/inserting the panel from a `Column`'s children list does not reflow siblings *above* it, so the map and its scroll position above the panel are unaffected.

### Why no additional bloc event for most interactions

- Marker tap → existing `MarkerSelected` (unchanged).
- List item tap → existing `ListItemSelected` (unchanged).
- Popup dismiss → existing popup-close path in `CaseMapView` already only touches `_popupId` (local widget state), **not** `state.selectedId**. Per Requirement 3.5/10.3, dismissing the popup must now also clear the shared selection. This requires changing `CaseMapView`'s popup-close handler (today `setState(() => _popupId = null)`) to also dispatch the new `SelectionCleared` event, so popup-dismiss, panel-close, and (indirectly) marker re-tap-to-deselect all converge on one bloc-level "clear selection" path.
- Filter hides selection → existing `_onFilter` already clears `selectedId` when the selected sighting leaves `visible` (Requirement 1.6, no change needed).
- Reload → existing `_onLoaded` already resets `selectedId` to `null` (Requirement 10.5, no change needed).

### New bloc event: `SelectionCleared`

```dart
class SelectionCleared extends CaseMapEvent {
  const SelectionCleared();
}
```

Handler: `on<SelectionCleared>((e, emit) => emit(state.copyWith(selectedId: null, selectionSource: SelectionSource.none)));`

This is the single clear-selection path used by the panel's close control (Requirement 1.5) and the Summary_Popup's dismiss control (Requirement 3.5), guaranteeing Requirement 10 (selection consistency): list, marker, popup, and panel all react to the same `state.selectedId`.

## Components and Interfaces

### `SightingDetailPanel` (new widget)

```dart
class SightingDetailPanel extends StatelessWidget {
  const SightingDetailPanel({
    super.key,
    required this.sighting,
    required this.onClose,
  });

  final Sighting sighting;
  final VoidCallback onClose;
}
```

Composed of four sections, each a private widget in the same file:

- `_SightingFactsSection` — Requirement 4: time (`timeDisplay`), full description or "no description", Match_Score or "score not available" (reusing `sightingScoreText` from `sighting_list_view.dart`), likely-match badge, coordinates (`toStringAsFixed(5)`), address.
- `_ReporterSection` — Requirement 5: name or "name not provided"; Report_Date (`reportedAt`) with its own localized label, formatted with `timeDisplay`, tooltip = UTC ISO, or "report date not available" if null (defensive; current model field is non-nullable).
- `_ContactInformationSection` — Requirement 6: phone/email as `SelectableText`, each with a copy `IconButton` (min 44×44 via `IconButton`'s default or explicit `ConstrainedBox`) that calls `Clipboard.setData` and `showFeedbackSnackBar` (reusing the existing helper from `core/widgets/app_snack_bar.dart`), or "contact information not available" when both are empty.
- `_ReportMediaSection` — Requirement 7: one `_MediaItem` per `SightingMedia` with non-empty `url`, in list order; photo thumbnail (`Image.network` with `errorBuilder` → broken-image icon) opening an enlarged `Dialog` on tap; video item (icon + open control) when `isVideoMedia(url)`; status label via the existing `sightingMediaStatusText`; semantic label "Photo/Video i of n"; "no photos or videos in this report" when the filtered list is empty.

Title bar: a `Semantics(liveRegion: true, child: Text(...))` showing e.g. "Sighting detail" (localized), plus a close `IconButton` (≥44×44, keyboard-focusable, visible focus ring from the existing theme's `FocusableActionDetector`/`InkWell` focus styling used elsewhere in `case_map_sighting_list.dart`).

### New pure helper: `isVideoMedia`

```dart
/// True when [url]'s path (ignoring query string and letter case) ends with
/// a known video extension (Req 7.6).
bool isVideoMedia(String url) {
  final path = Uri.tryParse(url)?.path ?? url;
  final lower = path.toLowerCase();
  const videoExtensions = ['.mp4', '.mov', '.webm', '.m4v', '.avi'];
  return videoExtensions.any(lower.endsWith);
}
```

Placed in `lib/core/util/marker_text.dart` (next to `truncateDescription`) or a new small `lib/core/util/media_kind.dart` — the design prefers a new file `media_kind.dart` since it is not marker-related, keeping `marker_text.dart` focused on marker/popup text. This is the one genuinely pure, input-sensitive function introduced by this feature, and is the primary property-test target of Requirement 7.

### Changes to existing files

- `case_map_bloc.dart`: add `SelectionCleared` event and its handler (shown above).
- `case_map_view.dart`: popup-close handler and Last_Seen-card-close handler change from local-only `setState` to also call `context.read<CaseMapBloc>().add(const SelectionCleared())` when closing the *Sighting* popup (not the Last_Seen card, which has no `selectedId` concept — only `_lastSeenPopup` local state, left unchanged per Requirement 3.3).
- `case_map_section.dart` (`_Ready`): reorganize the wide/narrow layout to insert `SightingDetailPanel` as described in Architecture, resolving the selected `Sighting` via a new small `_SelectedSightingPanel` wrapper that reads `CaseMapBloc`.
- `l10n/app_en.arb` / `app_es.arb`: add new keys (see Data Models) for panel labels not already present (`sightingsScoreNA`, `sightingsCoordinates`, `sightingsMediaVideoPending`, etc. are already reused as-is).

## Data Models

No changes to `Sighting`, `ReporterInfo`, or `SightingMedia` (`lib/core/models/sighting_models.dart`): all required data (reporter name/email/phone, media url/status, reportedAt, matchScore, likelyMatch, lat/lon, address, description) is already present.

New localization keys (ARB), added to both `app_en.arb` and `app_es.arb`:

| Key | English | Spanish |
|---|---|---|
| `sightingDetailTitle` | "Sighting detail" | "Detalle del reporte" |
| `sightingDetailClose` | "Close detail" | "Cerrar detalle" |
| `sightingsNoDescription` | "No description" | "Sin descripción" |
| `sightingDetailReporterSection` | "Reported by" | "Reportado por" |
| `sightingDetailNameNotProvided` | "Name not provided" | "Nombre no proporcionado" |
| `sightingDetailReportDateLabel` | "Report submitted" | "Reporte enviado" |
| `sightingDetailReportDateNA` | "Report date not available" | "Fecha de reporte no disponible" |
| `sightingDetailContactSection` | "Contact information" | "Información de contacto" |
| `sightingDetailContactNA` | "Contact information not available" | "Información de contacto no disponible" |
| `sightingDetailCopyPhone` | "Copy phone number" | "Copiar número de teléfono" |
| `sightingDetailCopyEmail` | "Copy email" | "Copiar correo electrónico" |
| `sightingDetailCopied` | "Copied to clipboard" | "Copiado al portapapeles" |
| `sightingDetailMediaSection` | "Photos and videos" | "Fotos y videos" |
| `sightingDetailNoMedia` | "No photos or videos in this report" | "No hay fotos ni videos en este reporte" |
| `sightingDetailPhotoLabel` | "Photo {index} of {total}" | "Foto {index} de {total}" |
| `sightingDetailVideoLabel` | "Video {index} of {total}" | "Video {index} de {total}" |
| `sightingDetailOpenVideo` | "Open video" | "Abrir video" |
| `sightingDetailClosePhoto` | "Close photo" | "Cerrar foto" |

Existing keys reused as-is: `sightingsScore`, `sightingsScoreNA`, `sightingsCoordinates`, `sightingsLikelyMatch`, `sightingsMediaVideoPending`, `sightingsMediaNoFace`, `sightingsMediaNoMainPhoto`, `sightingsMediaAnalysisError`, `sightingsMediaStatusOther`.

### `CaseMapState` / `CaseMapEvent` additions

```dart
class SelectionCleared extends CaseMapEvent {
  const SelectionCleared();
}
```

No new fields on `CaseMapState`: the panel is fully derived from existing `selectedId` and `visible`.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system—essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

**Property reflection.** The prework identified several groups of acceptance criteria that reduce to the same underlying property once the implementation is understood:

- Requirements 1.1, 1.2, and 10.1 all state that the panel's displayed content equals the sighting whose id is `state.selectedId`, regardless of whether the selection came from a marker tap or a list tap. Consolidated into **Property 1**.
- Requirement 1.3 (hidden when unselected) and its edge case 1.6 (hidden when the filter removes the selection) both reduce to "panel is shown iff `state.selectedId` is non-null and present in `state.visible`". Consolidated into **Property 2**.
- Requirements 1.5, 3.5, and 10.3 all describe actions (panel close, popup dismiss) that must clear `state.selectedId`; once cleared, Property 2 already guarantees the panel hides. Consolidated into **Property 3** (the clearing action itself).
- Requirements 3.2 and 10.4 both state that the Summary_Popup and the panel show the same sighting while one is selected; both are consequences of both widgets reading the same `state.selectedId`. Consolidated into **Property 4**.
- Requirements 5.2 and 5.3 (name shown vs. "name not provided") are two outcomes of one rendering function over the nullable/empty name domain. Consolidated into **Property 6**.
- Requirements 5.4, 5.5, and 5.6 (report-date label, locale formatting, missing-date fallback) are one rendering function over a nullable `DateTime`. Consolidated into **Property 7**.
- Requirements 6.2, 6.3, and 6.4 (phone shown, email shown, both-missing fallback) are one rendering function over the `(phone, email)` pair. Consolidated into **Property 8**.
- Requirements 6.5 and 6.6 (copy phone, copy email) are the same copy mechanism parameterized by which field is copied. Consolidated into **Property 9**.
- Requirements 7.3, 7.5, and 7.6 (photo classification, video classification, extension matching) are all outcomes of the single `isVideoMedia` classifier. Consolidated into **Property 10**, which is the primary, most input-sensitive property in this feature.
- Requirement 7.9 (empty-media fallback text) is the empty-list edge case of Requirement 7.2's ordering property. Consolidated into **Property 11**.

### Property 1: Panel shows the selected sighting regardless of selection source

*For any* `CaseMapState` with a non-empty `visible` list and *for any* sighting in that list, dispatching either `MarkerSelected(id)` or `ListItemSelected(id)` with that sighting's id SHALL result in the panel receiving exactly that sighting (by `sightingId` and by full field equality).

**Validates: Requirements 1.1, 1.2, 10.1**

### Property 2: Panel visibility mirrors selection membership

*For any* `CaseMapState`, the panel SHALL be shown if and only if `state.selectedId` is non-null and equal to the `sightingId` of some element of `state.visible`; this holds in particular right after a `FilterChanged` event that removes the previously selected sighting from `visible`.

**Validates: Requirements 1.3, 1.6**

### Property 3: Closing actions clear the selection

*For any* `CaseMapState` with a non-null `selectedId`, dispatching `SelectionCleared` (triggered by the panel's close control or the Summary_Popup's dismiss control) SHALL result in a state with `selectedId == null` and `selectionSource == SelectionSource.none`.

**Validates: Requirements 1.5, 3.5, 10.3**

### Property 4: Replacing the selection shows only the new sighting

*For any* `CaseMapState` and *for any* two distinct sightings A and B in `state.visible`, selecting A and then selecting B SHALL leave the panel showing only B's detail (not A's), and the Summary_Popup SHALL show the same sighting B as the panel.

**Validates: Requirements 1.4, 3.2, 10.4**

### Property 5: Sighting time display matches the shared time helper

*For any* `Sighting`, the panel's displayed local time text and tooltip SHALL equal `timeDisplay(sighting.effectiveTime).local` and `.utcIso` respectively.

**Validates: Requirements 4.1**

### Property 6: Description is shown in full, with an empty-description fallback

*For any* description string (including the empty string and strings longer than the marker-popup truncation limit), the panel SHALL display the description text unmodified when non-empty, and SHALL display the localized "no description" text when the description is empty; the panel SHALL never truncate a non-empty description.

**Validates: Requirements 4.2, 4.3**

### Property 7: Match score text matches the shared score helper

*For any* `matchScore` value, including `null`, the panel's displayed score text SHALL equal `sightingScoreText(l, matchScore)`.

**Validates: Requirements 4.4**

### Property 8: Likely-match badge reflects the flag

*For any* boolean `likelyMatch`, the panel SHALL display the likely-match badge if and only if `likelyMatch` is `true`.

**Validates: Requirements 4.5**

### Property 9: Coordinates are shown with five decimal places

*For any* `lat` and `lon` values, the panel's displayed coordinate text SHALL equal `lat.toStringAsFixed(5)` and `lon.toStringAsFixed(5)` formatted through the shared `sightingsCoordinates` message.

**Validates: Requirements 4.6**

### Property 10: Address is shown only when non-empty

*For any* address value, including `null` and the empty string, the panel SHALL display the address text if and only if it is non-null and non-empty, and the displayed text SHALL equal the address value exactly.

**Validates: Requirements 4.7**

### Property 11: Reporter name is shown or a fallback is shown

*For any* reporter `name` value, including `null` and the empty string, the panel SHALL display the name if and only if it is non-null and non-empty, and SHALL display the localized "name not provided" text otherwise.

**Validates: Requirements 5.2, 5.3**

### Property 12: Report date is formatted or a fallback is shown

*For any* nullable `reportedAt` value and *for any* supported locale (Spanish or English), the panel SHALL display, under the report-date label, the locale-correct local time text and UTC-ISO tooltip produced by the shared time-display helper when `reportedAt` is non-null, and SHALL display the localized "report date not available" text when `reportedAt` is null.

**Validates: Requirements 5.4, 5.5, 5.6**

### Property 13: Contact fields are shown or a fallback is shown

*For any* `phone` and `email` string pair, each possibly empty, the panel SHALL display the phone number if and only if it is non-empty, SHALL display the email if and only if it is non-empty, and SHALL display the localized "contact information not available" text if and only if both are empty.

**Validates: Requirements 6.2, 6.3, 6.4**

### Property 14: Copy control copies the exact field value

*For any* non-empty contact field value (phone or email) and *for any* choice of which field's copy control is activated, activating that control SHALL result in exactly that field's value being passed to the clipboard, and SHALL result in the localized confirmation message being shown.

**Validates: Requirements 6.5, 6.6**

### Property 15: Media classification by extension

*For any* URL string, *for any* letter-case variation of a known video extension (`.mp4`, `.mov`, `.webm`, `.m4v`, `.avi`), and *for any* optional query string appended after the extension, `isVideoMedia(url)` SHALL return `true`; for any URL whose path does not end with one of those extensions (ignoring case and query string), `isVideoMedia(url)` SHALL return `false`. The panel SHALL render a media item as a video item when `isVideoMedia` is `true` and as a photo thumbnail otherwise.

**Validates: Requirements 7.3, 7.5, 7.6**

### Property 16: Media list is shown in order, filtered by non-empty url, with an empty-state fallback

*For any* list of `SightingMedia`, the panel SHALL render exactly the sub-list of items with non-empty `url`, in their original relative order, as one rendered item each; when that filtered sub-list is empty, the panel SHALL display the localized "no photos or videos in this report" text instead.

**Validates: Requirements 7.2, 7.9**

### Property 17: Media status label matches the shared status helper

*For any* status string, including the empty string, a known status code, and an unrecognized status code, the label shown next to a media item SHALL equal `sightingMediaStatusText(l, status)` (no label when the helper returns `null`).

**Validates: Requirements 7.8**

### Property 18: Media semantic label includes position and total

*For any* non-empty list of `SightingMedia` with non-empty urls, each rendered item's semantic label SHALL include its 1-based position within the filtered list and the filtered list's total length, matching the localized "Photo/Video i of n" pattern.

**Validates: Requirements 7.10**

### Property 19: No horizontal overflow across viewport widths and long content

*For any* viewport width of 320 logical pixels or more and *for any* long string used as description, email, or address, the panel SHALL render without a horizontal overflow (no `RenderFlex` overflow, no introduced horizontal scrolling), with the long text wrapped onto additional lines instead.

**Validates: Requirements 9.6**

### Property 20: Selection round trip leaves map state unchanged except camera

*For any* `CaseMapState` and *for any* sighting in `state.visible`, selecting that sighting (via `MarkerSelected` or `ListItemSelected`) and then dispatching `SelectionCleared` SHALL result in a state equal to the original state in every field compared by `CaseMapState.props` (which does not include camera/viewport position, since that is owned by `CaseMapView`'s `MapController`, not by `CaseMapState`).

**Validates: Requirements 10.6**

## Error Handling

- **Missing/forbidden sightings data**: unchanged. `CaseMapSection._fetch()` already catches `ForbiddenFailure`/`NotAvailableFailure` and renders the existing not-available `Card` before `CaseMapBloc`/`_Ready` (and therefore the panel) is ever built (Requirement 8.2).
- **Non-staff, non-owner viewer**: unchanged. `CaseMapSection.build()` returns `SizedBox.shrink()` when `!widget.capabilities.showMap`, so the panel never mounts (Requirement 8.1).
- **Selected sighting no longer in `visible`** (filter change or reload mid-selection): the panel-resolution logic (`state.visible.firstWhere(..., orElse: () => null)` equivalent, e.g. via a null-safe lookup) treats a miss as "no sighting selected" and renders nothing; this is consistent with the bloc already clearing `selectedId` in these cases (`_onFilter`, `_onLoaded`), so the panel's own lookup is a defensive fallback, not the primary mechanism.
- **Photo thumbnail fails to load**: `Image.network`'s `errorBuilder` renders a broken-image icon in place of that one thumbnail; sibling media items are unaffected because each `_MediaItem` is rendered and errors independently (Requirement 7.7).
- **Video item activated**: opens the video (e.g. via `url_launcher` or an in-app video dialog, consistent with however the project already handles external links — to confirm against `pubspec.yaml`/existing usages before implementation; not currently used elsewhere in `lib/`, so the simplest option consistent with Requirement 7.5 is an external launch via `url_launcher` if added as a dependency, or a dialog with a `VideoPlayer` if video playback is already supported — **this is an open implementation decision to confirm during task planning**, not a blocking design question since the user-visible contract ("a control that opens the video") is satisfied either way).
- **Clipboard write failure**: `Clipboard.setData` returns a `Future`; on failure the `catch` suppresses the error and does not show the confirmation message, mirroring the existing pattern in `info_page_layout.dart`'s `_share()`.
- **Null/empty fields throughout** (`name`, `address`, `matchScore`, `reportedAt` treated defensively as nullable, `phone`, `email`, empty `media`): every section has an explicit localized fallback string per Requirements 4.3/4.4, 5.3/5.6, 6.4, 7.9, so there is no scenario where a section renders blank or throws.

## Testing Strategy

**Property-based tests** (using `package:glados`, already a dev dependency, ≥100 iterations each, one test per property, tagged with the property number and text):

- Property 1, 2, 3, 4, 20 — generate random `CaseMapState`/`Sighting` lists with `glados` generators (reusing/extending existing generators if present under `test/features/case_map/`), drive the real `CaseMapBloc` with `bloc_test` or direct `add`/`stream` assertions, and assert on `state.selectedId`/`state.visible` plus the pure "panel for this sighting" resolver function.
- Property 5, 6, 7, 8, 9, 10, 11, 12, 13, 17, 18 — these are pure rendering/formatting functions extracted as small, directly testable helpers (e.g. `sightingDetailScoreText`, `sightingDetailNameText`, `sightingDetailReportDateText`, `sightingDetailContactText`, `sightingDetailMediaSemanticLabel`) so each property test calls the helper directly with `glados`-generated inputs rather than needing a full widget pump, keeping iteration cost low.
- Property 15 (`isVideoMedia`) — pure string function, generate random URLs combining a random path, a random-case extension from the known list or a random non-matching extension, and an optional random query string; assert the boolean matches the expected classification.
- Property 16 — generate random `List<SightingMedia>` (including empty-url and empty-list cases) and assert the filtered/ordered result.
- Property 14 — generate random non-empty phone/email strings and a `mocktail`-mocked `Clipboard`/messenger (via a small injectable copy-callback), asserting the mock received exactly the generated value.
- Property 19 — generate random viewport widths in `[320, 1280]` and random long strings (including non-Latin and emoji where feasible) for description/email/address; pump `SightingDetailPanel` inside a `MediaQuery` of that width and assert no `FlutterError` overflow exception is recorded and no horizontal `Scrollable` is introduced by the panel itself.

**Unit/example-based tests**:

- Widget tests for layout placement and non-regression items not suited to PBT: Requirements 2.1–2.6 (panel position below map, map height unchanged, wide/narrow column arrangement, scroll position preserved, scroll-into-view), 3.1/3.3/3.4 (existing popup/marker/Last_Seen behavior unchanged), 5.1/6.1/7.1 (section containers always present), 6.7 (phone/email rendered as `SelectableText`), 7.4 (photo tap opens dialog with close control), 7.7 (broken-image fallback), 8.1/8.2 (non-staff/forbidden viewer sees no panel), 9.1 (both locales build without missing resources), 9.2 (title live region), 9.3 (44×44 touch targets), 9.4/9.5 (reduced-motion on/off), 9.7 (light/dark theme smoke test), 9.8 (keyboard focus and visible focus ring).
- Bloc tests (`bloc_test`) for the new `SelectionCleared` event handler in isolation, and for the changed popup/Last_Seen-card close handlers in `CaseMapView` dispatching it.

**Why PBT is skipped for some criteria**: layout/placement (Requirement 2), accessibility wiring (Requirement 9.1–9.5, 9.7–9.8), and the unchanged popup/marker/Last_Seen/access-control behaviors (Requirements 3.1, 3.3, 3.4, 8.1, 8.2, 10.2, 10.5) are either static widget-tree arrangements that don't vary meaningfully with input, or non-regression guarantees over already-tested existing code; these are better and more cheaply verified with 1–3 concrete widget-test examples than with iteration.
