# Implementation Plan: Sidebar Public Pages Navigation

## Overview

The implementation language is Dart (Flutter), as used by the design. The work proceeds bottom-up: localized Short_Labels, a shared title lookup, the per-destination attributes in `ResponsiveShell`, then the Info_Group wiring in `AppShell`. The settings defaults (English and Light) change next, followed by the new `ThemeSwitch` and `ThemeMenu` widgets and their placement in `AppShell` below the Language_Selector. All code lives under `flutter_client/`. No route, guard or Info_Page changes.

## Tasks

- [x] 1. Add Short_Label localization keys
  - [x] 1.1 Add the ten `infoNav*` keys to the ARB files and regenerate localizations
    - Add `infoNavAbout`, `infoNavGuide`, `infoNavHowItWorks`, `infoNavPrevention`, `infoNavSafeSharing`, `infoNavResources`, `infoNavFaq`, `infoNavContact`, `infoNavPrivacy`, `infoNavTerms` with an `@key` description each, next to `infoNavLabel`, in `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`
    - Use the Spanish and English values from the design's Short_Label table
    - Run `flutter gen-l10n` to regenerate `app_localizations.dart`, `app_localizations_es.dart` and `app_localizations_en.dart`; do not edit the generated files by hand
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 6.2_

  - [x] 1.2 Write localization test for Short_Labels
    - Create `test/l10n/info_short_labels_test.dart`
    - Verify that the ten new keys plus `infoNavLabel` exist, are non-empty and have at most 20 characters in `AppLocalizationsEs` and `AppLocalizationsEn`
    - _Requirements: 8.6, 2.4, 2.5_

- [x] 2. Expose the full Info_Page title lookup
  - In `lib/app_wiring/info_footer.dart`, rename the private `_infoLabel` to a public `infoPageTitle(AppLocalizations l10n, RouteKind kind)` and update the footer's own uses
  - Keep the footer's output and links unchanged
  - _Requirements: 2.6, 2.7, 7.2_

- [x] 3. Extend ResponsiveShell with per-destination attributes
  - [x] 3.1 Add `showInCompact`, `indented` and `tooltip` to `ShellDestination`, and `compactSelectedIndex` and `groupLabel` to `ResponsiveShell`
    - Defaults: `showInCompact = true`, `indented = false`, `tooltip = null`, so existing callers compile unchanged
    - Compact: build the `NavigationBar` from destinations with `showInCompact`, map the tapped index back to the full-list index, and use `compactSelectedIndex` when given
    - Medium: build rail destinations with a 20 px icon when `indented`, keep the existing scroll wrapper, wrap the label in `Tooltip` and set a semantic label from `tooltip`
    - Expanded: wrap the icon in `Padding(EdgeInsetsDirectional.only(start: 16))` when `indented`, wrap the label in `Tooltip`, and place a zero-size `Semantics(header: true, label: groupLabel)` sibling directly before the first Info_Group destination without wrapping any destination
    - Use theme colors only
    - _Requirements: 1.7, 2.7, 3.1, 3.3, 3.4, 3.5, 3.6, 4.5, 5.1, 5.2, 5.3, 5.4, 5.5_

  - [x] 3.2 Write widget tests for ResponsiveShell
    - Extend the existing `ResponsiveShell` test file, or create `test/core/layout/responsive_shell_test.dart` if none exists
    - Compact shows only `showInCompact` destinations and maps the tapped index to the full list
    - Expanded and medium show every destination, indented entries are offset, and tooltips and selected state are exposed
    - At 200% text scale and a short viewport, the last destination can be scrolled to and found
    - _Requirements: 1.7, 3.1, 3.5, 3.6, 5.3, 5.5_

