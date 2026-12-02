# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Configured tile values are not passed to flutter build web
  - **CRITICAL**: This test MUST FAIL on unfixed code - failure confirms the bug exists
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: This test encodes the expected behavior - it will validate the fix when it passes after implementation
  - **GOAL**: Surface counterexamples that demonstrate the bug exists
  - **Scoped PBT Approach**: Scope the property to concrete failing cases: any non-empty `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` or `TILE_API_KEY` (isBugCondition from design)
  - Add Pester tests to `install\deploy-web.Tests.ps1` (dot-source the pure functions) and `flutter_client\tool\tests\DeployDryRun.Tests.ps1`
  - Install URLs test: call `Get-DartDefines` with light, dark and attribution values; assert one exact `--dart-define=NAME=value` element per value
  - Environment resolution test: set `$env:TILE_URL_LIGHT`; assert it reaches the build args
  - Flutter client script test: set the three environment variables; assert `Get-BuildDefines` includes them
  - Special characters test: values with `{z}/{x}/{y}`, `?`, `=`, `©` and spaces stay one exact element
  - Assert no captured output contains the key sentinel
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests FAIL (this is correct - it proves the bug exists)
  - Document counterexamples found (e.g., "`Get-DartDefines` returns only the five base defines even with light, dark and attribution set")
  - Mark task complete when tests are written, run, and failure is documented
  - _Requirements: 1.1, 1.2, 1.3, 1.4_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Non-tile deploy behavior
  - **IMPORTANT**: Follow observation-first methodology
  - Observe on UNFIXED code: `Get-DartDefines` with no tile values returns the five base defines in order (six with a key)
  - Observe: the key from the prompt, a `SecureString` or `$env:TILE_API_KEY` is passed as `--dart-define=TILE_API_KEY=<key>` and never printed
  - Observe: with no tile values, no `TILE_*` define is passed and the script still reaches build and sync
  - Write property-based tests: for random base values and no tile values, output equals the observed baseline; for a random sentinel key, it never appears in captured output
  - Keep existing tests passing unchanged
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests PASS (this confirms baseline behavior to preserve)
  - Mark task complete when tests are written, run, and passing on unfixed code
  - _Requirements: 3.1, 3.2, 3.3, 3.5, 3.6_

- [x] 3. Fix for tile dart-defines missing from deploy builds

  - [x] 3.1 Implement the fix in install\deploy-web.ps1
    - Add `[string]$TileUrlLight`, `[string]$TileUrlDark`, `[string]$TileAttribution` parameters; keep `TileApiKey` as `[object]`
    - Extend `Get-DartDefines` with optional trailing `$TileUrlLight`, `$TileUrlDark`, `$TileAttribution`; append each define only when non-empty, one array element each, after the base defines and `TILE_API_KEY`
    - Add `Resolve-TileValue($Param, $EnvName, $ConfigValue)`: parameter, then environment variable, then `config.ps1`; whitespace-only counts as empty
    - Extend `Read-ConfigDefaults` to return `TileApiKey`, `TileUrlLight`, `TileUrlDark`, `TileAttribution` with `Get-Variable -ErrorAction SilentlyContinue` so older `config.ps1` files still load
    - Key order: parameter, `$env:TILE_API_KEY`, `config.ps1`, then the existing hidden prompt only in an interactive session
    - Add `Get-MissingTileSettings` and print one yellow warning per missing setting, naming it only, never its value
    - Do not echo `$defines` or the key in any output, error or verbose path
    - _Bug_Condition: isBugCondition(X) where a configured tile value is absent from X.buildArgs_
    - _Expected_Behavior: each non-empty tile value appears as one exact `--dart-define=NAME=value`; missing ones are omitted and warned; key never printed_
    - _Preservation: base defines, key handling, no-tile builds and S3/CloudFront steps unchanged_
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 3.1, 3.2, 3.3, 3.5_

  - [x] 3.2 Implement the fix in flutter_client\deploy.ps1
    - In `Get-BuildDefines`, read `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` from the environment, as `TILE_API_KEY` already is, and add each define when non-empty; keep `return ,$defines`
    - Print a warning naming each missing setting (no values) before the build step
    - Keep the script independent of `install\deploy-web.ps1`
    - Note: this script is outside `bugfix.md` but has the same defect; confirm the scope at review
    - _Bug_Condition: isBugCondition(X) for builds started from flutter_client\deploy.ps1_
    - _Expected_Behavior: same as 3.1 for environment-provided values_
    - _Preservation: URL_STRATEGY and TILE_API_KEY handling unchanged_
    - _Requirements: 2.1, 2.3, 2.5, 3.1, 3.3_

  - [x] 3.3 Document parameter usage in script headers
    - In the header comment and usage of `install\deploy-web.ps1`, add a clear example using `-UrlStrategy`, `-TileApiKey`, `-TileUrlLight`, `-TileUrlDark` and `-TileAttribution`
    - `-TileUrlLight` and `-TileUrlDark`: single-quoted full URLs with literal `{z}/{x}/{y}` and `?apikey=<key>` (placeholder only, never a real key)
    - `-UrlStrategy`: document the values `path` or `hash`
    - `-TileApiKey`: state that passing it through the environment variable `TILE_API_KEY` is preferred over the command line
    - Document the precedence: parameter, environment variable, `install\config.ps1`
    - Add the same example to the header of `flutter_client\deploy.ps1` using its supported inputs (`URL_STRATEGY`, `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION` as environment variables), with the same single-quote and `path|hash` notes
    - Add the optional variables with placeholders to `install\config.example.ps1` if it exists
    - _Requirements: 1.4, 2.4, 2.5_

  - [x] 3.4 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - Configured tile values reach the build
    - **IMPORTANT**: Re-run the SAME tests from task 1 - do NOT write new tests
    - The tests from task 1 encode the expected behavior
    - **EXPECTED OUTCOME**: Tests PASS (confirms bug is fixed)
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5_

  - [x] 3.5 Verify preservation tests still pass
    - **Property 2: Preservation** - Non-tile deploy behavior
    - **IMPORTANT**: Re-run the SAME tests from task 2 - do NOT write new tests
    - Also run a dry run of both scripts with stubbed `flutter` and `aws`, and run `flutter_client\tool\scan_secrets.ps1`
    - **EXPECTED OUTCOME**: Tests PASS (confirms no regressions)
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6_

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.
