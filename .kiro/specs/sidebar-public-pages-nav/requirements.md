# Requirements Document

## Introduction

The public-info-pages spec added eleven public Info_Pages. The Shell reaches them today through one side-menu destination, "Información", which opens the Info_Hub, and through the Info_Footer. A Visitor who wants a specific page, such as "¿Qué hago si alguien desaparece?" or "Recursos y apoyo", must open the Info_Hub first or scroll to the footer.

This feature adds the other ten Info_Pages to the left side menu of the Client, listed below the "Información" destination. Each entry uses an abbreviated name, in the same way "Información" abbreviates "Información y ayuda". The feature changes only the navigation of the Shell and the labels it uses. The content, routes, guards, and data of the Info_Pages stay as defined in the public-info-pages spec.

### Scope assumptions

- The "left side menu" is the navigation shown at the medium breakpoint (navigation rail) and at the expanded breakpoint (side navigation drawer). The compact breakpoint uses a bottom navigation bar with room for few destinations, so the compact layout keeps its current destinations.
- The Info_Hub keeps the abbreviated name "Información" and stays the first entry of the group.
- The abbreviated names are proposed in Requirement 2 and can be adjusted during review.
- The request adds a Theme_Selector below the Language_Selector. The Client already has the theme infrastructure: `AppTheme.light()`, `AppTheme.dark()`, `themeMode: settings.themeMode` in `app.dart`, `SettingsCubit.themeModeChanged`, `ThemeModeCodec`, the localized keys `theme`, `themeLight`, `themeDark`, `themeSystem`, and a theme selector in the profile screen. This feature adds only the control in the Shell.
- **Decision (language default):** English is the default language. The current code defines Spanish as the default (`SettingsCubit.defaultLocale = Locale('es')`). This feature changes the default to English and supersedes the Spanish default of the flutter-web-client spec. Requirement 14 states the code and test changes.
- **Decision (theme default):** Light is the default theme. The current code defaults to `ThemeMode.system` (in `SettingsState` and in `ThemeModeCodec.decode`), and the profile screen offers a third option "System". Requirement 10 sets Light as the default when no preference is stored, which changes the current default. The profile screen selector keeps its three options. Requirement 14 states the code and test changes.

## Glossary

- **Client**: The Flutter web application `belen_star` in `flutter_client`.
- **Shell**: The `AppShell` widget that wraps every screen and builds the navigation.
- **Side_Menu**: The left navigation of the Shell at the medium breakpoint (navigation rail) and the expanded breakpoint (side navigation drawer).
- **Bottom_Bar**: The bottom navigation bar of the Shell at the compact breakpoint.
- **Info_Page**: Any of the eleven public pages defined in the public-info-pages spec.
- **Info_Hub**: The Info_Page at `/info`.
- **Info_Group**: The Info_Hub entry together with the ten Info_Page entries listed below it in the Side_Menu.
- **Info_Entry**: One entry of the Info_Group.
- **Short_Label**: The abbreviated localized name of an Info_Entry shown in the Side_Menu.
- **Visitor**: A person using the Client with or without a Session.
- **Localization_Files**: `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`.
- **Language_Selector**: The existing control that changes the language of the Client: the `LanguageSwitch` segmented button in the trailing slot of the Shell (app bar at the compact breakpoint, Side_Menu footer at the expanded breakpoint) and the `_LanguageMenu` popup button in the leading slot at the medium breakpoint.
- **Theme_Selector**: The new control that changes the Theme_Mode of the Client, placed below the Language_Selector.
- **Theme_Mode**: The Light or Dark appearance of the Client, held in `SettingsCubit` and applied through `themeMode` of the `MaterialApp`.
- **Settings_Store**: The `KeyValueStore` in which `SettingsCubit` persists the keys `bs.themeMode` and `bs.locale`.
- **Default_Locale**: The language the Client applies when the Settings_Store holds no valid value under `bs.locale`. The Default_Locale is English (`Locale('en')`).
- **Default_Theme_Mode**: The Theme_Mode the Client applies when the Settings_Store holds no valid value under `bs.themeMode`. The Default_Theme_Mode is Light.

