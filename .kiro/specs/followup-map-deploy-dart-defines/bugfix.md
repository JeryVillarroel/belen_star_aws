# Bugfix Requirements Document

## Introduction

In production (S3/CloudFront), the "follow-up" page does not show the map tiles. Locally, `flutter run` is started with `--dart-define` values for `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK` and `TILE_ATTRIBUTION`, and the map works. The deploy script `install\deploy-web.ps1` runs `flutter build web --release` and only passes `TILE_API_KEY` (and only when the operator types it at a hidden prompt). It never passes `TILE_URL_LIGHT`, `TILE_URL_DARK` or `TILE_ATTRIBUTION`.

The Flutter client reads all four values with `String.fromEnvironment` in `AppConfig` (`flutter_client\lib\core\config\app_config.dart`). When a define is missing at build time, its value is compiled as empty. `TILE_URL_LIGHT` and `TILE_URL_DARK` then fall back to the CARTO basemap URLs, and `TILE_ATTRIBUTION` falls back to the CARTO attribution. The Thunderforest tiles used locally are therefore never requested in the deployed build, and the key is useless on its own because the Thunderforest URL templates are not passed. The values must also be supplied without committing the API key to the repository.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN `install\deploy-web.ps1` builds the web app THEN the system does not pass `--dart-define=TILE_URL_LIGHT`, `--dart-define=TILE_URL_DARK` or `--dart-define=TILE_ATTRIBUTION` to `flutter build web`, so these values are compiled as empty in the deployed build.

1.2 WHEN the deployed follow-up page renders its map THEN the system resolves the tile URLs to the built-in fallback templates instead of the configured tile provider URLs, and the map does not show the expected tiles.

1.3 WHEN the operator runs `install\deploy-web.ps1` without typing a Tile_Api_Key at the hidden prompt, or in a non-interactive session THEN the system builds without `TILE_API_KEY` and gives no warning that the map configuration is incomplete.

1.4 WHEN the operator wants to supply the tile values for a deploy THEN the system offers no non-interactive, untracked way to provide them (script parameter, environment variable or untracked config), apart from the single hidden key prompt.

### Expected Behavior (Correct)

2.1 WHEN `install\deploy-web.ps1` builds the web app and tile values are configured THEN the system SHALL pass `--dart-define=TILE_API_KEY`, `--dart-define=TILE_URL_LIGHT`, `--dart-define=TILE_URL_DARK` and `--dart-define=TILE_ATTRIBUTION` to `flutter build web --release`, each with its exact configured value, including values that contain `{z}/{x}/{y}`, `?`, `=`, `©` or spaces.

2.2 WHEN the deployed follow-up page renders its map with the tile values compiled in THEN the system SHALL request tiles from the configured `TILE_URL_LIGHT` and `TILE_URL_DARK` templates and show the configured `TILE_ATTRIBUTION`.

2.3 WHEN any of the four tile values is not configured at deploy time THEN the system SHALL omit only that define and SHALL print a warning naming the missing setting (never the key value), so the operator knows the deployed map will use the fallback tiles.

2.4 WHEN the operator provides the tile values THEN the system SHALL resolve each one from, in order of precedence, a script parameter, an environment variable of the same name, and an untracked local configuration (`install\config.ps1`, already git-ignored), without requiring any value to be committed to the repository.

2.5 WHEN the deploy script prints progress, errors or the build command THEN the system SHALL NOT print the `TILE_API_KEY` value or any tile URL that embeds it.

### Unchanged Behavior (Regression Prevention)

3.1 WHEN no tile values are configured THEN the system SHALL CONTINUE TO build and deploy successfully with the fallback CARTO tiles and attribution, with no `TILE_*` defines passed.

3.2 WHEN the build runs THEN the system SHALL CONTINUE TO pass `API_BASE_URL`, `COGNITO_POOL_ID`, `COGNITO_CLIENT_ID`, `AWS_REGION` and `URL_STRATEGY` as `--dart-define` values exactly as before.

3.3 WHEN `TILE_API_KEY` is provided through the hidden prompt, a `SecureString` parameter or an environment variable THEN the system SHALL CONTINUE TO pass it as `--dart-define=TILE_API_KEY=<key>` and never print it.

3.4 WHEN the Flutter client resolves tile URLs THEN `AppConfig` and `TileConfig` SHALL CONTINUE TO use their current defaults and the `{apiKey}` placeholder substitution, and local `flutter run` with `--dart-define` values SHALL CONTINUE TO work.

3.5 WHEN the deploy script runs the bucket, CloudFront, `s3 sync`, cache-control and invalidation steps THEN the system SHALL CONTINUE TO behave as before.

3.6 WHEN `flutter_client\tool\scan_secrets.ps1` scans the repository and `build\web` THEN the system SHALL CONTINUE TO pass, with no API key committed in tracked files.

## Bug Condition

```pascal
FUNCTION isBugCondition(X)
  INPUT: X of type DeployRun  // X.tileLight, X.tileDark, X.tileAttribution, X.tileKey: configured values
                              // X.buildArgs: dart-defines passed to flutter build web
  OUTPUT: boolean

  RETURN (X.tileLight  <> "" AND NOT contains(X.buildArgs, "TILE_URL_LIGHT"))
      OR (X.tileDark   <> "" AND NOT contains(X.buildArgs, "TILE_URL_DARK"))
      OR (X.tileAttribution <> "" AND NOT contains(X.buildArgs, "TILE_ATTRIBUTION"))
      OR (X.tileKey    <> "" AND NOT contains(X.buildArgs, "TILE_API_KEY"))
END FUNCTION
```

```pascal
// Property: Fix Checking
FOR ALL X WHERE isBugCondition(X) DO
  args ← deployWeb'(X).buildArgs
  ASSERT args contains "--dart-define=TILE_URL_LIGHT=" + X.tileLight       WHEN X.tileLight <> ""
  ASSERT args contains "--dart-define=TILE_URL_DARK=" + X.tileDark         WHEN X.tileDark <> ""
  ASSERT args contains "--dart-define=TILE_ATTRIBUTION=" + X.tileAttribution WHEN X.tileAttribution <> ""
  ASSERT args contains "--dart-define=TILE_API_KEY=" + X.tileKey           WHEN X.tileKey <> ""
  ASSERT no_output_contains(X.tileKey)
END FOR

// Property: Preservation Checking
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT deployWeb(X).buildArgs = deployWeb'(X).buildArgs
END FOR
```

**Counterexample:** `Get-DartDefines` called with a Thunderforest URL for light and dark and an attribution returns only the five base defines (plus `TILE_API_KEY` if typed), so the built `main.dart.js` uses the CARTO fallback URLs.
