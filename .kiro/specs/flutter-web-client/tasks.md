# Implementation Plan: Flutter Web Client

## Overview

The Client is built in Dart/Flutter inside `flutter_client/`, following the design (Bloc per feature, Dio, go_router, flutter_map). Work starts with pure, testable logic (validators, models, capabilities, failure mapping, auth), then the app shell, then each feature, then the Case_Map, and finally the S3/CloudFront deploy script and README. Property tests use `glados` with at least 100 runs and a tag comment `// Feature: flutter-web-client, Property N: <text>`. Property 42 is a Pester test. The application name (Requirement 21) is implemented with the localization and branding tasks (6.11 to 6.13) and verified by Property 43.

## Tasks

- [x] 1. Scaffold the Flutter project and configuration
  - Create `flutter_client/` with `pubspec.yaml` (dio, flutter_bloc, equatable, go_router, flutter_map, latlong2, shared_preferences, file_picker, geolocator, fl_chart, intl, flutter_localizations; dev: bloc_test, mocktail, http_mock_adapter, glados, fake_async), `analysis_options.yaml`, and the feature-first folder layout from the design
  - Copy `images/LogoBelenStar_ligth.jpeg` and `images/LogoBelenStar_dark.jpeg` to `assets/logo/` and declare them in `pubspec.yaml`
  - Create `lib/core/config/app_config.dart` with the fixed values and `String.fromEnvironment` overrides (API, Cognito, region, tile templates, attribution, URL strategy)
  - Create `web/index.html` with the base href placeholder and a `main.dart` that selects the URL strategy from `AppConfig.urlStrategy`
  - Set `name: belen_star` in `pubspec.yaml` and use `package:belen_star/...` imports
  - Set `<title>Estrella de Belén</title>` and `<meta name="apple-mobile-web-app-title" content="Estrella de Belén">` in `web/index.html`, and `name` and `short_name` "Estrella de Belén" in `web/manifest.json`
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 2.1, 20.1, 20.2, 20.4, 21.6, 21.7, 21.11_

- [x] 2. Implement validation and pure utility logic
  - [x] 2.1 Implement validators
    - `validators.dart` (E.164, country, 6-digit code, name, email, document), `case_form_validator.dart`, `sighting_validator.dart`, `date_range.dart` (max 92 days, default 30 days, `YYYY-MM-DD` codec), and `validateImage` (JPEG/PNG, 1 to 10,485,760 bytes, max 10 secondary files)
    - _Requirements: 5.1, 5.2, 6.5, 6.6, 7.3, 10.6, 10.7, 10.8, 10.10, 11.3, 11.8, 12.1, 12.2, 12.10, 13.1, 13.6, 15.9_

  - [x] 2.2 Write property test for identity and code validators
    - **Property 10: Identity and code validators**
    - **Validates: Requirements 5.1, 5.2, 6.5, 6.6, 7.3**

  - [x] 2.3 Write property test for case form validation
    - **Property 29: Case form validation**
    - **Validates: Requirements 10.6, 10.7, 10.8, 10.10, 11.3**

  - [x] 2.4 Write property test for sighting form validation
    - **Property 35: Sighting form validation**
    - **Validates: Requirements 13.1, 13.6**

  - [x] 2.5 Write property test for image file validation
    - **Property 33: Image file validation**
    - **Validates: Requirements 12.1, 12.2, 12.10**

  - [x] 2.6 Write property test for statistics range validation
    - **Property 40: Statistics range validation**
    - **Validates: Requirements 15.7, 15.8, 15.9**

  - [x] 2.7 Implement utility functions
    - `time_format.dart` (local display with UTC ISO hover), `phone_mask.dart`, `geo.dart` (distance formatting), query builders for portal and case list (clamped limits, optional lat/lon, status), resend countdown, carousel index reducer, marker summary text (140 chars, score label), sighting media status labels
    - _Requirements: 3.7, 8.3, 8.4, 8.5, 8.8, 9.2, 9.3, 9.8, 9.16, 13.9, 13.10, 6.3, 6.4, 10.5, 17.4_

  - [x] 2.8 Write property test for resend countdown
    - **Property 14: Resend countdown**
    - **Validates: Requirements 6.3, 6.4, 10.5**

  - [x] 2.9 Write property test for query builders
    - **Property 16: Query builders**
    - **Validates: Requirements 8.3, 8.4, 8.5, 9.2, 9.3**

  - [x] 2.10 Write property test for distance formatting
    - **Property 17: Distance formatting**
    - **Validates: Requirements 8.3**

  - [x] 2.11 Write property test for carousel index
    - **Property 18: Carousel index**
    - **Validates: Requirements 8.8**

  - [x] 2.12 Write property test for local time display
    - **Property 21: Local time display preserves the instant**
    - **Validates: Requirements 9.8**

  - [x] 2.13 Write property test for marker summary text
    - **Property 24: Marker summary text**
    - **Validates: Requirements 9.16, 13.10**

  - [x] 2.14 Write property test for sighting media status labels
    - **Property 36: Sighting media status labels**
    - **Validates: Requirements 13.9**

