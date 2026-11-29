# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Sign-out button missing or invisible in header
  - **CRITICAL**: This test MUST FAIL on unfixed code - failure confirms the bug exists
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: This test encodes the expected behavior - it will validate the fix when it passes after implementation
  - **GOAL**: Surface counterexamples that demonstrate the bug exists
  - **Scoped PBT Approach**: Scope the property to the concrete failing cases: authenticated user on a non-Home route (`/cases`, `/profile`, `/admin/users`, `/admin/stats`, an info page), and authenticated user on Home in the Light theme
  - Flutter widget test: pump `AppShell` with a stub `AuthBloc` in `Authenticated` state, `AppTheme.light()` and `AppTheme.dark()`, at widths 360, 700 and 1200
  - Assert `find.byKey(Key('sign-out'))` finds exactly one widget on every route (isBugCondition: authState = Authenticated AND page <> Home)
  - Assert contrast between the button's resolved foreground and the header background is at least 4.5:1, including Home in the Light theme
  - Run test on UNFIXED code
  - **EXPECTED OUTCOME**: Test FAILS (this is correct - it proves the bug exists)
  - Document counterexamples (e.g., "`/cases` has no `Key('sign-out')`", "Light Home foreground equals app bar background, contrast about 1:1")
  - Mark task complete when test is written, run, and failure is documented
  - _Requirements: 1.1, 1.2_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Non-buggy header behavior
  - **IMPORTANT**: Follow observation-first methodology
  - Observe on UNFIXED code: visitor routes (Portal, login, register, forgot password, onboarding) show no `Key('sign-out')`
  - Observe on UNFIXED code: Dark theme Home button has contrast of at least 4.5:1
  - Observe on UNFIXED code: language and theme switches render at compact, medium and expanded widths with no `RenderFlex` overflow
  - Observe on UNFIXED code: tapping the Home button emits `SignedOut` and navigates to `/`; label is `l10n.actionSignOut` and icon is `Icons.logout`
  - Write property-based tests over (unauthenticated route, theme, width) and (Dark theme, width): button absent for visitors, Dark contrast at least 4.5, switches present, no overflow
  - Write tests for the sign-out action and the localized label and icon (es and en)
  - Run tests on UNFIXED code
  - **EXPECTED OUTCOME**: Tests PASS (this confirms baseline behavior to preserve)
  - Mark task complete when tests are written, run, and passing on unfixed code
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6_

- [x] 3. Fix for sign-out button missing on internal pages and invisible in Light theme

  - [x] 3.1 Implement the fix
    - Create `flutter_client/lib/app_wiring/sign_out_button.dart` with `SignOutButton`: `TextButton.icon`, `Key('sign-out')`, `Icons.logout`, `l10n.actionSignOut`; `onPressed` dispatches `SignedOut` and calls `context.go('/')`; optional `foregroundColor` applied through `TextButton.styleFrom`
    - In `flutter_client/lib/app_wiring/app_shell.dart`, pass a `signOut` builder to `ResponsiveShell` when `auth is Authenticated`, otherwise null
    - In `flutter_client/lib/core/layout/responsive_shell.dart`, add optional `WidgetBuilder? signOut`
    - Compact: add the button to `AppBar.actions` with `Theme.of(context).appBarTheme.foregroundColor`
    - Medium and expanded: wrap `content` in a `Column` with a top row aligned to `AlignmentDirectional.centerEnd` holding the button, only when the slot is non-null
    - Check for no overflow with the language and theme switches at 360 width; fall back to icon-only with tooltip if needed
    - In `flutter_client/lib/features/auth/presentation/home_screen.dart`, remove the `Key('sign-out')` action and any imports left unused
    - _Bug_Condition: isBugCondition(input) where input.authState = Authenticated AND (input.page <> Home OR (input.theme = Light AND contrastRatio(signOutForeground, headerBackground) < 4.5))_
    - _Expected_Behavior: signOutButtonVisibleTopRight(result) AND contrastRatio(signOutForeground(result), headerBackground(result)) >= 4.5_
    - _Preservation: Sign-out action, Dark legibility, hidden for visitors, localized label and icon, switches layout, Light theme colors_
    - _Requirements: 2.1, 2.2, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6_

  - [x] 3.2 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - Sign-out button visible in header with contrast of at least 4.5:1
    - **IMPORTANT**: Re-run the SAME test from task 1 - do NOT write a new test
    - The test from task 1 encodes the expected behavior
    - When this test passes, it confirms the expected behavior is satisfied
    - Run bug condition exploration test from task 1
    - **EXPECTED OUTCOME**: Test PASSES (confirms bug is fixed)
    - _Requirements: 2.1, 2.2_

  - [x] 3.3 Verify preservation tests still pass
    - **Property 2: Preservation** - Non-buggy header behavior
    - **IMPORTANT**: Re-run the SAME tests from task 2 - do NOT write new tests
    - Run preservation property tests from task 2
    - **EXPECTED OUTCOME**: Tests PASS (confirms no regressions)
    - Confirm all tests still pass after fix (no regressions)

- [x] 4. Checkpoint - Ensure all tests pass
  - Run `flutter test` in `flutter_client` and ensure all tests pass, ask the user if questions arise.
