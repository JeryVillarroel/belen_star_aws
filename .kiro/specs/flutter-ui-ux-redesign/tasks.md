# Implementation Plan: Flutter UI/UX Redesign

## Overview

Presentation-only redesign of `flutter_client` (package `belen_star`, Dart/Flutter). Work proceeds bottom-up: Design_System (tokens, neutral scale, theme), base components, Shell and InfoFooter, Portal and public pages, Case_Map, then the remaining screens, and finally cross-cutting states and responsive checks.

Non-negotiable constraints for every task:
- Do not change `RouteKind`, `routeTemplates`, `decideRedirect`, `navEntriesFor`, blocs/cubits, repositories, models, validators or network clients (`lib/core`, `lib/features/*/bloc`, `lib/features/*/data`).
- Preserve every `Key` used by existing tests, all existing localized strings, routes and Semantics labels. New visible strings are added to both `app_es.arb` and `app_en.arb` with identical key sets.
- Do not change `BrandColors` hex values. Derive all colors from `BrandColors` and the Neutral_Scale.
- No maps on any Public_Page. The Portal keeps the carousel and cards, with the country filter only.
- Existing tests in `flutter_client/test` must keep passing. A test may only be edited when it asserted a visual detail that was replaced; it must still verify the same behavior, with a comment documenting the change (Requirement 1.8).
- Light, dark and system Theme_Mode apply to every Redesigned_Surface (Requirement 19). Outside `lib/core/theme/`, a surface takes colors only from `Theme.of(context)` (`colorScheme`, component themes, `textTheme`) or `AppTokens`; no `Color(...)`, `Colors.*` (except `Colors.transparent`), hex literal or `BrandColors.*`, and no `theme.brightness` branch to choose a color. The only allowed brightness reads are the logo asset (via `AppLogo`) and the tile URL (via `tileUrlFor`). Never cache a theme-derived value in `State` (`initState`, `late final`, `static`) or key a widget by brightness, so a theme switch preserves route and screen state.
- Property-based tests use `glados` (already in `pubspec.yaml`). Requirement 19 adds no new property test; its tests are enumerated widget, unit and static-scan tests, with no golden image comparison.
- All commands run from `flutter_client`.

## Tasks

- [x] 1. Design_System foundation (tokens, neutral scale, theme)
  - [x] 1.1 Create `lib/core/theme/neutral_scale.dart`
    - Derive border, divider and secondary-text colors per brightness with `Color.lerp` / `withValues(alpha:)` over existing `BrandColors` neutrals; no new hex literals
    - Implement `ensureContrast(Color fg, Color bg, {double min = 4.5})` that nudges only the derived tone, never `BrandColors`
    - _Requirements: 3.2, 3.7, 2.4_

  - [x] 1.2 Create `lib/core/theme/app_tokens.dart`
    - `AppTokens extends ThemeExtension<AppTokens>` with spacing scale (4, 8, 12, 16, 24, 32, 48, 64), radius scale (6, 8, 12, 16), hairline border color, text styles (display, title, subtitle, body, label, caption; one sans-serif family, weights 400/500/600) and elevation shadows (opacity at most 12%)
    - Implement `copyWith` and `lerp`; provide light and dark factory constructors built from `BrandColors` and `NeutralScale`
    - Use directional insets (`EdgeInsetsDirectional`) in any exposed padding helpers
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 4.3, 14.10_

  - [x] 1.3 Extend `lib/core/theme/app_theme.dart`
    - Attach `AppTokens` to `AppTheme.light()` and `AppTheme.dark()`; keep existing `ColorScheme` slots and values (additions only)
    - Define `NavigationBarThemeData`, `NavigationRailThemeData`, `NavigationDrawerThemeData` with the same background (`lightSurface` / `darkSurface`), tinted indicator (10% forestGreen light, 20% illuminatedGreen dark), primary-colored selected icon/label and neutral unselected
    - Update `appBarTheme` to surface background, neutral foreground and 1 px bottom border
    - Add card, input decoration, chip, dialog, bottom sheet, snackbar, tooltip, divider, list tile, filled/tonal/outlined/text button themes; focus ring of at least 2 px with 3:1 contrast and hover/focus overlays of 150 ms or less
    - Set `pageTransitionsTheme` using the existing `AppPageTransitionsBuilder` (150 to 300 ms, `easeOutCubic`); honor `Reduced_Motion`
    - Use light/dark logo assets selection unchanged
    - _Requirements: 2.6, 2.7, 3.2, 3.3, 3.4, 3.6, 4.2, 4.8, 4.9, 5.4, 5.8, 5.11, 5.12, 5.13, 5.14, 5.15, 5.18, 5.19, 5.20, 16.1_

  - [x] 1.7 Add brightness-dependent semantic colors and `StatusColors` to `AppTokens`
    - In `lib/core/theme/app_tokens.dart` add `focusRing`, `hoverOverlay`, `controlBorder`, `skeletonBase`, `skeletonHighlight`, `photoBorder`, `photoPlaceholderBackground`, `photoPlaceholderForeground`, `mapOverlaySurface`, `onMapOverlay`, `mapOverlayBorder` and `status` (`StatusColors`)
    - Create `StatusColors` and `StatusStyle` (background, foreground, border) keyed by the existing case-status enum; no new status values
    - Build both brightnesses through one shared constructor with required parameters, so a field cannot be set in one theme and missed in the other; derive values only from `BrandColors` and `NeutralScale`, using `ensureContrast` for derived tones (focus ring 3:1, status text 4.5:1, control border 3:1, skeleton tones 1.5:1 between each other and vs surface)
    - Light: `focusRing` forestGreen, `mapOverlaySurface` lightSurface; dark: `focusRing` goldenAmber or brightGoldenYellow (whichever clears 3:1), `mapOverlaySurface` darkSurface, `photoBorder` one step lighter than the hairline
    - Extend `copyWith` and `lerp` to every new color field
    - Wire `focusRing`, `hoverOverlay` and `controlBorder` into the focus/hover overlays and interactive borders of the button, chip, list tile, input and navigation themes in `lib/core/theme/app_theme.dart`
    - _Requirements: 19.1, 19.3, 19.5, 19.6, 3.2, 3.7, 4.8, 4.9_

  - [x] 1.8 Create `tileUrlFor(Brightness)` in `lib/core/config/`
    - Pure function returning `AppConfig.tileUrlDark` for `Brightness.dark` and `AppConfig.tileUrlLight` otherwise, resolving through the existing `TileConfig` (dark fallback `dark_all`); no change to `TileConfig` or the tile provider
    - _Requirements: 19.8, 19.9, 8.16_

  - [x] 1.9 Write unit tests for `tileUrlFor`
    - Dark returns the dark template, light returns the light template, including the `TileConfig` fallback when no dark define is set
    - _Requirements: 19.8, 19.9_

  - [x] 1.4 Write test that `BrandColors` values are unchanged
    - Assert each constant equals its documented hex literal
    - _Requirements: 3.1, 18.3_

  - [x] 1.5 Extend `test/**/contrast_test.dart` with new color pairs
    - Keep existing pairs (onSurface/surface, onSurface/surfaceContainerHighest, onPrimary/primary, onSecondary/secondary, onError/error) at 4.5:1 in both themes
    - Add active/inactive navigation text and icon pairs, app bar pairs, InfoFooter heading/link pairs, status badge pairs at 4.5:1, and interactive borders at 3:1
    - Add every new Requirement 19 pair, each run for `AppTheme.light()` and `AppTheme.dark()`, compositing translucent tokens over their backdrop first:
      - 4.5:1: body, secondary and caption text on `surface` and `background`; each `status` foreground on its background; `onMapOverlay` on `mapOverlaySurface`; `photoPlaceholderForeground` on `photoPlaceholderBackground`
      - 3:1: `controlBorder` on `surface`; `focusRing` on `surface` and on `mapOverlaySurface`; `hoverOverlay` over `surface` where it is the only hover cue; `photoBorder` on `background`; `mapOverlayBorder` against light (about `lightBackground`) and dark (about `deepNightBlue`) tile colors
        - 1.5:1 (decorative skeleton shimmer, Requirement 19.15): `skeletonHighlight` vs `skeletonBase`, and each of the two tones vs the adjacent `surface`/`background`; document in the test file that the shimmer is decorative and intentionally below 3:1
    - _Requirements: 3.7, 3.8, 5.21, 5.26, 14.1, 18.4, 19.5, 19.6, 19.13, 19.15_

  - [x] 1.6 Write unit tests for theme consistency
    - `AppTheme.light()`/`dark()` expose `AppTokens`; navigation bar, rail and drawer themes share background, indicator, icon and label colors; app bar uses surface background with neutral foreground; `ensureContrast` reaches 4.5:1 without altering `BrandColors`
    - _Requirements: 2.6, 5.11, 5.18, 3.7_