- [x] 3. Implement models, domain rules, and reducers
  - [x] 3.1 Implement immutable models with tolerant `fromJson`/`toJson`
    - Session, UserProfile, AdminUser (no `document`), PublicCase (no contact, medical, official number), CaseData, CaseRecord, HistoryEntry, Sighting, SightingMedia, PublishResult, ReportResult, AdminStats, MapMarker, SightingFilter, CaseToken
    - _Requirements: 9.4, 9.9, 15.10, 15.11, 17.3, 17.5, 1.7_

  - [x] 3.2 Write property test for model JSON round trip and field hygiene
    - **Property 19: Model JSON round trip and field hygiene**
    - **Validates: Requirements 9.4, 9.9, 15.10, 15.11, 17.3, 17.5**

  - [x] 3.3 Write property test for history and sighting ordering
    - **Property 20: History and sighting ordering**
    - **Validates: Requirements 9.5, 13.7**

  - [x] 3.4 Implement domain rules and JWT decoding
    - `profile_group.dart`, `capabilities.dart` (`CaseCapabilities.derive`, `canCreateCase`), `nav_entries.dart` (union of group entries), `jwt.dart` (unverified claims, tolerant of malformed tokens)
    - _Requirements: 3.5, 5.7, 9.6, 9.10, 10.1, 10.2, 11.1, 11.5, 11.9, 14.1, 14.2, 14.5, 14.8, 14.11, 15.1, 16.3, 16.5, 16.6_

  - [x] 3.5 Write property test for case capabilities
    - **Property 5: Case capabilities follow ownership, role, and status**
    - **Validates: Requirements 9.6, 9.10, 10.1, 10.2, 11.1, 11.5, 11.9, 14.1, 14.2, 14.5, 14.8, 14.11**

  - [x] 3.6 Write property test for navigation entries
    - **Property 3: Navigation entries are the union of group entries**
    - **Validates: Requirements 3.5, 15.1, 16.3, 16.6**

  - [x] 3.7 Write property test for ID token group extraction
    - **Property 12: ID token group extraction**
    - **Validates: Requirements 5.7**

  - [x] 3.8 Implement pure reducers
    - Profile diff payload and contact prefill, case edit payload (Case_Data keys only), status-change submit rule, publish channel selection, publish result replacement for one channel, user pagination accumulator, case token lifecycle reducer
    - _Requirements: 7.2, 10.9, 10.11, 10.12, 10.13, 10.14, 10.15, 11.2, 11.7, 11.8, 14.5, 14.6, 14.9, 15.3_

  - [x] 3.9 Write property test for profile update payload
    - **Property 15: Profile update sends only changed fields**
    - **Validates: Requirements 7.2, 10.9**

  - [x] 3.10 Write property test for case edit payload
    - **Property 31: Case edit payload**
    - **Validates: Requirements 11.2**

  - [x] 3.11 Write property test for status change submit rule
    - **Property 32: Status change submit rule**
    - **Validates: Requirements 11.7, 11.8**

  - [x] 3.12 Write property test for publish channel selection
    - **Property 37: Publish channel selection**
    - **Validates: Requirements 14.5, 14.6**

  - [x] 3.13 Write property test for retry replacing one channel
    - **Property 38: Retry replaces only one channel**
    - **Validates: Requirements 14.9**

  - [x] 3.14 Write property test for pagination accumulation
    - **Property 39: Pagination accumulation**
    - **Validates: Requirements 15.3**

  - [x] 3.15 Write property test for case token lifecycle
    - **Property 30: Case token lifecycle**
    - **Validates: Requirements 10.11, 10.12, 10.13, 10.14, 10.15**

