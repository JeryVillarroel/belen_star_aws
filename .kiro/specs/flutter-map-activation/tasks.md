# Implementation Plan: Flutter Map Activation

## Overview

The implementation language is Dart (Flutter client) plus PowerShell for the deploy and scan scripts, as set by the design. The plan adds a pure `TileConfig.resolve` function, wires it into `AppConfig`, and then updates `deploy.ps1`, `scan_secrets.ps1`, `.gitignore`, `deploy.config.example.ps1`, and `README.md`. All paths are relative to `flutter_client` unless stated. The three Map_Screens already read tile values from `AppConfig`, so they need no code change, only guard tests.

The empty-key rule from the design is kept: a keyless custom template is returned unchanged. The fallback applies only when the template is unset, or when it contains `{apiKey}` and the key is empty.

## Tasks

- [x] 1. Implement tile URL resolution and AppConfig wiring
  - [x] 1.1 Create `TileConfig` in `lib/core/config/tile_config.dart`
    - Add `abstract final class TileConfig` with `keyPlaceholder = '{apiKey}'`
    - Add pure `resolve({required String template, required String apiKey, required String fallback})`
    - Order of checks: empty template returns fallback; template without `{apiKey}` returns the template unchanged; empty key returns fallback; otherwise `replaceAll` the placeholder with the key
    - No I/O, no logging, no URL-encoding of the key
    - _Requirements: 3.1, 3.2, 3.4, 4.1, 4.3, 4.4_

  - [x] 1.2 Update `AppConfig` in `lib/core/config/app_config.dart`
    - Add `static const String tileApiKey = String.fromEnvironment('TILE_API_KEY', defaultValue: '')` with a comment that the key is visible to browser users and must be restricted at the Tile_Provider (referrer = CloudFront_Origin, tile product only), and must never be logged
    - Add `fallbackTileUrlLight`, `fallbackTileUrlDark` (CARTO) and `fallbackTileAttribution` (`© OpenStreetMap contributors © CARTO`) constants
    - Read `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` with an empty default (meaning "not provided")
    - Expose `tileUrlLight` and `tileUrlDark` as `static final` values built with `TileConfig.resolve`
    - Keep `tileAttribution` a `static const String` that selects the define when non-empty, else the fallback, because it is used in `const` widgets
    - Keep the public names unchanged; run `flutter analyze` to confirm no call site breaks
    - _Requirements: 1.4, 2.1, 2.2, 2.4, 3.3, 4.1, 4.2, 4.3, 4.4, 5.1, 5.2_

  - [x] 1.3 Write property test for key insertion
    - File: `test/core/config/tile_config_test.dart`, using `glados` with at least 100 runs
    - Generators: templates built from a host, path segments, a random mix of `{s}`, `{z}`, `{x}`, `{y}`, and 1 to 3 `{apiKey}`; keys of URL-safe characters without `{` or `}`
    - Tag: `Feature: flutter-map-activation, Property 1: Key insertion`
    - **Property 1: Key insertion**
    - **Validates: Requirements 3.1, 3.4, 3.5, 10.3**

  - [x] 1.4 Write property test for templates without the placeholder
    - Same file; non-empty templates without `{apiKey}` and any key (empty or not) return the template unchanged
    - **Property 2: Templates without the placeholder are unchanged**
    - **Validates: Requirements 3.2**

  - [x] 1.5 Write property test for the empty-key fallback
    - Same file; a template with `{apiKey}` and an empty key returns the fallback; an empty template with any key returns the fallback
    - **Property 3: Empty key gives the fallback**
    - **Validates: Requirements 4.1, 4.3, 4.4**

  - [x] 1.6 Write property test for idempotent resolution
    - Same file; resolving the output again with the same key and fallback gives the same output, for keys that do not contain `{apiKey}`
    - **Property 4: Resolution is idempotent**
    - **Validates: Requirements 3.5**

  - [x] 1.7 Write unit tests for `TileConfig.resolve`
    - Same file `test/core/config/tile_config_test.dart`
    - One placeholder and two placeholders are replaced (Req 10.1)
    - Empty key with a placeholder template returns the fallback (Req 10.2)
    - Empty key with a keyless custom template returns the template (documents the empty-key rule)
    - Unset template with a non-empty key returns the fallback
    - _Requirements: 3.1, 3.2, 4.1, 4.3, 10.1, 10.2_

  - [x] 1.8 Write unit tests for `AppConfig` defaults
    - File: `test/core/config/app_config_test.dart`
    - With no defines: `tileApiKey == ''`, `tileUrlLight` and `tileUrlDark` equal the CARTO fallbacks, `tileAttribution` equals `© OpenStreetMap contributors © CARTO`
    - _Requirements: 2.2, 4.1, 4.2, 5.2_

- [x] 2. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 3. Guard the Map_Screens against key leaks
  - [x] 3.1 Write a static test for screen wiring and logging
    - File: `test/core/config/map_screens_static_test.dart`
    - Read `case_map_view.dart`, `sighting_location_picker.dart`, and `location_picker.dart`
    - Assert every `TileLayer(` takes `urlTemplate` from `AppConfig.` values
    - Assert no `print`, `debugPrint`, `log`, or `Text` receives a tile URL, error, or stack from `errorTileCallback`
    - Assert no file outside `lib/core/config` mentions `TILE_API_KEY` or `tileApiKey`
    - _Requirements: 1.4, 3.3, 6.1, 6.2_

  - [x] 3.2 Write a static test that no key is committed
    - File: `test/core/config/no_committed_key_test.dart`
    - Scan `lib/`, `test/`, `web/`, `assets/`, and `pubspec.yaml` for the scanner key patterns (`?key=`, `&api_key=`, `&apikey=`, `&access_token=` with a literal value) and fail on any match that is not a placeholder
    - _Requirements: 2.3_

