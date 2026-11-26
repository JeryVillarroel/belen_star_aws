# Design Document

## Overview

The Shell lists one navigation destination, "Información", that opens the Info_Hub. This feature adds the other ten Info_Pages as destinations below it in the Side_Menu (navigation rail at the medium breakpoint, navigation drawer at the expanded breakpoint). The compact Bottom_Bar is unchanged.

The feature also adds a Theme_Selector (Light or Dark) directly below the Language_Selector in every layout, and changes the defaults: English language and Light theme (Requirements 6.3 to 6.5, 9 to 14). The theme infrastructure already exists (`AppTheme.light/dark`, `themeMode` in `app.dart`, `SettingsCubit.themeModeChanged`, `ThemeModeCodec`, the keys `theme`, `themeLight`, `themeDark`), so the new work is one control, its placement, and the default values.

The change touches no route, guard or page. It touches these places:

1. `lib/app_wiring/app_shell.dart` builds the destination list and the selected index, and places the Theme_Selector under the Language_Selector in the `leading` and `trailing` slots.
2. `lib/core/layout/responsive_shell.dart` learns three optional per-destination attributes: hidden in the Bottom_Bar, indented, and tooltip. Its `leading` and `trailing` slots are reused for the Theme_Selector, so the Theme_Selector needs no new parameter.
3. `lib/app_wiring/info_footer.dart` exposes its existing title lookup so the Shell reuses the full titles for tooltips.
4. `lib/l10n/app_es.arb`, `lib/l10n/app_en.arb` and the generated `app_localizations*.dart` gain ten Short_Label keys. The theme keys already exist and are reused.
5. `lib/features/settings/presentation/theme_switch.dart` (new) holds `ThemeSwitch` (segmented button) and `ThemeMenu` (popup button). `ThemeMenu` could live in `app_shell.dart` next to `_LanguageMenu`; it is kept in the new file so both variants are tested together.
6. `lib/features/settings/bloc/settings_cubit.dart` and `lib/core/theme/theme_mode_codec.dart` change their defaults to English and Light.

### Findings from the code that shape the design

- `AppShell._destinationsFor` already appends one `_Dest('/info', Icons.info_outline, l10n.infoNavLabel)` after the role entries (authenticated) or after Portal and Sign in (anonymous). The Info_Group goes where that entry is, so Requirement 1.3 holds for every Profile_Group.
- `info_footer.dart` already defines `infoRouteKinds`, the eleven kinds in the order of the "Proposed set of pages" table. `route_codec.dart` defines `routeTemplates` with the path of every kind. The Shell builds both order and paths from these two constants (Requirements 3.2, 7.4).
- `AppShell` currently selects the info destination with `infoRouteKinds.contains(route.kind) ? dests.length - 1 : selectedIndexFor(...)`. Selection depends on `route.kind`, not on the raw path, so the trailing-slash case (Requirement 4.4) is decided by `RouteCodec.parse`.
- `ResponsiveShell` renders the same `destinations` list in all three layouts. The rail is already wrapped in a `SingleChildScrollView` (Requirement 3.6) and the drawer is a scrolling list. The drawer width already scales with the text scale up to 2x (Requirement 3.5).
- `NavigationDrawer` counts only its direct `NavigationDrawerDestination` children for `selectedIndex`. A wrapper such as `Semantics` around a destination would break the index, so grouping semantics cannot wrap the destinations.
- The language control sits in three places today. `AppShell` passes `trailing: FittedBox(LanguageSwitch())` (a `SegmentedButton<String>` reading `SettingsCubit.state.locale`). `ResponsiveShell` renders `trailing` in the AppBar `actions` (compact, inside a `Flexible`) and at the end of the `NavigationDrawer` children (expanded). It does not render `trailing` at the medium breakpoint; there `AppShell.leading` returns a `Column` with the logo and `_LanguageMenu` (a `PopupMenuButton` with the tooltip `l10n.language`) above the rail destinations.
- `SettingsCubit` already has `themeModeChanged(ThemeMode)`, which emits the state and then writes `ThemeModeCodec.encode(mode)` under `bs.themeMode` inside a `try/catch` that swallows storage errors. `load()` reads both keys inside one `try/catch` and keeps the current state on failure. These behaviors satisfy Requirements 10.2 and 10.6 unchanged.
- The profile screen already has `SegmentedButton<ThemeMode>` (`profile-theme-selector`) with Light, Dark and System, bound to the same cubit state. Both controls read and write one source of truth, so Requirement 10.7 holds without extra code.
- Current defaults to change: `SettingsState.themeMode = ThemeMode.system`, `SettingsCubit.defaultLocale = Locale('es')`, and `ThemeModeCodec.decode` falls back to `ThemeMode.system`. `app.dart` builds `MaterialApp` from `SettingsCubit` state (`settings.themeMode`, `settings.locale`) and `SettingsCubit(store)` starts with `const SettingsState()`, so the first frame, before `load()` completes, already uses the state defaults. Changing the defaults in the cubit is enough for Requirement 14.7; `app.dart` needs no edit.
- The l10n keys `theme`, `themeLight`, `themeDark`, `themeSystem` exist in both ARB files ("Tema/Claro/Oscuro" and "Theme/Light/Dark").
- `app_localizations.dart` is generated by `flutter gen-l10n` from the ARB files. It is never edited by hand. `infoNavLabel` ("Información") already exists and stays the Info_Hub Short_Label. Full titles already exist as `infoHubTitle`, `infoAboutTitle`, ..., `infoTermsTitle`.