- [x] 2. Base reusable components
  - [x] 2.1 Create `BorderedCard` and `SectionHeader` / `PageHeader` in `lib/core/widgets/`
    - Use `AppTokens` for 1 px border, radius 12, elevation, 16 px minimum inner padding and 24 px section spacing; content width capped at 720 px for continuous text
    - _Requirements: 2.8, 4.1, 4.2, 4.5, 2.9_

  - [x] 2.2 Create `StatusBadge`, `EmptyStateView`, `ErrorStateView` and `AppFormField` in `lib/core/widgets/`
    - `StatusBadge`: colors from `AppTokens.status` (background, foreground, border) plus icon and text per case status (never color only)
    - Skeleton wrappers around `SkeletonBox`/`SkeletonList` pass `skeletonBase`/`skeletonHighlight` from `AppTokens` (no change to `motion.dart`)
    - `EmptyStateView`: icon, title, description, optional action; `ErrorStateView`: `Failure` message plus retry callback; reuse `SkeletonBox`/`SkeletonList` from `motion.dart` unchanged
    - `AppFormField`: wraps `TextFormField`, shows label and error below the field, announces error through a live-region Semantics; keeps caller validators and controllers
    - Touch targets of at least 44 px in compact and 40 px otherwise
    - _Requirements: 2.8, 9.3, 10.8, 13.1, 13.2, 13.3, 14.2, 14.7, 14.9, 19.3, 19.5_

  - [x] 2.4 Create `PhotoFrame` in `lib/core/widgets/photo_frame.dart`
    - `ClipRRect` with radius 12, a 1 px `photoBorder` outline drawn above the image, fixed aspect ratio; photos are never dimmed or recolored
    - Placeholder (no photo or image load error) uses `photoPlaceholderBackground` with an icon (or name initial) in `photoPlaceholderForeground`; preserve the `portal-photo-placeholder` key on the placeholder
    - _Requirements: 19.7, 19.3, 7.1, 7.2_

  - [x] 2.5 Create the shared test helper `test/support/pump_in_themes.dart`
    - `pumpInTheme(tester, child, {mode, size, textScale, platform, providers})`: `MaterialApp` with `AppTheme.light()`/`dark()`, localizations, sized `MediaQuery`, required blocs; settles after pumping
    - `testInBothThemes(name, build, {...})`: registers one `testWidgets` per `ThemeCase` (light, dark), asserting `tester.takeException()` is null and that no `RenderFlex` overflow was reported
    - `renderedColors(tester)`: collects resolved colors from `Text` styles, `Icon`, `DecoratedBox`/`Material`/`Ink` decorations and `Border` sides, plus an `allowedPalette(context)` helper (`ColorScheme`, `AppTokens`, component-theme colors and alpha variants, `Colors.transparent`)
    - _Requirements: 19.11, 19.3_

  - [x] 2.3 Write widget tests for base components
    - Cover `BorderedCard`, `StatusBadge` (icon and text per status), `EmptyStateView`, `ErrorStateView` (retry fires callback), `AppFormField` (error text and live region), skeleton wrappers and `PhotoFrame` (border equals `photoBorder`, placeholder uses `photoPlaceholderBackground`, error builder shows the placeholder), in light and dark themes using `testInBothThemes`; assert rendered colors come from the active theme or `AppTokens`
    - _Requirements: 18.2, 2.8, 14.9, 19.7, 19.11_