## Requirements

### Requirement 1: Info_Pages listed in the Side_Menu

**User Story:** As a Visitor, I want to open any public information page from the left menu, so that I reach the page I need without passing through the information hub.

#### Acceptance Criteria

1. THE Side_Menu SHALL list one Info_Entry for each of the eleven Info_Pages.
2. THE Side_Menu SHALL list the Info_Entry of the Info_Hub first in the Info_Group, followed by the Info_Entries of the other ten Info_Pages.
3. THE Side_Menu SHALL list the Info_Group directly below the last navigation destination that exists before this feature.
4. WHEN a Visitor selects an Info_Entry, THE Shell SHALL navigate to the path of the corresponding Info_Page.
5. WHILE a Visitor has no Session, THE Side_Menu SHALL show the Info_Group.
6. WHILE a Visitor has a Session, THE Side_Menu SHALL show the Info_Group for every Profile_Group.
7. WHILE the Client shows the Bottom_Bar, THE Shell SHALL keep the destinations of the Bottom_Bar unchanged.

### Requirement 2: Short_Labels

**User Story:** As a Visitor, I want short names in the left menu, so that the menu stays readable and each entry fits on one line.

#### Acceptance Criteria

1. THE Shell SHALL show the Short_Label of each Info_Entry in the Side_Menu instead of the full title of the Info_Page.
2. THE Info_Hub entry SHALL keep the Short_Label "Información" in Spanish and "Information" in English.
3. THE Localization_Files SHALL define the Short_Labels of the other ten Info_Entries as the following values, in Spanish and English respectively: "Acerca de" and "About"; "¿Qué hago?" and "What to do"; "Cómo funciona" and "How it works"; "Prevención" and "Prevention"; "Compartir seguro" and "Safe sharing"; "Recursos" and "Resources"; "Preguntas" and "FAQ"; "Contacto" and "Contact"; "Privacidad" and "Privacy"; "Términos" and "Terms".
4. THE Shell SHALL limit each Short_Label to 20 characters in each language.
5. THE Localization_Files SHALL define every Short_Label in both languages under the `info` key prefix, with identical key sets in Spanish and English.
6. THE Shell SHALL keep the full title of each Info_Page as the title shown on the Info_Page.
7. THE Shell SHALL provide each Info_Entry with a tooltip or semantic label that contains the full title of the corresponding Info_Page.

### Requirement 3: Visual grouping and order

**User Story:** As a Visitor, I want the information entries to look like a group under "Información", so that I can tell them apart from the account and case destinations.

#### Acceptance Criteria

1. THE Side_Menu SHALL show each Info_Entry other than the Info_Hub entry visually indented relative to the Info_Hub entry.
2. THE Side_Menu SHALL show the Info_Entries in the order of the "Proposed set of pages" table of the public-info-pages spec.
3. THE Side_Menu SHALL show each Info_Entry with an icon.
4. THE Side_Menu SHALL use the Material theme colors of the Client for the Info_Group, in light and dark theme.
5. WHILE the text scale of the device is 200 %, THE Side_Menu SHALL show each Short_Label without clipping the text of other entries.
6. WHILE the viewport height is smaller than the height of all Side_Menu entries, THE Side_Menu SHALL let the Visitor scroll to every entry.

### Requirement 4: Selection state

**User Story:** As a Visitor, I want the menu to highlight the page I am reading, so that I know where I am.

#### Acceptance Criteria

1. WHEN the current route is an Info_Page, THE Side_Menu SHALL mark the Info_Entry of that Info_Page as selected.
2. WHEN the current route is an Info_Page, THE Side_Menu SHALL mark no other destination as selected.
3. WHEN the current route is not an Info_Page, THE Side_Menu SHALL mark no Info_Entry as selected.
4. WHEN the current path ends with a trailing slash, THE Side_Menu SHALL mark the same Info_Entry as selected as for the path without the trailing slash.
5. WHILE the Client shows the Bottom_Bar, THE Shell SHALL mark the "Información" destination as selected on any Info_Page, as defined in the public-info-pages spec.