## Architecture

```mermaid
flowchart LR
    A[AuthBloc state] --> B[AppShell._destinationsFor]
    R[AppRoute.kind] --> C[AppShell selection]
    K[infoRouteKinds + routeTemplates] --> B
    L[AppLocalizations] --> B
    B --> D[List of ShellDestination]
    C --> S[selectedIndex / compactSelectedIndex]
    D --> RS[ResponsiveShell]
    S --> RS
    RS -->|compact| BB[NavigationBar: showInCompact only]
    RS -->|medium| NR[NavigationRail: all entries, scrolls]
    RS -->|expanded| ND[NavigationDrawer: all entries, indent]
    SC[SettingsCubit] --> TS[ThemeSwitch / ThemeMenu]
    TS -->|themeModeChanged| SC
    SC -->|themeMode, locale| APP[MaterialApp in app.dart]
    SC <--> KV[Settings_Store: bs.themeMode, bs.locale]
    TS --> RS
```

The Theme_Selector is a leaf widget that reads `SettingsCubit` and calls `themeModeChanged`. `AppShell` only places it. `MaterialApp` already rebuilds from `SettingsState`, so a change applies to every screen without a reload (Requirement 9.6).

`AppShell` builds one full destination list. `ResponsiveShell` decides what each layout shows. The Bottom_Bar receives the subset of destinations with `showInCompact: true`, which is exactly the list that exists before this feature (role entries or Portal and Sign in, plus "Información").

### Design decisions

| Decision | Alternatives | Rationale |
|---|---|---|
| One full list plus a `showInCompact` flag on `ShellDestination` | Two lists passed to `ResponsiveShell`; breakpoint check inside `AppShell` | One source of truth for order and index. `ResponsiveShell` already owns breakpoint logic. `AppShell` needs no layout knowledge. |
| Selection by `route.kind` for info routes | Longest path prefix on `/about`, `/help/missing-person`, ... | Reuses the decision `AppShell` already makes and the router's trailing-slash handling. Prefix matching would need trailing-slash code in the Shell. |
| Reuse `infoRouteKinds` and `routeTemplates` | New list of ten entries in `AppShell` | Satisfies Requirement 7.4 and keeps footer and menu in the same order. |
| Add 10 new ARB keys `infoNav*` for Short_Labels | Reuse `infoNavLabel` pattern with computed abbreviation | Requirement 2.5 and 7.5 require stored Short_Labels under the `info` prefix. |
| Make the footer's `_infoLabel` public as `infoPageTitle` | Duplicate the switch in `AppShell` | One mapping from kind to full title. |
| Indent through icon padding in the drawer; smaller icon in the rail | Custom drawer built from `ListTile`s | Keeps Material 3 selection indicator, focus ring and `selectedIndex` handling. |
| Theme_Selector placed through the existing `leading` and `trailing` slots | New `themeSelector` parameter on `ResponsiveShell` | The Language_Selector already uses these slots with the same per-breakpoint pattern (Requirement 9.3). `ResponsiveShell` stays free of settings logic. |
| New `ThemeSwitch` and `ThemeMenu` widgets in `features/settings/presentation` | Inline widgets in `app_shell.dart` | `LanguageSwitch` already lives there. Widgets are testable without the Shell. |
| Two options (Light, Dark) in the Shell; `system` stays reachable only from the profile screen | Three options in the Shell | Requirement 9.2 asks for exactly two. A stored `system` mode keeps working (Requirements 9.8, 10.4). |
| Defaults held in `SettingsCubit` constants (`defaultLocale`, `defaultThemeMode`) | Literals in state, codec and tests | One place to change each default. State, `load` and tests refer to the constants. |

