# Requirements Document

## Introduction

The Flutter web client in `flutter_client` already declares `flutter_map` (`^8.3.2`) and `latlong2` in `pubspec.yaml`, and two screens already render a `FlutterMap`: the Case_Map (`features/case_map/presentation/case_map_view.dart`) and the sighting location picker (`features/sightings/presentation/sighting_location_picker.dart`). Both read the tile URL templates `TILE_URL_LIGHT` and `TILE_URL_DARK` and the attribution `TILE_ATTRIBUTION` from `lib/core/config/app_config.dart`. The defaults point to CARTO basemaps that need no API key.

This feature activates the map with a tile provider that requires an API key (for example MapTiler, Stadia Maps, Thunderforest, or Mapbox). The key is supplied at build time through `--dart-define`, is never written in source files, and is inserted into the tile URL by the Client. The deployment script and the secret scanner are updated so the key can be used in a release build without being committed.

A Flutter web client runs in the browser, so a tile API key is delivered to every visitor inside the compiled JavaScript. The key therefore cannot be a true secret. It is protected by restricting it at the Tile_Provider (allowed HTTP referrers set to the CloudFront_Origin) and by keeping it out of the repository.

This feature supersedes the statement in the flutter-web-client spec that tiles are loaded "without an API key", and it extends Requirement 1 criteria 4 to 6 and Requirement 9 criterion 23 of that spec.

## Glossary

- **Client**: The Flutter web application `belen_star` in `flutter_client`.
- **App_Config**: The configuration class in `lib/core/config/app_config.dart`.
- **Map_Screens**: The Case_Map and the sighting location picker, the two screens that render a `FlutterMap`.
- **Tile_Provider**: The external service that serves map tiles to the browser through a URL template.
- **Tile_API_Key**: The access key issued by the Tile_Provider and supplied to the Client through the build-time define `TILE_API_KEY`.
- **Key_Placeholder**: The literal text `{apiKey}` inside a tile URL template, which the Client replaces with the Tile_API_Key.
- **Tile_URL**: The tile URL template after the Client has replaced the Key_Placeholder.
- **Deploy_Script**: The PowerShell script `flutter_client/deploy.ps1`.
- **Secret_Scanner**: The PowerShell script `flutter_client/tool/scan_secrets.ps1`.
- **CloudFront_Origin**: The HTTPS origin from which the Client is loaded in the browser.
- **Fallback_Tiles**: The default CARTO tile URL templates defined in App_Config that need no API key.

## Requirements

### Requirement 1: Keep flutter_map enabled in the Client

**User Story:** As a developer, I want `flutter_map` enabled and resolved in the Client, so that the Map_Screens render interactive maps.

#### Acceptance Criteria

1. THE Client SHALL declare `flutter_map` and `latlong2` as direct dependencies in `pubspec.yaml`.
2. WHEN `flutter pub get` runs in `flutter_client`, THE Client SHALL resolve all dependencies without a version conflict.
3. WHEN `flutter analyze` runs in `flutter_client`, THE Client SHALL report no error related to `flutter_map` or `latlong2`.
4. THE Map_Screens SHALL obtain every tile URL template and the attribution text from App_Config.

### Requirement 2: Supply the Tile_API_Key at build time

**User Story:** As a developer, I want to pass the Tile_API_Key as a build-time define, so that the key is not stored in source files.

#### Acceptance Criteria

1. THE App_Config SHALL expose the Tile_API_Key from the build-time define `TILE_API_KEY`.
2. WHEN the define `TILE_API_KEY` is not provided, THE App_Config SHALL set the Tile_API_Key to an empty string.
3. THE Client SHALL contain no Tile_API_Key value in any file under `lib/`, `test/`, `web/`, `assets/`, or in `pubspec.yaml`.
4. THE App_Config SHALL document in a code comment that the Tile_API_Key is visible to browser users and must be restricted at the Tile_Provider.

### Requirement 3: Insert the Tile_API_Key into tile URLs

**User Story:** As a developer, I want the Client to insert the key into the tile URL, so that I can use any Tile_Provider with a key-protected URL.

#### Acceptance Criteria

1. WHEN a tile URL template contains the Key_Placeholder and the Tile_API_Key is not empty, THE App_Config SHALL return the Tile_URL with every Key_Placeholder replaced by the Tile_API_Key.
2. WHEN a tile URL template does not contain the Key_Placeholder, THE App_Config SHALL return the template unchanged.
3. THE Map_Screens SHALL use the Tile_URL returned by App_Config for the light theme and for the dark theme.
4. THE Client SHALL preserve the `{s}`, `{z}`, `{x}`, and `{y}` placeholders of the tile URL template when it replaces the Key_Placeholder.
5. FOR ALL tile URL templates and all non-empty Tile_API_Key values that contain no `{apiKey}` text, replacing the Key_Placeholder and then searching for the Key_Placeholder SHALL find no occurrence (idempotence of the replacement).

### Requirement 4: Fall back to keyless tiles when the key is missing