- [x] 3. Checkpoint - Design_System
  - Run `flutter analyze` and `flutter test` in `flutter_client`; ensure no new analyzer warnings and all tests pass, ask the user if questions arise.

- [x] 4. Shell, navigation and InfoFooter
  - [x] 4.1 Relayout `lib/app_wiring/info_footer.dart`
    - Replace `Alignment.centerLeft` with `Center` + `ConstrainedBox(maxWidth: Breakpoint.maxContentWidth)`; `Wrap` with `alignment`, `runAlignment` `WrapAlignment.center`, token spacing
    - Surface background (`lightSurface` / `darkSurface`, obtained from the theme, not literals), 1 px top border, small uppercase muted heading (4.5:1), neutral small links with hover/focus feedback, 48 px minimum height in compact
    - Remove fixed `maxHeight: 112`; keep a `SingleChildScrollView` so content scrolls instead of overflowing at 200% text
    - Keep the Semantics label, `infoRouteKinds` order, the eleven `Key('info-footer-<RouteKind.name>')` buttons, destinations and l10n keys
    - _Requirements: 5.7, 5.23, 5.24, 5.25, 5.26, 5.27, 5.28, 5.29, 5.30, 5.31_

  - [x] 4.2 Restyle `ResponsiveShell` / `AppShell` visuals
    - Compact: top bar with logo and bottom navigation; medium: rail with logo, language/theme controls; expanded: persistent drawer with logo (at least 24 px above and below), entries, info group and controls
    - Consume the navigation themes from task 1.3; 1 px divider between navigation and content; admin group preceded by a subtle divider and small uppercase label while keeping `navEntriesFor` order; active entry with 3 px leading indicator not relying on color alone; route transition 150 to 300 ms
    - Keep entries, order, info-group indentation, `SignOutButton` behavior, existing keys (e.g. `language-menu`) and state across breakpoint changes
    - Show the logo only through `AppLogo` (no direct `Image.asset` of either logo file); take all colors from the theme or `AppTokens`
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6, 5.8, 5.9, 5.10, 5.13, 5.14, 5.15, 5.16, 5.17, 5.19, 5.22, 19.3, 19.10_

  - [x] 4.3 Create `lib/core/routing/route_kind_classification.dart`
    - Pure exhaustive `isPublicPageRouteKind(RouteKind)` switch with no default branch; do not touch `routeTemplates` or `decideRedirect`
    - _Requirements: 8.12, 8.14, 6.3_

  - [x] 4.4 Write property test for InfoFooter centering
    - **Property 1: InfoFooter link block is horizontally centered at any width**
    - Glados: widths in [320, 2560] and both `TextDirection` values, at least 100 iterations; link-block center equals footer center within 1 px
    - **Validates: Requirements 5.23, 5.30, 5.32**

  - [x] 4.5 Write property test for InfoFooter overflow
    - **Property 2: InfoFooter shows all eleven links without overflow at any width or text scale**
    - Glados: widths in [320, 2560], text scale in [1.0, 2.0], at least 100 iterations; `tester.takeException()` is null and all eleven `info-footer-<RouteKind.name>` keys are found (scroll into view if needed)
    - **Validates: Requirements 5.24, 5.29**

  - [x] 4.6 Write widget test for InfoFooter at 360, 768 and 1280 px
    - Eleven keyed links exist, are activable and navigate to the same routes and order as before; centered within 1 px; update any existing footer test only for the replaced visual details, with comment
    - _Requirements: 5.31, 5.32, 1.8_

  - [x] 4.7 Write widget tests for Shell styling
    - Per breakpoint, in light and dark via `testInBothThemes`: selected destination uses primary/indicator styling, others neutral; app bar surface background, 1 px bottom border, neutral foreground; keyboard focus ring (`focusRing`) and pointer hover change on a representative control; destinations equal `navEntriesFor` for each profile group
    - Logo: the shell logo asset equals `AppTheme.logoAsset(brightness)` in each theme, and `ThemeMode.light` on a dark platform shows the light logo
    - Rendered colors come from the active theme or `AppTokens`; no exception and no overflow
    - _Requirements: 5.4, 5.5, 5.14, 5.15, 5.18, 4.8, 4.9, 19.1, 19.10, 19.11_

