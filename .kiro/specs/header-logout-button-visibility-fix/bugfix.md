# Bugfix Requirements Document

## Introduction

The "Cerrar sesión" (Sign out) button in the top-right of the page header has two defects. First, it is only rendered on the Home screen, so it is missing from the other internal (signed-in) pages. Second, in the Light theme it is not visible: it is a text button that takes the primary (forest green) color, and the Light theme app bar background is also the primary color, so the label and icon blend into the bar. Users cannot find the sign-out action on most pages, and in the Light theme they cannot find it at all.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN a signed-in user opens an internal page other than Home (for example cases, new case, case edit, profile, admin users, admin stats, or an information page) THEN the system does not show the sign-out button in the top-right of the header
1.2 WHEN the Light theme is active and the sign-out button is rendered (Home screen) THEN the system draws the button label and icon in the same green as the header background, so the button is not visible

### Expected Behavior (Correct)

2.1 WHEN a signed-in user opens any internal page THEN the system SHALL show the sign-out button in the top-right of the page header
2.2 WHEN the Light theme is active and the sign-out button is shown THEN the system SHALL render the button with a foreground color that has clear contrast against the header background (at least WCAG AA 4.5:1 for the label text), so it is plainly visible

### Unchanged Behavior (Regression Prevention)

3.1 WHEN the user activates the sign-out button THEN the system SHALL CONTINUE TO clear the session (SignedOut event) and navigate to the Portal (`/`)
3.2 WHEN the Dark theme is active THEN the system SHALL CONTINUE TO show the sign-out button with legible contrast against the header
3.3 WHEN a visitor is not signed in (Portal, login, register, forgot password, onboarding) THEN the system SHALL CONTINUE TO not show the sign-out button
3.4 WHEN the sign-out button is shown THEN the system SHALL CONTINUE TO use the localized label ("Cerrar sesión" / "Sign out") and the logout icon
3.5 WHEN the language and theme switches are shown in the header or navigation THEN the system SHALL CONTINUE TO display and operate them as before, without overflow at compact, medium, and expanded widths
3.6 WHEN the Light theme is active THEN the system SHALL CONTINUE TO use the existing header background color and the other existing button styles

## Bug Condition

```pascal
FUNCTION isBugCondition(X)
  INPUT: X of type HeaderRenderContext (page, theme, authState)
  OUTPUT: boolean

  RETURN X.authState = Authenticated
         AND ( X.page <> Home
               OR (X.theme = Light AND contrastRatio(signOutForeground(X), headerBackground(X)) < 4.5) )
END FUNCTION
```

```pascal
// Property: Fix Checking
FOR ALL X WHERE isBugCondition(X) DO
  result <- renderHeader'(X)
  ASSERT signOutButtonVisibleTopRight(result)
         AND contrastRatio(signOutForeground(result), headerBackground(result)) >= 4.5
END FOR

// Property: Preservation Checking
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT renderHeader(X) = renderHeader'(X)
END FOR
```