### Requirement 5: Accessibility

**User Story:** As a Visitor who uses a keyboard or a screen reader, I want to operate the new menu entries, so that I can reach every information page.

#### Acceptance Criteria

1. THE Side_Menu SHALL make each Info_Entry reachable and operable with the keyboard.
2. THE Side_Menu SHALL show a visible focus indicator on each Info_Entry.
3. THE Side_Menu SHALL expose to assistive technology the selected state of each Info_Entry.
4. THE Side_Menu SHALL expose to assistive technology the Info_Group as one group labeled with the Short_Label "Información" or "Information".
5. THE Side_Menu SHALL give each Info_Entry a touch target of at least 48 by 48 logical pixels.

### Requirement 6: Localization

**User Story:** As a Visitor, I want the menu in Spanish or English, so that I understand each entry.

#### Acceptance Criteria

1. WHEN the Visitor changes the language, THE Side_Menu SHALL show the Short_Labels in the selected language without reloading the page.
2. THE Shell SHALL read each Short_Label from the Localization_Files.
3. WHEN the Client starts and the Settings_Store holds no value under `bs.locale`, THE Client SHALL apply the Default_Locale (English).
4. IF the Settings_Store holds an unsupported or malformed value under `bs.locale`, THEN THE SettingsCubit SHALL apply the Default_Locale (English).
5. WHEN the Client starts and the Settings_Store holds `es` or `en` under `bs.locale`, THE Client SHALL apply the stored language.

### Requirement 7: Compatibility with existing navigation

**User Story:** As a developer, I want the change to leave the existing navigation intact, so that no current behavior breaks.

#### Acceptance Criteria

1. THE Shell SHALL keep the existing destinations of the Side_Menu and their order, for the anonymous Visitor and for each Profile_Group.
2. THE Shell SHALL keep the Info_Footer unchanged.
3. THE Router SHALL keep the routes and guards of the Info_Pages unchanged.
4. THE Shell SHALL build the Info_Entry paths from the route templates of the Router.
5. THE Shell SHALL contain no string literal for a Short_Label outside the Localization_Files.

### Requirement 8: Tests and quality gates

**User Story:** As a developer, I want automated tests, so that the menu does not regress.

#### Acceptance Criteria

1. WHEN the widget tests run at the expanded breakpoint, THE test suite SHALL verify that the Side_Menu shows the eleven Info_Entries in order, below the existing destinations, in Spanish and in English.
2. WHEN the widget tests run at the medium breakpoint, THE test suite SHALL verify that the Side_Menu shows the eleven Info_Entries in order.
3. WHEN the widget tests run at the compact breakpoint, THE test suite SHALL verify that the Bottom_Bar shows the same destinations as before this feature.
4. WHEN a widget test selects each Info_Entry, THE test suite SHALL verify that the Shell navigates to the corresponding path.
5. FOR ALL ten Info_Page paths with and without a trailing slash, THE test suite SHALL verify that the selected Info_Entry corresponds to the Info_Page of the path (invariant).
6. WHEN the localization test runs, THE test suite SHALL verify that every Short_Label key exists in both Localization_Files, is not empty, and has at most 20 characters.
7. WHEN the test suite runs, THE Client SHALL pass all existing tests together with the new tests.

### Requirement 9: Theme_Selector below the Language_Selector

**User Story:** As a Visitor, I want to switch between the Light and Dark theme from the menu, below the language control, so that I can read the Client in the appearance I prefer without opening my profile.

#### Acceptance Criteria