- [x] 4. Implement networking, failure mapping, and authentication
  - [x] 4.1 Implement failure model, `mapFailure`, and `RedactingLogger`
    - Total mapping of status, body, timeout, and connection errors to sealed `Failure` kinds; 500/502 generic message with `step` only for 502; redactor for tokens, 6-digit codes, Case_Token, and phones
    - _Requirements: 4.5, 4.6, 4.7, 4.8, 4.9, 4.10, 17.4_

  - [x] 4.2 Write property test for failure mapping
    - **Property 8: Failure mapping is total and classified**
    - **Validates: Requirements 4.5, 4.6, 4.7, 4.8, 4.9, 6.7, 6.8, 6.9, 6.10, 6.11, 6.12, 10.13, 15.5, 15.6, 16.4**

  - [x] 4.3 Write property test for phone masking and log redaction
    - **Property 9: Phone masking and log redaction**
    - **Validates: Requirements 4.10, 17.4**

  - [x] 4.4 Implement `ApiClient`, `ApiRoutes`, and the interceptor chain
    - `HttpsGuard`, `AuthInterceptor` (API host and `auth:true` only), `RefreshInterceptor` (shared in-flight refresh, one replay), `ErrorInterceptor`, 30 s timeouts, dedicated Dio for S3 PUT without auth
    - _Requirements: 4.1, 4.2, 4.3, 4.4, 4.8, 12.8, 17.1_

  - [x] 4.5 Write property test for authorization header and HTTPS rule
    - **Property 6: Authorization header and HTTPS rule**
    - **Validates: Requirements 4.1, 4.2, 12.8, 17.1**

  - [x] 4.6 Write property test for refresh and replay at most once
    - **Property 7: Refresh and replay at most once**
    - **Validates: Requirements 4.3, 4.4**

  - [x] 4.7 Write test that `ApiRoutes` covers `api_gateway/routes.json`
    - Every route is declared with the same `auth` flag
    - _Requirements: 4.1, 4.2_

  - [x] 4.8 Implement `CognitoClient`, `SessionStore`, and `KeyValueStore`
    - signUp, confirmSignUp, resendConfirmation, signIn (USER_PASSWORD_AUTH), refresh, forgotPassword, confirmForgotPassword over Dio; sign-up attribute mapping; session JSON persistence and restore decision; no password storage
    - _Requirements: 5.3, 5.4, 5.6, 5.9, 5.11, 5.12, 17.2_

  - [x] 4.9 Write property test for sign-up attribute mapping
    - **Property 11: Sign-up attribute mapping**
    - **Validates: Requirements 5.3**

  - [x] 4.10 Write property test for session round trip and restore decision
    - **Property 13: Session round trip and restore decision**
    - **Validates: Requirements 5.11, 17.2**

  - [x] 4.11 Write integration tests for Cognito flows with a mock adapter
    - Sign-up, confirm, sign-in, refresh, forgot password
    - _Requirements: 5.3, 5.4, 5.6, 5.9, 4.3_