## Components and Interfaces

### `ShellDestination` (responsive_shell.dart)

Three optional fields are added. Existing callers compile unchanged.

```dart
class ShellDestination {
  const ShellDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.showInCompact = true, // false: not in the Bottom_Bar
    this.indented = false,     // true: nested under the previous entry
    this.tooltip,              // full title; also the semantic label
  });
}
```

### `ResponsiveShell` (responsive_shell.dart)

New optional parameters: `compactSelectedIndex` (int?) and `groupLabel` (String?, label of the Info_Group).

- **Compact.** Builds the `NavigationBar` from `destinations.where((d) => d.showInCompact)`. The tapped index is mapped back to the full-list index before calling `onDestinationSelected`. The selected index is `compactSelectedIndex` when given, otherwise the position of `selectedIndex` in the filtered list (clamped). With the current `AppShell` the compact index equals the position of the "Información" destination on any Info_Page (Requirement 4.5).
- **Medium.** Builds a `NavigationRailDestination` per entry. A destination with `indented: true` uses a 20 px icon instead of 24 px. The existing scroll wrapper keeps every entry reachable on short viewports. A `tooltip` becomes a `Tooltip` around the label text, and the destination gets `Semantics(label: tooltip)`.
- **Expanded.** Builds a `NavigationDrawerDestination` per entry. For `indented: true` the icon is wrapped in `Padding(padding: EdgeInsetsDirectional.only(start: 16))`, which also moves the label right. The label is `Tooltip(message: tooltip, child: Text(label))` when a tooltip exists. Before the first destination that is not `showInCompact`... see "Group semantics" below.
- **Group semantics.** Because wrappers around drawer destinations break indexing, the group is announced by a zero-size sibling placed directly before the Info_Hub destination: `Semantics(header: true, label: groupLabel, child: SizedBox.shrink())`. It is not counted by `NavigationDrawer`. The rail has no wrapper restriction on its `destinations`, so it uses the same header-in-leading approach only if the widget tests show assistive technology does not announce the group (see Testing Strategy).

### `AppShell` (app_wiring/app_shell.dart)

`_Dest` gains the same three optional fields. A new helper builds the group:

```dart
List<_Dest> _infoGroup(AppLocalizations l10n) => [
  for (final k in infoRouteKinds)
    _Dest(
      routeTemplates[k]!,
      _infoIcon(k),
      _infoShortLabel(l10n, k),
      showInCompact: k == RouteKind.infoHub,
      indented: k != RouteKind.infoHub,
      tooltip: infoPageTitle(l10n, k),
    ),
];
```

`_destinationsFor` replaces the single `info` entry with `..._infoGroup(l10n)` in both branches. Authenticated users receive `[...role entries, ..._infoGroup]`, anonymous visitors `[Portal, Sign in, ..._infoGroup]`. The role entries and their order are not touched (Requirement 7.1).

Selection:

```dart
int _selectedIndex(List<_Dest> dests, AppRoute route, String path) {
  if (infoRouteKinds.contains(route.kind)) {
    return dests.indexWhere((d) => d.path == routeTemplates[route.kind]);
  }
  return selectedIndexFor([for (final d in dests) d.path], path);
}
```

The compact index is `dests.where(showInCompact).toList().indexWhere((d) => d.path == '/info')` when the route is an Info_Page, otherwise the position of the full selected destination in the filtered list.

Route paths outside the info set cannot match an info entry, because `selectedIndexFor` is only used for non-info kinds and info paths (`/about`, `/info`, ...) share no prefix with the role entries (`/`, `/home`, `/cases`, `/profile`, `/admin/*`, `/login`).

### Short_Label and icon mapping