**User Story:** As a developer, I want the map to keep working when no key is configured, so that local development and tests do not need a key.

#### Acceptance Criteria

1. WHEN the Tile_API_Key is empty, THE App_Config SHALL return the Fallback_Tiles for the light theme and for the dark theme.
2. WHEN the Tile_API_Key is empty, THE App_Config SHALL return the default attribution of the Fallback_Tiles.
3. WHEN the Tile_API_Key is not empty and the define `TILE_URL_LIGHT` is not provided, THE App_Config SHALL return the Fallback_Tiles for the light theme.
4. WHEN the Tile_API_Key is not empty and the define `TILE_URL_DARK` is not provided, THE App_Config SHALL return the Fallback_Tiles for the dark theme.

### Requirement 5: Provider attribution

**User Story:** As a product owner, I want the map to show the Tile_Provider attribution, so that the Client complies with the Tile_Provider terms.

#### Acceptance Criteria

1. THE Map_Screens SHALL display the attribution text from the define `TILE_ATTRIBUTION` in the map attribution widget.
2. WHEN the define `TILE_ATTRIBUTION` is not provided, THE App_Config SHALL return the default attribution `© OpenStreetMap contributors © CARTO`.

### Requirement 6: Protect the key from leaking into logs and diagnostics

**User Story:** As a security reviewer, I want the key kept out of logs and error messages, so that the key is not exposed beyond the tile requests.

#### Acceptance Criteria

1. THE Client SHALL write no Tile_URL and no Tile_API_Key to the browser console, to logs, or to user-visible messages.
2. IF a tile fails to load, THEN THE Map_Screens SHALL show the existing localized map-unavailable message without the Tile_URL or the Tile_API_Key.

### Requirement 7: Pass the key through the Deploy_Script

**User Story:** As a developer, I want the Deploy_Script to inject the key from the environment, so that release builds use the key without committing it.

#### Acceptance Criteria

1. WHEN the environment variable `TILE_API_KEY` is set to a non-empty value, THE Deploy_Script SHALL pass `--dart-define=TILE_API_KEY=<value>` to `flutter build web`.
2. WHEN the environment variable `TILE_API_KEY` is not set or is empty, THE Deploy_Script SHALL run `flutter build web` without the define `TILE_API_KEY`.
3. THE Deploy_Script SHALL write no Tile_API_Key value to its console output.
4. THE `deploy.config.example.ps1` file SHALL contain no Tile_API_Key value.
5. THE repository `.gitignore` for `flutter_client` SHALL list `deploy.config.ps1` so a local configuration file is not committed.

### Requirement 8: Detect committed keys

**User Story:** As a security reviewer, I want the Secret_Scanner to flag tile keys in source, so that a hardcoded key is caught before release.

#### Acceptance Criteria

1. WHEN a file under `lib/` contains a tile URL with a literal `key`, `api_key`, `apikey`, or `access_token` query parameter, THE Secret_Scanner SHALL report the file and exit with code 1.
2. WHEN a file under `lib/` contains a tile URL that uses the Key_Placeholder, THE Secret_Scanner SHALL report no finding for that URL.
3. WHEN the scan covers `build/web`, THE Secret_Scanner SHALL accept the Tile_API_Key compiled into `main.dart.js` and SHALL report no finding for the exact value of the environment variable `TILE_API_KEY`.

### Requirement 9: Document the configuration

**User Story:** As a developer, I want clear instructions for the key, so that I can configure and rotate it correctly.

#### Acceptance Criteria

1. THE `flutter_client/README.md` SHALL list the define `TILE_API_KEY` in the defines table with its purpose and its empty default.
2. THE `flutter_client/README.md` SHALL give one example that runs `flutter run -d chrome` with `--dart-define=TILE_API_KEY=<your key>` and a `TILE_URL_LIGHT` template that contains the Key_Placeholder.
3. THE `flutter_client/README.md` SHALL state that the Tile_API_Key is visible to browser users and that the key must be restricted at the Tile_Provider to the HTTP referrer of the CloudFront_Origin and to the tile product only.
4. THE `flutter_client/README.md` SHALL state the steps to rotate the key: create a new key at the Tile_Provider, rebuild and deploy with the new value, then revoke the old key.

### Requirement 10: Test coverage

**User Story:** As a developer, I want automated tests for the key handling, so that regressions in tile URL construction are detected.

#### Acceptance Criteria

1. THE Client SHALL include a unit test that verifies the Key_Placeholder replacement for a template with one placeholder and for a template with two placeholders.
2. THE Client SHALL include a unit test that verifies the Fallback_Tiles are returned when the Tile_API_Key is empty.
3. THE Client SHALL include a property-based test that verifies, for generated templates and generated non-empty keys, that the output contains the key, contains no Key_Placeholder, and keeps the `{s}`, `{z}`, `{x}`, and `{y}` placeholders of the input.
4. WHEN `flutter test` runs in `flutter_client`, THE Client SHALL pass all existing Case_Map and sighting location picker tests without modification of their expected results.