- [x] 5. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 6. Implement theming, layout, routing, and localization
  - [x] 6.1 Implement brand theme and theme mode codec
    - `brand_colors.dart`, `app_theme.dart` (light and dark palettes, 250 ms animated switch, logo selection), `theme_mode_codec.dart`, `AppMotion` honoring reduced motion
    - _Requirements: 2.2, 2.3, 2.4, 2.5, 2.7, 3.9_

  - [x] 6.2 Write property test for theme mode codec and effective theme
    - **Property 41: Theme mode codec and effective theme**
    - **Validates: Requirements 2.4, 2.5, 9.22**

  - [x] 6.3 Write contrast test for both palettes
    - WCAG ratio at least 4.5 for body text and background pairs
    - _Requirements: 2.6_

  - [x] 6.4 Implement `Breakpoint` and `ResponsiveShell`
    - Bottom bar, rail, side drawer, max width 1280, column counts, skeleton and staggered list animation widgets, page transitions
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.6, 3.7, 3.8, 18.4_

  - [x] 6.5 Write property test for breakpoint layout
    - **Property 2: Breakpoint layout**
    - **Validates: Requirements 3.1, 3.2, 3.3, 9.27**

  - [x] 6.6 Implement route codec, guards, and `go_router` configuration
    - All paths from the design, `decideRedirect`, `returnTo` handling, access-denied flag
    - _Requirements: 3.10, 6.2, 8.9, 16.1, 16.2, 20.4_

  - [x] 6.7 Write property test for route codec round trip
    - **Property 1: Route codec round trip**
    - **Validates: Requirements 3.10, 8.9, 16.2**

  - [x] 6.8 Write property test for route guard decision
    - **Property 4: Route guard decision**
    - **Validates: Requirements 6.2, 16.1, 16.2**

  - [x] 6.9 Implement localization and `SettingsCubit`
    - `app_es.arb` (default) and `app_en.arb`, theme and locale persistence, language switch in navigation
    - _Requirements: 3.11, 7.8, 2.4_

  - [x] 6.10 Write ARB key parity test
    - `app_es.arb` and `app_en.arb` have the same keys, including `appName`
    - _Requirements: 3.11, 21.1_

  - [x] 6.11 Add the `appName` localization and title
    - Add `appName` ("Estrella de Belén" in `app_es.arb`, "Belen Star" in `app_en.arb`) with a description marking it as a proper noun
    - Set `MaterialApp.router` `onGenerateTitle` to `AppLocalizations.of(context)!.appName` with no static `title`
    - _Requirements: 21.1, 21.2, 21.4_

  - [x] 6.12 Implement `BrowserMetadata` with web and stub helpers
    - `core/branding/browser_metadata.dart` with the conditional import (`dart.library.js_interop`), `browser_metadata_web.dart` (sets `document.title`, `apple-mobile-web-app-title`, and a Blob URL manifest with `name` and `short_name`, caches the manifest, revokes the previous URL, ignores any error), and `browser_metadata_stub.dart` (no-op)
    - Add a `FakeBrowserMetadata` test double that records `apply` calls
    - _Requirements: 21.5, 21.8_

  - [x] 6.13 Implement `AppNameSync` and `AppLogo`
    - `AppNameSync` placed in `MaterialApp` `builder`: calls `BrowserMetadata.apply(appName)` after the frame on first build and on every locale change
    - `AppLogo` shows the theme-dependent logo with `Semantics(label: appName, image: true)` and the `appName` text beside it; add `logoSemanticLabel(l10n)`
    - Use `AppLogo` in the `ResponsiveShell` app bar and navigation area
    - _Requirements: 21.3, 21.5, 21.8, 21.9, 21.13_

  - [x] 6.14 Write property test for application name following the language
    - **Property 43: Application name follows the language**
    - Generate sequences of locales over `{es, en}`, switch through `SettingsCubit` with a `FakeBrowserMetadata`, and check the title, recorded `apply` calls, `AppLogo` text, and semantic label; include example assertions of the exact strings per language
    - **Validates: Requirements 21.1, 21.2, 21.4, 21.5, 21.8, 21.9, 21.10, 21.13, 21.14**

  - [x] 6.15 Write static and widget tests for the application name
    - `web/index.html` `<title>` and `apple-mobile-web-app-title`, `web/manifest.json` `name` and `short_name` equal "Estrella de Belén"; `pubspec.yaml` name is `belen_star`
    - Widget test: a language switch updates the displayed name within one 300 ms `pump` without rebuilding the app
    - _Requirements: 21.3, 21.6, 21.7, 21.11_

