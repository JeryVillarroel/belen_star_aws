# Design Document: Flutter Web Client

## Overview

The Client is a Flutter Web single-page application in `flutter_client/`. It talks to three remote systems directly from the browser:

1. The Platform REST API (`https://02hzhng6m8.execute-api.us-east-1.amazonaws.com/prod`, 25 routes in `api_gateway/routes.json`) with a Cognito ID token.
2. Amazon Cognito IDP (`us-east-1`, pool `us-east-1_2qFNA7KQh`, app client `7tsidvffs8jsj3r5icgqg2ktef`) for sign-up, sign-in, refresh, and password reset.
3. S3 presigned URLs (case media, sighting media) and an OSM-compatible tile server for the Case_Map.

It is delivered as static files in S3 behind CloudFront. There is no server component.

### Design decisions

| Decision | Choice | Rationale |
|---|---|---|
| HTTP | `dio` for API, Cognito, and S3 PUT | Required by Requirement 1.2. One interceptor chain gives uniform auth, error mapping, and redaction. |
| State | `flutter_bloc` (+ `equatable`) | Required. One Bloc per feature, repositories injected through `RepositoryProvider`. |
| Routing | `go_router` | URL-based deep links, `redirect` guard for roles and onboarding, `usePathUrlStrategy()` by default, hash strategy through `--dart-define=URL_STRATEGY=hash` (Req 3.10, 20.3, 20.4). |
| Cognito | Direct Cognito IDP JSON API over Dio (`X-Amz-Target: AWSCognitoIdentityProviderService.*`, `application/x-amz-json-1.1`) with `USER_PASSWORD_AUTH` | The app client has no secret. A thin `CognitoClient` (about 8 operations) avoids the dart:io-oriented storage and dependencies of `amazon_cognito_identity_dart_2`, keeps all traffic on the same Dio interceptors (timeouts, redaction), and is fully testable with a mock adapter. The pool must have `ALLOW_USER_PASSWORD_AUTH` and `ALLOW_REFRESH_TOKEN_AUTH` enabled on the app client (`cognito/app-client.json`). |
| Map | `flutter_map` + `latlong2` | Pure Dart, tiles loaded by the browser from a URL template, no API key (Req 9.23 to 9.25). Supports bounds fitting, markers, polylines, and `MapController`. |
| Local storage | `shared_preferences` (web: `window.localStorage`) | Theme, locale, and Session persistence with an abstract `KeyValueStore` so tests use an in-memory fake. |
| i18n | `flutter_localizations` + `intl` with ARB files `app_es.arb` (default) and `app_en.arb` | Req 3.11. |
| Application name | ARB key `appName` ("Estrella de Belén" in ES, "Belen Star" in EN), read through `AppLocalizations`. `MaterialApp.onGenerateTitle` sets the title. A web-only helper (`BrowserMetadata`, conditional import) updates `document.title`, the manifest, and `apple-mobile-web-app-title` at runtime. Dart package name is `belen_star`. | Req 21. One source of truth for the name, so a language switch updates every place within one frame. The conditional import keeps `dart:html`/`package:web` out of VM tests. |
| File picking | `file_picker` (web bytes) | Returns name, mime, size, and bytes for preview and PUT. |
| Geolocation | `geolocator` (web uses `navigator.geolocation`) | Portal distance and sighting form location (Req 8.3, 13.3). |
| Charts | `fl_chart` | Animated stats charts (Req 15.10). |
| Tests | `flutter_test`, `bloc_test`, `mocktail`, `http_mock_adapter`, `glados` (property-based) | `glados` is the maintained property-based testing library for Dart. |
| Session token storage | `localStorage` of the Client origin | Req 17.2. Only ID, access, refresh tokens and expiry are stored. No password, Verification_Code, or Case_Token is persisted. |

Why no `amazon_cognito_identity_dart_2`: it also works, but it brings its own HTTP client and storage abstraction, so the Dio rules (Req 4.10 redaction, Req 4.8 timeouts) would need to be duplicated. The REST approach is the alternative the requirements allow.

### Research summary