- [x] 4. Pass the key through the Deploy_Script
  - [x] 4.1 Update `deploy.ps1`
    - Add `Get-BuildDefines` that returns `--dart-define=URL_STRATEGY=...` and, only when `$env:TILE_API_KEY` is non-empty after trim, `--dart-define=TILE_API_KEY=<value>`
    - Call `flutter build web --release --no-web-resources-cdn --base-href $BaseHref @defines` from step 1 with a fixed step name
    - Do not print the command line, the defines array, or the key anywhere, including on build failure
    - Do not add a script parameter for the key
    - _Requirements: 7.1, 7.2, 7.3_

  - [x] 4.2 Write Pester tests for the define handling
    - Extend `DeployDryRun.Tests.ps1`
    - `Get-BuildDefines` includes the TILE_API_KEY define when the variable is set and omits it when empty or unset
    - A dry run with a sentinel key leaves the sentinel out of captured output
    - _Requirements: 7.1, 7.2, 7.3_

- [x] 5. Update the Secret_Scanner
  - [x] 5.1 Update `tool/scan_secrets.ps1`
    - Lower the minimum value length of `tile-api-key-param` from 12 to 8 characters; keep the lookahead that skips `{`, `$`, and `%7B` so `?key={apiKey}` yields no finding
    - When scanning `build/web`, read `$env:TILE_API_KEY` and, if non-empty, suppress only findings whose matched text contains that exact value, only for files under the build directory
    - Never print `$env:TILE_API_KEY`; keep findings redacted through `Format-Redacted`
    - _Requirements: 8.1, 8.2, 8.3_

  - [x] 5.2 Write Pester tests for the scanner
    - File: `tool/ScanSecrets.Tests.ps1`, using temporary directories
    - `lib/` file with `?key=abcdEFGH1234` exits 1, names the file, and the output omits the full key
    - `lib/` file with `?key={apiKey}` exits 0
    - `build/web/main.dart.js` containing the `$env:TILE_API_KEY` value exits 0; the same file with a different key exits 1
    - _Requirements: 8.1, 8.2, 8.3_

- [x] 6. Keep local configuration out of git
  - [x] 6.1 Update `.gitignore` and `deploy.config.example.ps1`
    - Add `deploy.config.ps1` to `flutter_client/.gitignore`; check the repository root `.gitignore` and add it there only if missing
    - Add a one-line comment to `deploy.config.example.ps1` saying the tile key is read from the `TILE_API_KEY` environment variable and never from this file; add no key value
    - _Requirements: 7.4, 7.5_

  - [x] 6.2 Write Pester tests for the config files
    - File: `tool/ConfigFiles.Tests.ps1`
    - `.gitignore` lists `deploy.config.ps1`
    - `deploy.config.example.ps1` has no line that matches the key patterns
    - _Requirements: 7.4, 7.5_

- [x] 7. Document the configuration
  - [x] 7.1 Update `README.md` (in Spanish, like the rest of the file)
    - Add a `TILE_API_KEY` row to the defines table with purpose (replaces `{apiKey}`) and empty default; mention `{apiKey}` in the `TILE_URL_*` rows
    - Add one `flutter run -d chrome` example with `--dart-define=TILE_API_KEY=<su clave>` and a `TILE_URL_LIGHT` template that contains `{apiKey}`, using a neutral host
    - In the tile provider section, replace the sentence that forbids keys: state the key is visible to browser users and must be restricted to the CloudFront_Origin referrer and the tile product only
    - Add the rotation steps: create a new key, rebuild and deploy with it, revoke the old key
    - Remind that the provider host must be added to the CSP `img-src`, and note that this feature supersedes the "no API key" statement from the flutter-web-client spec
    - _Requirements: 9.1, 9.2, 9.3, 9.4_

  - [x] 7.2 Write a documentation check
    - File: `test/core/config/readme_test.dart`
    - Assert `README.md` contains the `TILE_API_KEY` table row, the `flutter run` example with `{apiKey}`, the referrer-restriction statement, and the three rotation steps
    - _Requirements: 9.1, 9.2, 9.3, 9.4_

- [x] 8. Final checkpoint - Ensure all tests pass
  - Run `flutter pub get`, `flutter analyze`, and `flutter test` in `flutter_client`; confirm existing Case_Map and sighting picker tests pass unmodified (Req 1.2, 1.3, 10.4)
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Each task references specific requirements for traceability
- Property tests cover only `TileConfig.resolve`; scripts, README, and screens use example-based or static tests
- The Map_Screens need no code change because they already read `AppConfig`; task 3 only guards that

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["1.2"] },
    { "id": 2, "tasks": ["1.3"] },
    { "id": 3, "tasks": ["1.4"] },
    { "id": 4, "tasks": ["1.5"] },
    { "id": 5, "tasks": ["1.6"] },
    { "id": 6, "tasks": ["1.7", "1.8"] },
    { "id": 7, "tasks": ["2"] },
    { "id": 8, "tasks": ["3.1", "3.2", "4.1", "5.1", "6.1", "7.1"] },
    { "id": 9, "tasks": ["4.2", "5.2", "6.2", "7.2"] },
    { "id": 10, "tasks": ["8"] }
  ]
}
```