- [x] 5. Portal and public case detail
  - [x] 5.1 Restyle Portal and `Case_Card`
    - Files under `lib/features/portal/presentation/*` and shared case card/carousel widgets: large rounded photo and initial placeholder rendered through `PhotoFrame` (visible border in dark theme), name, age, place, date, `StatusBadge`, 1 px border, token spacing; `warmOrange` only on the primary action
    - Country filter as Design_System chips or selector dispatching the same `PortalCountrySelected`; no search field of any kind; loading uses card-shaped skeletons; error uses `ErrorStateView` with `PortalRefreshed` retry; empty uses `EmptyStateView` with illustration, `portalEmptyForCountry` and next step
    - Preserve keys `portal-login`, `portal-register`, `portal-guide-link`, `portal-empty`, `portal-error`, `portal-carousel`, `portal-photo-placeholder`; keep carousel order, navigation, autoplay, semantics and overflow handling so `portal_carousel_*` tests pass unchanged; Case_Card shows only public fields, single semantics node with name, age and status, `distanceKm` in the current format
    - No map, marker or map sheet anywhere
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7, 6.8, 6.9, 6.10, 6.11, 6.12, 6.13, 6.14, 6.15, 6.16, 7.1, 7.2, 7.3, 7.4, 7.5, 17.4, 19.3, 19.7_

  - [x] 5.2 Restyle public case detail and the not-found page
    - Enlarged photo through `PhotoFrame`, case data, last known address as plain text with no map, report-sighting action (navigates via `hasSession` as today) and return-to-Portal action; `portalCaseNotAvailable` fallback with return action
    - Not-found page with icon or illustration and return-to-Portal action; preserve keys `portal-report-sighting`, `portal-detail-missing`, `not-found`
    - _Requirements: 7.6, 7.7, 7.8, 7.9, 13.6, 19.7_

  - [x] 5.3 Write property test and widget test for the no-map invariant on public pages
    - **Property 3: No Public_Page route ever renders a map widget**
    - Iterate every `RouteKind` where `isPublicPageRouteKind` is true (finite domain), build each screen with minimal valid state, assert no `FlutterMap` and no `CaseMapView`; add an explicit widget test for Portal and public case detail
    - **Validates: Requirements 6.3, 8.12, 8.14, 18.2**

  - [x] 5.4 Write widget tests for Case_Card and the Portal filter bar
    - Case_Card: fields shown, placeholder initial without photo, omitted private fields, single semantics label, distance format; Filter_Bar exposes only a country control and dispatches `PortalCountrySelected`, results equal `filterByCountry`
    - Run the Case_Card, public case detail, carousel item and Filter_Bar cases in light and dark via `testInBothThemes`; with and without a photo, assert the `PhotoFrame` border equals `photoBorder` and the placeholder uses `photoPlaceholderBackground`; `StatusBadge` colors equal `AppTokens.status`; no exception and no overflow
    - _Requirements: 18.2, 6.4, 6.5, 7.1, 7.2, 7.4, 7.5, 18.7, 19.7, 19.11_

- [x] 6. Checkpoint - Shell and public pages
  - Run `flutter analyze` and `flutter test` in `flutter_client`; ensure no new analyzer warnings and all tests pass, ask the user if questions arise.

- [x] 7. Case_Map (Privileged_Screen only)
  - [x] 7.1 Restyle the Case_Map filter bar and layout
    - Time-filter chips and path toggle with Design_System chip styling pinned at the top; keep keys `map-filter-all`, `map-filter-24h`, `map-filter-7d`, `map-filter-custom`, `map-path-toggle`, zoom controls, tile style per theme, tile error banner, `TileConfig` and tile provider, `case_map_markers.dart` logic and marker semantics
    - Expanded: map beside list; compact/medium: map above list with `kMapMinHeight` of 280 px, using existing `Breakpoint.mapBesideList`
    - Filter_Bar renders on an opaque `mapOverlaySurface` with `mapOverlayBorder` and `onMapOverlay` text and icons (no translucent scrim over tiles); tile URL chosen with `tileUrlFor(Theme.of(context).brightness)`
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.8, 8.9, 8.10, 8.13, 8.16, 19.8, 19.9_

  - [x] 7.2 Restyle the summary popup into the Detail_Sheet
    - Expanded: docked side panel; compact/medium: bottom-sheet styled surface using `bottomSheetTheme` tokens; keep keys `map-popup`, `map-popup-last-seen`, truncated summary, local time, and view-in-list action that scrolls and highlights the list item; list selection highlights marker and centers map
    - Open/close animation of 300 ms or less; zero duration camera and sheet animation under `Reduced_Motion`; do not touch `CaseMapBloc`, `CaseMapState` or `MapLogic`
    - Detail_Sheet uses opaque `mapOverlaySurface`, `mapOverlayBorder`, `onMapOverlay` and `elevation2`
    - _Requirements: 8.5, 8.6, 8.7, 8.11, 8.15, 16.3, 16.5, 14.6, 19.8, 19.9_

  - [x] 7.4 Move brightness-dependent colors out of Case_Map surface files into tokens
    - `lib/features/case_map/presentation/sighting_list_view.dart`: replace the `theme.brightness` choice between `BrandColors.brightOrange` and `warmOrange` with a theme or `AppTokens` color (add a token in `app_tokens.dart` only if no existing slot fits); remove `BrandColors.*` references
    - `lib/features/case_map/presentation/case_map_view.dart`: replace literal and `BrandColors` colors with theme or token colors; use `tileUrlFor` for the tile template
    - Wrap the `map-attribution-text` label in a small chip with `mapOverlaySurface` background and `onMapOverlay` text; give `RichAttributionWidget` (`map-attribution`) the same themed background through its constructor parameters
    - Keep keys, marker logic in `case_map_markers.dart`, marker semantics, and `CaseMapBloc`/`CaseMapState`/`MapLogic` unchanged
    - _Requirements: 19.3, 19.8, 19.9, 8.3, 8.4_

  - [x] 7.3 Write widget tests for the Detail_Sheet
    - Side panel at expanded width and bottom sheet at compact/medium; view-in-list scrolls to and highlights the item; reduced motion disables animation; marker and list selection yield the same selection state; existing case map semantics tests still pass
    - Run the `CaseMapView` (Filter_Bar, Detail_Sheet, sighting list item, attribution) cases in light and dark via `testInBothThemes`: in dark the `TileLayer` `urlTemplate` equals `AppConfig.tileUrlDark`, in light `tileUrlLight`; `map-attribution-text`, Filter_Bar and `map-popup` use `mapOverlaySurface`/`onMapOverlay`; no exception and no overflow
    - _Requirements: 18.2, 18.8, 8.15, 8.11, 14.8, 19.8, 19.9, 19.11_