- `flutter_map` v7/v8 uses `TileLayer(urlTemplate, userAgentPackageName)`, `MapOptions(initialCameraFit: CameraFit.bounds(...))`, `MapController.fitCamera`, `MarkerLayer`, `PolylineLayer`, and `RichAttributionWidget` for attribution. The OSM standard tile server's usage policy forbids heavy use and requires attribution, so the config keeps the URL template and attribution replaceable (Carto/Stadia/self-hosted). Default templates: light `https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png`, dark `https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png`, attribution "© OpenStreetMap contributors © CARTO". These are keyless. ([flutter_map docs](https://docs.fleaflet.dev/), [OSM tile usage policy](https://operations.osmfoundation.org/policies/tiles/)). Content was rephrased for compliance with licensing restrictions.
- Cognito IDP accepts unauthenticated JSON calls for `SignUp`, `ConfirmSignUp`, `InitiateAuth`, `ForgotPassword`, `ConfirmForgotPassword`, `ResendConfirmationCode`, and refresh via `InitiateAuth` with `REFRESH_TOKEN_AUTH` ([Cognito API reference](https://docs.aws.amazon.com/cognito-user-identity-pools/latest/APIReference/Welcome.html)). CORS is allowed by the service for browser origins.
- Flutter web with CanvasKit needs `wasm-unsafe-eval`/`unsafe-eval`-class CSP allowances and loads CanvasKit from `gstatic` unless self-hosted (`--no-web-resources-cdn`). The design builds with `--no-web-resources-cdn` so CanvasKit is served from the same origin and the CSP stays narrow ([Flutter web docs](https://docs.flutter.dev/platform-integration/web/building)).
- CloudFront SPA deep links: custom error responses mapping 403 and 404 to `/index.html` with 200 (Req 20.3).

## Architecture

```mermaid
flowchart TB
  subgraph Browser["Browser (Flutter Web)"]
    UI["Presentation<br/>screens, widgets, app shell"]
    Blocs["Blocs<br/>auth, onboarding, portal, cases, case_form,<br/>media, sightings, case_map, publish, admin, settings"]
    Repos["Repositories<br/>AuthRepo, UsersRepo, CasesRepo, SightingsRepo,<br/>PublishRepo, AdminRepo, MediaUploader"]
    Core["Core<br/>ApiClient (Dio), CognitoClient, SessionStore,<br/>AppConfig, Failure mapper, Validators, Capabilities"]
  end
  UI --> Blocs --> Repos --> Core
  Core -->|"HTTPS + ID token"| API["API Gateway"]
  Core -->|"HTTPS JSON"| COG["Cognito IDP"]
  Core -->|"PUT, no Authorization"| S3["S3 presigned URLs"]
  UI -->|"tiles"| TILES["Tile_Provider"]
  CF["CloudFront + S3 (static hosting)"] -->|"serves build/web"| Browser
```

### Source layout (feature-first, Requirement 1.3)

```
flutter_client/
  pubspec.yaml (name: belen_star), analysis_options.yaml, README.md, deploy.ps1, deploy.config.example.ps1
  assets/logo/LogoBelenStar_ligth.jpeg, LogoBelenStar_dark.jpeg
  lib/
    main.dart, app.dart
    core/
      config/app_config.dart           // single configuration file (Req 1.4, 1.5)
      network/{api_client.dart, interceptors/, failure.dart, failure_mapper.dart, log_redactor.dart}
      auth/{cognito_client.dart, session.dart, session_store.dart, jwt.dart}
      domain/{capabilities.dart, profile_group.dart, nav_entries.dart}
      validation/{validators.dart, case_form_validator.dart, sighting_validator.dart, date_range.dart}
      branding/{app_logo.dart, browser_metadata.dart, browser_metadata_web.dart,
                browser_metadata_stub.dart, app_name_sync.dart}   // Req 21
      theme/{brand_colors.dart, app_theme.dart, theme_mode_codec.dart}
      layout/{breakpoints.dart, responsive_shell.dart}
      routing/{app_router.dart, route_codec.dart, guards.dart}
      i18n/ (ARB in lib/l10n)
      util/{time_format.dart, phone_mask.dart, geo.dart}
    features/
      auth/        {presentation, bloc, data}
      onboarding/  {presentation, bloc, data}
      profile/     {presentation, bloc, data}
      portal/      {presentation, bloc, data}
      cases/       {presentation, bloc, data}      // list, detail, history, edit, status
      case_form/   {presentation, bloc, data}      // verification + form
      media/       {presentation, bloc, data}
      sightings/   {presentation, bloc, data}
      case_map/    {presentation, bloc, data}
      publish/     {presentation, bloc, data}      // poster, report, publish, retry
      admin/       {presentation, bloc, data}
      settings/    {presentation, bloc, data}      // theme, language
  test/ (mirrors lib/)
  web/ (index.html with base href placeholder, <title>Estrella de Belén</title>, apple-mobile-web-app-title,
        manifest.json with name and short_name "Estrella de Belén")
```

### Request flow and session refresh

```mermaid
sequenceDiagram
  participant UI as Bloc
  participant I as Dio interceptors
  participant A as API Gateway
  participant C as Cognito
  UI->>I: request (route auth:true)
  I->>I: add Authorization: ID token
  I->>A: HTTPS
  A-->>I: 401
  I->>C: InitiateAuth REFRESH_TOKEN_AUTH (once)
  alt refresh ok
    C-->>I: new ID/access tokens
    I->>A: repeat original request (once, marked retried)
    A-->>I: response
  else refresh fails
    I-->>UI: SessionExpired failure (Auth_Bloc clears Session, router goes to /login)
  end
```

Interceptor order: `HttpsGuard` (rejects non-HTTPS URLs, Req 17.1) → `AuthInterceptor` (adds header only for routes with `auth:true` and only for the API host; never for S3 or Cognito, Req 4.2, 12.8) → `RefreshInterceptor` (401, single refresh with a shared in-flight future so concurrent 401s trigger one refresh, then one replay marked by `extra['retried']`) → `ErrorInterceptor` (maps `DioException` to `Failure`) → `RedactingLogger` (debug only, redacts tokens, codes, phones, Req 4.10). Timeouts: connect, send, and receive 30 s (Req 4.8).

### Routing and guards

```mermaid
flowchart LR
  P["/ (Portal)"] --- PD["/cases/public/:id"]
  L["/login"] --- R["/register"] --- F["/forgot-password"]
  O["/onboarding"] --- PR["/profile"]
  H["/home"] --- CL["/cases"] --- CD["/cases/:id"] --- CH["/cases/:id/history"]
  CD --- CM["/cases/:id/follow-up (Case_Map + sightings)"]
  CN["/cases/new"] --- CE["/cases/:id/edit"] --- MU["/cases/:id/media"]
  SG["/cases/:id/sightings/new"]
  AD["/admin/users"] --- AS["/admin/stats"] --- AU["/admin/users/:sub/stats"]
```

`redirect(state)` is a pure function `decideRedirect(location, session, profile)`:
1. Public paths (`/`, `/cases/public/:id`, `/login`, `/register`, `/forgot-password`) are always allowed.
2. No Session on a protected path → `/login?returnTo=<encoded path>` (Req 16.2, 8.9).
3. Session with `whatsappVerified == false` → only `/onboarding` and `/profile` are allowed, everything else goes to `/onboarding` (Req 6.2).
4. Session without the required group → home of the user plus an access-denied message (Req 16.1).
5. Otherwise allow.

### Responsive shell

`Breakpoint.of(width)`: compact < 600, medium 600 to 1023, expanded ≥ 1024. The shell renders `NavigationBar` (compact), `NavigationRail` (medium), or a persistent `NavigationDrawer` side panel (expanded). Content is wrapped in `ConstrainedBox(maxWidth: 1280)` and uses a column count of 1, 2, 3 respectively. The Case_Map layout: map above the Sighting_List at compact and medium, side by side at expanded, minimum height 280 px.

### Theming

`BrandColors` holds the palette constants. `AppTheme.light()` uses Forest Green `#1E3F20` as `primary` and Warm Orange `#F05A28` as `secondary`/action. `AppTheme.dark()` uses background `#0B1621`, primary `#2E7D32`, action `#F15A24`, tertiary highlight `#FFD100`, glow `#FFF5D1`, and secondary accents `#FFB81C`, `#FDF0CD`. Theme switches use `AnimatedTheme` with a 250 ms duration. `ThemeMode` is stored as the string `light|dark|system`. When `MediaQuery.disableAnimations` (mapped from the browser `prefers-reduced-motion`) is true, `AppMotion.duration()` returns `Duration.zero` and staggered animations are skipped (Req 3.9).

## Components and Interfaces

### AppConfig (`core/config/app_config.dart`)

```dart
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL',
      defaultValue: 'https://02hzhng6m8.execute-api.us-east-1.amazonaws.com/prod');
  static const cognitoPoolId = String.fromEnvironment('COGNITO_POOL_ID', defaultValue: 'us-east-1_2qFNA7KQh');
  static const cognitoClientId = String.fromEnvironment('COGNITO_CLIENT_ID', defaultValue: '7tsidvffs8jsj3r5icgqg2ktef');
  static const region = String.fromEnvironment('AWS_REGION', defaultValue: 'us-east-1');
  static const tileUrlLight = String.fromEnvironment('TILE_URL_LIGHT', defaultValue: '...light_all/{z}/{x}/{y}.png');
  static const tileUrlDark  = String.fromEnvironment('TILE_URL_DARK',  defaultValue: '...dark_all/{z}/{x}/{y}.png');
  static const tileAttribution = String.fromEnvironment('TILE_ATTRIBUTION', defaultValue: '© OpenStreetMap contributors © CARTO');
  static const urlStrategy = String.fromEnvironment('URL_STRATEGY', defaultValue: 'path'); // 'path' | 'hash'
  static String get cognitoEndpoint => 'https://cognito-idp.$region.amazonaws.com/';
}
```

No secrets live here. `ApiClient` asserts `Uri.parse(apiBaseUrl).scheme == 'https'`.

### Application Name (Requirement 21)

**Localization.** Both ARB files define the same key, with a description so translators keep it a proper noun:

```json
// lib/l10n/app_es.arb (template)
"appName": "Estrella de Belén",
"@appName": { "description": "Application name shown in the title, tab, manifest, and next to the logo." }
// lib/l10n/app_en.arb
"appName": "Belen Star"
```

The generated `AppLocalizations.appName` getter is the only runtime source of the name. The existing ARB parity test covers the key. Widgets never hard-code the string.

**MaterialApp title.** `MaterialApp.router` sets `onGenerateTitle: (context) => AppLocalizations.of(context)!.appName` and no static `title`, so the title follows the locale (Req 21.4). Locale comes from `SettingsCubit`, with `es` as default.

**Static defaults.** `web/index.html` has `<title>Estrella de Belén</title>` and `<meta name="apple-mobile-web-app-title" content="Estrella de Belén">`. `web/manifest.json` has `"name": "Estrella de Belén"` and `"short_name": "Estrella de Belén"`. These are the values shown before Flutter starts and when JavaScript or the runtime update fails (Req 21.6, 21.7).

**Runtime update (web-only helper with conditional import).**

```dart
// core/branding/browser_metadata.dart
abstract class BrowserMetadata {
  void apply(String appName);          // idempotent
  factory BrowserMetadata() => createBrowserMetadata();
}
// core/branding/browser_metadata.dart (top of file)
import 'browser_metadata_stub.dart'
    if (dart.library.js_interop) 'browser_metadata_web.dart';
```

- `browser_metadata_web.dart` uses `package:web` (`dart:js_interop`). `apply(name)` sets `document.title = name`, sets the `content` of `meta[name="apple-mobile-web-app-title"]`, and replaces `<link rel="manifest">` with a Blob URL built from the fetched manifest JSON where `name` and `short_name` equal `name`. The manifest JSON is fetched once and cached, and the previous Blob URL is revoked. Any exception is caught and ignored, so the static defaults stay (Req 21.8).
- `browser_metadata_stub.dart` is a no-op used by the VM, widget tests, and non-web targets. Tests inject a `FakeBrowserMetadata` that records calls.

**Sync widget.** `AppNameSync` is a small widget placed under `MaterialApp` (in `builder`). On first build and whenever `Localizations.localeOf(context)` changes it calls `BrowserMetadata.apply(AppLocalizations.of(context)!.appName)` after the frame (Req 21.5, 21.8). Because the update runs in the same frame as the locale change, the name changes everywhere within 300 ms without a reload (Req 21.3).

**Logo and name placement.** `AppLogo` shows the theme-dependent logo image with `Semantics(label: l10n.appName, image: true)` plus a `Text(l10n.appName)` beside it (Req 21.9, 21.10, 21.13). It is used by the app bar and navigation area of `ResponsiveShell`, and by the login and registration screens. A pure function `logoSemanticLabel(AppLocalizations l10n) => l10n.appName` makes the label testable.

**Package and docs.** `pubspec.yaml` declares `name: belen_star` (Req 21.11); imports use `package:belen_star/...`. The README title is "Estrella de Belén (Belen Star)", and its introduction states the Spanish and English forms of the App_Name and the Project_Name `belen_star` (Req 21.12).

### ApiClient and routes

`ApiClient` wraps Dio and exposes typed calls. Each route is declared in `ApiRoutes` with `method`, `path`, `auth` and mirrors `routes.json`; only `GET /public/cases` has `auth:false`. A test reads `api_gateway/routes.json` and checks that every route is declared.

### Failure model

```dart
sealed class Failure { final int? status; final String? code; final String message; ... }
// Kinds: Validation(fieldErrors), SessionExpired, Forbidden(code), WhatsappNotVerified, UserDisabled,
// NotAvailable (403/404 on a case), Conflict(code), Timeout, Network, Server(step?), Unknown
```

`mapFailure(status, body, {isTimeout, isConnection}) → Failure` is total: it never throws, tolerates non-JSON bodies, reads `error`, `code`, `step`, an errors array, and seconds-to-wait fields. Codes handled: `WHATSAPP_NOT_VERIFIED`, `USER_DISABLED`, `CODE_INCORRECT` (with remaining attempts), `CODE_EXPIRED`, `CODE_NOT_FOUND`, `CODE_ATTEMPTS_EXCEEDED`, `RESEND_TOO_SOON`, `CODE_REQUEST_LIMIT_EXCEEDED`, `WHATSAPP_NUMBER_INVALID`, `PHONE_ALREADY_VERIFIED`, `ALREADY_VERIFIED`, `CASE_TOKEN_REQUIRED`, `CASE_TOKEN_INVALID`, `CANNOT_DISABLE_SELF`, `LAST_ADMIN`. For 500 and 502 the user message is generic; `step` is exposed only for 502 (Req 4.9) and for poster, report, and admin failures where the requirements ask for it.

### Auth

`CognitoClient` operations: `signUp`, `confirmSignUp`, `resendConfirmation`, `signIn` (`InitiateAuth` `USER_PASSWORD_AUTH`), `refresh` (`REFRESH_TOKEN_AUTH`), `forgotPassword`, `confirmForgotPassword`. `signUp` sends attributes `name`, `email`, `phone_number`, `custom:country`, `custom:profile`, and optional `custom:document` (omitted when empty). `SessionStore` persists `Session{idToken, accessToken, refreshToken, expiresAt}` as JSON under one key. `Jwt.decodeClaims` (unverified decode, the API Gateway authorizer verifies the signature) reads `sub`, `cognito:groups`, and `exp`.

`AuthBloc` events: `AppStarted`, `LoginSubmitted`, `RegisterSubmitted`, `ConfirmCodeSubmitted`, `ForgotPasswordRequested`, `ForgotPasswordConfirmed`, `SignedOut`, `SessionExpired`, `SessionRefreshed`. States: `AuthUnknown`, `Unauthenticated(message?)`, `Authenticated(session, sub, groups)`. After sign-in `OnboardingBloc` loads `GET /users/me`.

### Domain: groups, capabilities, navigation

```dart
enum ProfileGroup { administrador, policia, denunciante, reportador }

class Viewer { final String sub; final Set<ProfileGroup> groups; final bool whatsappVerified; }

class CaseCapabilities {
  // pure: derive(Viewer, CaseSummary{ownerSub, status})
  bool showMap;        // staff || owner
  bool showPublishResults; // owner
  bool canEdit;        // owner && status in {ACTIVO, EN_INVESTIGACION}
  bool canChangeStatus;// staff || owner
  bool canPublish;     // owner && status in {ACTIVO, EN_INVESTIGACION}
  bool canRetry(PublishResult r); // owner && r.status == failed
  bool canPosterReport;// staff || owner
  bool canUpload;      // owner || staff
}
bool canCreateCase(Viewer v) => v.groups.contains(denunciante) && v.whatsappVerified && !isStaffOnlyRule...;
```

Create-case rule: the viewer belongs to `Denunciante` and has `whatsappVerified`. A Staff_User or pure Reportador never gets it. `navEntriesFor(Set<ProfileGroup>)` returns the union of per-group entries (Req 16.3). Reportador sees all cases and the sighting action; Denunciante sees own cases, create, and publish; Policia sees all cases and status change; Administrador sees the admin section and all cases.

### Feature Blocs (events → states)

| Bloc | Events | States / notes |
|---|---|---|
| `OnboardingBloc` | `ProfileRequested`, `CodeRequested`, `CodeSubmitted`, `Tick` | `OnboardingState{profile, expiresAt, resendAvailableAt, remainingAttempts, failure}`. Countdown derived from `resendAvailableAt`. |
| `ProfileBloc` | `Loaded`, `Saved(changedFields)` | Sends only changed fields (Req 7.2). On `whatsappVerified == false` emits a navigation effect to `/onboarding`. |
| `PortalBloc` | `Opened`, `Refreshed`, `LimitChanged`, `LocationResolved` | `PortalLoading/Loaded(cases, hasDistance)/Empty/Error`. Carousel index is local UI state with an 8 s timer, paused on hover or reduced motion. |
| `CaseListBloc`, `CaseDetailBloc` | `FilterChanged`, `LimitChanged`, `Opened`, `HistoryOpened`, `StatusChanged`, `EditSubmitted` | Detail state holds the `Case`, `CaseCapabilities`, and history sorted ascending. |
| `CaseVerificationBloc` + `CaseFormBloc` | `CodeRequested`, `CodeConfirmed`, `Submitted`, `TokenExpired` | `caseToken` and `expiresAt` kept only in this Bloc's memory (Req 10.4, 10.16). |
| `MediaUploadBloc` | `FilesSelected`, `UploadStarted`, `Retry` | Per-file `percent`, retry once with a fresh URL (Req 12.6). |
| `SightingFormBloc`, `SightingListBloc` | `Submitted`, `MediaAdded`, `Loaded` | List newest first. |
| `CaseMapBloc` | `Loaded`, `FilterChanged`, `PathToggled`, `MarkerSelected`, `ListItemSelected`, `ResetView`, `TilesFailed` | `CaseMapState{lastSeen, sightings, filter, showPath, selectedId, status}`. |
| `PublishBloc` | `PosterRequested`, `ReportRequested`, `PublishSubmitted(channels)`, `RetryRequested(channel)` | Holds `Map<Channel, PublishResult>`; retry replaces one entry. No automatic retry (Req 14.12). |
| `AdminUsersBloc`, `AdminStatsBloc` | `Loaded`, `LoadMore(nextToken)`, `StatusFilterChanged`, `StatusToggled`, `RangeChanged` | Stats default range last 30 days. |
| `SettingsCubit` | `themeModeChanged`, `localeChanged` | Persists to `KeyValueStore`. |

### Case_Map

`CaseMapView` composes `FlutterMap` with:
- `TileLayer` using `AppConfig.tileUrlLight` or `tileUrlDark` by effective brightness, wrapped in an `AnimatedSwitcher` (≤ 300 ms) so the style change is animated. `errorTileCallback` reports to `CaseMapBloc` which shows "map not available" while the Sighting_List stays usable.
- `RichAttributionWidget` with `AppConfig.tileAttribution`, always visible.
- `MarkerLayer`: one `Last_Seen` marker (pin icon, theme action color) and one marker per visible Sighting (circle `#FFD100`). A likely match uses a larger size, accent color ring, and a badge. With the path option each Sighting marker shows its order number.
- `PolylineLayer` for the chronological path.
- Zoom buttons (`+`, `-`, reset-view) plus drag, wheel, and touch from `flutter_map` defaults.
- Each marker is wrapped in `Semantics(label: markerSemanticLabel(...), button: true)` and `Focus` so keyboard arrows or Tab move between markers and Enter/Space selects.

`MapMath.boundsOf(points)` returns `LatLngBounds` of all points. With a single point it returns a degenerate bounds and the camera uses a fixed zoom (15). `CameraFit.bounds(bounds, padding: 48)` is applied when markers arrive and on reset.

### Media upload

`MediaUploader.upload(file, kind)`: 1) validate (`validateImage`), 2) `POST /cases/{id}/media-upload-url` (or `/sightings/media-upload-url`) with `contentType` and `size`, 3) `PUT` the bytes to the returned URL with `Content-Type`, a dedicated Dio instance without auth interceptors, `onSendProgress` → percent, 4) on failure or expired URL request a new URL once, repeat, then surface an error with retry, 5) `POST /cases/{id}/media` with one main key or 1 to 10 secondary keys. An indexing failure for the main photo is reported as "no face detected".