| Kind | Short_Label key | es | en | Icon |
|---|---|---|---|---|
| infoHub | `infoNavLabel` (existing) | Información | Information | `info_outline` |
| infoAbout | `infoNavAbout` | Acerca de | About | `favorite_border` |
| infoGuide | `infoNavGuide` | ¿Qué hago? | What to do | `help_outline` |
| infoHowItWorks | `infoNavHowItWorks` | Cómo funciona | How it works | `account_tree_outlined` |
| infoPrevention | `infoNavPrevention` | Prevención | Prevention | `shield_outlined` |
| infoSafeSharing | `infoNavSafeSharing` | Compartir seguro | Safe sharing | `share_outlined` |
| infoResources | `infoNavResources` | Recursos | Resources | `support_agent_outlined` |
| infoFaq | `infoNavFaq` | Preguntas | FAQ | `quiz_outlined` |
| infoContact | `infoNavContact` | Contacto | Contact | `mail_outline` |
| infoPrivacy | `infoNavPrivacy` | Privacidad | Privacy | `lock_outline` |
| infoTerms | `infoNavTerms` | Términos | Terms | `description_outlined` |

All ten new strings are 16 characters or fewer. Icons use `Icon` with the theme color (no hard-coded colors), so light and dark themes work (Requirement 3.4).

### Localization files

`app_es.arb` and `app_en.arb` receive the ten `infoNav*` keys with an `@key` description each, next to `infoNavLabel`. Running `flutter gen-l10n` regenerates `app_localizations.dart`, `app_localizations_es.dart` and `app_localizations_en.dart`. Language changes rebuild `AppShell` through the existing `AppLocalizations` dependency, so no reload is needed (Requirement 6.1).

### Accessibility

- Keyboard and focus: `NavigationDrawerDestination` and `NavigationRailDestination` are focusable `InkResponse`s with Material focus indication. No custom widget replaces them.
- Selected state: the Material destinations expose `selected` in the semantics tree.
- Touch target: drawer destinations are 56 px high and rail destinations 72 px high, both at least 48 px.
- Full title: `tooltip` provides the hover/long-press tooltip and the semantic label.

### Theme_Selector

#### `ThemeSwitch` (expanded and compact)

A `SegmentedButton<ThemeMode>` with two segments, mirroring `LanguageSwitch`:

```dart
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key});
  // key: Key('theme-switch')
  // segments: ThemeMode.light (Icons.light_mode_outlined, l10n.themeLight),
  //           ThemeMode.dark  (Icons.dark_mode_outlined,  l10n.themeDark)
  // selected: {selectedThemeOption(settings.themeMode, platformBrightness)}
  // onSelectionChanged: (s) => cubit.themeModeChanged(s.first)
}
```

- **Selected option.** The stored mode is read with `context.select((SettingsCubit c) => c.state.themeMode)` and the platform brightness with `MediaQuery.platformBrightnessOf(context)`. A pure helper `ThemeMode selectedThemeOption(ThemeMode mode, Brightness platform)` returns `light` or `dark` using the existing `ThemeModeCodec.effectiveBrightness`. For a stored `system` mode the segment matching the platform is marked selected (Requirement 9.8), and the stored value stays `system` until the Visitor chooses an option.
- **Labels.** Segment labels come from `l10n.themeLight` and `l10n.themeDark`. The control title comes from `l10n.theme`. No literal appears in the widget (Requirement 11.4).
- **Icons.** Each segment has an icon in addition to the text, so the state is not conveyed by color alone.

#### `ThemeMenu` (medium)

A `PopupMenuButton<ThemeMode>` mirroring `_LanguageMenu`:

- key `Key('theme-menu')`, `tooltip: l10n.theme` (Requirement 12.5), `icon: Icon(Icons.brightness_6_outlined)`.
- Items are `CheckedPopupMenuItem<ThemeMode>` for Light and Dark, with `checked` computed by `selectedThemeOption`, which exposes the selected state to assistive technology.
- `onSelected: (m) => context.read<SettingsCubit>().themeModeChanged(m)`.

#### Placement per breakpoint

| Breakpoint | Language_Selector today | Theme_Selector |
|---|---|---|
| Expanded | `trailing` at the end of the `NavigationDrawer` children: `FittedBox(LanguageSwitch)` | Same `trailing` slot, a `Column(crossAxisAlignment: start, mainAxisSize: min)` with `FittedBox(LanguageSwitch)`, `SizedBox(height: 12)`, `FittedBox(ThemeSwitch)` |
| Medium | `leading` column: logo, `SizedBox(8)`, `_LanguageMenu` | Same `leading` column: logo, `_LanguageMenu`, `SizedBox(8)`, `ThemeMenu` |
| Compact | AppBar `actions`: `Flexible(trailing)` = `FittedBox(LanguageSwitch)` | Same slot, a `Row(mainAxisSize: min)` with `LanguageSwitch`, `SizedBox(width: 8)`, `ThemeSwitch`, inside `FittedBox(fit: BoxFit.scaleDown, alignment: centerRight)` |

