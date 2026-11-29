# Header Logout Button Visibility Fix Bugfix Design

## Overview

The "Cerrar sesión" / "Sign out" button is declared only inside the `AppBar` of `HomeScreen`, so no other signed-in page shows it. On Home in the Light theme it is a `TextButton.icon` that inherits `colorScheme.primary` (forest green `0xFF1E3F20`) as foreground, while the Light `AppBar` background is also `colorScheme.primary`. The label and icon are therefore invisible.

The fix moves the button into the shared `AppShell`/`ResponsiveShell`, which wraps every route, and renders it only when `AuthBloc` is `Authenticated`. It gets an explicit foreground color that contrasts with its background. The per-screen button in `HomeScreen` is removed so Home does not show two. The sign-out behavior (dispatch `SignedOut`, `context.go('/')`) is unchanged.

## Glossary

- **Bug_Condition (C)**: An authenticated user on a page other than Home, or on Home in the Light theme where the button foreground has contrast below 4.5:1 against the header background.
- **Property (P)**: The sign-out button is visible in the top-right of the header with contrast of at least 4.5:1.
- **Preservation**: Sign-out behavior, Dark theme legibility, hidden state for visitors, localized label and icon, language/theme switch layout, and existing Light theme colors.
- **HomeScreen**: `flutter_client/lib/features/auth/presentation/home_screen.dart`. Currently owns the only `Key('sign-out')` button.
- **AppShell**: `flutter_client/lib/app_wiring/app_shell.dart`. Wraps every route and knows the `AuthState`.
- **ResponsiveShell**: `flutter_client/lib/core/layout/responsive_shell.dart`. Builds the compact app bar, medium rail, or expanded drawer.
- **AppTheme**: `flutter_client/lib/core/theme/app_theme.dart`. Light `appBarTheme` uses `primary` background and `onPrimary` (white) foreground. Dark uses `darkSurface` background and `onSurface`.

## Bug Details

### Bug Condition

The button exists only in `HomeScreen.build`, so any other route has no sign-out control. In `HomeScreen`, `TextButton.icon` takes its foreground from `colorScheme.primary`, not from `appBarTheme.foregroundColor`, so in the Light theme it matches the bar background (contrast about 1:1).

**Formal Specification:**
```
FUNCTION isBugCondition(input)
  INPUT: input of type HeaderRenderContext (page, theme, authState)
  OUTPUT: boolean

  RETURN input.authState = Authenticated
         AND ( input.page <> Home
               OR (input.theme = Light
                   AND contrastRatio(signOutForeground(input), headerBackground(input)) < 4.5) )
END FUNCTION
```

### Examples

- Signed-in user opens `/cases`: no sign-out button anywhere in the header. Expected: button at top-right.
- Signed-in user opens `/profile`, `/admin/users`, `/admin/stats`, an info page: same defect.
- Light theme on Home: button is rendered, but green on green. Expected: white-on-green (about 11:1).
- Dark theme on Home: button is legible today (`illuminatedGreen` on `darkSurface`). It must stay legible.
- Visitor on `/login`: no button. Must remain so.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Activating the button dispatches `SignedOut` and navigates to `/`.
- Dark theme shows the button with legible contrast.
- Visitors (Portal, login, register, forgot password, onboarding) see no button.
- Label comes from `l10n.actionSignOut`; icon is `Icons.logout`.
- Language and theme switches render and work as before at compact, medium and expanded widths, without overflow.
- Light theme header background and other button styles are unchanged.

**Scope:**
All inputs where `authState` is not `Authenticated`, and Dark theme rendering, are unaffected. The button is the only new element added to the header area for signed-in users.

## Hypothesized Root Cause

1. **Button declared per screen**: `HomeScreen` is the only screen that adds it to `AppBar.actions`. `AppShell` and `ResponsiveShell` have no sign-out slot, and several screens (cases, admin, info) have no `AppBar` at all, so a per-screen fix would miss them.
2. **Foreground inherited from the wrong color**: `TextButton` uses `colorScheme.primary` for its foreground. The Light `appBarTheme` sets the background to `primary`, so they coincide. Dark has a different `primary` and a different bar background, which hides the problem.
3. **No header at medium/expanded widths**: `ResponsiveShell` only has an `AppBar` at the compact breakpoint. A top-right header position must be provided at the other breakpoints.

## Correctness Properties

Property 1: Bug Condition - Sign-out button visible in the header

_For any_ input where the bug condition holds (isBugCondition returns true), the fixed header SHALL show the sign-out button in the top-right of the page header, with foreground-to-background contrast of at least 4.5:1.

**Validates: Requirements 2.1, 2.2**

Property 2: Preservation - Non-buggy header behavior

_For any_ input where the bug condition does NOT hold (isBugCondition returns false), the fixed header SHALL produce the same result as the original, preserving the sign-out action, Dark theme legibility, hidden state for visitors, localized label and icon, language and theme switches, and Light theme colors.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6**

## Fix Implementation

### Changes Required

Assuming the root cause analysis is correct:

**File**: `flutter_client/lib/app_wiring/sign_out_button.dart` (new)

**Widget**: `SignOutButton`

