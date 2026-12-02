# Follow-up Map Deploy Dart Defines Bugfix Design

## Overview

The deployed follow-up page shows no Thunderforest tiles because the deploy scripts never pass `TILE_URL_LIGHT`, `TILE_URL_DARK` or `TILE_ATTRIBUTION` to `flutter build web`. `AppConfig` reads them with `String.fromEnvironment`, so they compile as empty and the client falls back to CARTO. `TILE_API_KEY` is passed only when the operator types it at a hidden prompt, and nothing warns when it is missing.

The fix extends `Get-DartDefines` in `install\deploy-web.ps1` with three optional tile parameters. It also resolves all four tile values from a parameter, an environment variable or the untracked `install\config.ps1`, in that order. It warns (never printing the key) when a value is missing, and keeps the key out of all output. No Dart code changes.

Scope check on `flutter_client\deploy.ps1`: it has the same defect. Its `Get-BuildDefines` passes only `URL_STRATEGY` and `TILE_API_KEY` (read from `$env:TILE_API_KEY`), so a build from that script also loses `TILE_URL_LIGHT`, `TILE_URL_DARK` and `TILE_ATTRIBUTION`. The same change applies there, kept small (environment variables only, plus the same warning), so the two scripts stay independent as they are today. `bugfix.md` names only `install\deploy-web.ps1`. Treat `flutter_client\deploy.ps1` as an extension of the same fix and confirm it when reviewing this design.

## Glossary

- **Bug_Condition (C)**: A deploy run where a tile value is configured but its `--dart-define` is not passed to `flutter build web`.
- **Property (P)**: Every configured tile value reaches the build as an exact `--dart-define`, and the key is never printed.
- **Preservation**: Existing defines, fallback behavior, prompt behavior and S3/CloudFront steps stay unchanged.
- **Get-DartDefines**: Function in `install\deploy-web.ps1` that builds the `--dart-define` array.
- **Get-BuildDefines**: Equivalent function in `flutter_client\deploy.ps1`.
- **Resolve-Param**: Helper in `install\deploy-web.ps1` that resolves a value from an argument, a prompt or a default.
- **Read-ConfigDefaults**: Helper that reads `install\config.ps1` in an isolated scope.
- **Tile values**: `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION`.
- **AppConfig / TileConfig**: Client classes (`flutter_client\lib\core\config\app_config.dart`) that read the defines and apply the CARTO fallback and `{apiKey}` substitution.

## Bug Details

### Bug Condition

The bug manifests when a deploy runs with any tile value configured. `Get-DartDefines` has no parameters for the URL and attribution values, and only emits `TILE_API_KEY`. The script also has no way to read the values from an environment variable or `config.ps1`.

**Formal Specification:**
```
FUNCTION isBugCondition(X)
  INPUT: X of type DeployRun
  OUTPUT: boolean

  RETURN (X.tileLight <> ""        AND NOT contains(X.buildArgs, "TILE_URL_LIGHT"))
      OR (X.tileDark <> ""         AND NOT contains(X.buildArgs, "TILE_URL_DARK"))
      OR (X.tileAttribution <> ""  AND NOT contains(X.buildArgs, "TILE_ATTRIBUTION"))
      OR (X.tileKey <> ""          AND NOT contains(X.buildArgs, "TILE_API_KEY"))
END FUNCTION
```

### Examples

- Light and dark URLs plus an attribution configured: `Get-DartDefines` returns the five base defines only. Expected: eight defines, nine with the key.
- `TILE_URL_LIGHT=https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey={apiKey}` in the environment: not passed today. Expected: passed verbatim, including `{z}/{x}/{y}`, `?` and `=`.
- `TILE_ATTRIBUTION=© Thunderforest, © OpenStreetMap contributors` (spaces, `©`): expected to arrive as one argument, unsplit.
- Non-interactive run with no tile values: builds silently with CARTO today. Expected: still builds, with a warning per missing setting (the key value is never printed).
- Edge case: only `TILE_API_KEY` set. Expected: only that define is passed and warnings name the three missing URL and attribution settings.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- With no tile values, the build and deploy succeed with CARTO fallback and no `TILE_*` define (3.1).
- `API_BASE_URL`, `COGNITO_POOL_ID`, `COGNITO_CLIENT_ID`, `AWS_REGION`, `URL_STRATEGY` are passed as before, in the same order (3.2).
- `TILE_API_KEY` via hidden prompt, `SecureString` parameter or environment variable is passed as `--dart-define=TILE_API_KEY=<key>` and never printed (3.3).
- `AppConfig`, `TileConfig` defaults, `{apiKey}` substitution and local `flutter run` are untouched (3.4).
- Bucket, CloudFront, `s3 sync`, cache-control and invalidation steps are untouched (3.5).
- `flutter_client\tool\scan_secrets.ps1` still passes (3.6).