`AppShell` chooses the compact or expanded variant of `trailing` with `Breakpoint.of(MediaQuery.sizeOf(context).width)`, the same call its `leading` builder already uses. At the compact breakpoint "below" means "next to" in the AppBar (Requirement 9.4). The Bottom_Bar destinations are not touched. The Language_Selector widgets, options and behavior are unchanged (Requirement 9.11); only their parent changes.

The Theme_Selector is built outside the destination list, so it is shown for the anonymous Visitor and for every Profile_Group (Requirements 9.9, 9.10).

#### Accessibility of the Theme_Selector

- Keyboard and focus: `SegmentedButton` and `PopupMenuButton` are Material controls with focus traversal and a visible focus indicator.
- Group label: `ThemeSwitch` is wrapped in `Semantics(container: true, label: l10n.theme)`, since `SegmentedButton` exposes no group label. The selected state of each segment comes from the Material semantics.
- Touch target: web builds can default to `MaterialTapTargetSize.shrinkWrap`, which gives segments about 40 px of height. `ThemeSwitch` sets `style: SegmentedButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded, minimumSize: Size(48, 48))` so each segment is at least 48 by 48 (Requirement 12.4). `PopupMenuButton` uses a 48 px `IconButton`.
- Colors: only theme colors (`ColorScheme`) are used, so both themes apply (Requirement 12.7).
- Text scale 200%: the expanded layout stacks the two selectors vertically, and each is inside `FittedBox(scaleDown)`, so they shrink instead of overlapping. The drawer width already scales with the text scale. At the compact breakpoint the single `FittedBox` around the `Row` scales both controls down together (Requirement 12.6).
- Scrolling: the rail is wrapped in a scroll view and the drawer is a scrolling list, so the selectors stay reachable on short viewports (Requirement 12.8).

### Settings defaults and persistence

Changes to existing code (Requirement 14):

```dart
// settings_cubit.dart
class SettingsState extends Equatable {
  const SettingsState({
    this.themeMode = SettingsCubit.defaultThemeMode,   // was ThemeMode.system
    this.locale = SettingsCubit.defaultLocale,
  });
}

class SettingsCubit extends Cubit<SettingsState> {
  static const Locale defaultLocale = Locale('en');            // was Locale('es')
  static const ThemeMode defaultThemeMode = ThemeMode.light;   // new
  // decodeLocale: unknown, null or unsupported -> defaultLocale (now 'en')
}

// theme_mode_codec.dart
static ThemeMode decode(String? value) => switch (value) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  'system' => ThemeMode.system,   // explicit, was the fallback
  _ => ThemeMode.light,           // was ThemeMode.system
};
```

- `ThemeModeCodec.encode` and `effectiveBrightness` do not change. `encode` then `decode` is the identity for all three modes (Requirement 10.8). `system` becomes an explicit branch, so profile selections made before this feature remain valid (Requirement 10.4).
- `SettingsCubit.themeModeChanged` and `load` keep their code. `themeModeChanged` emits first and then writes `bs.themeMode`, and a failing write is swallowed, so the in-memory mode stays (Requirement 10.6). `load` decodes both keys and, on a read error, keeps the current state.
- `app.dart` is not edited. `SettingsCubit(store)` starts from `const SettingsState()`, so the first frame already uses English and Light before `load()` completes (Requirement 14.7). The supported locales stay `es` and `en` (Requirement 14.8).
- Behavior change for returning users: a Visitor with no stored `bs.themeMode` now starts in Light instead of following the platform. A stored `system`, `light` or `dark` is applied as stored. A Visitor with no stored `bs.locale` now starts in English.
- Tests that assumed Spanish or `ThemeMode.system` as defaults are updated (see Testing Strategy).

## Data Models

No stored or network data changes. In-memory types:

```dart
class _Dest {            // AppShell
  final String path;     // routeTemplates[kind] for info entries
  final IconData icon;
  final String label;    // Short_Label for info entries
  final bool showInCompact;
  final bool indented;
  final String? tooltip; // full Info_Page title

}

// Settings (existing types, new defaults)
// SettingsState { ThemeMode themeMode = light; Locale locale = Locale('en'); }
// Storage keys: 'bs.themeMode' in {'light','dark','system'}, 'bs.locale' in {'es','en'}.
// The Theme_Selector offers {light, dark}; the stored mode may also be system.

class ShellDestination { // ResponsiveShell
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool showInCompact;
  final bool indented;
  final String? tooltip;
}
```

## Assessment of property-based testing

This feature assembles a static navigation list from existing constants (`infoRouteKinds`, `routeTemplates`, localized strings) and renders it with existing Material widgets. The only input space with meaningful variation is: the current route (does it match an Info_Page, with or without a trailing slash) and the locale. That variation is covered well by iterating the ten Info_Page paths with and without a trailing slash, which Requirement 8.5 already asks for as an explicit "for all" case. There is no parser, serializer, or algorithm with a large or infinite input domain to justify general property-based testing, and the feature is UI composition, not a pure function. Property-based testing is used for the one acceptance criterion that is a genuine universal statement over an enumerable set (the ten paths); everything else is covered by example-based widget tests.

`ThemeModeCodec` is a small pure encode/decode pair over a three-value enum. Its round-trip (Requirement 10.8) is a genuine, if small, universal property and is tested as one, iterating the enum values. The Theme_Selector widgets and the default-value changes are UI composition and configuration, covered by example-based widget and unit tests, consistent with the rest of this feature.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Trailing slash does not change selection

For all of the ten non-hub Info_Page paths, computing the selected Info_Entry for the path and for the same path with a trailing slash appended yields the same entry.

**Validates: Requirements 4.4**

### Property 2: ThemeModeCodec round-trip

For all `ThemeMode` values (`light`, `dark`, `system`), decoding the result of encoding the value yields the original value: `ThemeModeCodec.decode(ThemeModeCodec.encode(mode)) == mode`.

**Validates: Requirements 10.8**

## Error Handling

- **Missing localization key.** `flutter gen-l10n` fails the build if an `infoNav*` key exists in one ARB file and not the other (Requirement 2.5). This is a build-time error, not a runtime one.
- **Route that matches no destination.** `_selectedIndex` falls back to `selectedIndexFor`, which already returns `0` when nothing matches (unchanged behavior for `RouteKind.notFound`).
- **Destination list shorter than 2.** `ResponsiveShell` already hides the Bottom_Bar and the rail when `destinations.length < 2`; the Info_Group guarantees at least 12 entries, so this path is unreachable through `AppShell` but stays safe for other callers.
- **Text scale up to 200%.** The drawer width calculation already clamps to `constraints.maxWidth * 0.5`; Short_Labels are capped at 20 characters so `Text` wrapping, if it occurs, does not overlap the icon or clip neighboring entries, verified by the widget test at 200% text scale (Requirement 3.5).
- **Unsupported or malformed `bs.locale`.** `decodeLocale` falls through to `defaultLocale` (now English) for any value other than `es` or `en`, including `null` (Requirements 6.3, 6.4).
- **Unknown or malformed `bs.themeMode`.** `ThemeModeCodec.decode` falls through to `ThemeMode.light` for any value other than `light`, `dark`, or `system`, including `null` (Requirement 10.5).
- **Settings_Store read or write failure.** `SettingsCubit.load` and `themeModeChanged`/`localeChanged` already wrap storage calls in `try/catch`; a failure leaves the in-memory state unchanged and the app keeps running (Requirement 10.6).

## Testing Strategy

**Unit tests** (`test/app_wiring/app_shell_test.dart`, extended):
- At the expanded breakpoint, `AppShell` shows eleven Info_Entries in order below the existing destinations, in Spanish and in English (Requirement 8.1).
- At the medium breakpoint, `AppShell` shows the eleven Info_Entries in order (Requirement 8.2).
- At the compact breakpoint, the Bottom_Bar shows the same destinations as before this feature, for an anonymous visitor and for each Profile_Group (Requirement 8.3).
- Tapping each Info_Entry navigates to the path from `routeTemplates` (Requirement 8.4).
- Visiting an Info_Page selects its entry and no other; visiting a non-info route selects no Info_Entry (Requirement 4.1, 4.2, 4.3).
- At the compact breakpoint, visiting any Info_Page selects the "Información" Bottom_Bar entry (Requirement 4.5).
- The Info_Footer and its eleven links are unchanged (Requirement 7.2), and `AppShell` builds Info_Entry paths from `routeTemplates` (Requirement 7.4), checked by asserting equality with the constant rather than a literal.