### Deploy_Script (`flutter_client/deploy.ps1`)

Follows the style of `install/deploy.ps1` (strict mode, `$ErrorActionPreference = 'Stop'`, step banners, config file `deploy.config.ps1` with `deploy.config.example.ps1` committed). Parameters: `-BucketName`, `-DistributionId`, `-Region`, `-BaseHref`, `-UrlStrategy`. Steps in order:

1. `flutter build web --release --no-web-resources-cdn --base-href $BaseHref --dart-define=...`
2. `aws s3 sync build/web s3://$Bucket --delete --exclude <entry files>` with `--cache-control "public, max-age=31536000, immutable"`
3. Upload the Entry_Files (`index.html`, `flutter_service_worker.js`, `flutter_bootstrap.js`, `version.json`, `manifest.json`) with `--cache-control "no-cache, no-store, must-revalidate"` and the right content type.
4. `aws cloudfront create-invalidation` for `/index.html`, `/flutter_service_worker.js`, `/flutter_bootstrap.js`, `/version.json`, `/manifest.json`.
5. Print `https://<distribution domain>`.

Each step runs through `Invoke-Step` that prints the step name, checks `$LASTEXITCODE`, and exits non-zero on failure (Req 20.11). `Get-CacheControl($relativePath)` is the single function deciding the header class and is unit-tested with Pester. Because Flutter files such as `main.dart.js` do not carry content hashes in their names, the design treats everything outside the Entry_Files as the immutable class, as the requirements define Hashed_Asset by build versioning; the service worker and `version.json` guarantee that a new `index.html` loads the new `main.dart.js` through the bootstrap query string `?v=<buildId>`. The README documents the CloudFront rewrite (403/404 → `/index.html` 200), OAC, HTTP→HTTPS redirect, CORS for API Gateway and for both media buckets (PUT, `Content-Type`, CloudFront origin), and a CSP:

```
default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline';
img-src 'self' data: blob: https://*.basemaps.cartocdn.com https://*.s3.us-east-1.amazonaws.com;
connect-src 'self' https://02hzhng6m8.execute-api.us-east-1.amazonaws.com https://cognito-idp.us-east-1.amazonaws.com
  https://*.s3.us-east-1.amazonaws.com https://*.basemaps.cartocdn.com;
font-src 'self' data:; worker-src 'self' blob:; frame-ancestors 'none'
```

### Sequence: create a case

```mermaid
sequenceDiagram
  participant U as Denunciante
  participant V as CaseVerificationBloc
  participant F as CaseFormBloc
  participant A as API
  U->>V: start new case
  V->>A: POST /cases/verification/request
  A-->>V: expiresAt, resendAvailableAt
  U->>V: 6-digit code
  V->>A: POST /cases/verification/confirm
  A-->>V: caseToken, expiresAt (memory only)
  U->>F: fill form (validated locally)
  F->>A: POST /cases {data, caseToken}
  alt 201
    A-->>F: caseId
    F->>F: discard token, go to /cases/:id/media
  else 403 CASE_TOKEN_*
    F->>F: discard token, keep form, back to code step
  else 400
    F->>F: keep token, show field errors
  end
```

## Data Models

All models are immutable (`equatable`), parse with `fromJson` tolerant of missing and extra keys, and expose `toJson` where the Client sends them. URL fields are stored verbatim.

