# Implementation Plan: Follow-up Sighting Detail Panel

## Overview

Implementation language: Dart (Flutter). All paths are relative to `flutter_client/`. The plan builds bottom-up: the pure `isVideoMedia` helper, the `SelectionCleared` bloc event, localization keys, then the `SightingDetailPanel` widget (facts, reporter, contact, media), and finally wiring into `CaseMapView` and `CaseMapSection`. Property tests use `glados`, bloc tests use `bloc_test`, mocks use `mocktail` (all already dev dependencies).

## Tasks

- [x] 1. Add media-kind helper
  - [x] 1.1 Create `lib/core/util/media_kind.dart` with `isVideoMedia(String url)`
    - Match `.mp4`, `.mov`, `.webm`, `.m4v`, `.avi` on the URI path, ignoring case and query string
    - _Requirements: 7.3, 7.5, 7.6_

  - [x] 1.2 Write property test for `isVideoMedia`
    - **Property 15: Media classification by extension**
    - **Validates: Requirements 7.3, 7.5, 7.6**

- [x] 2. Add `SelectionCleared` bloc event
  - [x] 2.1 Add `SelectionCleared` event and handler in `case_map_bloc.dart`
    - Handler emits `selectedId: null` and `selectionSource: SelectionSource.none`
    - _Requirements: 1.5, 3.5, 10.3_

  - [x] 2.2 Write property test for closing actions
    - **Property 3: Closing actions clear the selection**
    - **Validates: Requirements 1.5, 3.5, 10.3**

  - [x] 2.3 Write property tests for selection behavior
    - **Property 1: Panel shows the selected sighting regardless of selection source**
    - **Property 2: Panel visibility mirrors selection membership**
    - **Property 4: Replacing the selection shows only the new sighting**
    - **Property 20: Selection round trip leaves map state unchanged except camera**
    - Implement each as its own test case
    - **Validates: Requirements 1.1, 1.2, 1.3, 1.4, 1.6, 3.2, 10.1, 10.4, 10.6**

- [x] 3. Add localization keys and dependencies
  - [x] 3.1 Add the new `sightingDetail*` and `sightingsNoDescription` keys to `l10n/app_en.arb` and `l10n/app_es.arb`
    - Include placeholders `index` and `total` for photo/video labels; regenerate localizations
    - _Requirements: 9.1_

  - [x] 3.2 Add `url_launcher` to `pubspec.yaml` for opening videos
    - Resolves the open decision in the design: videos open via external launch
    - _Requirements: 7.5_

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 5. Build `SightingDetailPanel`
  - [x] 5.1 Create `lib/features/case_map/presentation/sighting_detail_panel.dart` with the panel shell and sighting facts section
    - `SightingDetailPanel({sighting, onClose})`, title as live region, close `IconButton` (min 44x44, focusable)
    - Facts: `timeDisplay` with UTC tooltip, full description or "no description", `sightingScoreText`, likely-match badge, coordinates with 5 decimals, optional address
    - Extract small pure text helpers so they are directly testable
    - Use theme tokens; wrap long text; no horizontal overflow at 320 px
    - _Requirements: 4.1, 4.2, 4.3, 4.4, 4.5, 4.6, 4.7, 9.2, 9.3, 9.6, 9.7, 9.8_

  - [x] 5.2 Write property tests for facts section
    - **Property 5: Sighting time display matches the shared time helper**
    - **Property 6: Description is shown in full, with an empty-description fallback**
    - **Property 7: Match score text matches the shared score helper**
    - **Property 8: Likely-match badge reflects the flag**
    - **Property 9: Coordinates are shown with five decimal places**
    - **Property 10: Address is shown only when non-empty**
    - Implement each as its own test case
    - **Validates: Requirements 4.1, 4.2, 4.3, 4.4, 4.5, 4.6, 4.7**

  - [x] 5.3 Implement the reporter section
    - Name or "name not provided"; Report_Date with its own label, locale formatting, UTC tooltip, or "report date not available"
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6_

  - [x] 5.4 Write property tests for reporter section
    - **Property 11: Reporter name is shown or a fallback is shown**
    - **Property 12: Report date is formatted or a fallback is shown**
    - **Validates: Requirements 5.2, 5.3, 5.4, 5.5, 5.6**

  - [x] 5.5 Implement the contact information section
    - `SelectableText` for phone and email, copy buttons (min 44x44) using `Clipboard.setData` and `showFeedbackSnackBar`, fallback text when both empty; suppress clipboard errors without confirmation
    - Use an injectable copy callback for testing
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7, 8.4_

  - [x] 5.6 Write property tests for contact section
    - **Property 13: Contact fields are shown or a fallback is shown**
    - **Property 14: Copy control copies the exact field value**
    - **Validates: Requirements 6.2, 6.3, 6.4, 6.5, 6.6**

  - [x] 5.7 Implement the media section
    - Filter items with non-empty url, keep API order; photo thumbnails with `errorBuilder` broken-image icon; enlarged photo `Dialog` with close control; video item with icon and open control via `url_launcher`; status label via `sightingMediaStatusText`; semantic label "Photo/Video i of n"; empty-state text
    - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 7.7, 7.8, 7.9, 7.10_

  - [x] 5.8 Write property tests for media section
    - **Property 16: Media list is shown in order, filtered by non-empty url, with an empty-state fallback**
    - **Property 17: Media status label matches the shared status helper**
    - **Property 18: Media semantic label includes position and total**
    - **Validates: Requirements 7.2, 7.8, 7.9, 7.10**

  - [x] 5.9 Write property test for overflow
    - **Property 19: No horizontal overflow across viewport widths and long content**
    - **Validates: Requirements 9.6**

  - [x] 5.10 Write widget tests for panel behavior
    - Section containers always present (5.1, 6.1, 7.1), photo tap opens dialog (7.4), broken image fallback (7.7), 44x44 targets (9.3), keyboard focus (9.8), Spanish and English builds (9.1), light and dark themes (9.7)
    - _Requirements: 5.1, 6.1, 6.7, 7.1, 7.4, 7.7, 9.1, 9.3, 9.7, 9.8_