- [x] 8. Authentication and onboarding screens
  - [x] 8.1 Restyle login, register and password reset
    - Centered card (max width 440 px) with logo, title, fields, one primary action; use `AppFormField` while keeping validators, `returnTo` behavior, progress indicators and error messages; disabled action with in-button progress during requests; inline `Failure` message next to the action; keep `accessDeniedMessage` one-time notice, phone mask and country selector, and all existing keys
    - _Requirements: 9.1, 9.2, 9.3, 9.4, 9.5, 9.7, 9.8, 4.4_

  - [x] 8.2 Restyle onboarding and WhatsApp verification
    - Same card layout; keep code entry, resend, messages in `onboarding_messages.dart` and existing keys
    - _Requirements: 9.1, 9.2, 9.6, 9.8_

- [x] 9. Home, case list and case detail
  - [x] 9.1 Restyle Home and Case_List
    - Keep `HomeScope`, status chips, carousel, loading/empty/error states (skeletons, `EmptyStateView`, `ErrorStateView` with same retry); Case_List as a grid with `Breakpoint.columns` (1/2/3), lazy building when more than 20 items, keep pagination, ordering, filters and `onOpenCase`
    - _Requirements: 10.1, 10.2, 10.3, 13.1, 13.2, 13.3, 17.3_

  - [x] 9.2 Restyle Case_Detail and status change dialog
    - Titled sections: person data, last location, status, map and sightings, media, publication, history; actions per `CaseCapabilities` (edit, change status, history, follow-up, media, report sighting, poster and PDF, publish); keep keys `open-follow-up`, `open-media`; status dialog keeps fields and validations with Design_System style; `StatusBadge` for status; `casesNotAvailable` message with return-to-list action
    - _Requirements: 10.4, 10.5, 10.6, 10.7, 10.8, 10.9_

- [x] 10. Checkpoint - Map, auth and cases
  - Run `flutter analyze` and `flutter test` in `flutter_client`; ensure no new analyzer warnings and all tests pass, ask the user if questions arise.

- [x] 11. Forms, profile and media
  - [x] 11.1 Restyle the case registration form
    - Sections with titles and visible progress; keep WhatsApp code step, `case_form_validator`, `location_picker`, date selection; focus first invalid field on submit; disabled submit with progress while sending; two columns for short fields at expanded; fixed bottom action bar in compact
    - _Requirements: 11.1, 11.2, 11.6, 11.7, 11.8, 11.9_

  - [x] 11.2 Restyle case edit and sighting forms
    - Keep editable fields, edit payload computation, navigation to detail after save, `sighting_validator`, location picker; same focus, disabled-while-submitting, two-column and bottom action bar behavior
    - _Requirements: 11.3, 11.4, 11.6, 11.7, 11.8, 11.9_

  - [x] 11.3 Restyle media upload rows
    - Row per file with thumbnail, name, size and status; keep image validation, per-file progress bar, retry and status handling; keep key `open-media` destination behavior
    - _Requirements: 11.5_

  - [x] 11.4 Restyle profile screen
    - Design_System sections; keep editable fields, profile diff detection, WhatsApp verification, language and theme controls with persistence (keep `profile-theme-selector`)
    - _Requirements: 12.1, 1.10_

  - [x] 11.5 Move brightness-dependent colors out of the location pickers
    - `location_picker.dart` and `sighting_location_picker.dart`: use `tileUrlFor(Theme.of(context).brightness)` instead of a local `dark ? tileUrlDark : tileUrlLight` choice; replace literal colors with theme or `AppTokens` colors; use the same attribution chip as the Case_Map (`mapOverlaySurface`, `onMapOverlay`)
    - Keep keys, selection behavior, validators and `TileConfig` unchanged; pickers appear only in Privileged_Screen forms
    - _Requirements: 19.3, 19.8, 19.9, 8.16_

- [x] 12. Administration and informational pages
  - [x] 12.1 Restyle Admin_Users and Admin_Stats
    - Users as a table at expanded and card list at compact/medium; keep list, search, group changes, activate/deactivate, per-user stats navigation; charts keep `fl_chart` data with Brand_Palette colors and accessible labels
    - _Requirements: 12.2, 12.3, 12.7, 14.4_

  - [x] 12.2 Restyle Info_Hub and the ten Info_Pages
    - Hub as card grid with icon, title, description; pages with 720 px text width, heading hierarchy, fixed index or header on legal pages; keep content, `sources_section`, FAQ search, mailto contact link and per-country emergency contacts
    - _Requirements: 12.4, 12.5, 12.6_

  - [x] 12.3 Remove literal colors, font sizes and spacings outside the Design_System
    - Replace remaining hard-coded values in screens with `AppTokens` / theme lookups; use outline icons from a single set
    - Remove every Brightness_Literal (`Color(...)`, `Colors.*` except `Colors.transparent`, hex literals, `BrandColors.*`) and every `theme.brightness` color branch from files outside `lib/core/theme/`; add any missing brightness-dependent token to `AppTokens` instead of a local constant
    - Route every logo through `AppLogo` (shell, auth card, onboarding, not-found); no direct `Image.asset` of either logo file
    - Check that no screen caches a theme-derived value in `State` or keys a widget by brightness
    - _Requirements: 2.9, 4.7, 3.6, 3.5, 19.3, 19.4, 19.10_