```dart
class Session { String idToken, accessToken, refreshToken; DateTime expiresAt; }
class UserProfile { String userSub, fullName, email, phone, country, profile, status; String? document; bool whatsappVerified; }
class AdminUser  { String userSub, fullName, email, phone, country, profile, status; bool whatsappVerified; } // no document field
class PublicCase { String caseId, fullName; int? age; String? photoUrl, lastSeenAddress, status; DateTime? lastSeenAt; double? distanceKm; } // no contact, medical, official number
class CaseData   { /* all Req 10.6 fields */ String fullName; List<String> nicknames; int age; String? birthDate; String gender; ...
                   DateTime lastSeenAt; double lat, lon; String address, clothing; ComplainantContact contact; }
class CaseRecord { String caseId, ownerSub, status; CaseData data; MediaInfo media; Map<Channel, PublishResult>? publishResults; DateTime createdAt, updatedAt; }
class HistoryEntry { String eventType; String? previousStatus, newStatus, note, author; DateTime timestamp; }
class Sighting { String sightingId; double lat, lon; String? address; String description; DateTime? seenAt; DateTime reportedAt;
                 double? matchScore; bool likelyMatch; List<SightingMedia> media; ReporterInfo reporter; }
class SightingMedia { String url; String status; } // VIDEO_PENDIENTE_REVISION_MANUAL | SIN_ROSTRO_DETECTADO | CASO_SIN_FOTO_PRINCIPAL | ERROR_ANALISIS | ...
class PublishResult { Channel channel; PublishStatus status; String? reason, step, message; DateTime? timestamp; }
class ReportResult { String reportKey, reportUrl; int expiresInSeconds, sightingsCount, pages; int warnings; }
class AdminStats { String from, to; int casesCreated, statusChanges, sightingsReported, posterGenerations, reportGenerations;
                   PublishAttempts publishAttempts; Map<String, Map<String,int>> notifications; }
enum Channel { facebook, whatsapp, tiktok }
enum CaseStatus { ACTIVO, EN_INVESTIGACION, ENCONTRADO, CERRADO }
class MapMarker { MarkerKind kind; double lat, lon; DateTime? time; String? sightingId; int? order; bool likelyMatch; }
class SightingFilter { FilterKind kind /* all|24h|7d|custom */; DateTime? from, to; }
class CaseToken { String value; DateTime expiresAt; }  // memory only
```

Storage keys (localStorage, origin-scoped): `bs.session`, `bs.themeMode`, `bs.locale`. Nothing else is persisted.

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

Reflection on redundancy: the application-name criteria that depend on the language (21.1, 21.2, 21.4, 21.5, 21.8, 21.13) collapse into one property over the supported locales. Static file defaults, `pubspec.yaml`, README, and the 300 ms switch are examples or smoke checks. Route and returnTo round trips (3.10, 8.9, 16.2) collapse into one property. The capability rules for owner, staff, and status (9.6, 9.10, 10.1, 10.2, 11.1, 11.5, 11.9, 14.5, 14.8, 14.11) collapse into one. Field-limit validators are grouped by form. The authorization-header rules (4.1, 4.2, 12.8, 17.1) are one property. Marker count, bounds, and map empty state (9.11, 9.13, 9.20, 13.11) share one property. Time filter and path are separate because they check different functions.

### Property 1: Route codec round trip

*For any* application route (path with any case or user identifier and any `returnTo` target), formatting it to a URL and parsing that URL yields the same route and the same `returnTo`.