- [x] 7. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 8. Implement feature Blocs, repositories, and screens
  - [x] 8.1 Implement auth feature
    - `AuthBloc`, login, register with confirmation code, forgot password, sign out, session restore on start, home screens per group
    - Show `AppLogo` (logo and App_Name) on the login and registration screens
    - _Requirements: 5.1 to 5.12, 16.6, 2.7, 21.10_

  - [x] 8.2 Implement onboarding and profile features
    - `OnboardingBloc` (code request, countdown, verify, error messages, sandbox and 24 h notes), `ProfileBloc`, profile screen with changed-fields update, phone-change warning, read-only email
    - _Requirements: 6.1 to 6.14, 7.1 to 7.8_

  - [x] 8.3 Implement inactivity timer
    - 30 minutes of inactivity shows a confirm dialog, sign out after 2 minutes without confirmation
    - _Requirements: 17.6, 18.7_

  - [x] 9.1 Implement portal feature
    - `PortalBloc`, geolocation, limit selector, cards with placeholder photo, public detail, carousel with pause, empty state, refresh, login and register entry points, report-sighting redirect
    - _Requirements: 8.1 to 8.12, 17.5_

  - [x] 10.1 Implement case list, detail, history, edit, and status features
    - `CaseListBloc`, `CaseDetailBloc`, status and limit filters, detail sections, history, publish results for owner, not-available state, edit form, status dialog with confirmation for `ENCONTRADO` and `CERRADO`
    - _Requirements: 9.1 to 9.9, 11.1 to 11.10, 16.5_

  - [x] 12.1 Implement media upload feature
    - `MediaUploader` (validate, presigned URL, PUT with progress, one retry with fresh URL, confirm keys), previews, indexing failure message, progress percent reducer
    - _Requirements: 12.1 to 12.10_

  - [x] 14.1 Implement Case_Map logic
    - `MapMath` (markers, bounds, single point zoom), sighting time filter, chronological path with order numbers, marker styling spec, semantic labels, selection sync state in `CaseMapBloc`
    - _Requirements: 9.11, 9.13, 9.14, 9.15, 9.17, 9.18, 9.19, 9.20, 9.28, 9.29, 13.11_

  - [x] 15.1 Implement poster, report, and publish features
    - `PublishBloc`, poster and report actions with `step` errors and 30 s timeout, channel selection, results per channel, per-channel retry, 409 handling, no automatic retry
    - _Requirements: 14.1 to 14.13_

  - [x] 16.1 Implement admin features
    - `AdminUsersBloc`, `AdminStatsBloc`, user list with filter and load more, enable/disable with confirmation and reason, error handling, stats with range controls, animated counters and `fl_chart` charts, no `document` field
    - _Requirements: 15.1 to 15.11_

  - [x] 11.1 Implement case registration feature
    - `CaseVerificationBloc`, `CaseFormBloc`, code step, form with location picker map and typed coordinates, contact prefill, token handling in memory only, navigation to media step
    - _Requirements: 10.1 to 10.16_

  - [x] 13.1 Implement sightings feature
    - `SightingFormBloc` with media upload through `/sightings/media-upload-url`, location picker and browser location, prefill, confirmation, `SightingListBloc` with likely match badge, status labels, 403 message
    - _Requirements: 13.1 to 13.12_

  - [x] 14.8 Implement `CaseMapView` and follow-up screen
    - `flutter_map` with theme-based tile layer and animated switch, attribution, markers, polyline, zoom and reset buttons, tile error banner, skeleton, empty state, responsive placement, keyboard focus and semantics, owner and staff gating
    - _Requirements: 9.10, 9.12, 9.16, 9.17, 9.20 to 9.30_

  - [x] 8.4 Write bloc tests for auth, onboarding, profile, and inactivity
    - Main transitions and error codes
    - _Requirements: 1.7, 5.7, 5.8, 6.7 to 6.13, 17.6_

  - [x] 9.2 Write bloc and widget tests for the portal
    - Distances shown or hidden, empty state, carousel pause, null photo placeholder
    - _Requirements: 8.3, 8.4, 8.6, 8.8, 8.10_

  - [x] 10.2 Write bloc and widget tests for case list, detail, and status
    - Capability gating, 409 handling, confirmation dialog, not-available state
    - _Requirements: 9.7, 11.4, 11.9, 11.10_

  - [x] 11.2 Write bloc tests for case verification and form
    - 201, 400, 403 token errors, expiry, form values kept
    - _Requirements: 10.11 to 10.16_

  - [x] 12.2 Write property test for upload progress
    - **Property 34: Upload progress**
    - **Validates: Requirements 12.5**

  - [x] 12.3 Write integration test for presigned upload
    - One retry with a fresh URL and no `Authorization` header on the PUT
    - _Requirements: 12.3, 12.6, 12.8_

  - [x] 13.2 Write bloc tests for sightings
    - Valid and invalid submit, list ordering, 403 handling
    - _Requirements: 13.5, 13.6, 13.7, 13.12_

  - [x] 14.2 Write property test for map markers and bounds
    - **Property 22: Map markers and bounds**
    - **Validates: Requirements 9.11, 9.13, 9.20, 13.11**

  - [x] 14.3 Write property test for marker styling
    - **Property 23: Marker styling**
    - **Validates: Requirements 9.14, 9.15**

  - [x] 14.4 Write property test for marker and list selection sync
    - **Property 25: Marker and list selection stay in sync**
    - **Validates: Requirements 9.17**

  - [x] 14.5 Write property test for sighting time filter
    - **Property 26: Sighting time filter**
    - **Validates: Requirements 9.18**

  - [x] 14.6 Write property test for chronological path
    - **Property 27: Chronological path**
    - **Validates: Requirements 9.19**

  - [x] 14.7 Write property test for marker semantic label
    - **Property 28: Marker semantic label**
    - **Validates: Requirements 9.28, 9.29**

  - [x] 14.9 Write widget tests for the Case_Map
    - Tile style by theme, attribution always visible, tile failure keeps list usable, layout placement per Breakpoint, minimum height 280 px
    - _Requirements: 9.22, 9.24, 9.26, 9.27_

  - [x] 15.2 Write bloc and integration tests for publishing
    - Publish, retry without automatic retry, 409 hides actions, poster and report step errors
    - _Requirements: 14.3, 14.6, 14.9, 14.10, 14.12_

  - [x] 16.2 Write bloc and integration tests for admin
    - `LAST_ADMIN`, `CANNOT_DISABLE_SELF`, 502 step, range validation, load more
    - _Requirements: 15.3, 15.5, 15.6, 15.9_