1. THE Shell SHALL show the Theme_Selector directly below the Language_Selector, in the same area of the Shell as the Language_Selector.
2. THE Theme_Selector SHALL offer exactly two options: Light and Dark.
3. THE Theme_Selector SHALL follow the presentation pattern of the Language_Selector at each breakpoint: a segmented button at the expanded breakpoint, a popup menu button at the medium breakpoint, and a segmented button in the app bar at the compact breakpoint.
4. WHILE the Client shows the Bottom_Bar, THE Shell SHALL show the Theme_Selector next to the Language_Selector in the app bar, and THE Shell SHALL keep the destinations of the Bottom_Bar unchanged.
5. WHEN a Visitor selects an option of the Theme_Selector, THE Shell SHALL call `SettingsCubit.themeModeChanged` with the selected Theme_Mode.
6. WHEN the Theme_Mode changes, THE Client SHALL apply the new Theme_Mode to all screens without reloading the page.
7. THE Theme_Selector SHALL mark the active Theme_Mode as selected.
8. WHERE the stored Theme_Mode is `system`, THE Theme_Selector SHALL mark the Theme_Mode matching the effective brightness of the platform as selected.
9. WHILE the Visitor has no Session, THE Shell SHALL show the Theme_Selector.
10. WHILE the Visitor has a Session, THE Shell SHALL show the Theme_Selector for every Profile_Group.
11. THE Shell SHALL keep the Language_Selector, its options, and its behavior unchanged.

### Requirement 10: Theme default and persistence

**User Story:** As a Visitor, I want the Client to start in Light theme and remember my choice, so that the appearance is the same every time I return.

#### Acceptance Criteria

1. WHEN the Client starts and the Settings_Store holds no value for `bs.themeMode`, THE Client SHALL apply the Default_Theme_Mode (Light).
2. WHEN a Visitor changes the Theme_Mode, THE SettingsCubit SHALL write the encoded Theme_Mode to the Settings_Store under the key `bs.themeMode`.
3. WHEN the Client starts and the Settings_Store holds `light` or `dark` under `bs.themeMode`, THE Client SHALL apply that Theme_Mode.
4. WHEN the Client starts and the Settings_Store holds `system` under `bs.themeMode`, THE Client SHALL keep applying the platform brightness, so that profile screen selections made before this feature remain valid.
5. IF the Settings_Store holds an unknown or malformed value under `bs.themeMode`, THEN THE SettingsCubit SHALL apply the Default_Theme_Mode (Light).
6. IF reading or writing the Settings_Store fails, THEN THE SettingsCubit SHALL keep the current Theme_Mode and continue operation.
7. WHEN the Visitor changes the Theme_Mode in the Theme_Selector, THE profile screen theme selector SHALL show the same Theme_Mode as selected, and the reverse SHALL hold.
8. FOR ALL Theme_Mode values `light`, `dark`, and `system`, decoding the encoded value SHALL produce the original Theme_Mode (round-trip property of `ThemeModeCodec`).

### Requirement 11: Theme_Selector labels and localization

**User Story:** As a Visitor, I want the theme control in Spanish or English, so that I understand each option.

#### Acceptance Criteria

1. THE Shell SHALL read the labels of the Theme_Selector from the Localization_Files, using the existing keys `theme`, `themeLight`, and `themeDark`.
2. THE Localization_Files SHALL define "Tema", "Claro", and "Oscuro" in Spanish, and "Theme", "Light", and "Dark" in English, for these keys.
3. WHEN the Visitor changes the language, THE Theme_Selector SHALL show its labels in the selected language without reloading the page.
4. THE Shell SHALL contain no string literal for a Theme_Selector label outside the Localization_Files.
5. THE Localization_Files SHALL keep identical key sets in Spanish and English after this feature.

### Requirement 12: Theme_Selector accessibility and layout

**User Story:** As a Visitor who uses a keyboard or a screen reader, I want to operate the theme control, so that I can change the theme without a pointer.

#### Acceptance Criteria