- [x] 6. Wire the panel into the case map
  - [x] 6.1 Update `CaseMapView` popup close handler
    - Closing the Sighting popup also dispatches `SelectionCleared`; Last_Seen card close stays local-only
    - _Requirements: 3.3, 3.5, 10.3_

  - [x] 6.2 Update `_Ready` in `case_map_section.dart`
    - Add `_SelectedSightingPanel` wrapper that resolves the selected `Sighting` from `visible` (null-safe) and dispatches `SelectionCleared` on close
    - Wide layout: map column becomes `[CaseMapView, panel?]`; narrow layout: `[map, panel?, list]`
    - Reserve no space when nothing is selected; keep map height; scroll panel into view in narrow layout; skip animation under reduced motion, otherwise animate at most 300 ms
    - _Requirements: 1.1, 1.2, 1.3, 1.5, 1.6, 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 3.1, 3.2, 3.4, 8.1, 8.2, 8.3, 9.4, 9.5, 10.1, 10.2, 10.4, 10.5_

  - [x] 6.3 Write widget and bloc tests for wiring
    - Layout placement wide and narrow, map height unchanged, popup and panel shown together, popup dismiss clears selection, Last_Seen card unchanged, non-staff viewer sees no panel, reduced-motion on and off
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 3.1, 3.2, 3.3, 3.5, 8.1, 9.4, 9.5_

- [x] 7. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation
- Property tests validate universal correctness properties
- Unit and widget tests validate specific examples and layout behavior

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "2.1", "3.1", "3.2"] },
    { "id": 1, "tasks": ["1.2", "2.2", "2.3"] },
    { "id": 2, "tasks": ["4"] },
    { "id": 3, "tasks": ["5.1"] },
    { "id": 4, "tasks": ["5.2", "5.3"] },
    { "id": 5, "tasks": ["5.4", "5.5"] },
    { "id": 6, "tasks": ["5.6", "5.7"] },
    { "id": 7, "tasks": ["5.8", "5.9", "5.10"] },
    { "id": 8, "tasks": ["6.1"] },
    { "id": 9, "tasks": ["6.2"] },
    { "id": 10, "tasks": ["6.3"] },
    { "id": 11, "tasks": ["7"] }
  ]
}
```