- [x] 17. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 18. Implement the S3 and CloudFront deploy script and documentation
  - [x] 18.1 Implement `deploy.ps1` and `deploy.config.example.ps1`
    - Follow the style of `install/deploy.ps1`; parameters `-BucketName`, `-DistributionId`, `-Region`, `-BaseHref`, `-UrlStrategy`; `Get-CacheControl` as the single classifier; `Invoke-Step` stops with a non-zero exit code; steps: `flutter build web --release --no-web-resources-cdn`, `aws s3 sync` with immutable header, Entry_Files upload with no-cache header, CloudFront invalidation of the five entry paths, print CloudFront origin URL; no real account values committed
    - _Requirements: 20.5, 20.6, 20.10, 20.11, 20.14, 20.15_

  - [x] 18.2 Write Pester property test for Cache-Control classification
    - **Property 42: Cache-Control classification**
    - **Validates: Requirements 20.5, 20.6**

  - [x] 18.3 Write Pester dry-run test with the AWS CLI mocked
    - Step order, non-zero exit on a failing step, failing step name printed
    - _Requirements: 20.10, 20.11_

  - [x] 18.4 Write `flutter_client/README.md`
    - Install, run, test, build, and deploy commands; CloudFront 403/404 to `/index.html` 200 rewrite and the hash URL strategy define; OAC, HTTP to HTTPS redirect, blocked public bucket access; API Gateway CORS for the CloudFront origin; PUT and `Content-Type` CORS for both media buckets; Content-Security-Policy from the design; Tile_Provider configuration; Kapso sandbox and 24 h note
    - Title "Estrella de Belén (Belen Star)" and an introduction stating both forms of the App_Name and the Project_Name `belen_star`
    - _Requirements: 19.1, 19.2, 19.3, 19.6, 19.7, 19.8, 20.3, 20.4, 20.7, 20.8, 20.9, 20.12, 21.12_

  - [x] 18.5 Implement the secret scan script and `index.html` base href check
    - Script scans `lib/` and `build/web` for secrets, AWS credentials, and tile API keys; test that `index.html` carries the configured base href
    - _Requirements: 1.6, 9.25, 20.2, 20.13_

  - [x] 18.6 Write README check for the application name
    - Test that the README title contains "Estrella de Belén" and "Belen Star" and mentions `belen_star`
    - _Requirements: 21.12_