**Specific Changes**:
1. **Shared widget**: A `TextButton.icon` with `Key('sign-out')`, `Icons.logout`, and `l10n.actionSignOut`. `onPressed` dispatches `SignedOut` and calls `context.go('/')`, as in `HomeScreen` today.
2. **Explicit foreground**: Takes an optional `foregroundColor`. The compact app bar passes `Theme.of(context).appBarTheme.foregroundColor` (white in Light, `onSurface` in Dark) via `TextButton.styleFrom(foregroundColor: ...)`, which sets both label and icon.

**File**: `flutter_client/lib/app_wiring/app_shell.dart`

**Function**: `AppShell.build`

3. **Pass the button to the shell**: When `auth is Authenticated`, pass a new `signOut` builder to `ResponsiveShell`. When not, pass null.

**File**: `flutter_client/lib/core/layout/responsive_shell.dart`

**Class**: `ResponsiveShell`

4. **New optional slot `signOut`** (`WidgetBuilder?`):
   - Compact: add it to `AppBar.actions` next to the existing `trailing` flexible, using the app bar foreground color.
   - Medium and expanded: wrap `content` in a `Column` with a slim top row aligned to the end (`AlignmentDirectional.centerEnd`) holding the button, shown only when the slot is non-null. It uses the default `primary` foreground on the page background (forest green on white in Light, `illuminatedGreen` on `deepNightBlue` in Dark), both above 4.5:1.
   - Verify there is no overflow with the language and theme row at the narrowest compact width (the existing `FittedBox` handles the trailing row; the button may be shown as icon-only with tooltip if it does not fit).

**File**: `flutter_client/lib/features/auth/presentation/home_screen.dart`

5. **Remove the per-screen button**: Delete the `actions` entry with `Key('sign-out')`. Remove imports left unused (`go_router`, `AuthBloc` if no longer needed).

## Testing Strategy

### Validation Approach

First surface counterexamples on the unfixed code, then verify the fix and check that unrelated behavior is unchanged. Tests are Flutter widget tests with a stub `AuthBloc` and `AppTheme.light()` / `AppTheme.dark()`.

### Exploratory Bug Condition Checking

**Goal**: Show the bug on unfixed code and confirm the root cause.

**Test Plan**: Pump `AppShell` with an `Authenticated` state for several routes and themes and look for `Key('sign-out')`. Compute the contrast between the button's resolved foreground and the app bar background.

**Test Cases**:
1. **Cases page**: Authenticated, `/cases`, find the button (will fail on unfixed code).
2. **Admin and info pages**: Authenticated, `/admin/users` and an info route (will fail on unfixed code).
3. **Light Home contrast**: Authenticated, Home, Light theme, contrast is at least 4.5 (will fail on unfixed code, about 1:1).
4. **Width sweep**: Compact (360), medium (700) and expanded (1200) widths (may fail on unfixed code).

**Expected Counterexamples**:
- Button absent on every route except Home.
- Foreground equals the app bar background in the Light theme.
- Possible causes: button declared only in `HomeScreen`, foreground inherited from `colorScheme.primary`.

### Fix Checking

**Goal**: For all inputs where the bug condition holds, the fixed header shows a visible, high-contrast button.

**Pseudocode:**
```
FOR ALL input WHERE isBugCondition(input) DO
  result := renderHeader'(input)
  ASSERT signOutButtonVisibleTopRight(result)
         AND contrastRatio(signOutForeground(result), headerBackground(result)) >= 4.5
END FOR
```

### Preservation Checking

**Goal**: For all inputs where the bug condition does NOT hold, the output is unchanged.

**Pseudocode:**
```
FOR ALL input WHERE NOT isBugCondition(input) DO
  ASSERT renderHeader(input) = renderHeader'(input)
END FOR
```

**Testing Approach**: Property-based testing is recommended for preservation checking because it generates many combinations of route, theme, width and auth state, catches edge cases that hand-written tests miss, and gives strong guarantees for all non-buggy inputs.

**Test Plan**: Observe behavior on the unfixed code first for visitors and Dark theme, then write tests that capture it.

**Test Cases**:
1. **Visitor routes**: Portal, login, register, forgot password and onboarding show no `Key('sign-out')`.
2. **Dark theme legibility**: Contrast stays at least 4.5 on all signed-in routes.
3. **Switches and layout**: Language and theme switches are present and no overflow is reported at compact, medium and expanded widths.
4. **Sign-out action**: Tapping the button emits `SignedOut` and the location becomes `/`.

### Unit Tests

- `SignOutButton` renders the localized label (es and en) and `Icons.logout`.
- `SignOutButton` applies the supplied foreground color to both label and icon.
- A contrast helper returns at least 4.5 for Light (white on `forestGreen`) and Dark foreground/background pairs.

### Property-Based Tests

- For random (authenticated route, theme, width) combinations, the button is found exactly once and its contrast is at least 4.5.
- For random (unauthenticated route, theme, width) combinations, the button is absent.
- For random widths, no `RenderFlex` overflow is reported with the button and both switches.

### Integration Tests

- Sign in, navigate through Home, cases, profile and an info page; the button is visible on each; tap it and land on the Portal with a cleared session.
- Toggle Light and Dark while signed in; the button stays legible.
- Switch language between es and en; the label changes to "Cerrar sesión" / "Sign out".