- [x] 13. Cross-cutting feedback and responsive verification
  - [x] 13.1 Apply success and confirmation patterns
    - Non-blocking success `SnackBar` of 3 to 5 s with live-region announcement; confirmation dialog naming the action on destructive or irreversible actions, without changing the underlying flows
    - _Requirements: 13.4, 13.5, 14.9, 1.9_

  - [x] 13.2 Write overflow tests for main screens
    - Render main screens at widths 360, 768, 1280 with text scale 1.0 and 2.0 and assert no overflow, in both light and dark themes (via `pumpInTheme`); include margin checks (16/24/32 px) and max content width 1280 px
    - _Requirements: 18.5, 14.5, 15.2, 15.3, 15.4, 15.5, 19.1, 19.11_

  - [x] 13.3 Write widget tests for form and state behavior
    - Error shown under field and announced; submit disabled with progress; first invalid field focused; retry in error states repeats the request; theme and language switching still persist
    - Run the form, error, empty and loading state cases in light and dark via `testInBothThemes`; error text, focus ring and disabled-action colors come from the theme or `AppTokens`
    - _Requirements: 9.3, 9.4, 11.6, 11.7, 13.3, 1.10, 19.1, 19.5, 19.6, 19.11_

  - [x] 13.4 Write the per-surface light/dark widget test over a `redesignedSurfaces` registry
    - Create `test/design_system/redesigned_surfaces_themes_test.dart` with a `redesignedSurfaces` registry covering: Shell at three breakpoints (AppBar, rail, drawer, bottom bar), `InfoFooter`, Portal carousel and `Case_Card`, public detail, auth screens, onboarding, each Form_Screen, profile, media, admin screens, each Info_Page, loading/empty/error views, `CaseMapView` with Filter_Bar and Detail_Sheet, dialog, snackbar, bottom sheet and `SkeletonBox`
    - One loop runs `testInBothThemes` over the registry (no golden comparison); each case asserts no exception, no overflow, and that `renderedColors` is a subset of `allowedPalette` of the active theme (this also catches colors built through helpers that the static scan cannot see)
    - Logo surfaces: the asset equals `AppTheme.logoAsset(brightness)` in each theme
    - _Requirements: 19.1, 19.3, 19.10, 19.11_

  - [x] 13.5 Write the theme-switch state-preservation test
    - Create `test/design_system/theme_switch_state_test.dart`: mount the real `App` (or the router with `SettingsCubit`) with an in-memory settings store; navigate to a form with typed text, the Portal with a selected country, the Case_Map with a selected sighting, and a scrolled list
    - Cycle `themeModeChanged` through light, dark, system (platform brightness dark, then flipped to light with `platformBrightnessTestValue`) and light; after each change and `pumpAndSettle` assert: router location, `TextEditingController` text, Portal country, `CaseMapState.selectedSighting` and `ScrollController.offset` are unchanged, `Theme.of(context).brightness` equals the expected effective brightness, and the same `State` instance is still mounted
    - _Requirements: 19.2, 19.4, 19.12, 1.10_

  - [x] 13.6 Write the static scan test forbidding Brightness_Literal outside `lib/core/theme/`
    - Create `test/design_system/no_brightness_literal_test.dart`: scan `lib/**/*.dart` as text, excluding only `lib/core/theme/**`, `*.g.dart` and `lib/l10n/**`; strip `//` and `///` comments; fail with `path:line` on `Color\(`, `Colors\.` (except `Colors.transparent`), `0x[0-9A-Fa-f]{6,8}`, a `#RRGGBB` hex inside a `Color`/`fromRGBO`/`fromARGB` call, or `BrandColors\.`
    - Keep the allow-list as a short explicit constant; each entry needs a comment naming the requirement that justifies it
    - Add a scanner self-test: a fixture with `Color(0xFF000000)`, `Colors.red` and `BrandColors.forestGreen` is flagged, and a fixture using `Theme.of(context).colorScheme.primary` is not
    - _Requirements: 19.3, 19.14, 2.9_

- [x] 14. Final checkpoint - Ensure all tests pass
  - Run `flutter analyze` and `flutter test` in `flutter_client`; confirm no new analyzer warnings versus the pre-redesign baseline, existing `route_codec_property_test.dart`, `portal_carousel_*` and case map tests pass, and all new tests pass, ask the user if questions arise.