**Localization test** (`test/l10n/info_short_labels_test.dart`, new):
- Every `infoNav*` key (the ten new keys plus `infoNavLabel`) exists, is non-empty, and is at most 20 characters, in both `AppLocalizationsEs` and `AppLocalizationsEn` (Requirement 8.6).

**Property-based tests** (using `glados`, ≥ 100 iterations):
- **Feature: sidebar-public-pages-nav, Property 1: Trailing slash does not change selection** (`test/app_wiring/app_shell_test.dart`) — generate one of the ten non-hub `RouteKind` values, compute `RouteCodec.parse(routeTemplates[kind]!)` and `RouteCodec.parse('${routeTemplates[kind]!}/')`, and assert `_selectedIndex` returns the same index for both.
- **Feature: sidebar-public-pages-nav, Property 2: ThemeModeCodec round-trip** (`test/core/theme/theme_mode_codec_test.dart`, extended) — generate one of `ThemeMode.light`, `ThemeMode.dark`, `ThemeMode.system`, and assert `ThemeModeCodec.decode(ThemeModeCodec.encode(mode)) == mode`.

**Manual/visual check:** 200% text scale and scroll-to-every-entry on a short viewport (Requirement 3.5, 3.6, 12.6, 12.8) are exercised with a widget test that sets `tester.platformDispatcher.textScaleFactorTestValue = 2.0` and a constrained `MediaQuery`/`SizedBox` height smaller than the drawer's intrinsic height, then scrolls to the last destination and finds it, and confirms the Language_Selector and Theme_Selector do not overlap.

**Unit tests for the Theme_Selector** (`test/features/settings/presentation/theme_switch_test.dart`, new):
- At the expanded breakpoint, `ThemeSwitch` is present below `LanguageSwitch`, in Spanish and in English (Requirement 13.1).
- At the medium breakpoint, `ThemeMenu` follows `_LanguageMenu` in the `leading` column; at the compact breakpoint, `ThemeSwitch` follows `LanguageSwitch` in the AppBar (Requirement 13.2).
- Selecting Dark then Light updates `SettingsCubit.state.themeMode`, and a widget test on `app.dart`'s `MaterialApp` confirms `themeMode` changes accordingly (Requirement 13.3).
- `selectedThemeOption` returns the segment matching platform brightness when the stored mode is `system` (Requirement 9.8).
- `ThemeMenu`'s tooltip equals `l10n.theme` at the medium breakpoint (Requirement 12.5).

**Unit tests for `SettingsCubit`** (`test/features/settings/bloc/settings_cubit_test.dart`, extended):
- With an empty Settings_Store, `load()` yields `locale == Locale('en')` and `themeMode == ThemeMode.light` (Requirements 13.4, 14.10).
- With an unsupported value under `bs.locale`, `load()` yields `Locale('en')` (Requirement 14.11).
- A selected `ThemeMode` written by `themeModeChanged` is read back by a subsequent `load()` (Requirement 13.5).
- Changing the Theme_Mode through `ThemeSwitch`/`ThemeMenu` is reflected by the profile screen's selector and vice versa, since both read `SettingsCubit.state.themeMode` (Requirement 10.7).

**Unit tests for `ThemeModeCodec`** (`test/core/theme/theme_mode_codec_test.dart`, extended):
- `decode(null)` and `decode('not-a-mode')` both equal `ThemeMode.light` (Requirement 14.12).
- `decode('system')` equals `ThemeMode.system`, preserving stored values from before this feature (Requirement 10.4).

**Updated existing tests** (Requirement 14.9, 14.13, 14.14):
- Tests in `settings_cubit_test.dart` and `theme_mode_codec_test.dart` that asserted `ThemeMode.system` or `Locale('es')` as defaults are updated to assert `ThemeMode.light` and `Locale('en')`.
- Widget tests that relied on the Client rendering Spanish text without setting a locale explicitly now set `locale: const Locale('es')` on the test harness.
- The full suite, including the tests above, passes together (Requirements 8.7, 13.6).