**Validates: Requirements 3.10, 8.9, 16.2**

### Property 2: Breakpoint layout

*For any* viewport width from 320 to 2560 px, the layout kind is bottom navigation with 1 column below 600, rail with at most 2 columns from 600 to 1023, and side navigation with at most 3 columns from 1024; the content width never exceeds 1280 px and the Case_Map placement is above the list unless the width is at least 1024.

**Validates: Requirements 3.1, 3.2, 3.3, 9.27**

### Property 3: Navigation entries are the union of group entries

*For any* set of Profile_Groups, the navigation entries equal the union of the entries of each group, contain the admin section only when `Administrador` is present, and contain no entry outside the union.

**Validates: Requirements 3.5, 15.1, 16.3, 16.6**

### Property 4: Route guard decision

*For any* location, session presence, group set, and `whatsappVerified` value, `decideRedirect` sends unauthenticated users on protected paths to login with the original path, allows only onboarding and profile while `whatsappVerified` is false, sends users without the required group to their home with an access-denied flag, and otherwise allows the path; public paths are always allowed.

**Validates: Requirements 6.2, 16.1, 16.2**

### Property 5: Case capabilities follow ownership, role, and status

*For any* viewer (sub, groups, `whatsappVerified`) and any case (ownerSub, status), each capability equals its rule: map, poster, report, status change, and upload require staff or owner; publish results, publish, and edit require the owner, and publish and edit additionally require status `ACTIVO` or `EN_INVESTIGACION`; retry requires the owner and a `failed` result; create-case requires `Denunciante` and `whatsappVerified` and is never granted to a viewer who is only staff or only `Reportador`; a staff viewer who is not the owner never gets edit, publish, or retry.

**Validates: Requirements 9.6, 9.10, 10.1, 10.2, 11.1, 11.5, 11.9, 14.1, 14.2, 14.5, 14.8, 14.11**

### Property 6: Authorization header and HTTPS rule

*For any* request, the `Authorization` header with the ID token is present if and only if the target is an API route declared `auth: true` on the API host; it is absent for `GET /public/cases`, for S3 presigned URLs, and for Cognito calls, and any request whose URL scheme is not `https` is rejected before sending.

**Validates: Requirements 4.1, 4.2, 12.8, 17.1**

### Property 7: Refresh and replay at most once

*For any* sequence of API responses to one request that begin with HTTP 401, the interceptor performs at most one Session refresh and replays the original request at most once; if the refresh fails the result is a session-expired failure and the original request is not replayed.

**Validates: Requirements 4.3, 4.4**

### Property 8: Failure mapping is total and classified

*For any* HTTP status, response body (valid Error_Envelope, other JSON, non-JSON, or empty), and timeout or connection condition, `mapFailure` returns a failure without throwing; known codes (`WHATSAPP_NOT_VERIFIED`, `USER_DISABLED`, `CODE_INCORRECT`, `CODE_EXPIRED`, `CODE_NOT_FOUND`, `CODE_ATTEMPTS_EXCEEDED`, `RESEND_TOO_SOON`, `CODE_REQUEST_LIMIT_EXCEEDED`, `WHATSAPP_NUMBER_INVALID`, `PHONE_ALREADY_VERIFIED`, `ALREADY_VERIFIED`, `CASE_TOKEN_REQUIRED`, `CASE_TOKEN_INVALID`, `CANNOT_DISABLE_SELF`, `LAST_ADMIN`) map to their dedicated kinds, HTTP 400 carries field errors, and the user message for HTTP 500 and 502 never contains the raw body, with `step` exposed only for 502.

**Validates: Requirements 4.5, 4.6, 4.7, 4.8, 4.9, 6.7, 6.8, 6.9, 6.10, 6.11, 6.12, 10.13, 15.5, 15.6, 16.4**

### Property 9: Phone masking and log redaction

*For any* E.164 phone number, the masked text reveals only its last 4 digits, and *for any* string containing an ID, access, or refresh token, a 6-digit verification code, a Case_Token, or a full phone number, the log redactor output contains none of them.

**Validates: Requirements 4.10, 17.4**

### Property 10: Identity and code validators

*For any* string, the E.164 validator accepts it if and only if it is `+` followed by 8 to 15 digits with first digit 1 to 9; the country validator accepts if and only if it is two uppercase letters; the verification-code validator accepts if and only if it is exactly 6 digits; full name, email, and document length rules accept if and only if they are within 1 to 200, up to 254 with a valid shape, and 0 to 50. An invalid registration form produces an error for every invalid field and no Cognito call.

**Validates: Requirements 5.1, 5.2, 6.5, 6.6, 7.3**

### Property 11: Sign-up attribute mapping

*For any* valid registration form, the Cognito attribute list contains `name`, `email`, `phone_number`, `custom:country`, `custom:profile` with the form values, and contains `custom:document` if and only if the document is non-empty.

**Validates: Requirements 5.3**

### Property 12: ID token group extraction

*For any* list of group names placed in the `cognito:groups` claim of a token, decoding returns exactly the recognized Profile_Groups of that list, and *for any* malformed token decoding returns an empty set without throwing.

**Validates: Requirements 5.7**

### Property 13: Session round trip and restore decision

*For any* Session, storing then loading it yields an equal Session, and the restore decision is "restore" if and only if the ID token is unexpired or a refresh token exists.

**Validates: Requirements 5.11, 17.2**

### Property 14: Resend countdown

*For any* current time and `resendAvailableAt`, the remaining seconds are never negative and the resend action is enabled if and only if the current time is at or after `resendAvailableAt`.

**Validates: Requirements 6.3, 6.4, 10.5**

### Property 15: Profile update sends only changed fields

*For any* original profile and edited profile, the update payload contains exactly the keys of the editable fields (full name, phone, country, document) whose values differ, and applying the payload to the original yields the edited profile; the contact prefill of the case form copies the profile's name, phone, and email.

**Validates: Requirements 7.2, 10.9**

### Property 16: Query builders

*For any* optional coordinates, requested limit, and status filter, the public query contains `lat` and `lon` if and only if a location is available and a limit clamped to 1 to 50; the case list query contains a `status` only from the four statuses and a limit clamped to 1 to 100.

**Validates: Requirements 8.3, 8.4, 8.5, 9.2, 9.3**

### Property 17: Distance formatting

*For any* non-negative distance in kilometers, the formatted text has exactly one decimal place and parses back to a value within 0.05 of the input.

**Validates: Requirements 8.3**

### Property 18: Carousel index

