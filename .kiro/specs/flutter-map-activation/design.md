# Design Document

## Overview

The Client already renders maps with `flutter_map` and reads tile settings from `AppConfig`. This feature adds one build-time define, `TILE_API_KEY`, and a pure resolver that inserts the key into a tile URL template that contains `{apiKey}`. When no key is set, the Client keeps using the CARTO Fallback_Tiles.

The change touches five places:

1. `lib/core/config/app_config.dart`: new define, a pure `TileConfig` resolver, and resolved tile URLs and attribution.
2. The three screens that build a `TileLayer` read the resolved values. No screen builds a URL on its own.
3. `deploy.ps1`: passes `--dart-define=TILE_API_KEY=...` from the environment, without printing it.
4. `tool/scan_secrets.ps1`: keeps flagging literal keys in `lib/`, and accepts the one expected key value in `build/web`.
5. `.gitignore`, `deploy.config.example.ps1`, and `README.md`.

### Research findings that shape the design

- A Flutter web build embeds every `--dart-define` value in `main.dart.js`, so the key is visible to any visitor. The design treats the key as restricted, not secret. The mitigations are the Tile_Provider referrer restriction and keeping the key out of the repository (Requirement 2.4, 9.3).
- `String.fromEnvironment` is evaluated at compile time and returns a `const` string. `AppConfig.tileAttribution` is used inside `const` widgets (`RichAttributionWidget`, `SimpleAttributionWidget`, `TextSourceAttribution`). The attribution must therefore stay a compile-time constant. String `==` and the conditional operator are allowed in constant expressions, so the attribution can be selected in a `const` initializer. `String.replaceAll` is not allowed, so resolved URLs are `static final`.
- `flutter_map` `TileLayer.urlTemplate` accepts `{s}`, `{z}`, `{x}`, `{y}` and also `additionalOptions` keys as `{name}` placeholders. The design does not use `additionalOptions`. Replacement happens before the template reaches `TileLayer`, so the key never needs to be carried by the widget tree. See [flutter_map TileLayer documentation](https://docs.fleaflet.dev/layers/tile-layer).
- The existing `TileLayer` code calls `errorTileCallback` without logging the URL. `flutter_map` can include the tile URL in its own error objects, so the design never prints `error` or `stack` from that callback.

## Architecture

```mermaid
flowchart LR
    DEF["--dart-define TILE_API_KEY, TILE_URL_LIGHT, TILE_URL_DARK, TILE_ATTRIBUTION"] --> AC["AppConfig (const defines)"]
    AC --> TC["TileConfig.resolve (pure function)"]
    TC --> RU["AppConfig.tileUrlLight / tileUrlDark (resolved)"]
    TC --> RA["AppConfig.tileAttribution (const, resolved)"]
    RU --> CM["CaseMapView TileLayer"]
    RU --> SP["SightingLocationPicker TileLayer"]
    RU --> LP["LocationPicker TileLayer"]
    RA --> CM
    RA --> SP
    RA --> LP
    ENV["env TILE_API_KEY"] --> DP["deploy.ps1"] --> DEF
    ENV --> SS["scan_secrets.ps1 (build/web allowance)"]
```

Resolution rules, applied separately to the light and the dark template:

```mermaid
flowchart TD
    A["template, key, fallback"] --> B{"key empty?"}
    B -- yes --> F["return fallback template"]
    B -- no --> C{"template contains {apiKey}?"}
    C -- yes --> R["replace every {apiKey} with key"]
    C -- no --> U["return template unchanged"]
```

### Design decisions

| Decision | Rationale |
|---|---|
| Put the replacement in a pure function that takes `template`, `key`, and `fallback` as parameters. | Compile-time defines cannot change inside a test run. A pure function lets unit tests and the property test cover every case without rebuilding. |
| Keep `tileAttribution` a `const String`. | Three call sites use it in `const` widgets. Changing it to a non-const value would force edits and risk to those widgets for no gain. |
| Resolve URLs once as `static final` fields. | The inputs are compile-time constants, so the result never changes at runtime. |
| Do not URL-encode the key. | Providers issue keys in URL-safe characters. Encoding could corrupt a valid key. The Secret_Scanner rule and the README tell users to use the key exactly as issued. |
| Apply the fallback only when the key is empty and the active template needs a key (see "Empty-key rule"). | Meets Requirement 4 without breaking existing keyless overrides of `TILE_URL_LIGHT`. |
| The Tile_API_Key is not stored in `deploy.config.ps1`. It comes from the environment only. | Requirement 7.1 reads the environment variable, and the example config file must hold no key (7.4). |

### Empty-key rule

Requirement 4.1 says that an empty key returns the Fallback_Tiles. Read literally, this would also discard a keyless custom `TILE_URL_LIGHT`, which works today. The design returns the fallback when the key is empty and the template contains `{apiKey}`, or when the template is the unset default. A keyless custom template without the placeholder is returned unchanged. This keeps every behavior that Requirement 4 describes for the intended cases: no key and no override gives the fallback, and a placeholder with no key gives the fallback instead of a broken URL. Open question for review: confirm this refinement, or change the rule to always return the fallback when the key is empty (see Error Handling).

Attribution follows the same idea. When the key is empty and `TILE_ATTRIBUTION` is not provided, the default CARTO attribution applies. When the key is empty and `TILE_ATTRIBUTION` is provided, the provided text is kept, because the user may be pointing at a keyless provider of their own.

## Components and Interfaces

### 1. `AppConfig` (`lib/core/config/app_config.dart`)

New and changed members:

```dart
class AppConfig {
  // Visible to every browser user: the key is compiled into main.dart.js.
  // Restrict it at the Tile_Provider (allowed referrers = CloudFront_Origin,
  // tile product only). Never log it or show it in the UI.
  static const String tileApiKey =
      String.fromEnvironment('TILE_API_KEY', defaultValue: '');

  static const String fallbackTileUrlLight =
      'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';
  static const String fallbackTileUrlDark =
      'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
  static const String fallbackTileAttribution =
      '© OpenStreetMap contributors © CARTO';

  static const String _tileUrlLightDefine =
      String.fromEnvironment('TILE_URL_LIGHT', defaultValue: '');
  static const String _tileUrlDarkDefine =
      String.fromEnvironment('TILE_URL_DARK', defaultValue: '');
  static const String _tileAttributionDefine =
      String.fromEnvironment('TILE_ATTRIBUTION', defaultValue: '');

  // Resolved, used by every Map_Screen.
  static final String tileUrlLight = TileConfig.resolve(
      template: _tileUrlLightDefine, apiKey: tileApiKey,
      fallback: fallbackTileUrlLight);
  static final String tileUrlDark = TileConfig.resolve(
      template: _tileUrlDarkDefine, apiKey: tileApiKey,
      fallback: fallbackTileUrlDark);

  // Stays const: used inside const widgets.
  static const String tileAttribution = _tileAttributionDefine != ''
      ? _tileAttributionDefine
      : fallbackTileAttribution;
}
```

The public names `tileUrlLight`, `tileUrlDark`, and `tileAttribution` do not change, so no call site needs a new name. `tileUrlLight` and `tileUrlDark` change from `const` to `static final`. The existing call sites use them in non-const expressions (`TileLayer(...)` is not `const`), so they compile unchanged. Implementation must confirm this with `flutter analyze`.

The empty-key attribution rule above is covered by `tileAttribution`: when `TILE_ATTRIBUTION` is not provided, the default applies regardless of the key.

### 2. `TileConfig` (new, same file or `lib/core/config/tile_config.dart`)

```dart
abstract final class TileConfig {
  static const String keyPlaceholder = '{apiKey}';

  /// Pure. No I/O, no logging.
  static String resolve({
    required String template,   // '' means "define not provided"
    required String apiKey,
    required String fallback,
  }) {
    if (template.isEmpty) return fallback;                 // Req 4.3, 4.4
    if (!template.contains(keyPlaceholder)) return template; // Req 3.2
    if (apiKey.isEmpty) return fallback;                    // Req 4.1
    return template.replaceAll(keyPlaceholder, apiKey);     // Req 3.1, 3.4
  }
}
```

Behavior against the requirements:

- `{s}`, `{z}`, `{x}`, `{y}` are untouched, because only the exact text `{apiKey}` is replaced (Req 3.4).
- If the key contains `{apiKey}`, one pass of `replaceAll` does not re-scan inserted text, so no recursion happens. Requirement 3.5 covers keys that do not contain `{apiKey}`.
- When the template is the unset default (`''`) and the key is not empty, the fallback applies (Req 4.3, 4.4). This is intended: a key without a matching template has nowhere to go.

### 3. Map_Screens

| File | Change |
|---|---|
| `features/case_map/presentation/case_map_view.dart` (`TileLayer` near line 263, attribution near lines 315 and 340) | None. Already reads `AppConfig.tileUrlLight`, `tileUrlDark`, `tileAttribution`. `errorTileCallback` only dispatches `TilesFailed`. |
| `features/sightings/presentation/sighting_location_picker.dart` (`TileLayer` near line 142) | None. `errorTileCallback` sets `_tilesFailed` and the screen shows `sightingsMapUnavailable`. |
| `features/case_form/presentation/location_picker.dart` (`TileLayer` near line 52) | None. This is a third `FlutterMap` screen that the requirements do not name. It reads the same `AppConfig` values, so it gets the key through the same path. |

All three already take tile values only from `AppConfig`, which satisfies Requirement 1.4 and 3.3. The implementation adds a test, not code, to keep it that way (see Testing Strategy).

Requirement 6 is met by keeping the current behavior and adding a check: no `print`, `debugPrint`, `log`, or `Text` in these files receives a tile URL, error object, or stack from `errorTileCallback`. The callbacks ignore their arguments today, and they must continue to.

### 4. `deploy.ps1`

Step 1 builds an argument list instead of a fixed command:

```powershell
$defines = @("--dart-define=URL_STRATEGY=$UrlStrategy")
$tileKey = [string]$env:TILE_API_KEY
if ($tileKey.Trim()) { $defines += "--dart-define=TILE_API_KEY=$tileKey" }   # Req 7.1, 7.2

Invoke-Step '1/5 flutter build web --release' {
  flutter build web --release --no-web-resources-cdn --base-href $BaseHref @defines
}
```

- The step name is a fixed string, so the key is never printed (Req 7.3). The script prints no command line and no `$defines` list.
- If `flutter build` fails, `Invoke-Step` prints only the step name and exit code. It does not print the arguments.
- The build step should be moved into a small function, for example `Get-BuildDefines`, which returns the defines array. This lets `DeployDryRun.Tests.ps1` check the output with and without the environment variable without running Flutter.
- `$env:TILE_API_KEY` is read only in `deploy.ps1`, not in `deploy.config.ps1`. A parameter is not added, because PowerShell parameters can appear in shell history and process listings.

### 5. `scan_secrets.ps1`

Existing rules already cover the main cases:

- `tile-api-key-param` matches `?key=`, `&api_key=`, `&apikey=`, `&access_token=` followed by 12 or more key characters, and its lookahead `(?!\{|\$|%7B)` skips a value that starts with `{`, `$`, or `%7B`. A URL with `?key={apiKey}` therefore produces no finding (Req 8.2). A literal key produces a finding and exit code 1 (Req 8.1).
- `mapbox-key` and `tile-api-key-literal` stay as they are.

Needed changes:

1. **Short keys.** The existing rule needs 12 or more characters. Requirement 8.1 says "a literal key parameter" without a length. Lower the minimum for `tile-api-key-param` to 8 characters. The existing lookahead still skips placeholders.
2. **Build output allowance (Req 8.3).** When scanning `build/web`, read `$env:TILE_API_KEY`. If it is not empty, suppress only findings whose matched text contains that exact value, and only for files under the build directory. The existing allowlist loop already suppresses by `Contains`. The new check adds the key to the allowlist for build files only, so a key found in `lib/` is still reported.
3. **Redaction.** Findings already print through `Format-Redacted`. The matched key is shown as 4 characters plus `****`. For a key of 8 characters or fewer the output is `****`. No change needed.
4. **Key not logged by the scanner.** The scanner never prints `$env:TILE_API_KEY`. The suppression is silent.

Edge case: a different key (for example an old, revoked one) in `build/web` is still reported, which is the intended signal that a stale build is being published.

### 6. `.gitignore`, `deploy.config.example.ps1`, `README.md`

- `flutter_client/.gitignore`: add the line `deploy.config.ps1` (Req 7.5). The current file has no such entry. Implementation should check the repository root `.gitignore` too, and add it only where missing.
- `deploy.config.example.ps1`: no new variable. It receives a one-line comment: the tile key is read from the `TILE_API_KEY` environment variable, never from this file (Req 7.4).
- `README.md` changes, in Spanish like the rest of the file:
  - Defines table: add `TILE_API_KEY | Clave del proveedor de teselas; se inserta en lugar de {apiKey} | vacío`. Update the `TILE_URL_*` descriptions to mention `{apiKey}`.
  - Example (Req 9.2): `flutter run -d chrome --dart-define=TILE_API_KEY=<su clave> --dart-define=TILE_URL_LIGHT=https://api.example.com/tiles/{z}/{x}/{y}.png?key={apiKey}`. The template uses a neutral host, not a real key.
  - Section "Proveedor de teselas": replace the sentence that forbids keys in defines. State that the key is visible to browser users and must be restricted to the CloudFront_Origin referrer and to the tile product (Req 9.3).
  - Rotation steps (Req 9.4): create a new key, rebuild and deploy with it, revoke the old key.
  - CSP: remind the reader that the provider host must be added to `img-src` (the README already says this for provider changes).
  - Add the statement that this feature supersedes the "no API key" note from the flutter-web-client spec.

## Data Models

There is no persisted data. The configuration values are:

| Name | Type | Source | Default | Notes |
|---|---|---|---|---|
| `TILE_API_KEY` | `String` | `--dart-define` | `''` | Compiled into `main.dart.js`. |
| `TILE_URL_LIGHT` / `TILE_URL_DARK` | `String` | `--dart-define` | `''` (means not provided) | May contain `{apiKey}`, `{s}`, `{z}`, `{x}`, `{y}`. |
| `TILE_ATTRIBUTION` | `String` | `--dart-define` | `''` (means not provided) | Falls back to `© OpenStreetMap contributors © CARTO`. |
| `Key_Placeholder` | `String` constant | code | `{apiKey}` | Case-sensitive. |

The defaults of `TILE_URL_LIGHT`, `TILE_URL_DARK`, and `TILE_ATTRIBUTION` move from the define's `defaultValue` into the `fallback*` constants. The observable result when nothing is defined is the same as today.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

PBT applies to `TileConfig.resolve`, which is a pure string function with a large input space. It does not apply to the PowerShell scripts, the README, or the widget wiring. Those use example-based tests.

### Property 1: Key insertion

For any template that contains one or more `{apiKey}` placeholders and any non-empty key, `resolve` returns a string that contains the key, contains no `{apiKey}`, and contains the same number of `{s}`, `{z}`, `{x}`, and `{y}` placeholders as the template, when the key does not itself contain any of those placeholders.

**Validates: Requirements 3.1, 3.4, 3.5, 10.3**

### Property 2: Templates without the placeholder are unchanged

For any non-empty template that does not contain `{apiKey}` and any key (empty or not), `resolve` returns the template unchanged.

**Validates: Requirements 3.2**

### Property 3: Empty key gives the fallback

For any template that contains `{apiKey}` and any fallback, `resolve` with an empty key returns the fallback. For any key and fallback, `resolve` with an empty template returns the fallback.

**Validates: Requirements 4.1, 4.3, 4.4**

### Property 4: Resolution is idempotent

For any template, key, and fallback, resolving the output of `resolve` again with the same key and fallback gives the same output, when the key does not contain `{apiKey}`.

**Validates: Requirements 3.5**

Redundancy review: the idempotence property overlaps with the "contains no placeholder" clause of the key insertion property. It stays separate because it also covers the fallback and unchanged branches. Requirements 3.1 and 3.4 are both covered by the key insertion property, so one property serves both.

## Error Handling

| Situation | Behavior |
|---|---|
| `TILE_API_KEY` set, no `TILE_URL_*` template | Fallback tiles are used. The map works but does not use the keyed provider. The README states that both defines are needed. |
| Template contains `{apiKey}`, key empty | Fallback tiles. The browser never requests a URL with a literal `{apiKey}`. |
| Wrong or revoked key at the provider | The provider returns 401 or 403 per tile. `errorTileCallback` fires. Case_Map dispatches `TilesFailed`, and the sighting picker sets `_tilesFailed`. Both show the existing localized map-unavailable text, with no URL or key (Req 6.2). |
| Referrer restriction rejects the origin | Same as a wrong key. The README names this as the first thing to check. |
| Key contains `{apiKey}` text | The replacement runs once and does not recurse. The result is deterministic, but Property 4 excludes this input. Not expected from real providers. |
| Key not URL-safe | Inserted as given. The provider rejects it and the map-unavailable path applies. |
| Key found in `lib/` | `scan_secrets.ps1` prints `file:line [rule]` with the value redacted and exits 1. |
| Key in `build/web` equals `$env:TILE_API_KEY` | Accepted silently. A different key is reported. |
| `deploy.ps1` with an empty or whitespace key | The define is omitted and the build uses fallback tiles. The script prints no warning that contains the key. |
| `flutter build` fails | `Invoke-Step` prints the step name and exit code. The command line is not printed. |

Open question for review: the Empty-key rule section describes a refinement of Requirement 4.1. If the strict reading is preferred, `resolve` returns the fallback whenever `apiKey` is empty, before the placeholder check, and the keyless-override case is dropped.

## Testing Strategy

PBT applies only to `TileConfig.resolve`. The scripts, README, and screens use example-based, mock-based, or static checks.

### PBT tests

- Library: `glados` (already in `dev_dependencies`). Do not write a custom generator framework.
- Configuration: at least 100 iterations per property (`Glados(...).test` with `ExploreConfig(numRuns: 100)` or higher).
- File: `test/core/config/tile_config_test.dart`.
- Generators: templates are built from a host, path segments, and a random mix of `{s}`, `{z}`, `{x}`, `{y}`, and 0 to 3 `{apiKey}` placeholders. Keys are non-empty strings of URL-safe characters (`A-Z a-z 0-9 _ - .`), without `{` or `}`.
- Each test carries a comment tag in the form `Feature: flutter-map-activation, Property N: <text>`.
- One property-based test implements each of Properties 1 to 4.

### Unit tests

- `TileConfig.resolve` with one placeholder and with two placeholders (Req 10.1).
- `resolve` returns the fallback when the key is empty (Req 10.2).
- `resolve` with a keyless custom template and an empty key returns the template (documents the Empty-key rule).
- `AppConfig` with no defines: `tileApiKey == ''`, `tileUrlLight` and `tileUrlDark` equal the CARTO fallbacks, `tileAttribution` equals `© OpenStreetMap contributors © CARTO` (Req 2.2, 4.2, 5.2).
- A static test reads all files under `lib/features/**/presentation` and `lib/features/case_form/presentation`, and asserts that every `TileLayer(` uses `AppConfig.` for `urlTemplate`, and that no file contains the text `TILE_API_KEY` or `tileApiKey` outside `lib/core/config` (Req 1.4, 3.3, 6.1).
- A static test asserts that no file under `lib/`, `test/`, `web/`, `assets/`, nor `pubspec.yaml` matches the scanner key patterns (Req 2.3).
- Existing Case_Map and sighting picker tests run unmodified (Req 10.4). These are the regression check for the `const` to `static final` change.

### PowerShell tests (Pester, next to `CacheControl.Tests.ps1` and `DeployDryRun.Tests.ps1`)

- `Get-BuildDefines` returns `--dart-define=TILE_API_KEY=<value>` when `$env:TILE_API_KEY` is set, and omits it when the variable is empty or unset (Req 7.1, 7.2).
- Running the deploy dry run with a sentinel key captures stdout and asserts the sentinel is absent (Req 7.3).
- `deploy.config.example.ps1` has no line that matches the key patterns (Req 7.4).
- `flutter_client/.gitignore` contains `deploy.config.ps1` (Req 7.5).
- `scan_secrets.ps1` against temporary directories:
  - a `lib/` file with `...?key=abcdEFGH1234` exits 1 and reports the file, and the output does not contain the full key (Req 8.1);
  - a `lib/` file with `...?key={apiKey}` exits 0 (Req 8.2);
  - a `build/web/main.dart.js` containing the value of `$env:TILE_API_KEY` exits 0, and the same file with a different key exits 1 (Req 8.3).

### Documentation checks

A short test, or a manual review item, confirms that `README.md` contains the `TILE_API_KEY` table row, the `flutter run` example, the referrer-restriction statement, and the three rotation steps (Req 9.1 to 9.4).

### Verification commands

- `flutter pub get` and `flutter analyze` in `flutter_client` (Req 1.2, 1.3).
- `flutter test` in `flutter_client` (Req 10.4).
- `pwsh -File tool/scan_secrets.ps1` against the repository (Req 8).