1. THE Theme_Selector SHALL be reachable and operable with the keyboard.
2. THE Theme_Selector SHALL show a visible focus indicator on each option.
3. THE Theme_Selector SHALL expose to assistive technology its label "Tema" or "Theme" and the selected state of each option.
4. THE Theme_Selector SHALL give each option a touch target of at least 48 by 48 logical pixels.
5. WHEN the popup menu button of the Theme_Selector is shown at the medium breakpoint, THE Theme_Selector SHALL provide a tooltip with the localized label "Tema" or "Theme".
6. WHILE the text scale of the device is 200 %, THE Shell SHALL show the Language_Selector and the Theme_Selector without overlapping each other or the Side_Menu entries.
7. THE Theme_Selector SHALL use the Material theme colors of the Client in light and dark theme.
8. WHILE the viewport height is smaller than the height of all Side_Menu entries, THE Side_Menu SHALL let the Visitor scroll to the Language_Selector and the Theme_Selector.

### Requirement 13: Tests for the Theme_Selector

**User Story:** As a developer, I want automated tests for the theme control, so that it does not regress.

#### Acceptance Criteria

1. WHEN the widget tests run at the expanded breakpoint, THE test suite SHALL verify that the Theme_Selector appears below the Language_Selector, in Spanish and in English.
2. WHEN the widget tests run at the medium and compact breakpoints, THE test suite SHALL verify that the Theme_Selector is present and follows the Language_Selector.
3. WHEN a widget test selects Dark and then Light, THE test suite SHALL verify that the `themeMode` of the `MaterialApp` changes accordingly.
4. WHEN the unit tests of `SettingsCubit` run with an empty Settings_Store, THE test suite SHALL verify that the Theme_Mode is Light.
5. WHEN the unit tests of `SettingsCubit` run, THE test suite SHALL verify that a selected Theme_Mode is written under `bs.themeMode` and read back by `load`.
6. WHEN the test suite runs, THE Client SHALL pass all existing tests together with the new tests.

### Requirement 14: Default language and theme code changes

**User Story:** As a developer, I want the required code and test changes for the new defaults stated explicitly, so that English and Light are the defaults everywhere and no test relies on the old defaults.

#### Acceptance Criteria

1. THE SettingsCubit SHALL define `SettingsCubit.defaultLocale` as `Locale('en')`.
2. THE SettingsCubit SHALL define the initial `SettingsState.locale` as `SettingsCubit.defaultLocale`.
3. THE SettingsCubit SHALL return `SettingsCubit.defaultLocale` when the stored `bs.locale` value is null or not in the supported locales.
4. THE SettingsState SHALL define the initial `themeMode` as `ThemeMode.light`.
5. THE ThemeModeCodec SHALL decode a null, unknown, or malformed value to `ThemeMode.light`.
6. THE ThemeModeCodec SHALL keep decoding `light`, `dark`, and `system` to `ThemeMode.light`, `ThemeMode.dark`, and `ThemeMode.system` respectively.
7. THE Client SHALL use the Default_Locale and the Default_Theme_Mode from `SettingsCubit` in `app.dart` before `SettingsCubit.load` completes, so that the first frame shows English and Light.
8. THE Client SHALL keep the supported locales `es` and `en` unchanged.
9. THE Client SHALL update every existing test that assumes Spanish as the default language, Spanish text on first render without an explicit locale, or `ThemeMode.system` as the default for null or unknown values, including the tests of `SettingsCubit` and `ThemeModeCodec`.
10. WHEN the unit tests of `SettingsCubit` run with an empty Settings_Store, THE test suite SHALL verify that the locale is English and the Theme_Mode is Light.
11. WHEN the unit tests of `SettingsCubit` run with an unsupported value under `bs.locale`, THE test suite SHALL verify that the locale is English.
12. WHEN the unit tests of `ThemeModeCodec` run, THE test suite SHALL verify that null and any string other than `light`, `dark`, and `system` decode to Light.
13. WHEN the widget tests need Spanish text, THE test suite SHALL set the locale to Spanish explicitly.
14. WHEN the test suite runs, THE Client SHALL pass all existing tests, updated as stated in this requirement, together with the new tests.