- [x] 4. Wire the Info_Group into AppShell
  - [x] 4.1 Build the Info_Group and selection logic in `lib/app_wiring/app_shell.dart`
    - Add `showInCompact`, `indented` and `tooltip` to `_Dest`
    - Add `_infoGroup(l10n)` that builds entries from `infoRouteKinds` and `routeTemplates`, with Short_Labels from `AppLocalizations`, icons from the design's mapping, `showInCompact: k == RouteKind.infoHub`, `indented: k != RouteKind.infoHub`, and `tooltip: infoPageTitle(l10n, k)`
    - Replace the single `/info` entry with `..._infoGroup(l10n)` in both the authenticated and anonymous branches of `_destinationsFor`, leaving role entries and their order unchanged
    - Add `_selectedIndex(dests, route, path)`: for info kinds, select the entry whose path equals `routeTemplates[route.kind]`; otherwise use `selectedIndexFor`
    - Compute `compactSelectedIndex` as the position of `/info` in the compact subset on any Info_Page, and pass it and `groupLabel` (`infoNavLabel`) to `ResponsiveShell`
    - Make `_selectedIndex` reachable from tests (for example a top-level `@visibleForTesting` function)
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 2.1, 2.2, 2.7, 3.2, 4.1, 4.2, 4.3, 4.4, 4.5, 5.4, 6.1, 7.1, 7.3, 7.4, 7.5_

  - [x] 4.2 Write widget tests for AppShell navigation
    - Extend `test/app_wiring/app_shell_test.dart`
    - Expanded breakpoint: eleven Info_Entries in order below the existing destinations, in Spanish and English (set the locale explicitly), for anonymous and each Profile_Group
    - Medium breakpoint: eleven Info_Entries in order
    - Compact breakpoint: Bottom_Bar destinations unchanged, and "Información" selected on any Info_Page
    - Tapping each Info_Entry navigates to its `routeTemplates` path
    - Visiting an Info_Page selects only its entry; a non-info route selects no Info_Entry
    - Info_Footer and its eleven links are unchanged
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 4.1, 4.2, 4.3, 4.5, 7.1, 7.2, 7.4_

  - [x] 4.3 Write property test for trailing slash selection
    - Add to `test/app_wiring/app_shell_test.dart` using `glados`, at least 100 iterations
    - **Property 1: Trailing slash does not change selection**
    - Generate one of the ten non-hub `RouteKind` values, parse `routeTemplates[kind]` with and without a trailing slash through `RouteCodec.parse`, and assert `_selectedIndex` returns the same index
    - **Validates: Requirements 4.4, 8.5**

- [x] 5. Change settings defaults to English and Light
  - [x] 5.1 Update `SettingsCubit`, `SettingsState` and `ThemeModeCodec` defaults
    - In `lib/features/settings/bloc/settings_cubit.dart`, set `SettingsCubit.defaultLocale` to `Locale('en')`, add `static const ThemeMode defaultThemeMode = ThemeMode.light`, and make `SettingsState` default `themeMode` and `locale` to these constants
    - Make the locale decoding return `defaultLocale` for null, unsupported or malformed `bs.locale` values; keep supported locales `es` and `en`
    - In `lib/core/theme/theme_mode_codec.dart`, add an explicit `'system'` branch and make `decode` return `ThemeMode.light` for null, unknown or malformed values; leave `encode` and `effectiveBrightness` unchanged
    - Leave `themeModeChanged`, `load` and `app.dart` unchanged
    - _Requirements: 6.3, 6.4, 6.5, 10.1, 10.3, 10.4, 10.5, 10.6, 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.8_

  - [x] 5.2 Update existing tests that assume Spanish or `ThemeMode.system` defaults
    - Update `test/features/settings/bloc/settings_cubit_test.dart` and `test/core/theme/theme_mode_codec_test.dart` to assert `Locale('en')` and `ThemeMode.light` where they asserted `Locale('es')` or `ThemeMode.system` as defaults
    - Search `test/` for widget tests that render Spanish text without setting a locale and set `locale: const Locale('es')` explicitly on their harness
    - Do not change tests that already set the locale or store values explicitly
    - _Requirements: 14.9, 14.13, 14.14_

  - [x] 5.3 Write property test for ThemeModeCodec round-trip
    - Extend `test/core/theme/theme_mode_codec_test.dart` using `glados`, at least 100 iterations
    - **Property 2: ThemeModeCodec round-trip**
    - Generate one of `ThemeMode.light`, `ThemeMode.dark`, `ThemeMode.system` and assert `ThemeModeCodec.decode(ThemeModeCodec.encode(mode)) == mode`
    - **Validates: Requirements 10.8**

  - [x] 5.4 Write unit tests for the new defaults
    - Extend `test/features/settings/bloc/settings_cubit_test.dart`: with an empty Settings_Store `load()` yields `Locale('en')` and `ThemeMode.light`; an unsupported `bs.locale` value yields `Locale('en')`; a mode set with `themeModeChanged` is written under `bs.themeMode` and read back by `load()`; a failing store read or write keeps the current state
    - Extend `test/core/theme/theme_mode_codec_test.dart`: `decode(null)` and any string other than `light`, `dark`, `system` yield `ThemeMode.light`; `decode('system')` yields `ThemeMode.system`
    - _Requirements: 13.4, 13.5, 14.10, 14.11, 14.12, 10.4, 10.5, 10.6_