*For any* number of items n ≥ 1 and any number of ticks, the index stays in `[0, n)`, advances by one modulo n per tick while not paused, and does not change while paused.

**Validates: Requirements 8.8**

### Property 19: Model JSON round trip and field hygiene

*For any* valid `CaseRecord`, `Sighting`, `UserProfile`, `AdminStats`, and `PublishResult`, `fromJson(toJson(x))` equals `x`; media and photo URL strings are preserved verbatim; and *for any* public case JSON that also includes contact, medical, official case number, or `document` keys, the parsed `PublicCase` and `AdminUser` expose none of those values.

**Validates: Requirements 9.4, 9.9, 15.10, 15.11, 17.3, 17.5**

### Property 20: History and sighting ordering

*For any* list of history entries the displayed order is a permutation sorted by ascending timestamp, and *for any* list of sightings the list order is a permutation sorted by descending time.

**Validates: Requirements 9.5, 13.7**

### Property 21: Local time display preserves the instant

*For any* UTC instant and time zone offset, the hover text equals the UTC ISO value and parses back to the same instant, and the local text represents the same instant shifted by the offset.

**Validates: Requirements 9.8**

### Property 22: Map markers and bounds

*For any* last-seen coordinate and any list of Sightings (including empty), the marker list has exactly one last-seen marker plus one marker per Sighting, the computed bounds contain every marker and are the smallest such box, and an empty Sighting list yields only the last-seen marker with the empty-state flag set.

**Validates: Requirements 9.11, 9.13, 9.20, 13.11**

### Property 23: Marker styling

*For any* Sighting, its marker color is `#FFD100`, the last-seen marker differs from it in shape and color, and a likely-match Sighting has a larger size, the accent color, and a badge while a non-match Sighting has the base size and no badge.

**Validates: Requirements 9.14, 9.15**

### Property 24: Marker summary text

*For any* description and match score, the summary description is at most 140 characters and is a prefix of the original (or equals it), a null score yields the "score not available" label, and a non-null score appears in the text.

**Validates: Requirements 9.16, 13.10**

### Property 25: Marker and list selection stay in sync

*For any* sequence of marker selections and list selections, after each event the selected marker id equals the highlighted list item id and equals the id of the last selected element.

**Validates: Requirements 9.17**

### Property 26: Sighting time filter

*For any* list of Sightings, current time, and filter (all, last 24 hours, last 7 days, custom range), the visible set equals the Sightings whose time satisfies the filter predicate, is a subset of the input, and equals the input for "all".

**Validates: Requirements 9.18**

### Property 27: Chronological path

*For any* list of visible Sightings, the path starts at the last-seen point followed by the Sightings in non-decreasing time order, and the order numbers are exactly 1 to n in that order.

**Validates: Requirements 9.19**

### Property 28: Marker semantic label

*For any* marker, the semantic label contains the marker type, the formatted time (for Sightings), and both coordinates.

**Validates: Requirements 9.28, 9.29**

### Property 29: Case form validation

*For any* case form values placed at, below, and above each limit (text lengths, age 0 to 120, height 20 to 260, latitude, longitude, list sizes, phone, email, required fields), the validator reports an error for exactly the fields that violate their rule; a last-seen time more than 5 minutes after now is invalid and a time up to 5 minutes after is valid; and an edit form uses the same validator.

**Validates: Requirements 10.6, 10.7, 10.8, 10.10, 11.3**

### Property 30: Case token lifecycle

*For any* sequence of events (token confirmed, submit 201, submit 400, submit 403 `CASE_TOKEN_REQUIRED` or `CASE_TOKEN_INVALID`, expiry reached), the token is discarded after 201, after a 403 token error, and at expiry, is kept after 400, and the entered form values are never lost until a 201.

**Validates: Requirements 10.11, 10.12, 10.13, 10.14, 10.15**

### Property 31: Case edit payload

*For any* case, the edit payload contains only Case_Data keys and none of `caseId`, `ownerSub`, `status`, media, or publish results.

**Validates: Requirements 11.2**

### Property 32: Status change submit rule

*For any* current status, selected status, and note, submit is enabled if and only if the selected status differs from the current one and the note length is at most 1000.

**Validates: Requirements 11.7, 11.8**

### Property 33: Image file validation

*For any* file name, MIME type, and size, the file is accepted if and only if the type is JPEG or PNG and the size is between 1 and 10,485,760 bytes; a rejected file's error names the file; and a selection of more than 10 secondary files is rejected.

**Validates: Requirements 12.1, 12.2, 12.10**

### Property 34: Upload progress

*For any* non-decreasing sequence of sent byte counts with total > 0 and sent ≤ total, the reported percent is within 0 to 100 and non-decreasing, and is 100 when sent equals total.

**Validates: Requirements 12.5**

### Property 35: Sighting form validation

*For any* sighting form values, the validator accepts if and only if latitude is in -90 to 90, longitude in -180 to 180, address is at most 300, description is 5 to 3000, the optional time is not later than now, email is at most 254, phone is E.164, name is at most 100, and media count is 1 to 10, and reports every violating field.

**Validates: Requirements 13.1, 13.6**

### Property 36: Sighting media status labels

*For any* media status string, the label function returns a non-empty explanation, a specific one for each of `VIDEO_PENDIENTE_REVISION_MANUAL`, `SIN_ROSTRO_DETECTADO`, `CASO_SIN_FOTO_PRINCIPAL`, `ERROR_ANALISIS`, and a generic fallback otherwise.

**Validates: Requirements 13.9**

### Property 37: Publish channel selection

*For any* collection of channel names, the selection is valid if and only if it contains 1 to 3 distinct elements, all among `facebook`, `whatsapp`, `tiktok`.

**Validates: Requirements 14.5, 14.6**

### Property 38: Retry replaces only one channel

*For any* map of Publish_Results, channel, and new result, replacing that channel yields a map equal to the original except for that channel, whose value is the new result.

**Validates: Requirements 14.9**

### Property 39: Pagination accumulation

*For any* sequence of pages of users, the accumulated list equals the concatenation of the pages in order, and each load-more request carries the `nextToken` of the previous page.

**Validates: Requirements 15.3**

### Property 40: Statistics range validation

*For any* pair of dates, the range is valid if and only if `from` is not after `to` and the span is at most 92 days; the default range ends today and spans 30 days; and a date formatted as `YYYY-MM-DD` parses back to the same date.

**Validates: Requirements 15.7, 15.8, 15.9**

### Property 41: Theme mode codec and effective theme

