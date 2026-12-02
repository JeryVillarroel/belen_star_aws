# Design Document

## Overview

This design modernizes the presentation layer of the `flutter_client` (`belen_star`) app without changing any routing, guards, blocs, repositories, validators, network clients, or test-visible `Key`s. It introduces a centralized Design_System (tokens + `ThemeExtension` + component theming) consumed by all screens, restyles navigation (`ResponsiveShell` consumers, `AppBar`, `NavigationBar`/`Rail`/`Drawer`) through theme configuration, centers the `InfoFooter`, and reshapes the Case_Map into an "Airbnb-style" filter-bar + detail-sheet layout reserved for Privileged_Screen. The Portal and every Public_Page keep the existing carousel/card-based UI with no maps and no new search capability (country filter only).

Because this is a pure UI/visual-and-layout redesign, almost all of the work is restyling existing widgets and adding declarative theme configuration. The amount of new *logic* (as opposed to new *styling*) is deliberately kept small, confined to: InfoFooter centering/wrap layout, a helper that classifies a `RouteKind` as a Public_Page (for the "no maps on public pages" guarantee and for tests), and minor presentational helpers (status badge icon/text mapping, skeleton shapes). All existing business logic (`filterByCountry`, `decideRedirect`, `navEntriesFor`, blocs, `RouteCodec`, map selection logic) is untouched.

Every Redesigned_Surface must also work in light, dark and system Theme_Mode (Requirement 19). The mechanism is the same Design_System: surfaces read colors only from `ThemeData`, `ColorScheme` or `AppTokens`, and `AppTokens` gains brightness-dependent semantic colors (status, skeleton, photo, map overlay, focus, hover) so no widget needs to branch on brightness or carry a Brightness_Literal. Theme switching is already handled by `MaterialApp.themeMode` bound to `SettingsCubit`; the design adds no new state, only guarantees (and tests) that switching preserves route and screen state.

### Research summary