**Scope:**
All deploy runs with no tile value configured are unaffected, apart from the new warning lines. The existing `Get-DartDefines` call with six arguments keeps working because the new parameters are optional and trailing.

## Hypothesized Root Cause

1. **Missing parameters in `Get-DartDefines`**: The function only knows `TileApiKey`. This is confirmed by reading the code.
2. **Missing resolution path**: The script has no parameters, environment lookup or `config.ps1` fields for the three URL and attribution values, and the key only has the hidden prompt (1.4).
3. **No diagnostics**: A missing value is silent, so the operator cannot tell the deployed map uses fallback tiles (1.3).
4. **Same pattern in `flutter_client\deploy.ps1`**: `Get-BuildDefines` hard-codes `URL_STRATEGY` and `TILE_API_KEY` only.

## Correctness Properties

Property 1: Bug Condition - Configured tile values reach the build

_For any_ deploy run where the bug condition holds (isBugCondition returns true), the fixed deploy script SHALL include `--dart-define=<NAME>=<exact value>` for each non-empty tile value among `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK` and `TILE_ATTRIBUTION`, omit the define of each empty value, print a warning naming each missing setting, and never write the key value (or any URL containing it) to output.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5**

Property 2: Preservation - Non-tile deploy behavior

_For any_ deploy run where the bug condition does NOT hold (no tile value configured), the fixed deploy script SHALL produce exactly the same `flutter build web` arguments as the original script, and leave the S3 and CloudFront steps unchanged.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6**

## Fix Implementation

### Changes Required

Assuming our root cause analysis is correct:

**File**: `install\deploy-web.ps1`

**Functions**: `param` block, `Get-DartDefines`, `Read-ConfigDefaults`, new `Resolve-TileValue` and `Get-MissingTileSettings`, build step

**Specific Changes**:
1. **New parameters**: Add `[string]$TileUrlLight`, `[string]$TileUrlDark`, `[string]$TileAttribution`. `TileApiKey` stays `[object]` (SecureString or text).
2. **`Get-DartDefines`**: Add optional trailing parameters `$TileUrlLight`, `$TileUrlDark`, `$TileAttribution` (default empty). Append `--dart-define=TILE_URL_LIGHT=...`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` after the base defines and `TILE_API_KEY`, each only when non-empty. Each define is one array element, so PowerShell passes `{z}/{x}/{y}`, `?`, `=`, `©` and spaces without splitting.
3. **Resolution (2.4)**: Add `Resolve-TileValue($Param, $EnvName, $ConfigValue)` returning the first non-empty of: script parameter, `$env:<EnvName>` (`TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION`, `TILE_API_KEY`), value from `config.ps1`. `Read-ConfigDefaults` also returns `TileApiKey`, `TileUrlLight`, `TileUrlDark`, `TileAttribution`, read with `Get-Variable -ErrorAction SilentlyContinue` so older `config.ps1` files without them still load. These stay untracked in `install\config.ps1`, which is already git-ignored.
4. **Key resolution order**: The key uses parameter, then `$env:TILE_API_KEY`, then `config.ps1`, then the existing hidden prompt only in an interactive session. The prompt and `SecureString` handling stay as they are (3.3). Non-interactive runs never prompt.
5. **Warnings (2.3, 1.3)**: `Get-MissingTileSettings` returns the names of empty values. The build step prints `ADVERTENCIA: falta TILE_URL_LIGHT (...); el mapa usará los mosaicos CARTO de respaldo`, one line per name, in yellow. Only names appear, never values.
6. **Output safety (2.5)**: The existing `Write-Host` of the build line already omits the defines. Keep it that way and do not echo `$defines`. Error paths must not interpolate `$defines` or the key. Also avoid `Write-Verbose` and `Set-PSDebug` of the array.
7. **Documentation**: Update the header comment and `install\config.example.ps1` (if present) with the new optional variables, with placeholders only.

**File**: `flutter_client\deploy.ps1`

**Function**: `Get-BuildDefines`

**Specific Changes**:
1. Read `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` from the environment, as `TILE_API_KEY` already is, and add each define when non-empty. Keep `return ,$defines`.
2. Print a warning line with the names of missing settings (no values) before the build step. The script already calls `flutter build web ... @defines`, so no other change is needed.
3. Keep this script independent of `install\deploy-web.ps1` (no shared module), matching the existing design.

No change to `AppConfig`, `TileConfig`, `scan_secrets.ps1` or the CloudFront and S3 steps.

## Testing Strategy

### Validation Approach

The testing strategy follows a two-phase approach: first, surface counterexamples that demonstrate the bug on unfixed code, then verify the fix works correctly and preserves existing behavior. Tests are Pester, added to `install\deploy-web.Tests.ps1` and `flutter_client\tool\tests\DeployDryRun.Tests.ps1`, using dot-sourcing for the pure functions.

### Exploratory Bug Condition Checking

**Goal**: Surface counterexamples that demonstrate the bug BEFORE implementing the fix. Confirm or refute the root cause analysis. If we refute, we will need to re-hypothesize.

**Test Plan**: Call the defines functions with tile values set and assert the matching `--dart-define` entries exist. Run on the UNFIXED code to observe failures.

**Test Cases**:
1. **Install URLs Test**: `Get-DartDefines` with light, dark and attribution; assert three extra defines (will fail on unfixed code).
2. **Environment Resolution Test**: Set `$env:TILE_URL_LIGHT`; assert it reaches the build args (will fail on unfixed code).
3. **Flutter Client Script Test**: Set the three environment variables; assert `Get-BuildDefines` includes them (will fail on unfixed code).
4. **Special Characters Test**: Value with `{z}/{x}/{y}`, `?`, `=`, `©` and spaces stays one exact element (may fail on unfixed code).

**Expected Counterexamples**:
- The returned array contains only base defines (and the key).
- Possible causes: missing parameters, no environment or config lookup.

### Fix Checking

**Goal**: Verify that for all inputs where the bug condition holds, the fixed function produces the expected behavior.

**Pseudocode:**
```
FOR ALL input WHERE isBugCondition(input) DO
  result := Get-DartDefines'(input)
  ASSERT expectedBehavior(result)