*For any* Theme_Mode and browser brightness, storing then reading the mode returns the same mode, an absent or unknown stored value yields `system`, and the effective brightness is the mode's brightness for `light` and `dark` and the browser's brightness for `system`.

**Validates: Requirements 2.4, 2.5, 9.22**

### Property 42: Cache-Control classification

*For any* relative path in the Build_Output, the deploy script assigns `no-cache, no-store, must-revalidate` if the path is one of the five Entry_Files and `public, max-age=31536000, immutable` otherwise, so the two sets are disjoint and cover every file.

**Validates: Requirements 20.5, 20.6**

### Property 43: Application name follows the language

*For any* supported interface language, the `appName` of its localization equals "Estrella de Belén" for Spanish and "Belen Star" for English, and *for any* sequence of language changes, after each change the `MaterialApp` title, the value passed to `BrowserMetadata.apply` (tab title, manifest `name` and `short_name`, `apple-mobile-web-app-title`), the text next to the logo, and the logo semantic label all equal the `appName` of the last selected language.

**Validates: Requirements 21.1, 21.2, 21.4, 21.5, 21.8, 21.9, 21.10, 21.13**

## Error Handling

| Condition | Behavior |
|---|---|
| 401 | One refresh and one replay. On failure clear Session, go to `/login` with "session expired". |
| 403 `WHATSAPP_NOT_VERIFIED` | Navigate to `/onboarding`. |
| 403 `USER_DISABLED` | Clear Session, show "account disabled". |
| 403/404 on a case | Not-available message with a link back to the list. 403 on the sighting list hides the Case_Map and shows the Req 13.12 message. |
| 400 | Field errors next to the matching fields (text, not only color). |
| 409 | Edit: found or closed cannot be edited and the edit action hides. Publish and retry: cannot publish and publish actions hide. `PHONE_ALREADY_VERIFIED`: keep previous values. |
| 500, 502 | Generic message. Show `step` for 502, poster, report, and admin failures when present. |
| Timeout 30 s or connection failure | Message plus retry action. Report generation shows progress and the timeout message after 30 s. |
| Presigned PUT failure or expiry | Request a new URL once and retry, then error with manual retry. |
| Tile errors | "Map not available" banner, Sighting_List remains usable. |
| Geolocation denied | Call without `lat` and `lon`, hide distances. |
| Inactivity 30 min | Confirm dialog, sign out after 2 minutes without confirmation. |
| Case_Token expiry | Discard the token, ask for a new code, keep form values. |
| Browser metadata update fails (manifest fetch, Blob URL, missing meta tag) | Ignore the error and keep the static defaults of `index.html` and `manifest.json`. The tab title is still set. Not shown to the user. |

Messages remain visible at least 4 seconds in a snackbar or banner. No token, code, Case_Token, or full phone is written to the console (`RedactingLogger`, which is disabled in release builds).

## Testing Strategy

**Why property-based testing applies in part.** The Client has a large layer of pure logic (validators, codecs, query builders, capability rules, map math, filters, reducers, failure mapping) where input variation matters, so those use property-based tests. Rendering, animation, accessibility, and hosting are not suited to it and use widget tests, `bloc_test`, mock-adapter integration tests, and smoke checks.

**Libraries.** `glados` for property tests, `flutter_test`, `bloc_test`, `mocktail`, `http_mock_adapter`, `fake_async`. Pester for the PowerShell Deploy_Script. No property-based framework is written from scratch.

**Property tests.**
- Each of the 43 properties is implemented by one `Glados`-based test with at least 100 iterations (`ExploreConfig(numRuns: 100)`; the number is set explicitly).
- Each test carries a comment tag in the form `// Feature: flutter-web-client, Property N: <property text>`.
- Property 43 is a Glados test with a generator of locale sequences over `{es, en}`. It pumps the app with a `FakeBrowserMetadata`, switches locale through `SettingsCubit`, and checks title, recorded `apply` calls, and the `AppLogo` text and semantics. It also serves as the unit test required by Req 21.14: a plain example test asserts the exact strings per language and reports pass or fail.
- Custom generators: E.164 strings (valid and near-miss), identifiers, `CaseRecord`, `Sighting`, coordinate pairs, instants, date pairs, viewer and case combinations, response status/body combinations.
- Property 42 runs as a Pester test over generated relative paths. Property 6 and 7 run against Dio with `http_mock_adapter`.

**Unit and widget tests (examples and edge cases).**
- Every Bloc has `bloc_test` cases for its main transitions and errors (Req 1.7). Every model parser has a parser test.
- Widget tests at widths 320, 600, 1024, and 2560 check there is no overflow (Req 3.4), the Case_Map placement, the touch target size (44 px), logo visibility, empty states, and skeletons.
- Contrast test: WCAG ratio ≥ 4.5 for each body text and background pair in both palettes (Req 2.6).
- ARB parity test: `app_es.arb` and `app_en.arb` have the same keys, including `appName`.
- Static file tests (Req 21): `web/index.html` `<title>` and `apple-mobile-web-app-title` equal "Estrella de Belén"; `web/manifest.json` `name` and `short_name` equal "Estrella de Belén"; `pubspec.yaml` `name` is `belen_star`; the README title contains "Estrella de Belén" and "Belen Star" and mentions `belen_star`. A widget test checks that a language switch updates the displayed name within 300 ms (one `pump` of 300 ms) without rebuilding the app.
- `browser_metadata_web.dart` is verified by a manual check in a browser (tab title, manifest in DevTools) because it needs a real DOM; the stub is covered by VM tests.
- A test reads `api_gateway/routes.json` and checks `ApiRoutes` covers every route with the same `auth` flag.
- Tile style by theme, attribution visible, and tile failure state are checked with widget tests.
- Inactivity timer uses `fake_async`.

**Integration tests (1 to 3 examples each, mock adapter).** Cognito sign-up, confirm, sign-in, refresh, forgot password; presigned upload with one retry and no `Authorization` header; publish, retry without automatic retry; admin status change with `LAST_ADMIN` and 502.

**Smoke checks.** `flutter analyze` and `flutter test` report no failures at the end of every task (Req 19.4, 19.5). A scan script checks `lib/` and `build/web` for secrets, AWS credentials, and tile API keys (Req 1.6, 9.25, 20.13). `index.html` contains the configured base href. The README contains the sections required by Requirements 19 and 20. Deploy_Script is dry-run tested with the AWS CLI mocked for step order and non-zero exit on failure; the real S3 and CloudFront behavior (rewrite rule, OAC, HTTPS redirect, CORS) is verified with a manual checklist after the first deployment.