- **Existing theme** (`lib/core/theme/app_theme.dart`, `brand_colors.dart`): `AppTheme.light()`/`dark()` build a `ColorScheme` from `BrandColors` and a minimal `ThemeData` with only `appBarTheme` and `filledButtonTheme` set. No `NavigationBarThemeData`, `NavigationRailThemeData`, `NavigationDrawerThemeData`, card/input/dialog/snackbar themes exist yet — confirms Requirement 2.7 and 5.11 are net-new configuration, not changes to existing configured values.
- **Shell** (`lib/core/layout/responsive_shell.dart`, `lib/app_wiring/app_shell.dart`): `ResponsiveShell` already implements the three breakpoint layouts (bottom bar / rail / drawer) and delegates all visuals to the ambient `Theme`. No `Key`s are attached to `NavigationBar`/`Rail`/`Drawer` destinations themselves (keys live on inner leaf widgets like `language-menu`), so restyling via `ThemeData` cannot break widget-finder-based tests. `AppShell` computes destinations, the selected index, and wires `InfoFooter` under the body — none of this logic needs to change.
- **InfoFooter** (`lib/app_wiring/info_footer.dart`): currently `Align(alignment: Alignment.centerLeft)` wrapping a `Wrap` with no `alignment`/`runAlignment` set, background `surfaceContainerLow`, no top border, max height 112 with internal scrolling. This directly causes Requirement 5.23–5.31 gaps: not centered, not direction-aware, no brand surface color, no border. The existing `Key('info-footer-<RouteKind.name>')` pattern and the `infoRouteKinds` list stay as-is.
- **Portal** (`lib/features/portal/presentation/*`, `lib/core/widgets/case_carousel.dart`): `PortalPage` already renders only `PortalCarouselView` + `Case_Card`-like items, with no map import anywhere in the Portal feature folder (confirmed by `grep` — only `case_map` feature imports `flutter_map`). This confirms Requirement 6.3/8.14 are already true structurally; the design only needs a regression test, not a code change to remove a map.
- **Case_Map** (`lib/features/case_map/presentation/case_map_view.dart`): already implements the time filter bar, path toggle, zoom controls, tile-error banner, and a bottom/side "popup" card used as a lightweight Detail_Sheet (`_summaryCard`). It is driven purely by `CaseMapBloc`/`CaseMapState`, which is unchanged. The redesign's job here is restyling (`Card` becomes a proper `BottomSheet`-styled or side-panel-styled `Detail_Sheet` using Design_System tokens, `Filter_Bar` chip styling) plus confirming/测 placement rules already expressed in `Breakpoint.mapBesideList`.
- **Theme wiring today** (`lib/app.dart`, `settings_cubit.dart`, `theme_mode_codec.dart`): `MaterialApp` is built with `theme: AppTheme.light()`, `darkTheme: AppTheme.dark()` and `themeMode: settings.themeMode` from `SettingsCubit`; `ThemeMode.system` already follows the platform brightness, and Flutter rebuilds `MaterialApp` when `MediaQuery.platformBrightness` changes. `MaterialApp` sits above the router and the blocs, so changing `themeMode` rebuilds `Theme` without recreating the `Navigator`, route stack or screen `State` objects. `ThemeData` is animated via `themeAnimationDuration` (already set from reduced-motion). This satisfies Requirement 19.2 and 19.4 structurally; the work is to keep screens from holding theme-dependent values in `State` (see Component 9).
- **Existing brightness branching outside the Design_System**: `AppLogo` uses `AppTheme.logoAsset(brightness)`; `sighting_list_view.dart` picks `BrandColors.brightOrange`/`warmOrange` from `theme.brightness`; `case_map_view.dart`, `location_picker.dart` and `sighting_location_picker.dart` choose `AppConfig.tileUrlDark`/`tileUrlLight` from `theme.brightness`; the map attribution uses `theme.textTheme.labelSmall` over the map with no background. The `BrandColors`/`brightness` branch in the sighting list is the kind of per-widget color decision that moves into `AppTokens`. Tile URL selection is data, not color, and stays (resolved by `TileConfig.resolve` into `AppConfig.tileUrlLight`/`tileUrlDark`).
- **Brand colors**: `BrandColors` has 13 constants (forestGreen, warmOrange, lightBackground, lightSurface, lightText, deepNightBlue, illuminatedGreen, brightOrange, brightGoldenYellow, softLightBeam, goldenAmber, cream, darkSurface, darkText). These values are the fixed palette the Design_System must derive everything from (Requirement 3).
- **Testing tooling**: `pubspec.yaml` already depends on `glados: ^1.1.7` (the project's property-based testing library for Dart), confirming the established convention for property tests across the suite (e.g. `theme_mode_codec_property_test.dart`, `portal_carousel_*_property_test.dart`). New property tests in this design use `glados` for consistency with the existing Test_Suite.

## Architecture

```mermaid
graph TD
    subgraph Design_System [lib/core/theme]
        Tokens[AppTokens ThemeExtension<br/>spacing, radius, typography, borders, elevation]
        Palette[BrandColors unchanged]
        NeutralScale[NeutralScale derived from BrandColors]
        AppTheme[AppTheme.light/dark<br/>ColorScheme + component themes]
        Tokens --> AppTheme
        Palette --> NeutralScale
        NeutralScale --> AppTheme
        Palette --> AppTheme
    end

    subgraph Components [lib/core/widgets]
        BaseCard[BorderedCard]
        SectionHeader[SectionHeader / PageHeader]
        FormField[AppFormField]
        StatusBadge[StatusBadge]
        EmptyState[EmptyState]
        ErrorState[ErrorStateView]
        Skeletons[SkeletonBox / SkeletonList - existing]
        Carousel[CaseCarousel - existing, restyled]
    end

    AppTheme --> Components

    subgraph Shell [app_wiring + core/layout]
        ResponsiveShell[ResponsiveShell - unchanged logic]
        AppShell[AppShell - unchanged logic]
        InfoFooter[InfoFooter - relayout only]
    end

    AppTheme --> ResponsiveShell
    Components --> AppShell
    AppShell --> InfoFooter

    subgraph PublicPages [Public_Page - no maps]
        Portal[PortalPage + PortalCarouselView]
        PublicCaseDetail[Public case detail]
        AuthScreens[Login/Register/Reset/Onboarding]
        InfoPages[Info Hub + 10 Info_Pages]
    end

    subgraph PrivilegedScreens [Privileged_Screen - maps allowed]
        CaseMap[CaseMapView + Detail_Sheet]
        CaseDetail[Case_Detail sections]
        CaseForms[Case_Form, Sighting_Form, Media_Upload]
        Admin[Admin_Users, Admin_Stats]
    end

    Components --> PublicPages
    Components --> PrivilegedScreens
    AppShell --> PublicPages
    AppShell --> PrivilegedScreens
```

**Layering rules (unchanged):** `lib/core/*` stays presentation-and-pure-logic only; `lib/features/*/bloc` and `lib/features/*/data` are untouched; only `lib/features/*/presentation` and `lib/app_wiring/*` and `lib/core/theme|layout|widgets/*` are touched by this redesign.

## Components and Interfaces

### 1. Design tokens (`lib/core/theme/app_tokens.dart`, new)

A `ThemeExtension<AppTokens>` exposing:

```dart
class AppTokens extends ThemeExtension<AppTokens> {
  final EdgeInsets spacing4, spacing8, spacing12, spacing16, spacing24, spacing32, spacing48, spacing64; // or a single scale list
  final BorderRadius radius6, radius8, radius12, radius16;
  final Color hairlineBorder;       // 1px border color for the active brightness
  final TextStyle display, title, subtitle, body, label, caption;
  final List<BoxShadow> elevation1, elevation2; // max 12% opacity

  // Brightness-dependent semantic colors (Requirement 19). Each theme supplies its own value.
  final Color focusRing;            // >= 3:1 vs adjacent background
  final Color hoverOverlay;         // >= 3:1 where it is the only hover cue, else paired with a border change
  final Color skeletonBase, skeletonHighlight; // shimmer pair: >= 1.5:1 between the two tones and vs adjacent background (decorative)
  final Color photoBorder;          // 1px frame around photos and placeholders
  final Color photoPlaceholderBackground, photoPlaceholderForeground;
  final Color mapOverlaySurface, onMapOverlay, mapOverlayBorder; // Filter_Bar, Detail_Sheet, attribution chip
  final StatusColors status;        // per case status: background, foreground, border
}
```

Accessed via `Theme.of(context).extension<AppTokens>()!`. `AppTheme.light()`/`dark()` attach one `AppTokens` instance each, built from `BrandColors`/`NeutralScale` — satisfies Requirement 2.6, 2.9 (no literal colors/spacing outside Design_System files).

### 2. Neutral scale (`lib/core/theme/neutral_scale.dart`, new)

Pure functions deriving a 1px border color and secondary-text color per brightness by interpolating between the existing neutrals (`lightBackground`/`lightSurface`/`lightText` and `darkSurface`/`darkText`) — no new hex literals, only `Color.lerp`/`withValues(alpha:)` over `BrandColors` values. Includes the contrast-adjustment function required by 3.7 (nudges a derived text tone within the scale until the ratio against its background reaches 4.5:1), implemented as a small pure function `ensureContrast(Color fg, Color bg, {double min = 4.5}) -> Color`.

### 3. `AppTheme` (`lib/core/theme/app_theme.dart`, extended)

Adds, built only from `BrandColors` + `NeutralScale` + `AppTokens`:
- `navigationBarTheme`, `navigationRailTheme`, `navigationDrawerTheme` — same background (`lightSurface`/`darkSurface`), same indicator (10%/20% brand green tint), same icon/label color logic (primary when selected, neutral otherwise), satisfying 5.11, 5.14, 5.15, 5.20.
- `appBarTheme` updated to `lightSurface`/`darkSurface` background with neutral foreground and a 1px bottom border (via `AppBar.shape` or a wrapping `Container` decoration in `ResponsiveShell`'s compact branch), replacing the current solid-primary/`darkSurface` mix — satisfies 5.18, 5.19.
- `cardTheme`, `inputDecorationTheme`, `chipTheme`, `dialogTheme`, `bottomSheetTheme`, `snackBarTheme`, `tooltipTheme`, `dividerTheme`, `filledButtonTheme`/`outlinedButtonTheme`/`textButtonTheme` — all derived from tokens, satisfying Requirement 2.7.
- `pageTransitionsTheme` wired to the existing `AppPageTransitionsBuilder` (already in `motion.dart`) for all platforms, satisfying 5.8/16.1 without new motion code.

No change to `ColorScheme` semantic slots that other code already reads (`primary`, `secondary`, `surface`, `onSurface`, etc.) — only additions, so existing widgets referencing `Theme.of(context).colorScheme.*` keep working.

### 4. Base components (`lib/core/widgets/*`, new files)

- `BorderedCard`: `Card`-equivalent using `AppTokens.hairlineBorder` + `radius12` + `elevation1`, replacing ad hoc `Card`/`Container` usage across screens where literal styling existed.
- `SectionHeader` / `PageHeader`: title + optional subtitle/action, token spacing.
- `AppFormField`: wraps `TextFormField` and binds label + error text + a semantics `liveRegion` for the error message (Requirement 9.3, 14.9), used progressively by Form_Screens without changing their validators.
- `StatusBadge`: maps a case status to a `Brand_Palette` color **and** an icon/text pair (never color-only), used by Case_Card and Case_Detail (Requirement 10.8, 14.7).
- `EmptyStateView` / `ErrorStateView`: icon/title/description/optional action and message/retry button respectively, replacing centered `CircularProgressIndicator`/raw `Text` error patterns (Requirement 6.8–6.10, 13.1–13.3). These wrap the already-existing `SkeletonList`/`SkeletonBox` from `motion.dart` — no change to `motion.dart` itself.

These are purely additive files; existing screens are updated to use them but no existing public API (bloc, repository, route) changes.

### 5. `InfoFooter` (`lib/app_wiring/info_footer.dart`, relayout only)

```dart
class InfoFooter extends StatelessWidget {
  // same infoRouteKinds, same infoPageTitle, same Key pattern — unchanged.
  @override
  Widget build(BuildContext context) {
    return Semantics(container: true, label: l10n.infoFooterLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surfaceColorForBrightness, // lightSurface/darkSurface
          border: Border(top: BorderSide(width: 1, color: tokens.hairlineBorder)),
        ),
        child: SingleChildScrollView(
          child: Center(                                   // <- centers content block
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Breakpoint.maxContentWidth),
              child: Padding(
                padding: tokens.spacing16Symmetric,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: tokens.spacing4 /* or spacing8 */,
                  runSpacing: tokens.spacing8,
                  children: [heading, ...elevenLinkButtons],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

Key changes versus today: `Alignment.centerLeft` → `Center` + `WrapAlignment.center`/`WrapAlignment.center` (removes the directional `Alignment.centerLeft`, satisfying 5.30 by relying on `Center`/`WrapAlignment` which are already direction-agnostic/direction-aware), fixed `maxHeight: 112` removed in favor of natural height with scroll-if-needed (satisfies 5.29), background and top border added (5.25), link `TextButton`s get a minimum `Size(0, 48)` tap target in compact via `ButtonStyle.minimumSize` sourced from tokens (5.28). The eleven `Key('info-footer-<RouteKind.name>')` buttons, their `onPressed: () => context.go(...)`, their order, and `infoFooterLabel`/`infoFooterHeading` l10n keys are all unchanged.

### 6. Portal (`lib/features/portal/presentation/*`, restyle only)

`PortalPage`, `PortalCarouselView`, `PortalCarouselItem`, `portal_widgets.dart` are restyled to use `BorderedCard`/`StatusBadge`/tokens (rounded photo corners, 1px border instead of heavy shadow, generous spacing) exactly per Requirement 6.13–6.15. No widget is added that renders a map; the `Filter_Bar` wraps the existing country `ChoiceChip`/selector with Design_System chip styling and dispatches the same `PortalCountrySelected` event — no search field of any kind is added (Requirement 6.4). All `Key`s (`portal-login`, `portal-register`, `portal-guide-link`, `portal-empty`, `portal-error`, `portal-carousel`, `portal-report-sighting`, `portal-detail-missing`, `portal-photo-placeholder`) are preserved verbatim.

### 7. Case_Map (`lib/features/case_map/presentation/case_map_view.dart`, restyle + layout only)

- `CaseMapFilterBar` keeps its `ChoiceChip`/`FilterChip` widgets and `Key`s (`map-filter-all/24h/7d/custom`, `map-path-toggle`) but adopts Design_System chip theming and is pinned to the top of the Case_Map region (already the case structurally).
- The existing `_summaryCard` (`map-popup`, `map-popup-last-seen`) becomes the `Detail_Sheet`: at `Breakpoint.expanded` it renders as a side panel (already positioned via `Positioned`/`Align`, restyled to a fixed-width side `Card` docked to one edge of the map region); at compact/medium it is presented as a Material **bottom sheet** styled surface (anchored to the bottom, matching the existing `Positioned(bottom: 28)` placement but using `bottomSheetTheme` tokens for elevation/radius/border). `CaseMapBloc`/`CaseMapState`/`MapLogic` are untouched; only the `Widget` tree around the already-existing popup changes shape/surface.
- `Breakpoint.mapBesideList` (existing, in `breakpoints.dart`) continues to decide the expanded-only side-by-side layout (Requirement 8.8); no new breakpoint logic is introduced.
- No change to tile provider, `TileConfig`, marker logic (`case_map_markers.dart`), or guards in `decideRedirect`.

### 8. Public-page map guard (new, tiny pure helper)

`lib/core/routing/route_kind_classification.dart` (new):

```dart
/// True when [kind] is a Public_Page per Requirement 6/8: reachable without
/// a session and never shows a map. Used only by tests and, optionally,
/// by AppShell to decide whether to pass a map-disabled flag — no routing
/// or guard behavior changes.
bool isPublicPageRouteKind(RouteKind kind) => switch (kind) {
  RouteKind.portal, RouteKind.publicCase, RouteKind.login, RouteKind.register,
  RouteKind.passwordReset, RouteKind.infoHub, RouteKind.infoAbout, RouteKind.infoGuide,
  RouteKind.infoHowItWorks, RouteKind.infoPrevention, RouteKind.infoSafeSharing,
  RouteKind.infoResources, RouteKind.infoFaq, RouteKind.infoContact,
  RouteKind.infoPrivacy, RouteKind.infoTerms => true,
  _ => false,
};
```

This function does not change `decideRedirect`, `routeTemplates`, or any guard — it exists purely so the regression test required by Requirement 18.2 ("Portal and public case detail render no map widget") can be generalized to every Public_Page `RouteKind` without hardcoding a second list in the test file.

### 9. Light/dark/system support across Redesigned_Surfaces (Requirement 19)

**Single rule.** A Redesigned_Surface file outside `lib/core/theme/` obtains every color from `Theme.of(context)` (`colorScheme`, component themes, `textTheme`) or `AppTokens`. It contains no `Color(...)`, `Colors.*`, hex literal, or direct `BrandColors.*` reference. `BrandColors.*` is included in the ban because its values are identical in both themes, which is exactly what a Brightness_Literal is; per-brightness choices belong to `AppTheme.light()`/`dark()`. Widgets do not branch on `theme.brightness` to pick a color; they read the token. The only permitted brightness read in a surface is for non-color data: the logo asset and the tile URL template.

**Theme resolution and switching.**
- `MaterialApp` keeps `theme`/`darkTheme`/`themeMode` (no change). `ThemeMode.system` resolves from `MediaQuery.platformBrightness`, so a platform change rebuilds the theme with no app code (19.2).
- Switching `SettingsCubit.themeMode` (via `ThemeSwitch` or the `profile-theme-selector`) changes only the inherited `Theme`. Route, `Bloc` state, `TextEditingController`s, `ScrollController`s, `PortalBloc` country filter and `CaseMapBloc` selection live above or independently of the theme, so they survive (19.4). The design constraint on surfaces is: never cache a theme-derived value in `State` (`initState`, a `late final` field, or a `static`); read it in `build` or `didChangeDependencies`. Any widget keyed by brightness (for example, a `ValueKey(brightness)` used to force a rebuild) is forbidden because it would recreate `State`.
- `AppTokens.lerp` must interpolate every new color field so `themeAnimationDuration` produces a smooth transition; when Reduced_Motion is on the duration is already zero.

**Per-brightness token values** (all derived from `BrandColors` + `NeutralScale`, no new hexes; `ensureContrast` adjusts derived tones only):

| Token | Light | Dark |
|---|---|---|
| `focusRing` | `forestGreen` (3:1 vs `lightSurface`) | `goldenAmber` or `brightGoldenYellow`, whichever clears 3:1 vs `darkSurface` |
| `hoverOverlay` | 8% `forestGreen` over surface, with a border change as the paired cue | 12% `illuminatedGreen` over surface, with a border change |
| `skeletonBase`/`skeletonHighlight` | neutral scale steps near `lightBackground`/`lightSurface` | neutral steps near `darkSurface`, highlight lighter than base (both themes: >= 1.5:1 between tones and vs surface) |
| `photoBorder` | `hairlineBorder` | one step lighter than `hairlineBorder` so the frame reads on `deepNightBlue` |
| `photoPlaceholderBackground`/`Foreground` | light neutral step / `lightText` tone | `darkSurface` raised step / `darkText` tone |
| `mapOverlaySurface`/`onMapOverlay` | `lightSurface` / `lightText` | `darkSurface` / `darkText` |
| `status.*` | status hues in their light-theme tone | status hues in their dark-theme tone, adjusted to 4.5:1 for text against the badge background |

The skeleton pair is consumed by the existing `SkeletonBox`/`SkeletonList` through a change inside `core/widgets` only; `motion.dart` stays untouched as stated in Component 4, so the shimmer colors are passed in by the wrapper widgets (`SkeletonBox` wrappers read `AppTokens`).

**Skeleton contrast rule (19.15).** The shimmer is decorative and conveys no information, so it is not held to 4.5:1 or 3:1. `skeletonHighlight` against `skeletonBase`, and each of the two tones against the adjacent `surface`/`background`, must reach at least 1.5:1 in both themes. Informative text and icons stay at 4.5:1; interactive borders, focus rings and hover overlays stay at 3:1.

**Photos, placeholders and skeletons in dark theme (19.7, 19.5).** `Case_Card`, public case detail and the carousel item render photos inside a `PhotoFrame` (new, `lib/core/widgets/photo_frame.dart`): `ClipRRect` with `radius12`, a 1px `photoBorder` outline drawn above the image (so a dark photo does not blend into `deepNightBlue`), and, for missing photos, a placeholder using `photoPlaceholderBackground` with an icon in `photoPlaceholderForeground`. The `portal-photo-placeholder` key is preserved on the placeholder. A photo is never dimmed or recolored; only the frame and placeholder change per theme.

**Status badges (19.5).** `StatusBadge` takes `AppTokens.status` for its background, foreground and border, keeping the icon-plus-text pair so status is never color-only. Each status foreground/background pair is a contrast-test row in both themes.

**Case_Map legibility (19.8, 19.9).**
- Tiles: unchanged selection `dark ? AppConfig.tileUrlDark : AppConfig.tileUrlLight` (from `TileConfig.resolve` with the dark fallback `dark_all`). `CaseMapView` already reads brightness for this, which is allowed as non-color data. The redesign moves this choice into one helper, `tileUrlFor(Brightness)`, in `lib/core/config/` so `CaseMapView`, `LocationPicker` and `SightingLocationPicker` share it and a test can assert it.
- Overlays: the Filter_Bar and Detail_Sheet sit on tiles whose luminance the app does not control, so they render on an opaque `mapOverlaySurface` (alpha 1.0, with `mapOverlayBorder` and `elevation2`) and use `onMapOverlay` for text and icons. They never rely on a translucent scrim over tiles. Chips use the themed `chipTheme`, whose selected/unselected colors are derived against `mapOverlaySurface`.
- Attribution: the `map-attribution-text` label is wrapped in a small chip with `mapOverlaySurface` background and `onMapOverlay` text, so it stays legible on light and dark tiles. The `RichAttributionWidget` (`map-attribution`) is given the same themed background through its constructor parameters. `LocationPicker` and `SightingLocationPicker` attribution use the same chip.

**Logo per brightness (19.10).** `AppLogo` is the only place that renders the logo; it already calls `AppTheme.logoAsset(Theme.of(context).brightness)`. The design requires every surface that shows the logo (Shell AppBar, rail, drawer, auth card, onboarding, not-found if applicable) to go through `AppLogo`, with no direct `Image.asset` of either logo file. `Theme.of(context).brightness`, not `MediaQuery.platformBrightness`, is the source, so an explicit `ThemeMode.light` on a dark platform shows the light logo.

**Focus and hover (19.5, 19.6).** `focusRing` and `hoverOverlay` feed `focusColor`/`hoverColor` and `overlayColor` of the button, chip, `InkWell`/list tile and navigation themes. Interactive control borders use `hairlineBorder`-derived `controlBorder` (>= 3:1) rather than the decorative hairline.

### 10. Static brightness-literal guard (test-only)

A test, `test/design_system/no_brightness_literal_test.dart`, scans `lib/**/*.dart` as text. It excludes only `lib/core/theme/**` (the Design_System) and generated files (`*.g.dart`, `lib/l10n/**`). For each remaining file it strips `//` and `///` comments and string literals that are not color constructors, then fails with `path:line` if it finds any of: `Color\(`, `Colors\.` (except `Colors.transparent`), `0x[0-9A-Fa-f]{6,8}`, `#[0-9A-Fa-f]{6}` inside a `Color`/`fromRGBO`/`fromARGB`, `BrandColors\.`. The allow-list is a short, explicit constant in the test file; adding to it requires a comment naming the requirement. It is a regex test over text, so it is intentionally conservative and cannot see colors built through helper functions; the rendered-color assertions in the widget tests (below) cover that gap.

### 11. Photo geometry shared by Portal, Home and public detail (Requirement 20.1, 20.2, 20.11)

**Problem.** `PortalCarouselItem` and `HomeCard` size the photo as `min(width * kPortalPhotoAspect, kPortalPhotoMaxHeight)` with `BoxFit.contain`, but `PortalCaseDetailPage` still uses `CasePhoto(height: 280)` with the default `BoxFit.cover`, which crops. The three call sites repeat the geometry by hand, so the detail page drifted.

**Constants (Design_System).** The photo constants move from `portal_widgets.dart` to a new `lib/core/theme/photo_metrics.dart` (the Design_System owns sizes), and `portal_widgets.dart` re-exports them so existing imports keep compiling:

```dart
const double kPortalPhotoAspect = 0.75;        // height / width of the photo box (4:3 frame)
const double kPortalPhotoMaxHeight = 160;      // carousel and Home card cap (unchanged)
const double kPortalDetailPhotoMaxHeight = 360; // public detail cap (new)
```

`kPortalDetailPhotoMaxHeight = 360` keeps the photo on screen with the facts and actions on a 360x640 phone (about 56% of the height) and does not grow beyond a readable size inside the 1280 px content column. At the 4:3 aspect, 360 px of height is reached at 480 px of width; wider layouts show a 480x360 box centered in the column. Values are layout sizes, not colors, so no brightness handling is needed.

**Shared widget.** `CasePhotoBox` in `lib/core/widgets/case_photo_box.dart` (new) replaces the three hand-written geometries:

```dart
class CasePhotoBox extends StatelessWidget {
  const CasePhotoBox({super.key, required this.photoUrl, required this.width,
      this.maxHeight = kPortalPhotoMaxHeight, this.initial});
  // height = min(width * kPortalPhotoAspect, maxHeight); fit is always BoxFit.contain.
  // Builds CasePhoto(photoUrl, height, fit: BoxFit.contain, initial) inside SizedBox(width: ...).
}
```

- `PortalCarouselItem`: `CasePhotoBox(width: inner, initial: name)`, default cap (same geometry as today).
- `HomeCard`: `CasePhotoBox(width: photoWidth)`.
- `PortalCaseDetailPage`: `LayoutBuilder` reads the available width and renders `CasePhotoBox(width: constraints.maxWidth, maxHeight: kPortalDetailPhotoMaxHeight)`. When the cap binds (width above 480 px), the box is `Center`-aligned with the width reduced to `maxHeight / kPortalPhotoAspect`, so the frame keeps 4:3 instead of stretching. This replaces `CasePhoto(height: 280)`.
- The fit is not a parameter: `BoxFit.contain` is fixed inside the helper so a call site cannot reintroduce `cover`.
- `PhotoFrame` is unchanged (`aspectRatio` default 4/3, 1 px `photoBorder`, `portal-photo-placeholder` key). The helper's height equals `width * 0.75`, so the `AspectRatio(4/3)` inside `PhotoFrame` is satisfied exactly; with the cap, the width reduction keeps that equality.
- Missing photo (20.2): `CasePhoto` already forwards a null or empty URL to the `PhotoFrame` placeholder, so the `portal-photo-placeholder` key survives with the same geometry.

### 12. Dark-green navigation in the light theme (Requirements 20.3 to 20.7, 5.12, 5.14)

**Approach.** Navigation colors become `AppTokens` fields, resolved per theme in `AppTokens.light()`/`dark()`. `AppTheme._build` feeds them to `NavigationBarThemeData`, `NavigationRailThemeData` and `NavigationDrawerThemeData`, and a theme scope (below) feeds them to the non-Material parts of the menu. Surface files read `Theme.of(context)` only and never branch on brightness. The dark values equal today's values, so the dark theme does not change (20.7).

**Tokens** (new fields of `AppTokens`; constructor, `_build`, `copyWith` and `lerp` all updated):

| Token | Light | Dark (unchanged from today) |
|---|---|---|
| `navSurface` | `BrandColors.forestGreen` (`#1E3F20`), no new hue | `BrandColors.darkSurface` |
| `onNavSurface` (labels, icons, switches, sign-out) | `ensureContrast(BrandColors.cream, navSurface)` (>= 4.5:1; cream is already near 12:1) | `onSurface` of the dark scheme |
| `onNavSurfaceMuted` (unselected entries, group label) | `ensureContrast(cream blended 80% over navSurface, navSurface)`, 4.5:1 | `NeutralScale.secondaryText(dark)` |
| `onNavSelected` (selected icon and label) | `onNavSurface` | the current `accent` (primary nudged to 4.5:1) |
| `navIndicator` | `onNavSurface` at 16% alpha over `navSurface`, a translucent light tint | `primary` at 20% alpha |
| `navAccentBar` (3 px leading bar) | `BrandColors.goldenAmber` (about 7:1 on `forestGreen`, passes the 3:1 indicator rule) | `scheme.primary` |
| `navDivider` (1 px edge, group divider) | `ensureContrast(onNavSurface at 40% over navSurface, navSurface, min: 3)` | `hairlineBorder` |
| `navHoverOverlay` | `onNavSurface` at 12% alpha | `hoverOverlay` |
| `navLogoPlate` | `BrandColors.lightSurface` | `null` (no plate) |

`forestGreen` is chosen as the exact surface, not a darker derivative, because white-ish text on it already reaches about 11:1 and it keeps the fixed brand value. Any tone derived from it goes through `ensureContrast`, never a new hex. The `ensureContrast` calls use the existing function in `neutral_scale.dart`.

**Material navigation themes.** `AppTheme._build` replaces `surface`, `indicator`, `selectedIcon`, `unselectedIcon`, `selectedLabel` and `unselectedLabel` in the three navigation themes with `navSurface`, `navIndicator`, `onNavSelected` and `onNavSurfaceMuted`, and uses `navHoverOverlay` for the bar's `overlayColor`. The three themes keep identical values (Requirement 5.11). The 3 px bar in `ResponsiveShell._drawerIcon` reads `tokens.navAccentBar` instead of `colorScheme.primary`.

**Theme scope for the non-Material parts.** `NavigationDrawer` and `NavigationRail` only theme their own destinations. The group label, the logo row, the pinned language/theme switches and the sign-out button read `colorScheme`, `textTheme` and button themes. A new `NavSurfaceScope` widget (`lib/core/layout/nav_surface_scope.dart`) wraps those regions in `Theme(data: base.copyWith(...))` with:
- `colorScheme`: `onSurface` = `onNavSurface`, `onSurfaceVariant` = `onNavSurfaceMuted`, `outlineVariant`/`outline` = `navDivider`, `primary` = `onNavSelected`, `onPrimary` = `navSurface`, `secondaryContainer` = `navIndicator`, `onSecondaryContainer` = `onNavSelected`. `surface` and `surfaceContainer*` are left alone.
- `iconTheme`, `dividerTheme.color` (`navDivider`), `textButtonTheme` and `iconButtonTheme` (foreground `onNavSurface`, overlay `navHoverOverlay`), and `segmentedButtonTheme` (selected: `navIndicator` background with `onNavSelected` text and icon; unselected: transparent with `onNavSurface`; side `navDivider`), so `LanguageSwitch`, `ThemeSwitch` and `SignOutButton` (key `sign-out`) pick the on-nav colors without changes to those widgets.
- `popupMenuTheme` and `menuTheme` restored to the base theme values, so the `ThemeMenu` popup (rail) opens on the normal light surface with dark text and is not rendered light-on-light.

`NavSurfaceScope` reads only tokens and the ambient theme. In the dark theme every token above equals the ambient value, so the scope is a visual no-op. It is applied by `ResponsiveShell` in these places: the whole `NavigationDrawer` column (header, group label, pinned area), the `NavigationRail` including `leading` and `trailing`, and the bottom `NavigationBar`. Its `ColoredBox` behind the pinned area uses `navSurface` (today it reads `navigationDrawerTheme.backgroundColor`, which keeps working because that theme now carries `navSurface`).

**Relationships.**
- `AppBar` (compact only): stays on `surface` with the neutral foreground and 1 px bottom border (Requirement 5.18, 5.19). It is not part of the scope. In the light theme the compact screen therefore has a light top bar and a dark-green bottom bar, which keeps the top bar's logo and actions in neutral colors as 5.19 requires.
- `InfoFooter`: unchanged (`surface`, hairline top border). It sits in the content column, outside the navigation region, so it never inherits the scope.
- Edge divider: `_separated` uses `navDivider` instead of `hairlineBorder` for the navigation's end border.
- Group label (`_groupHeader`): `Divider` and label use the scoped `dividerTheme` and `onSurfaceVariant`, so they resolve to `navDivider` and `onNavSurfaceMuted`.
- Sign-out in expanded/medium: today it sits in the content area's top row (not on the nav), so it keeps the neutral theme there. Where Requirement 20.4 lists sign-out as part of the menu content, only a sign-out rendered inside the nav region gets the scope; the placement stays as it is today.

**Logo legibility decision.** `assets/logo` has `LogoBelenStar_ligth.jpeg` and `LogoBelenStar_dark.jpeg`: opaque JPEGs with their own background, with no transparency. `AppLogo` already clips the image to an 8 px rounded square. Placing the light-theme image directly on `forestGreen` would show a pale square with a hard edge, and recoloring a JPEG is not possible. The chosen option is a light rounded plate behind the mark:
- `AppLogo` gets an `onNavSurface` flag (default false). When true, it wraps the `ClipRRect` in a `DecoratedBox` using `tokens.navLogoPlate` with `AppTokens.radius12` and `AppTokens.padding4`; when `navLogoPlate` is null (dark) nothing is added, so the dark layout and size are unchanged. The flag selects only whether to use the token, so there is no brightness branch in the widget; the existing `AppTheme.logoAsset(brightness)` choice (non-color data) stays.
- With the plate, the app name text next to the logo uses `tokens.onNavSurface` instead of `titleMedium`'s default color. The plate adds 4 px of padding on each side, so the logo column keeps the 24 px vertical spacing from Requirement 5.16 outside the plate.
- `ResponsiveShell` passes `onNavSurface: true` for the drawer header and the rail `leading` default; the compact `AppBar` title keeps `AppLogo()` unchanged. A caller-supplied `leading` builder (from `AppShell`) is built inside `NavSurfaceScope`, and `AppShell` passes the same flag.
- Rejected alternative: a third logo asset for dark backgrounds. It needs a new design asset and would add a new file to maintain; the plate needs none.

### 13. Home card facts (Requirements 20.8 to 20.12)

**`HomeCardItem`** (`lib/features/home/bloc/home_logic.dart`) gains three optional fields. Blocs are unchanged; only this view-model and its two factories change:

```dart
const HomeCardItem({..., this.age, this.lastSeenAt, this.lastSeenAddress});
final int? age;
final DateTime? lastSeenAt;
final String? lastSeenAddress;

factory HomeCardItem.fromRecord(CaseRecord r) => HomeCardItem(
  ...existing fields,
  age: r.data.age,                       // CaseData.age is a required int
  lastSeenAt: r.data.lastSeenAt,         // CaseData.lastSeenAt is a required DateTime
  lastSeenAddress: _nonEmpty(r.data.address),   // CaseData.address is a required String
);
factory HomeCardItem.fromPublic(PublicCase p) => HomeCardItem(
  ...existing fields,
  age: p.age, lastSeenAt: p.lastSeenAt, lastSeenAddress: p.lastSeenAddress,
);
```

`_nonEmpty` returns null for a blank string, so a record with an empty address omits the line instead of showing a blank row (20.10). `props` adds the three fields, so `Equatable` comparison and `HomeBloc` state de-duplication include them.

**Privacy note update.** The doc comment on `fromPublic` ("Copies only the identifier, name, status and photo URL") becomes "Copies the identifier, name, status, photo URL, age, last-seen time and last-seen address, all of which `PublicCase` already exposes publicly". The same fields are what the Portal carousel already shows, so no new data crosses the boundary: `PublicCase` is the server's public projection, and `fromRecord` copies only fields that the Portal also shows. `fromRecord` does not copy contact, medical or `officialCaseNumber`, consistent with Requirement 7.4. The class comment of `HomeCard` ("Read-only public items show only photo, name and status") is updated to match, as is the test in `home_card_test.dart` that asserts it (see Requirement 20.12 and 20.26).

**Shared facts widget.** `CaseFacts` takes a `PublicCase`, which a `CaseRecord` item cannot provide. The facts layout moves into `CaseFactsView` (same file, `portal_widgets.dart`) with primitive parameters:

```dart
class CaseFactsView extends StatelessWidget {
  const CaseFactsView({super.key, required this.fullName, this.age, this.lastSeenAt,
      this.lastSeenAddress, this.status, this.distanceKm, this.showDistance = false, this.statusKey});
}
class CaseFacts extends StatelessWidget {   // public API unchanged
  Widget build(...) => CaseFactsView(fullName: item.fullName, age: item.age, ...);
}
```

The body of today's `CaseFacts.build` moves unchanged: it already omits null age, null time and empty address, and falls back to a plain text when the status is not a known `CaseStatus`. `HomeCard` replaces its own `Text(item.fullName)` and status `Wrap` entry with `CaseFactsView(statusKey: Key('home-status-${item.caseId}'))`, so the `home-status-<id>` key stays on the badge. The likely-match chip (`home-likely-match-<id>`) moves to its own row below the facts; the report-sighting button and its key are unchanged. `HomeCard` keeps its `Semantics` label (`homeCardSemantics`) with the same inputs, so the screen-reader text does not change.

**Layout.** The facts add up to three lines to the card. `HomeCard` already scrolls non-interactively inside `ClipRect`, so a bounded height can not raise an overflow. The Home carousel uses `CaseCarousel` with `kPortalCarouselHeight`, the same height the Portal carousel uses for the same facts, so the extra lines fit as they do in the Portal. The likely chip and report button add height only for staff and reporter cards, which the clip already tolerates; if a test at 2.0 text scale shows clipped content, the fix is a larger carousel height for Home, not a layout change in the card.

### 14. Case detail layout (Requirements 20.13 to 20.21)

**Today.** `_detailSlot` in `lib/app_wiring/route_builders.dart` returns a column with `open-follow-up` and `open-media` as `OutlinedButton`s plus the `PublishSection` inside a `BlocProvider<PublishBloc>`. `CaseDetailView` renders that slot under a "follow-up" `SectionHeader` after the sections grid, only when `caps.showMap && mapSlotBuilder != null`. The action row at the top has history, edit and change status.

**New composition.** `CaseDetailScreen`/`CaseDetailView` get explicit, route-agnostic parameters, because the screen cannot call `context.go`/`AppRoute` itself (those live in `route_builders.dart`):

```dart
final void Function(String caseId)? onOpenFollowUp;  // wired to AppRoute.caseFollowUp(id)
final void Function(String caseId)? onOpenMedia;     // wired to AppRoute.caseMedia(id)
final CaseMapSlotBuilder? publishSlotBuilder;        // builds BlocProvider<PublishBloc> + PublishSection
```

`_detailSlot` is split into `_publishSlot` (the `BlocProvider`/`PublishSection` part, unchanged) and two `context.go` callbacks, all in `route_builders.dart`. Both routes that pass `_detailSlot` today (the detail route and the history route) pass the three new parameters. `mapSlotBuilder` stays as a parameter so existing callers and tests that pass it still render it under the follow-up header; `route_builders.dart` stops passing it, so that header is no longer built. No bloc, repository, capability or route changes.

**Top action row** (replaces the current `Wrap`): history (outlined, unchanged), edit (filled, unchanged), `action-status` ("Change status", shown when `caps.canChangeStatus`) and `open-follow-up` ("Case follow-up", shown when `caps.showMap` and `onOpenFollowUp != null`, which is the visibility the slot had). `open-follow-up` is a plain `FilledButton.icon`. `AppTheme` already sets `filledButtonTheme` to `scheme.secondary`/`onSecondary` (`warmOrange` in light, `brightOrange` in dark), so no style override is needed (20.15). The change-status button keeps `FilledButton.tonal`, so the two adjacent buttons are visually distinct.

**Media section.** `_Section(casesSectionMedia, [_MediaBlock(media), if (caps.canUpload && onOpenMedia != null) FilledButton.icon(key: Key('open-media'), ...)])`, shown below the photos with `AppTokens.space12` spacing (20.14). The label is `mediaScreenTitle` ("Case photos") as today. When `canUpload` is false the button is absent.

**Publish section.** A new `_Section(l10n.casesSectionPublish, [...])` (`BorderedCard` + `SectionHeader`, same as the others), built when `(caps.canPosterReport || caps.canPublish) && publishSlotBuilder != null`. Its child is `publishSlotBuilder(context, r, caps)`, so the `PublishBloc` is still created in `route_builders.dart` with the same constructor arguments and `ValueKey('publish-${caseId}')`. It sits in the sections grid after the media/status sections and before `casesSectionPublishResults` (the existing read-only results block for `caps.showPublishResults`, which is unrelated and unchanged). New l10n key `casesSectionPublish` ("Publicar" / "Publish") in `app_es.arb` and `app_en.arb`, then `flutter gen-l10n`.

`PublishSection` keeps poster/report buttons (`poster-action`, `report-action`, `FilledButton`s already), the async blocks, `publish-conflict`/`publish-failure`, result tiles and retries with their keys. Only `_ChannelPicker` changes:

```dart
const visibleChannels = [Channel.facebook, Channel.whatsapp];   // Channel.tiktok stays in the enum
class _ChannelPickerState extends State<_ChannelPicker> {
  final Set<Channel> _selected = {};          // same state as before
  build: for (final c in visibleChannels)
    SwitchListTile(key: Key('channel-${c.name}'), value: _selected.contains(c),
        title: Text(channelLabel(c)), onChanged: (v) => setState(() => v ? _selected.add(c) : _selected.remove(c)));
  FilledButton(key: Key('publish-submit'), onPressed: valid && !widget.busy ? ... : null)
}
```

- `visibleChannels` is a filter on what the picker offers; `Channel.values`, `isValidChannelSelection`, `PublishBloc`, `PublishResult` and the results list still contain `tiktok`, so a result for TikTok already stored on a case is still displayed with its `result-tiktok` key and retry (20.18).
- The enablement rule is unchanged: `valid = isValidChannelSelection(_selected.map((c) => c.name))` (1 to 3 channels) and `!busy`. Because `_selected` can only contain visible channels, "at least one visible channel on" and "1 to 3 valid" give the same answer (the maximum visible count is 2), which satisfies 20.19 without a second rule.
- The title/hint (`publishChannelsTitle`, `publishChannelsHint`) stay above the switches. The hint text mentions the 1 to 3 limit; since only two channels are visible, the hint wording is kept to avoid a copy change outside this requirement. Switch labels use the capitalized channel name through a small `channelLabel` helper in the file (today the chip shows `c.name` in lowercase). `SwitchListTile` colors come from `switchTheme`/`listTileTheme` in `AppTheme` and need no literals.
- Existing tests that tap `channel-tiktok` or find three chips are updated per Requirement 20.26 (behavior kept: selection drives `publish-submit`).

**Exception to Requirement 4.4.** Requirement 4.4 reserves the accent for main actions and uses neutral/outlined styling elsewhere. Requirement 20.15 makes `open-follow-up` and `open-media`, which were navigation `OutlinedButton`s, orange `FilledButton`s together with `poster-action`, `report-action` and `publish-submit`. This is an intentional, scoped exception: these five are the primary actions of their sections, and the case detail page then has at most five accent buttons, each in a different section or row. No other screen changes its secondary navigation buttons.

**Data flow.** `CaseDetailView` reads `state.record` and `state.capabilities` as today; the new parameters carry only callbacks and a builder, so `CaseDetailBloc` is untouched.

## Data Models

No persisted or transmitted data model changes. This redesign introduces only presentation-local, in-memory value types:

```dart
/// Design token bundle (Requirement 2.1-2.5). Immutable, theme-scoped.
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.spacingScale,   // const [4,8,12,16,24,32,48,64]
    required this.radiusScale,    // const [6,8,12,16]
    required this.hairlineBorder,
    required this.textStyles,     // {display, title, subtitle, body, label, caption}
    required this.elevation1,
    required this.elevation2,
  });
  final List<double> spacingScale;
  final List<double> radiusScale;
  final Color hairlineBorder;
  final Map<String, TextStyle> textStyles;
  final List<BoxShadow> elevation1;
  final List<BoxShadow> elevation2;

  @override
  AppTokens copyWith({...});
  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t);
}
```

Requirement 19 adds the brightness-dependent color fields shown in Component 1 and one small value type, also theme-scoped and immutable:

```dart
/// Badge colors for each case status, one instance per brightness.
class StatusColors {
  const StatusColors({required this.byStatus});
  final Map<CaseStatus, StatusStyle> byStatus; // keyed by the existing status enum
}
class StatusStyle {
  const StatusStyle({required this.background, required this.foreground, required this.border});
  final Color background, foreground, border;
}
```

`lerp` interpolates every color field. The enum key is whatever status type `StatusBadge` already maps today; no new status values are introduced.

Requirement 20 adds only presentation-local values: `HomeCardItem` gains optional `age`, `lastSeenAt` and `lastSeenAddress` (Component 13), `AppTokens` gains the `nav*` colors (Component 12), and `photo_metrics.dart` adds `kPortalDetailPhotoMaxHeight` (Component 11). `Channel.tiktok` stays in the enum and in every model; only the picker's `visibleChannels` list omits it.

No changes to `PublicCase`, `Sighting`, `MapMarker`, `AppRoute`, `RouteKind`, bloc states, or any API/storage model. `BrandColors` constants are unchanged (Requirement 3.1) — this is itself an acceptance criterion and is verified by a property/example test below.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

This feature is primarily declarative UI restyling (theming, layout), which `verify_requirements`/PBT guidance says is generally not suited to property-based testing. Property-based testing IS applicable, however, to the small amount of genuine logic this redesign introduces: the `InfoFooter`'s centering/wrap/overflow behavior across widths and text scales, and the "no map on any Public_Page" invariant across the enumerated set of Public_Page route kinds. Requirement 19 adds no new property. Its criteria are either declarative theming (19.1–19.3, 19.7–19.10), fixed enumerated color pairs (19.5, 19.6, 19.13, 19.15), or a finite surface list rendered under two themes (19.11, 19.12, 19.14), where 100 random iterations find nothing that the full enumeration does not. See the reflection below. All other acceptance criteria (navigation theme consistency, contrast of fixed color pairs, focus-ring/hover styling, filter-bar restyling) are configuration/snapshot/example concerns and are covered in the Testing Strategy as unit, widget, or example tests instead.

### Property 1: InfoFooter link block is horizontally centered at any width

*For any* viewport width between 320 and 2560 px (inclusive) and *for any* text direction (`ltr` or `rtl`), rendering the `InfoFooter` and measuring the bounding box of its heading-plus-eleven-links `Wrap` content SHALL produce a horizontal center that equals the horizontal center of the `InfoFooter`'s own bounding box, within a tolerance of 1 px.

**Validates: Requirements 5.23, 5.30, 5.32**

### Property 2: InfoFooter shows all eleven links without overflow at any width or text scale

*For any* viewport width between 320 and 2560 px and *for any* text scale factor between 1.0 and 2.0, rendering the `InfoFooter` SHALL produce no layout overflow (no `RenderFlex overflowed` / clipped content) and all eleven `Key('info-footer-<RouteKind.name>')` buttons SHALL remain present and reachable (scrolled into view if necessary) in the widget tree.

**Validates: Requirements 5.29, 5.24**

### Property 3: No Public_Page route ever renders a map widget

*For all* `RouteKind` values for which `isPublicPageRouteKind(kind)` is true, building the screen registered for that route (via the app's existing route builders, with a minimal valid auth/bloc state) SHALL produce a widget tree containing zero instances of `FlutterMap`/`CaseMapView`.

**Validates: Requirements 6.3, 8.12, 8.14, 18.2**

### Reflection on redundancy

- Properties 1 and 2 both exercise `InfoFooter` across a width parameter, but they assert different, non-overlapping facts (centering vs. no-overflow/all-links-present), so they are kept separate rather than merged — merging would hide which invariant broke on failure.
- A fourth candidate property, "eleven links keep their routes and order," was considered but dropped: this is a static, data-driven mapping (`infoRouteKinds` → `routeTemplates`) with no varying input to generate over, so it is better covered by the existing explicit-width widget test (Requirement 5.32) than by PBT.
- Candidate "for any surface and any theme, rendering has no exception and no overflow" (19.11) was considered and kept as an enumerated, parametrized widget test, not a property: the domain is the finite surface list times two brightnesses, so enumeration is exhaustive. Likewise "switching mode preserves state" (19.12) is a three-mode example over a mounted screen, and "no Brightness_Literal" (19.14) is a static scan.
- A fifth candidate, "active nav entry is always exactly one of N destinations," was dropped from PBT per the prework: the active/inactive visual treatment is driven by declarative `ThemeData` (Material's own `NavigationBar`/`Rail`/`Drawer` selection rendering), not app-owned transformation logic, so it is covered by a representative widget test instead (see Testing Strategy).

### Decision on Requirement 20 and correctness properties

The three existing properties are unchanged and no property is added for Requirement 20. A candidate property, "for any subset of visible channels, `publish-submit` is enabled iff the subset is non-empty", was considered and rejected: the visible set has two elements, so the whole domain is four subsets, and an enumerated widget test covers it exhaustively (see Testing Strategy). The photo geometry is a closed-form `min(width * 0.75, cap)`, checked at fixed widths on both sides of the cap. The navigation colors are fixed token pairs checked in `contrast_test.dart`. `HomeCardItem` mapping is the one pure input-varying piece, but each field is copied verbatim, and the example tests with and without optional values cover it without a generator.

## Error Handling

- **Theme/token misuse at compile time**: `AppTokens` is a `ThemeExtension`; `Theme.of(context).extension<AppTokens>()!` will throw if a theme is built without attaching it. Both `AppTheme.light()` and `AppTheme.dark()` always attach one, so this is a programmer error caught immediately in any widget test (non-null assertion fails fast with a clear stack trace) rather than a runtime failure mode users can hit.
- **InfoFooter overflow fallback**: if, at extreme text scale, the eleven links plus heading still cannot fit the viewport height, the `SingleChildScrollView` (kept from the current implementation, just no longer height-capped at 112) allows vertical scrolling instead of clipping, directly satisfying Requirement 5.29's `IF` branch.
- **Public-page map guard**: `isPublicPageRouteKind` is a pure, exhaustive `switch` over `RouteKind` (no `default` fallthrough masking new route kinds); adding a new `RouteKind` in the future without updating this function is caught by the Dart analyzer's exhaustiveness check on sealed/enum switches, not a runtime error.
- **Design_System contrast guarantee**: `ensureContrast` only ever nudges a *derived* tone within the Neutral_Scale; it never mutates `BrandColors` values, so Requirement 3.7's adjustment mechanism cannot violate Requirement 3.1 (unchanged brand hex values) even under future palette-adjacent bugs.
- **Case_Map Detail_Sheet restyle**: because `CaseMapBloc`/`CaseMapState` selection logic is untouched, any error in the new side-panel/bottom-sheet rendering is confined to presentation (e.g., a null `selectedSighting` already renders nothing, as today) and cannot corrupt map state.
- **Theme tokens missing for a brightness**: `AppTheme.light()` and `dark()` build `AppTokens` through one shared constructor taking a brightness-specific `NeutralScale`, so a field cannot be set in one theme and forgotten in the other (compile-time required parameters). A widget test fails fast if `extension<AppTokens>()` is null.
- **Theme change during a transition or in-flight screen state**: surfaces hold no theme-derived values in `State`, so a switch mid-form or mid-map-selection only repaints. If a surface violated this rule, the theme-switch test (below) detects it as lost form text, country filter, map selection or scroll offset.
- **Platform brightness change under `ThemeMode.system`**: handled by `MaterialApp`; there is no app-side listener to fail.
- **Photo load failure in dark theme**: the `PhotoFrame` error builder falls back to the same themed placeholder, so a failed image never shows an unframed hole on `deepNightBlue`.
- **Unreadable attribution on unknown tile luminance**: attribution always sits on an opaque `mapOverlaySurface` chip, so a custom `TILE_URL_*` define with unusual tile colors cannot reduce legibility.
- **Existing `Failure`-based error flows** (Portal error, form submission error, data load error) are unchanged in blocs; the redesign only swaps the *visual* presentation (`ErrorStateView`) for the same `Failure.message` and retry callback already wired today.

## Testing Strategy

**Dual approach.** Most of this feature is verified with unit/widget/golden-style example tests because it is primarily declarative theming and layout, per the PBT applicability assessment above. Property-based tests (via the project's existing `glados` dependency, consistent with `theme_mode_codec_property_test.dart` and the `portal_carousel_*_property_test.dart` files) are used only for the two genuinely input-varying behaviors identified: `InfoFooter` layout and the public-page map guard.

### Unit / example tests
- `BrandColors` values unchanged: one test asserting each of the 13 constants equals its documented hex literal (Requirement 3.1, 18.3).
- `contrast_test.dart` extended with the new navigation/app-bar/footer color pairs for both themes (Requirement 3.8, 5.21, 5.26), each a fixed-pair ≥4.5:1 (text) / ≥3:1 (borders) assertion — finite, enumerated pairs, not generated inputs.
- Navigation theme consistency: one test building `AppTheme.light()`/`dark()` and asserting `navigationBarTheme`, `navigationRailTheme`, `navigationDrawerTheme` share the same background/indicator/icon/label colors (Requirement 5.11).
- Active-vs-inactive destination styling: a representative widget test per breakpoint (compact/medium/expanded) with a small destination list, asserting the selected index renders with the tinted indicator/primary color and others render neutral (Requirement 5.4, 5.14, 5.15).
- `AppBar` restyle: widget test asserting `lightSurface`/`darkSurface` background, 1px bottom border, neutral foreground, in both themes (Requirement 5.18, 5.19).
- `InfoFooter` explicit widths (360, 768, 1280 px): widget test confirming the eleven `Key('info-footer-<RouteKind.name>')` buttons exist, are tappable, and `context.go` is invoked with the same routes/order as today (Requirement 5.32, 5.31).
- Portal: existing `portal_carousel_*` tests continue to pass unmodified (logic untouched); new widget test asserting the `Filter_Bar` exposes only a country control (no text/search field) (Requirement 6.4).
- Case_Map Detail_Sheet: widget tests confirming side-panel rendering at expanded width and bottom-sheet-styled rendering at compact/medium width, reusing existing `map-popup`/`map-popup-last-seen` keys (Requirement 8.15).
- Focus ring / hover: one representative interactive control (e.g., a nav destination or a button) tested for a visible focus highlight on keyboard focus and a background/border change on pointer hover (Requirement 4.8, 4.9).
- Reduced-motion: existing coverage in `motion.dart`/carousel tests is unchanged; no new motion code is introduced by this design.

### Property-based tests (via `glados`, ≥100 iterations each)
- **Feature: flutter-ui-ux-redesign, Property 1: InfoFooter link block is horizontally centered at any width** — generates random widths in [320, 2560] and both `TextDirection` values, renders `InfoFooter` inside a sized `MediaQuery`/`Directionality` host, and asserts `measured link-block center == footer center` within 1 px.
- **Feature: flutter-ui-ux-redesign, Property 2: InfoFooter shows all eleven links without overflow at any width or text scale** — generates random widths in [320, 2560] and text scale factors in [1.0, 2.0], renders `InfoFooter`, asserts `tester.takeException()` is null (no overflow) and all eleven footer link keys are found (scrolling into view first if needed).
- **Feature: flutter-ui-ux-redesign, Property 3: No Public_Page route ever renders a map widget** — iterates over every `RouteKind` for which `isPublicPageRouteKind` is true (an enumerated/exhaustive domain rather than a random generator, since the domain is small and fixed), builds each route's screen with minimal valid state, and asserts `find.byType(FlutterMap)` and `find.byType(CaseMapView)` both find nothing. Run as a single parametrized test iterating the full enumeration (equivalent to the "for all" guarantee over this finite domain) rather than 100 random draws, since the input space is the fixed, small set of `RouteKind` values.

### Light/dark/system tests (Requirement 19)

These are example and enumerated tests, with no golden image comparison (19.11). PBT does not apply, for the reasons in the property reflection.

**Shared helper** `test/support/pump_in_themes.dart`:
```dart
enum ThemeCase { light, dark }

/// Pumps [child] inside a MaterialApp using AppTheme.light()/dark() with the
/// given mode, localizations, a sized MediaQuery and required blocs, then
/// returns after pumpAndSettle.
Future<void> pumpInTheme(WidgetTester t, Widget child, {
  required ThemeMode mode, Size size = const Size(360, 800), double textScale = 1.0,
  Brightness platform = Brightness.light, List<BlocProvider> providers = const [],
});

/// Runs [body] once per theme: registers one testWidgets per ThemeCase and
/// asserts, after the body's pump, that no exception was thrown
/// (tester.takeException() == null) and that no RenderFlex overflow was reported.
void testInBothThemes(String name, Widget Function() build, {...extra checks});

/// Walks the rendered tree and returns every resolved color from Text styles,
/// Icon colors, DecoratedBox/Material/Ink decorations and Border sides.
Set<Color> renderedColors(WidgetTester t);
```
- A `redesignedSurfaces` registry lists each Redesigned_Surface (Shell at three breakpoints, AppBar, rail, drawer, bottom bar, `InfoFooter`, Portal carousel and `Case_Card`, public detail, auth screens, onboarding, each Form_Screen, profile, media, admin screens, each Info_Page, loading/empty/error views, `CaseMapView` with `Filter_Bar` and `Detail_Sheet`, dialog, snackbar, bottom sheet, `SkeletonBox`). One parametrized loop runs `testInBothThemes` over the registry, so adding a surface to the registry is the only step to cover it in both themes.
- Each case asserts: no exception, no overflow, and `renderedColors` is a subset of the active theme's palette (the `ColorScheme` colors, `AppTokens` colors, component-theme colors, and their alpha variants). Because `renderedColors` ignores colors built from outside the palette, the same check fails when a Brightness_Literal slips in through a helper that the static scan cannot see. Flutter framework defaults (`Colors.transparent`, ink splash from the theme) are in the allowed set.
- Logo: for each surface that shows the logo, assert the `Image` asset name equals `AppTheme.logoAsset(brightness)` in each theme and that `ThemeMode.light` on a dark platform shows the light logo (19.10).
- Dark photo treatment: pump `Case_Card` and public detail with a photo and with none; assert a `PhotoFrame` border color equals `AppTokens.photoBorder` and the placeholder uses `photoPlaceholderBackground` (19.7).
- Map: in dark, assert the `TileLayer` `urlTemplate` equals `AppConfig.tileUrlDark`; in light, `tileUrlLight` (a test of `tileUrlFor(Brightness)` plus one `CaseMapView` widget check). In both, `map-attribution-text`, the Filter_Bar and `map-popup` use `mapOverlaySurface`/`onMapOverlay` and their contrast is covered in `contrast_test.dart` (19.8, 19.9).

**Theme-switch test** `test/design_system/theme_switch_state_test.dart` (19.4, 19.12): mount the real `App` (or the router with `SettingsCubit`) with an in-memory settings store, then navigate to a representative stateful screen per area: a form with typed text, the Portal with a country filter selected, the Case_Map with a selected sighting, and a scrolled list. Cycle `themeModeChanged` through light → dark → system (with `platformBrightness` set to dark, then flipped to light via `tester.platformDispatcher.platformBrightnessTestValue`) → light. After each change and `pumpAndSettle`, assert: the router's current location is unchanged, the `TextEditingController` text is unchanged, the Portal selected country is unchanged, `CaseMapState.selectedSighting` is unchanged, the `ScrollController.offset` is unchanged, `Theme.of(context).brightness` equals the expected effective brightness, and the same `State` object instance is still mounted (compare `tester.state(find.byType(...))` identity before and after).

**Contrast pairs in both themes** (extend `contrast_test.dart`, 19.5, 19.6, 19.13, 19.15). Enumerated tables, each run for `AppTheme.light()` and `AppTheme.dark()`:
- ≥ 4.5:1 (text and informative icons): body/secondary/caption text on `surface` and `background`; each `status` foreground on its background; `onMapOverlay` on `mapOverlaySurface`; placeholder foreground on `photoPlaceholderBackground`; navigation active/inactive text and icons.
- ≥ 1.5:1 (decorative skeleton, 19.15): `skeletonHighlight` against `skeletonBase`, and `skeletonBase` and `skeletonHighlight` each against the adjacent `surface`/`background`. The test file documents that the shimmer is decorative and intentionally below 3:1.
- ≥ 3:1 (non-text UI): `controlBorder` against `surface`; `focusRing` against `surface` and `mapOverlaySurface`; `hoverOverlay` composited over `surface` against `surface` where it is the only hover cue; `photoBorder` against `background`; `mapOverlayBorder` against the darkest and lightest representative tile colors (light tile ≈ `lightBackground`, dark tile ≈ `deepNightBlue`).
- Tests compute the contrast ratio with the existing helper in `contrast_test.dart` and composite any translucent token over its backdrop first.

**Static guard** `test/design_system/no_brightness_literal_test.dart` (19.14): the scan described in Component 10. It also has a self-test: a fixture string containing `Color(0xFF000000)`, `Colors.red` and `BrandColors.forestGreen` must be flagged, and a fixture using `Theme.of(context).colorScheme.primary` must not. This guards the scanner against silently matching nothing.

### Requirement 20 tests (visual review adjustments)

All widget tests below run in light and dark through `testInBothThemes` (Requirement 20.22 to 20.25).

- **Public detail photo (20.1, 20.2, 20.22)**: pump `PortalCaseDetailPage` with a case that has a photo. Assert the `Image` inside `PhotoFrame` has `fit == BoxFit.contain` and the `PhotoFrame` box has `width / height == 4/3` (0.75 height ratio) at widths 360 and 480, and at 900 where the cap binds (`height == kPortalDetailPhotoMaxHeight`, width reduced to 480, ratio still 4/3). With no photo, `portal-photo-placeholder` is found with the same ratio. A unit test checks `CasePhotoBox` height `min(w * 0.75, cap)` for a few widths on both sides of each cap.
- **Navigation colors (20.3 to 20.7, 20.23)**: in light, pump the shell at compact, medium and expanded widths; assert the `NavigationBar`, `NavigationRail` and `NavigationDrawer` themes resolve to `tokens.navSurface == BrandColors.forestGreen`, the active entry shows `navIndicator` and a 3 px `navAccentBar`, the group label, switches (`language-menu` area, `theme-switch`), and `sign-out` use `onNavSurface`/`onNavSurfaceMuted`, and `ThemeMenu`'s popup items keep dark text on a light surface. In dark, assert every nav token equals the previous value (`darkSurface`, `primary`-based indicator, `hairlineBorder`) and `navLogoPlate` is null.
- **Logo (20.6)**: in light, the nav header `AppLogo(onNavSurface: true)` has a `DecoratedBox` with `navLogoPlate`; in dark there is none and the size is unchanged; the compact `AppBar` logo has no plate.
- **Contrast** (`contrast_test.dart`, both themes): `onNavSurface`, `onNavSurfaceMuted` and `onNavSelected` against `navSurface` and against `navIndicator` composited over `navSurface` at 4.5:1; `navAccentBar`, `navDivider` and `navHoverOverlay` composited over `navSurface` at 3:1 (hover where it is the only cue); `navLogoPlate` against `navSurface` at 3:1. The existing 5.21 rows for active/inactive entries are re-pointed to these tokens.
- **Token guard**: the existing `no_brightness_literal_test.dart` keeps passing: `NavSurfaceScope`, `AppLogo`, `ResponsiveShell` and `PublishSection` use no `Color(...)`, `Colors.*` or `BrandColors.*` outside `lib/core/theme/**`.
- **Home card facts (20.8 to 20.12, 20.24)**: pump `HomeCard` for a public item and for a `CaseRecord` item with all fields; assert name, age, last-seen time, address and status badge (`home-status-<id>`) are below the photo, the photo `fit` is `BoxFit.contain` at the 0.75 ratio, and the likely-match chip (staff), the report button (reporter) and the semantics label still work. Pump items with null age, null time and null or blank address and assert those lines are absent, with no `SizedBox` gap or placeholder text. Unit tests for `HomeCardItem.fromPublic` and `fromRecord` check the three new fields and that a blank record address maps to null. `home_card_test.dart` and any test asserting that public items show only photo, name and status are updated to the new behavior with a comment (20.12, 20.26).
- **Case detail layout (20.13 to 20.21, 20.25)**: with capabilities that allow status change, upload, poster and publish: `open-follow-up` and `action-status` are in the same top row (same ancestor `Wrap`), `open-follow-up` is a `FilledButton`, and tapping it calls `onOpenFollowUp(caseId)`. `open-media` is inside the media section card when `canUpload` is true and absent when false. The Publish section (`BorderedCard` with its `SectionHeader`) exists when `canPosterReport || canPublish`, contains `poster-action`, `report-action`, the channel switches and `publish-submit`, and is absent when both are false. `channel-facebook` and `channel-whatsapp` are `SwitchListTile`s, `channel-tiktok` is not found, and `PublishBloc` still receives `Channel.tiktok` data when a stored `result-tiktok` exists (the result tile renders). `publish-submit` is disabled with no switch on, enabled after turning on either one or both, and disabled again after turning all off; while `busy` it stays disabled. `PublishSubmitted` carries exactly the selected channels. An enumerated test covers the four subsets of `[facebook, whatsapp]`. `route_builders` wiring is checked with a small test that `open-follow-up` navigates to `AppRoute.caseFollowUp(id)` and `open-media` to `AppRoute.caseMedia(id)`.
- **Existing tests (20.26)**: tests that find `OutlinedButton` for `open-follow-up`/`open-media`, `FilterChip` for `channel-*`, or a `channel-tiktok` chip are updated for the new widget types and the hidden TikTok, with a comment citing Requirement 20; the behavior they verify (selection drives submit, results and retries) is kept.

### Regression safety net
- Full existing `flutter test` suite (unit, widget, property, e2e, integration) must continue to pass unmodified in intent — any test that only asserted a visual detail being replaced (e.g., `surfaceContainerLow` footer background, `Alignment.centerLeft`) is updated to assert the same *behavior* with the new presentation, per Requirement 1.8, and the change is documented in the test file's comment.
- `flutter analyze` must show no new warnings versus the pre-redesign baseline (Requirement 17.1).
- A new widget test verifies the Portal and public case detail screens render no `FlutterMap`/map-related widget, satisfying Requirement 18.2 directly (in addition to the enumerated Property 3 above, which covers all Public_Page kinds).