- [x] 15. Ajustes tras revisión visual (Requirement 20)
  - [x] 15.1 Create `photo_metrics.dart` and the shared `CasePhotoBox`, and use it in the Portal carousel item, `HomeCard` and the public detail
    - Create `photo_metrics.dart` with the 4:3 (0.75) aspect constant, the existing carousel cap and the new `kPortalDetailPhotoMaxHeight`; `CasePhotoBox` renders `PhotoFrame` with `BoxFit.contain`, height `min(width * 0.75, cap)` and the `portal-photo-placeholder` placeholder when there is no photo
    - Replace the hand-written geometry in `PortalCarouselItem` and `HomeCard` with `CasePhotoBox`, and replace `CasePhoto(height: 280)` with `BoxFit.cover` in `PortalCaseDetailPage` (`portal_page.dart`) so the public detail photo is neither stretched nor cropped
    - Keep `portal_carousel_*` tests passing and all existing keys
    - _Requirements: 20.1, 20.2, 20.11_

  - [x] 15.2 Navigation surface tokens and light dark-green menu
    - Add the `nav*` tokens to `AppTokens` (`app_tokens.dart`): `navSurface`, `onNavSurface`, `onNavSurfaceMuted`, `navDivider`, `navIndicator`, `navIndicatorBar`, with `copyWith`/`lerp`; light uses a dark green derived from `BrandColors.forestGreen`, dark keeps today's values; ensure 4.5:1 for text and icons and 3:1 for dividers and indicators
    - In `app_theme.dart` point `NavigationBarThemeData`, `NavigationRailThemeData` and `NavigationDrawerThemeData` at the `nav*` tokens (translucent light tint for the active entry); dark theme unchanged
    - Add `NavSurfaceScope` (scoped `ThemeData` for foreground, icon, divider and switch colors) and an `AppLogo` `onNavSurface` option that draws a light rounded plate behind the logo; no `brightness` branch for color in surface files
    - Wire `ResponsiveShell` / `AppShell`: menu foreground colors, group label and divider, language and theme switches pinned under the menu, sign-out rendered inside the nav region, 3 px leading indicator with `navIndicatorBar`, edge divider with `navDivider`
    - Update shell tests that asserted the replaced light tint (`lightSurface` background), with a comment citing Requirement 1.8
    - _Requirements: 20.3, 20.4, 20.5, 20.6, 20.7, 5.12, 5.13_

  - [x] 15.3 Home card facts under the photo
    - In `home_logic.dart` add optional `age`, `lastSeenAt` and `lastSeenAddress` to `HomeCardItem` (included in `props`); fill them in `fromPublic` and `fromRecord`, mapping a blank record address to null; no change to bloc behavior
    - In `portal_widgets.dart` extract `CaseFactsView` with primitive parameters from `CaseFacts` (keep `CaseFacts` delegating to it); `HomeCard` shows name, age, last-seen time, address and `StatusBadge` under the photo, omitting null or blank fields without gaps
    - Keep the likely-match chip (staff), the report-sighting button (reporter), keys, routes, tap behavior and semantics
    - Update `home_card_test.dart` and any test asserting that read-only public items show only photo, name and status, with a comment citing Requirements 20.12 and 1.8
    - _Requirements: 20.8, 20.9, 20.10, 20.11, 20.12_

  - [x] 15.4 Case detail layout and Publish section
    - Add `casesSectionPublish` ("Publicar" / "Publish") to `app_es.arb` and `app_en.arb` with identical key sets
    - In `case_detail_screen.dart` and `_detailSlot` in `route_builders.dart`: move `open-follow-up` to the top action row next to change status; show `open-media` inside the `casesSectionMedia` section only when `caps.canUpload`; add a new Publish section (`BorderedCard` + `SectionHeader`) shown when `canPosterReport` or `canPublish`, grouping `poster-action`, `report-action`, the channel picker, `publish-submit` and its results, retries and errors; pass callbacks and a builder as parameters so `CaseDetailBloc` stays untouched
    - Render `open-follow-up`, `open-media`, `poster-action`, `report-action` and `publish-submit` as `FilledButton` with the secondary color (scoped exception to Requirement 4.4)
    - Keep keys `publish-submit`, `poster-action`, `report-action`, `result-<channel>`, `retry-<channel>`
    - _Requirements: 20.13, 20.14, 20.15, 20.16, 20.20, 20.21_

  - [x] 15.5 Channel picker as switches in `PublishSection`
    - In `publish_section.dart` replace the channel chips with `SwitchListTile` for Facebook and WhatsApp (keys `channel-facebook`, `channel-whatsapp`) driving the same selection set; hide TikTok through a `visibleChannels` list while `Channel.tiktok` stays in the model, results and `isValidChannelSelection`
    - Enable `publish-submit` only when at least one visible channel is on and not busy; add a `channelLabel` helper for capitalized names; keep `PublishBloc`, repositories and capabilities unchanged
    - Update existing tests that tap `channel-tiktok` or find three chips, keeping the behavior verified (selection drives `publish-submit`), with a comment citing Requirement 20.26
    - _Requirements: 20.17, 20.18, 20.19, 20.20, 20.21, 20.26_

  - [x]* 15.6 Write widget tests for the photo box in both themes
    - Using `testInBothThemes`: public detail `Image` uses `BoxFit.contain` and the `PhotoFrame` box keeps ratio 4:3 at widths 360 and 480, and at 900 where the cap binds (`kPortalDetailPhotoMaxHeight`); without a photo `portal-photo-placeholder` has the same ratio; unit test for `CasePhotoBox` height `min(w * 0.75, cap)` on both sides of each cap
    - _Requirements: 20.1, 20.2, 20.22_

  - [x]* 15.7 Write contrast and navigation tests for the light dark-green menu
    - Extend `contrast_test.dart` with rows for `onNavSurface`, `onNavSurfaceMuted` (4.5:1) and `navDivider`, `navIndicator`, `navIndicatorBar` (3:1) against `navSurface`, in both themes
    - Shell tests in both themes: light menu, rail and bottom bar background equals `navSurface` (dark green), foreground colors, active-entry tint and 3 px indicator, logo plate, pinned switches and sign-out; dark theme appearance unchanged
    - _Requirements: 20.3, 20.4, 20.5, 20.6, 20.7, 20.23_

  - [x]* 15.8 Write Home card facts tests
    - In both themes, for a public item and a `CaseRecord` item with all fields: name, age, last-seen time, address and status badge appear below the photo, photo `BoxFit.contain` at ratio 0.75; null or blank fields leave no line or gap; likely-match chip, report button and semantics label still work; unit tests for `HomeCardItem.fromPublic` and `fromRecord` (new fields, blank address to null)
    - _Requirements: 20.8, 20.9, 20.10, 20.11, 20.12, 20.24_

  - [x]* 15.9 Write case detail layout and channel switch tests
    - In both themes: `open-follow-up` sits in the top row next to change status; `open-media` appears in the media section only when `caps.canUpload`; Publish section with `SwitchListTile` for Facebook and WhatsApp, no TikTok selector, `publish-submit` enabled only with at least one visible channel on (enumerate the four subsets); the five action buttons are `FilledButton` with the secondary color
    - _Requirements: 20.13, 20.14, 20.15, 20.16, 20.17, 20.18, 20.19, 20.25_

- [x] 16. Final checkpoint - Ensure all tests pass
  - Run `flutter analyze` and `flutter test` in `flutter_client`; confirm no new analyzer warnings and all tests pass, ask the user if questions arise.