- [x] 19. Wire the application together
  - [x] 19.1 Wire `app.dart` and `main.dart`
    - `RepositoryProvider` and `BlocProvider` setup, router with guards, theme and locale, global snackbar (at least 4 s), `ResponsiveShell` navigation entries, all feature routes connected
    - Connect `onGenerateTitle` and `AppNameSync` (in `builder`) with the real `BrowserMetadata` and `SettingsCubit` locale
    - _Requirements: 1.3, 3.5, 3.10, 16.1, 16.2, 18.6, 21.4, 21.5, 21.8_

  - [x] 19.2 Write widget tests at widths 320, 600, 1024, and 2560
    - No overflow, touch targets at least 44 px at compact width, logo visible, 200% text scale without clipping
    - _Requirements: 2.7, 3.4, 18.4, 18.5_

  - [x] 19.3 Write end-to-end flow tests with mock adapters
    - Login to onboarding to create case to media upload; sighting submit to Case_Map marker
    - _Requirements: 6.2, 10.12, 12.4, 13.5, 9.11_

- [x] 20. Final checkpoint - Ensure all tests pass
  - Ensure `flutter analyze` and `flutter test` report no failures, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Checkpoints ensure incremental validation
- Property tests validate the 43 correctness properties of the design; Property 42 runs with Pester
- Unit, bloc, widget, and integration tests validate examples and edge cases

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1"] },
    { "id": 1, "tasks": ["2.1", "2.7", "3.1", "3.4", "3.8", "4.1"] },
    { "id": 2, "tasks": ["2.2", "2.3", "2.4", "2.5", "2.6", "2.8", "2.9", "2.10", "2.11", "2.12", "2.13", "2.14", "3.2", "3.3", "3.5", "3.6", "3.7", "3.9", "3.10", "3.11", "3.12", "3.13", "3.14", "3.15", "4.2", "4.3", "4.4", "4.8"] },
    { "id": 3, "tasks": ["4.5", "4.6", "4.7", "4.9", "4.10", "4.11"] },
    { "id": 4, "tasks": ["5"] },
    { "id": 5, "tasks": ["6.1", "6.4", "6.6", "6.9", "6.12"] },
    { "id": 6, "tasks": ["6.2", "6.3", "6.5", "6.7", "6.8", "6.10", "6.11"] },
    { "id": 7, "tasks": ["6.13", "6.15"] },
    { "id": 8, "tasks": ["6.14"] },
    { "id": 9, "tasks": ["7"] },
    { "id": 10, "tasks": ["8.1", "8.2", "9.1", "10.1", "12.1", "14.1", "15.1", "16.1"] },
    { "id": 11, "tasks": ["8.3", "11.1", "13.1", "14.8"] },
    { "id": 12, "tasks": ["8.4", "9.2", "10.2", "11.2", "12.2", "12.3", "13.2", "14.2", "14.3", "14.4", "14.5", "14.6", "14.7", "14.9", "15.2", "16.2"] },
    { "id": 13, "tasks": ["17"] },
    { "id": 14, "tasks": ["18.1", "18.5", "19.1"] },
    { "id": 15, "tasks": ["18.2", "18.3", "18.4", "19.2", "19.3"] },
    { "id": 16, "tasks": ["18.6"] },
    { "id": 17, "tasks": ["20"] }
  ]
}
```