END FOR
```

where `expectedBehavior` asserts each non-empty value appears as one exact `--dart-define=NAME=value` element, empty values are omitted, a warning names each missing setting, and no captured output contains the key.

### Preservation Checking

**Goal**: Verify that for all inputs where the bug condition does NOT hold, the fixed function produces the same result as the original function.

**Pseudocode:**
```
FOR ALL input WHERE NOT isBugCondition(input) DO
  ASSERT Get-DartDefines(input) = Get-DartDefines'(input)
END FOR
```

**Testing Approach**: Property-based testing is recommended for preservation checking because:
- It generates many test cases automatically across the input domain
- It catches edge cases that manual unit tests might miss
- It provides strong guarantees that behavior is unchanged for all non-buggy inputs

**Test Plan**: Observe behavior on UNFIXED code first for runs with no tile values, then write tests capturing that behavior.

**Test Cases**:
1. **Base Defines Preservation**: The five base defines keep their values and order; count is 5, or 6 with a key (existing tests keep passing unchanged).
2. **Key Handling Preservation**: Key from prompt, `SecureString` or environment is passed and never printed (existing sentinel test).
3. **No-Tile Build Preservation**: With no tile values, no `TILE_*` define is passed and the script still reaches build and sync.

### Unit Tests

- `Get-DartDefines` with every combination of present and empty tile values.
- `Resolve-TileValue` precedence: parameter over environment over config; whitespace-only counts as empty.
- `Get-MissingTileSettings` names each missing setting and never includes values.
- `Read-ConfigDefaults` with a `config.ps1` that lacks the new variables.

### Property-Based Tests

- Generate random strings (with `{}`, `?`, `=`, `&`, `©`, spaces) for the four values and assert each arrives as one exact define.
- Generate random subsets of configured values and assert define count equals base count plus number of non-empty values.
- Generate a random sentinel key and assert it never appears in captured host output or warnings.

### Integration Tests

- Dry run of `install\deploy-web.ps1` with a stubbed `flutter` and `aws`: assert the recorded `flutter` arguments include all four tile defines and the key is absent from output.
- Dry run of `flutter_client\deploy.ps1` (existing `Invoke-DeployDryRun`) with the environment variables set.
- Run `flutter_client\tool\scan_secrets.ps1` after the changes to confirm no key is committed in tracked files.