- [x] 17. Acciones de sesión en la fila de la guía del Portal (Requirement 20.27-20.33)
  - [x] 17.1 Move `portal-login` and `portal-register` into the guide row in `lib/features/portal/presentation/portal_page.dart`
    - Place `portal-guide-link` at the start of the row and the session buttons (`portal-login` `FilledButton`, `portal-register` `OutlinedButton`) at the end, using directional alignment (`AlignmentDirectional`, `WrapAlignment.end` or equivalent) so the layout mirrors in RTL
    - When the three buttons do not fit on one line (e.g. 320 px width or text scale 2.0), wrap the session buttons to a second end-aligned line without `RenderFlex` overflow (e.g. `LayoutBuilder` or `Wrap` fallback)
    - Leave only the Portal title in the title row; remove the session buttons from it
    - Keep the same keys, routes, localized texts and `hasSession` condition: with a session the buttons are omitted with no empty space left
    - Update existing Portal tests only when they assert the replaced position of the buttons (Requirement 1.8): keep the behavior verified and add a comment documenting the change
    - Take colors from the theme or `AppTokens`; no new Brightness_Literal
    - _Requirements: 20.27, 20.28, 20.29, 20.30, 20.31, 20.32, 20.26, 6.11, 6.12, 1.8_

  - [x]* 17.2 Write widget tests for the Portal session actions row
    - In `test/features/portal/` with `testInBothThemes`, for widths 320, 768 and 1280 px and text scale 1.0 and 2.0: when the buttons fit, `portal-guide-link`, `portal-login` and `portal-register` share a row (vertical centers within 2 px) and the session buttons end at the content end edge (within 1 px)
    - When they do not fit (320 px or scale 2.0), the session buttons sit on a second end-aligned line with no overflow (`tester.takeException()` is null)
    - Also check an RTL case mirroring the layout, that the title row contains only the title, that with `hasSession` true neither `portal-login` nor `portal-register` exists, and that tapping each navigates to the same route as before
    - _Requirements: 20.27, 20.28, 20.29, 20.30, 20.31, 20.32, 20.33_

- [x] 18. Final checkpoint - Ensure all tests pass
  - Run `flutter analyze` and `flutter test` in `flutter_client`; confirm no new analyzer warnings and all tests pass, ask the user if questions arise.

## Notes

- Task 15 and its sub-tasks implement Requirement 20 (Component 11 to 14 of the design); tasks 1 to 14 are unchanged. Updates to existing tests that asserted replaced visual details are part of 15.2, 15.3 and 15.5 and are not optional, so the suite keeps passing (Requirement 1.8).
- Task 17 implements Requirement 20 criteria 27 to 33 (session actions in the Portal guide row); tasks 1 to 16 are unchanged. Updating existing Portal tests that asserted the old button position is part of 17.1 and is not optional (Requirement 1.8).
- Tasks marked with `*` are optional and can be skipped for a faster MVP.
- Each task references specific requirements for traceability.
- Property tests (Properties 1 to 3 from the design) validate universal behaviors; Requirements 18.6 to 18.8 are covered by existing tests (`route_codec_property_test.dart`, portal filter and case map selection tests), which must keep passing.
- Checkpoints run `flutter analyze` and `flutter test` in `flutter_client`.
- Requirement 19 (light/dark/system) is covered by tasks 1.7, 1.8, 2.4, 2.5, 7.4, 11.5 and 12.3 (implementation) and by the per-surface sub-tasks 1.5, 1.9, 2.3, 4.7, 5.4, 7.3, 13.2 and 13.3 plus 13.4 (surface registry in both themes), 13.5 (theme-switch state preservation) and 13.6 (static Brightness_Literal scan). Task numbers keep their original meaning; new sub-tasks were added with the next free number in their group, so list order within a group does not always match numeric order.
- Task 13.6 passes only after tasks 7.4, 11.5 and 12.3 have removed every Brightness_Literal outside `lib/core/theme/`.
- This plan covers code changes only; it does not deploy or change AWS infrastructure.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2", "1.8"] },
    { "id": 1, "tasks": ["1.3", "1.9"] },
    { "id": 2, "tasks": ["1.7"] },
    { "id": 3, "tasks": ["1.4", "1.5", "1.6", "2.1", "2.2", "2.4", "2.5"] },
    { "id": 4, "tasks": ["2.3"] },
    { "id": 5, "tasks": ["3"] },
    { "id": 6, "tasks": ["4.1", "4.2", "4.3", "5.1"] },
    { "id": 7, "tasks": ["4.4", "4.5", "4.6", "4.7", "5.2", "5.4"] },
    { "id": 8, "tasks": ["5.3"] },
    { "id": 9, "tasks": ["6"] },
    { "id": 10, "tasks": ["7.1", "8.1", "8.2", "9.1"] },
    { "id": 11, "tasks": ["7.2", "9.2"] },
    { "id": 12, "tasks": ["7.4"] },
    { "id": 13, "tasks": ["7.3"] },
    { "id": 14, "tasks": ["10"] },
    { "id": 15, "tasks": ["11.1", "11.2", "11.4", "12.1", "12.2"] },
    { "id": 16, "tasks": ["11.3", "11.5"] },
    { "id": 17, "tasks": ["12.3"] },
    { "id": 18, "tasks": ["13.1"] },
    { "id": 19, "tasks": ["13.2", "13.3", "13.4", "13.5", "13.6"] },
    { "id": 20, "tasks": ["14"] },
    { "id": 21, "tasks": ["15.1", "15.2", "15.4"] },
    { "id": 22, "tasks": ["15.3", "15.5", "15.6", "15.7"] },
    { "id": 23, "tasks": ["15.8", "15.9"] },
    { "id": 24, "tasks": ["16"] },
    { "id": 25, "tasks": ["17.1"] },
    { "id": 26, "tasks": ["17.2"] },
    { "id": 27, "tasks": ["18"] }
  ]
}
```