- [x] 6. Add the Theme_Selector
  - [x] 6.1 Create `ThemeSwitch`, `ThemeMenu` and `selectedThemeOption`
    - Create `lib/features/settings/presentation/theme_switch.dart`
    - `selectedThemeOption(ThemeMode mode, Brightness platform)` returns `light` or `dark`, using `ThemeModeCodec.effectiveBrightness` for a stored `system`
    - `ThemeSwitch` (key `theme-switch`): `SegmentedButton<ThemeMode>` with Light and Dark segments, each with an icon and the labels `l10n.themeLight` and `l10n.themeDark`; wrapped in `Semantics(container: true, label: l10n.theme)`; style with `tapTargetSize: MaterialTapTargetSize.padded` and `minimumSize: Size(48, 48)`; selection calls `SettingsCubit.themeModeChanged`
    - `ThemeMenu` (key `theme-menu`): `PopupMenuButton<ThemeMode>` with tooltip `l10n.theme`, icon `Icons.brightness_6_outlined`, and `CheckedPopupMenuItem` for Light and Dark; selection calls `SettingsCubit.themeModeChanged`
    - Read the mode with `context.select` on `SettingsCubit`, the platform brightness with `MediaQuery.platformBrightnessOf`, and use theme colors and localization keys only
    - _Requirements: 9.2, 9.3, 9.5, 9.7, 9.8, 11.1, 11.2, 11.4, 12.1, 12.2, 12.3, 12.4, 12.5, 12.7_

  - [x] 6.2 Write widget tests for `ThemeSwitch` and `ThemeMenu`
    - Create `test/features/settings/presentation/theme_switch_test.dart`
    - `ThemeSwitch` shows exactly Light and Dark in Spanish and in English; the active mode is marked selected
    - With a stored `system` mode and each platform brightness, `selectedThemeOption` and the widget mark the matching option
    - Selecting an option updates `SettingsCubit.state.themeMode` and writes `bs.themeMode`
    - `ThemeMenu` tooltip equals `l10n.theme` and the active item is checked
    - Each segment is at least 48 by 48 logical pixels
    - _Requirements: 9.2, 9.5, 9.7, 9.8, 11.3, 12.3, 12.4, 12.5, 10.7_

  - [x] 6.3 Place the Theme_Selector in `AppShell` below the Language_Selector
    - In `lib/app_wiring/app_shell.dart`, choose the variant with `Breakpoint.of(MediaQuery.sizeOf(context).width)`
    - Expanded: `trailing` becomes a `Column(crossAxisAlignment: start, mainAxisSize: min)` with `FittedBox(LanguageSwitch)`, `SizedBox(height: 12)`, `FittedBox(ThemeSwitch)`
    - Medium: add `SizedBox(height: 8)` and `ThemeMenu` after `_LanguageMenu` in the `leading` column
    - Compact: `trailing` becomes a `FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight)` around a `Row(mainAxisSize: min)` with `LanguageSwitch`, `SizedBox(width: 8)`, `ThemeSwitch`
    - Keep the Language_Selector widgets, the destination list and the Bottom_Bar destinations unchanged; show the selector for the anonymous Visitor and every Profile_Group
    - _Requirements: 9.1, 9.3, 9.4, 9.6, 9.9, 9.10, 9.11, 12.6, 12.8, 1.7_

  - [x] 6.4 Write widget tests for Theme_Selector placement and effect
    - Create `test/app_wiring/app_shell_theme_test.dart`
    - Expanded: `ThemeSwitch` appears below `LanguageSwitch`, in Spanish and English
    - Medium: `ThemeMenu` follows the language menu; compact: `ThemeSwitch` follows `LanguageSwitch` in the app bar
    - Selecting Dark then Light changes `MaterialApp.themeMode` accordingly; the profile screen selector shows the same mode
    - Selector present for the anonymous Visitor and each Profile_Group; Bottom_Bar destinations unchanged
    - At 200% text scale the two selectors do not overlap each other or the destinations, and they stay reachable on a short viewport
    - _Requirements: 13.1, 13.2, 13.3, 9.4, 9.6, 9.9, 9.10, 10.7, 12.6, 12.8, 13.6_

- [x] 7. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- `app_localizations*.dart` are generated by `flutter gen-l10n` and must not be edited by hand
- Property test 4.3 validates the trailing slash property and 5.3 validates the codec round-trip; other behavior is covered by example-based tests
- Task 5.2 updates existing tests and is not optional, because the new defaults would otherwise break the current suite

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "2", "3.1", "5.1"] },
    { "id": 1, "tasks": ["1.2", "3.2", "4.1", "5.2", "6.1"] },
    { "id": 2, "tasks": ["4.2", "5.3", "6.2", "6.3"] },
    { "id": 3, "tasks": ["4.3", "5.4", "6.4"] },
    { "id": 4, "tasks": ["7"] }
  ]
}
```
