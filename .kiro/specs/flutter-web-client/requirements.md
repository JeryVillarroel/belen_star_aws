# Requirements Document

## Introduction

This document specifies the responsive Flutter Web client of the Belen Star missing-persons platform, located in `flutter_client/`. The client consumes the REST API defined in `api_gateway/routes.json` and authenticates with Amazon Cognito. It covers every client-side capability of the spec `missing-persons-serverless-platform`: public portal, registration and login, onboarding with WhatsApp verification, case registration with Case_Token, case management, media upload, sightings, poster and PDF report, publishing with retry, and administration with statistics.

The Flutter application is named "Belen Star" in English and "Estrella de Belén" in Spanish (the App_Name), and the name follows the selected interface language, with Spanish as default.

Fixed deployment data: API base URL `https://02hzhng6m8.execute-api.us-east-1.amazonaws.com/prod`, Cognito User Pool `us-east-1_2qFNA7KQh`, App Client `7tsidvffs8jsj3r5icgqg2ktef`, region `us-east-1`. HTTP calls use Dio and state management and architecture use Bloc (`flutter_bloc`). The client supports a light theme and a dark theme with the brand palettes below, and uses animations and transitions.

The Client is deployed as a static website in an Amazon S3 bucket served through Amazon CloudFront, with no server-side component. The case follow-up screen includes an interactive map (Case_Map) that shows the last-seen location of the Case and the locations of its Sightings, using open map tiles that are loaded directly by the browser without a proxy and without an API key.

Brand palette:
- Light theme: Forest Green `#1E3F20` (Pantone 553 C), Warm Orange `#F05A28` (Pantone 1655 C).
- Dark theme: Deep Night Blue `#0B1621` (Pantone 532 C, background), Illuminated Green `#2E7D32` (Pantone 341 C), Bright Orange `#F15A24` (Pantone 1665 C), Bright Golden Yellow `#FFD100` (Pantone 108 C), Soft Light Beam `#FFF5D1` (Pantone 7401 C), Golden Amber `#FFB81C` (Pantone 1235 C), Cream `#FDF0CD` (Pantone 7401 C).

## Glossary

- **Client**: The Flutter Web application in `flutter_client/`.
- **App_Name**: The name of the Client in the selected interface language: "Estrella de Belén" for Spanish (default) and "Belen Star" for English.
- **Project_Name**: The Dart package name `belen_star` declared in `pubspec.yaml`.
- **Localization_Files**: The Spanish and English localization resource files of the Client.
- **API**: The Amazon API Gateway REST API of the Platform, reached through the API_Client.
- **API_Client**: The Dio-based HTTP component of the Client that sends requests to the API and attaches the Cognito ID token.
- **Auth_Bloc**: The Bloc that holds the authentication state (signed out, signed in, tokens, groups).
- **Cognito**: The Amazon Cognito User Pool `us-east-1_2qFNA7KQh` with App Client `7tsidvffs8jsj3r5icgqg2ktef`.
- **Session**: The set of Cognito ID token, access token, and refresh token of the signed-in user.
- **Profile_Group**: One of `Administrador`, `Policia`, `Denunciante`, `Reportador`, read from the `cognito:groups` claim of the ID token.
- **User_Profile**: The profile returned by `GET /users/me`, including `whatsappVerified` and `status`.
- **Onboarding_Routes**: `GET /users/me`, `PUT /users/me`, `POST /users/me/whatsapp/code`, and `POST /users/me/whatsapp/verify`.
- **Case**: A missing-person record returned by the API.
- **Case_Owner**: The Complainant whose `ownerSub` equals the `sub` of the Session.
- **Staff_User**: A user in the group `Administrador` or `Policia`.
- **Case_Token**: The single-use token returned by `POST /cases/verification/confirm` and sent in the `caseToken` field of `POST /cases`.
- **Portal**: The public screen that lists Cases from `GET /public/cases` without authentication.
- **Sighting**: A report of a possible identification, created through `POST /cases/{caseId}/sightings`.
- **Publish_Channel**: One of `facebook`, `whatsapp`, `tiktok`.
- **Publish_Result**: The per-channel result stored on a Case with status `success`, `failed`, or `not_configured`.
- **Theme_Mode**: The user-selected mode `light`, `dark`, or `system`.
- **Breakpoint**: A viewport width threshold: compact (below 600 px), medium (600 to 1023 px), expanded (1024 px or more).
- **Error_Envelope**: The JSON error body of the API with `error` (message), optional `code`, and an array of validation errors.
- **Case_Map**: The interactive map on the case follow-up screen that shows the Last_Seen_Marker and one Sighting_Marker per Sighting of a Case.
- **Last_Seen_Marker**: The Case_Map marker at the last-seen latitude and longitude of the Case.
- **Sighting_Marker**: A Case_Map marker at the latitude and longitude of one Sighting.
- **Sighting_List**: The textual list of Sightings of a Case that is shown next to or below the Case_Map and serves as its text alternative.
- **Tile_Provider**: The external service that serves map tiles to the browser through a configurable URL template (default: OpenStreetMap-compatible tiles).
- **Hosting**: The static website hosting of the Client, made of one Amazon S3 bucket and one Amazon CloudFront distribution.
- **CloudFront_Origin**: The HTTPS origin (domain of the CloudFront distribution or its custom domain) from which the Client is loaded in the browser.
- **Build_Output**: The directory `flutter_client/build/web` produced by `flutter build web`.
- **Hashed_Asset**: A file in the Build_Output whose name contains a content hash or that is versioned by the build, such as `main.dart.js` assets and files under `assets/` and `canvaskit/`.
- **Entry_Files**: The files `index.html`, `flutter_service_worker.js`, `flutter_bootstrap.js`, `version.json`, and `manifest.json` of the Build_Output.
- **Deploy_Script**: The PowerShell script in `flutter_client/` that builds the Client, synchronizes the Build_Output to S3, and invalidates CloudFront.

## Requirements

### Requirement 21: Application Name

**User Story:** As a user, I want the application to carry its name in my language, so that I recognize it in the browser, the interface, and the project documentation.

#### Acceptance Criteria

1. THE Client SHALL define the App_Name as "Estrella de Belén" in the Spanish Localization_File and as "Belen Star" in the English Localization_File.
2. WHILE the interface language is Spanish, THE Client SHALL display the App_Name "Estrella de Belén", and WHILE the interface language is English, THE Client SHALL display the App_Name "Belen Star".
3. WHEN the user switches the interface language, THE Client SHALL update every displayed App_Name within 300 ms without reloading the page.
4. THE Client SHALL set the `title` of the `MaterialApp` from the App_Name of the Localization_Files.
5. WHEN the Client starts, THE Client SHALL set the browser tab title to the App_Name of the selected interface language, and WHEN the interface language changes, THE Client SHALL update the browser tab title to the new App_Name.
6. THE Client SHALL set the `<title>` of `index.html` to "Estrella de Belén" as the value shown before the application starts.
7. THE Client SHALL set the `name` and `short_name` of `web/manifest.json` to "Estrella de Belén" as the default values.
8. WHEN the Client starts, THE Client SHALL update the `name` and `short_name` of the web manifest and the `apple-mobile-web-app-title` metadata to the App_Name of the selected interface language.
9. THE Client SHALL show the App_Name next to the logo in the application bar or navigation area of every screen.
10. THE Client SHALL show the App_Name next to the logo on the login screen and on the registration screen.
11. THE Client SHALL declare the Project_Name `belen_star` as the `name` in `pubspec.yaml`.
12. THE README SHALL state both forms of the App_Name and the Project_Name, and SHALL use the App_Name "Estrella de Belén" in its title with "Belen Star" as the English name.
13. THE Client SHALL provide a semantic label containing the App_Name on the logo image.
14. THE Client SHALL provide a unit test that verifies the App_Name for each supported interface language, and the test SHALL report pass or fail.

### Requirement 1: Project Setup, Architecture, and Configuration

**User Story:** As a developer, I want a Flutter Web project with a clear Bloc architecture and fixed deployment configuration, so that the Client is maintainable and connects to the deployed Platform.

#### Acceptance Criteria

1. THE Client SHALL reside in `flutter_client/` as a Flutter project that builds for the web target with `flutter build web`.
2. THE Client SHALL use the package `dio` for every HTTP request and the package `flutter_bloc` for state management.
3. THE Client SHALL organize its source by feature, with each feature separating presentation (screens and widgets), Bloc (events and states), and data (repositories and models).
4. THE Client SHALL define the API base URL, the Cognito User Pool identifier, the App Client identifier, the region, and the Tile_Provider URL templates and attribution in one configuration file, using the values given in the Introduction.
5. WHERE a build-time define overrides a configuration value, THE Client SHALL use the overriding value.
6. THE Client SHALL store no Cognito client secret, Kapso credential, or social network credential in its source files.
7. THE Client SHALL provide unit tests for each Bloc and each model parser, and each test SHALL report pass or fail.

### Requirement 2: Brand Themes and Visual Identity

**User Story:** As a user, I want a light theme and a dark theme with the Belen Star brand, so that the interface is recognizable and comfortable in any lighting.

#### Acceptance Criteria

1. THE Client SHALL copy `images/LogoBelenStar_ligth.jpeg` and `images/LogoBelenStar_dark.jpeg` into the Flutter assets of `flutter_client/` and declare them in `pubspec.yaml`.
2. WHILE the effective theme is light, THE Client SHALL use Forest Green `#1E3F20` as the primary color, Warm Orange `#F05A28` as the action color, and the light logo.
3. WHILE the effective theme is dark, THE Client SHALL use Deep Night Blue `#0B1621` as the background, Illuminated Green `#2E7D32` as the primary color, Bright Orange `#F15A24` as the action color, Bright Golden Yellow `#FFD100` for location and highlight accents, Soft Light Beam `#FFF5D1` for glow accents, Golden Amber `#FFB81C` and Cream `#FDF0CD` as secondary accents, and the dark logo.
4. WHEN the user selects a Theme_Mode, THE Client SHALL apply it within 300 ms with an animated transition and SHALL persist the selection in browser local storage.
5. WHILE the stored Theme_Mode is `system` or absent, THE Client SHALL follow the browser color-scheme preference.
6. THE Client SHALL keep a text-to-background contrast ratio of at least 4.5:1 for body text in both themes.
7. THE Client SHALL show the logo in the application bar or navigation area of every screen and on the login and registration screens.

### Requirement 3: Responsive Layout, Navigation, and Animations

**User Story:** As a user on any device, I want a layout that adapts to my screen and moves smoothly, so that the Client is easy to use.

#### Acceptance Criteria

1. WHILE the viewport width is at the compact Breakpoint, THE Client SHALL show a bottom navigation bar and single-column content.
2. WHILE the viewport width is at the medium Breakpoint, THE Client SHALL show a navigation rail and a content area with up to two columns.
3. WHILE the viewport width is at the expanded Breakpoint, THE Client SHALL show a persistent side navigation and a content area with up to three columns, with the content width limited to 1280 px.
4. THE Client SHALL render without horizontal overflow at every viewport width from 320 px to 2560 px.
5. THE Client SHALL show only the navigation entries permitted to the Profile_Group of the Session.
6. WHEN the user navigates between screens, THE Client SHALL play a transition of 200 to 400 ms.
7. WHEN a list or grid of Cases, Sightings, or users first appears, THE Client SHALL animate its items with a staggered fade and slide of at most 600 ms in total.
8. WHILE data is loading, THE Client SHALL show an animated skeleton or progress indicator in the area that loads.
9. WHERE the browser reports the reduced-motion preference, THE Client SHALL disable non-essential animations.
10. THE Client SHALL use URL-based routing so that every screen has a path that can be opened directly and bookmarked.
11. THE Client SHALL provide a Spanish interface and English interface, defaulting to Spanish, and SHALL let the user switch language from the navigation area.

### Requirement 4: HTTP Client, Error Handling, and Session Refresh

**User Story:** As a user, I want errors to be explained and sessions to renew automatically, so that I can keep working without confusion.

#### Acceptance Criteria

1. WHEN the API_Client sends a request to a route with `auth: true`, THE API_Client SHALL add the `Authorization` header with the Cognito ID token of the Session.
2. THE API_Client SHALL send no `Authorization` header to `GET /public/cases`.
3. IF the API returns HTTP 401 and a refresh token exists, THEN THE API_Client SHALL refresh the Session once through Cognito and repeat the original request once.
4. IF the Session refresh fails, THEN THE Client SHALL clear the Session and navigate to the login screen with a message that the session expired.
5. WHEN the API returns an Error_Envelope, THE Client SHALL show the `error` message and, for HTTP 400, the validation errors next to the matching form fields.
6. IF the API returns HTTP 403 with the code `WHATSAPP_NOT_VERIFIED`, THEN THE Client SHALL navigate to the WhatsApp verification screen.
7. IF the API returns HTTP 403 with the code `USER_DISABLED`, THEN THE Client SHALL clear the Session and show a message that the account is disabled.
8. IF a request does not complete within 30 seconds or the connection fails, THEN THE Client SHALL show a timeout or connection message with a retry action.
9. IF the API returns HTTP 500 or 502, THEN THE Client SHALL show a generic error message without technical details and, for 502, the failing `step` when present.
10. THE Client SHALL write no token, Verification_Code, Case_Token, or full phone number to the browser console.

### Requirement 5: Registration and Login

**User Story:** As a new user, I want to register and sign in with email and password, so that I can use the platform according to my profile.

#### Acceptance Criteria

1. THE Client SHALL provide a registration form with full name (1 to 200 characters), email (valid, up to 254 characters), phone in E.164 format (a "+" followed by 8 to 15 digits, first digit 1 to 9), country (two uppercase letters, ISO 3166-1 alpha-2), optional document (0 to 50 characters), profile (`Denunciante` or `Reportador`), and password.
2. WHEN the user submits an invalid registration form, THE Client SHALL show every invalid field with a message and SHALL NOT call Cognito.
3. WHEN the user submits a valid registration form, THE Client SHALL call Cognito sign-up with the attributes `name`, `email`, `phone_number`, `custom:country`, `custom:profile`, and optional `custom:document`.
4. WHEN Cognito requires an email confirmation code, THE Client SHALL show a screen to enter the code and SHALL call Cognito confirm sign-up with it.
5. IF Cognito rejects the sign-up (including the codes `PHONE_ALREADY_VERIFIED` or an already registered email), THEN THE Client SHALL show the rejection message and keep the form values.
6. THE Client SHALL provide a login form with email and password that authenticates with Cognito using the email and password flow.
7. WHEN login succeeds, THE Client SHALL store the Session, read the Profile_Group from the ID token, and navigate to the home screen of that Profile_Group.
8. IF login fails, THEN THE Client SHALL show the Cognito failure message without revealing whether the email exists.
9. THE Client SHALL provide a forgot-password flow that requests a code and sets a new password through Cognito.
10. WHEN the user chooses to sign out, THE Client SHALL clear the Session and navigate to the Portal.
11. WHILE a Session exists in browser storage and has a valid or refreshable token, THE Client SHALL restore it on application start without asking for credentials.
12. THE Client SHALL send passwords only to Cognito and SHALL NOT store passwords.

### Requirement 6: Onboarding and WhatsApp Verification

**User Story:** As a registered user, I want to verify my WhatsApp number, so that I can complete my registration.

#### Acceptance Criteria

1. WHEN a Session starts, THE Client SHALL call `GET /users/me` and keep the User_Profile in the application state.
2. WHILE the User_Profile has `whatsappVerified` equal to false, THE Client SHALL allow only the onboarding screen and the profile screen, and SHALL redirect every other protected path to the onboarding screen.
3. WHEN the user requests a verification code, THE Client SHALL call `POST /users/me/whatsapp/code` and show the expiry from `expiresAt` and a countdown until `resendAvailableAt`.
4. WHILE the countdown to `resendAvailableAt` has not ended, THE Client SHALL disable the resend action.
5. WHEN the user submits a code of exactly 6 digits, THE Client SHALL call `POST /users/me/whatsapp/verify`.
6. IF the code field is not exactly 6 digits, THEN THE Client SHALL show a field error and SHALL NOT call the API.
7. WHEN the API returns `CODE_INCORRECT`, THE Client SHALL show the number of remaining attempts.
8. WHEN the API returns `CODE_EXPIRED`, `CODE_NOT_FOUND`, or `CODE_ATTEMPTS_EXCEEDED`, THE Client SHALL show the matching message and offer a new code request.
9. WHEN the API returns `RESEND_TOO_SOON` or `CODE_REQUEST_LIMIT_EXCEEDED`, THE Client SHALL show the number of seconds to wait returned by the API.
10. WHEN the API returns `WHATSAPP_NUMBER_INVALID`, THE Client SHALL show instructions to use a valid WhatsApp number and, in sandbox mode, to join the Kapso sandbox and message it first.
11. WHEN the API returns `PHONE_ALREADY_VERIFIED`, THE Client SHALL show that the phone belongs to another user and offer to change the phone.
12. WHEN the API returns `ALREADY_VERIFIED`, THE Client SHALL refresh the User_Profile and navigate to the home screen.
13. WHEN verification succeeds, THE Client SHALL update the User_Profile and navigate to the home screen of the Profile_Group with a success animation.
14. THE Client SHALL display a note that WhatsApp free-text messages are delivered only within 24 hours after the last message received from the recipient.

### Requirement 7: Profile Management

**User Story:** As a user, I want to view and edit my profile, so that my data stays accurate.

#### Acceptance Criteria

1. THE Client SHALL show the User_Profile (full name, email, phone, country, document, profile, WhatsApp verification state) on a profile screen.
2. WHEN the user submits valid changes to full name, phone, country, or document, THE Client SHALL call `PUT /users/me` with only the changed fields and show the updated User_Profile.
3. THE Client SHALL validate the edited fields with the rules of Requirement 5 criterion 1 before calling the API.
4. WHEN the user changes the phone, THE Client SHALL warn before saving that WhatsApp must be verified again.
5. WHEN `PUT /users/me` returns a User_Profile with `whatsappVerified` equal to false, THE Client SHALL navigate to the WhatsApp verification screen.
6. WHEN `PUT /users/me` returns HTTP 409 `PHONE_ALREADY_VERIFIED`, THE Client SHALL show that the phone belongs to another user and keep the previous values.
7. THE Client SHALL show the email as read-only.
8. THE Client SHALL offer the theme selector (Requirement 2 criterion 4) and language selector (Requirement 3 criterion 11) on the profile screen.

### Requirement 8: Public Portal

**User Story:** As a citizen, I want to see active missing-person cases near me without signing in, so that I can help locate them.

#### Acceptance Criteria

1. THE Client SHALL make the Portal the landing screen at the root path, available without a Session.
2. WHEN the Portal opens, THE Client SHALL call `GET /public/cases`.
3. WHERE the browser grants location permission, THE Client SHALL send `lat` and `lon` and show the distance in kilometers (one decimal place) on each item.
4. IF the browser denies or does not provide location, THEN THE Client SHALL call the API without `lat` and `lon` and SHALL NOT show distances.
5. THE Client SHALL let the user choose a `limit` from 1 to 50, with 20 as default.
6. THE Client SHALL show each Case as a card with the photo (a placeholder when the photo URL is null), name, age, last-seen date and address, and status.
7. WHEN the user selects a card, THE Client SHALL show a public detail view with the data returned by the API and a call-to-action to report a sighting.
8. WHILE the Portal shows Cases, THE Client SHALL rotate the highlighted Case in a carousel every 8 seconds and pause the rotation while the pointer is over the carousel or the user prefers reduced motion.
9. WHEN the user selects the report-a-sighting action without a Session, THE Client SHALL navigate to the login screen and return to the sighting form after sign-in.
10. IF the API returns an empty list, THEN THE Client SHALL show an empty-state message.
11. THE Client SHALL refresh the Portal list when the user pulls to refresh or presses a refresh action.
12. THE Client SHALL show the entry points to login and registration on the Portal when no Session exists.

### Requirement 9: Case List and Detail

**User Story:** As an authenticated user, I want to browse cases and open their details, so that I can follow them according to my profile.

#### Acceptance Criteria

1. WHEN an authenticated user opens the case list, THE Client SHALL call `GET /cases` and show Cases ordered as returned by the API (newest first).
2. THE Client SHALL provide a status filter with `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, and `CERRADO` that sends the `status` query parameter.
3. THE Client SHALL provide a page-size control with values 1 to 100 (default 50) that sends the `limit` query parameter.
4. WHEN the user opens a Case, THE Client SHALL call `GET /cases/{caseId}` and show identification, physical traits, disappearance context, medical data, legal and contact data, media, and status.
5. WHEN the user opens the history of a Case, THE Client SHALL call `GET /cases/{caseId}/history` and show the entries in ascending timestamp order with event type, previous status, new status, note, author, and timestamp.
6. WHILE the Session user is the Case_Owner, THE Client SHALL show the Publish_Results of the Case.
7. IF the API returns HTTP 403 or 404 for a Case, THEN THE Client SHALL show a not-available message and a link back to the list.
8. THE Client SHALL display all timestamps in the local time zone of the browser and keep the UTC value available on hover.
9. THE Client SHALL show the Case media by using the presigned URLs returned by the API and SHALL NOT build media URLs itself.
10. WHERE the Session user is a Staff_User or the Case_Owner, THE Client SHALL show the Case_Map on the follow-up screen of the Case, and THE Client SHALL NOT show the Case_Map to any other user.
11. WHEN the Case_Map opens, THE Client SHALL call `GET /cases/{caseId}/sightings` and display the Last_Seen_Marker and one Sighting_Marker for each returned Sighting.
12. THE Case_Map SHALL support panning and zooming by pointer drag, mouse wheel, touch gestures, and on-screen zoom buttons.
13. WHEN the Case_Map receives its markers, THE Case_Map SHALL fit its viewport to the bounds that contain all markers, and WHEN the user selects a reset-view action, THE Case_Map SHALL fit the viewport to those bounds again.
14. THE Case_Map SHALL render the Last_Seen_Marker with a style that differs in shape and color from the Sighting_Marker, and SHALL render each Sighting_Marker in Bright Golden Yellow `#FFD100`.
15. WHEN a Sighting has a likely match, THE Case_Map SHALL render its Sighting_Marker with the accent color, a larger size, and a badge, in addition to the Bright Golden Yellow base style.
16. WHEN the user selects a marker by pointer, touch, or keyboard, THE Case_Map SHALL show a summary with the time (local time zone), the description shortened to 140 characters, the Match_Score (or a statement that the score is not available), and a link to the Sighting in the Sighting_List.
17. WHEN the user selects a Sighting_Marker, THE Client SHALL highlight and scroll to the matching item of the Sighting_List, and WHEN the user selects an item of the Sighting_List, THE Case_Map SHALL center on the matching marker and open its summary.
18. THE Client SHALL provide a time filter on the Case_Map with the options all Sightings, last 24 hours, last 7 days, and a custom date range, and SHALL show only the markers of Sightings inside the selected range.
19. WHERE the user enables the chronological path option, THE Case_Map SHALL draw a line connecting the Last_Seen_Marker and the Sighting_Markers in ascending order of sighting time, and SHALL show the order number on each Sighting_Marker.
20. IF the Case has no Sightings, THEN THE Case_Map SHALL show only the Last_Seen_Marker and an empty-state message that no sightings were reported.
21. IF `GET /cases/{caseId}/sightings` returns HTTP 403, THEN THE Client SHALL NOT show the Case_Map and SHALL show the not-available message defined in Requirement 13 criterion 12.
22. WHILE the effective theme is dark, THE Case_Map SHALL use a dark tile style, and WHILE the effective theme is light, THE Case_Map SHALL use a light tile style, switching within 300 ms of a theme change.
23. THE Client SHALL load the tiles of the Case_Map directly from the Tile_Provider by a URL template taken from the configuration file, with separate templates for the light style and the dark style.
24. THE Client SHALL show the attribution text required by the Tile_Provider on the Case_Map at every zoom level.
25. THE Client SHALL store no Tile_Provider API key in source files or in the Build_Output.
26. IF the Case_Map fails to load tiles, THEN THE Client SHALL show a message that the map is not available and SHALL keep the Sighting_List usable.
27. THE Case_Map SHALL resize to the available width and to a height of at least 280 px at the compact Breakpoint, SHALL be placed beside the Sighting_List at the expanded Breakpoint, and SHALL be placed above the Sighting_List at the compact and medium Breakpoints.
28. THE Client SHALL show the Sighting_List with the time, description, Match_Score, and coordinates of each Sighting, so that every marker has a text equivalent for keyboard and screen-reader users.
29. THE Case_Map SHALL let the user move focus between markers with the keyboard and SHALL provide a semantic label on each marker with its type, time, and coordinates.
30. WHILE the Case_Map is loading Sightings, THE Client SHALL show an animated skeleton in the Case_Map area.

### Requirement 10: Case Registration with WhatsApp Verification

**User Story:** As a Complainant, I want to register a missing person after confirming a fresh WhatsApp code, so that only I can register cases.

#### Acceptance Criteria

1. WHERE the Session user is a Complainant with `whatsappVerified` equal to true, THE Client SHALL show the create-case action.
2. THE Client SHALL NOT show the create-case action to a Staff_User or to a user who is only a Reporter.
3. WHEN the Complainant starts a new Case, THE Client SHALL call `POST /cases/verification/request` and ask for the 6-digit code.
4. WHEN the Complainant submits a 6-digit code, THE Client SHALL call `POST /cases/verification/confirm` and keep the returned `caseToken` and `expiresAt` only in memory.
5. THE Client SHALL apply to the case verification the same code format validation, countdown, and error messages as Requirement 6 criteria 3 to 9.
6. THE Client SHALL provide a case form with the fields and limits of the Platform requirements: full name (1 to 200), nicknames (0 to 10 entries of 1 to 100), age (integer 0 to 120), birth date, gender, nationality (1 to 100), languages (0 to 10 entries of 1 to 50), height in cm (integer 20 to 260), build, hair, facial features, skin tone, distinguishing marks (each text 0 to 500), last-seen date and time, latitude (-90 to 90), longitude (-180 to 180), address (1 to 500), clothing (1 to 1000), circumstances (0 to 2000), urgent-medication flag, medication details (0 to 1000), physical disabilities (0 to 1000), cognitive conditions (0 to 1000), notes (0 to 2000), police report status (`NO_REPORTADO`, `EN_TRAMITE`, `REGISTRADO`), official case number (0 to 50), and Complainant_Contact with full name (1 to 200), phone in E.164, and email (up to 254).
7. THE Client SHALL require full name, age, gender, last-seen time, location, clothing, and Complainant_Contact.
8. IF the last-seen time is more than 5 minutes in the future, THEN THE Client SHALL show a field error and SHALL NOT call the API.
9. THE Client SHALL let the user pick the location on an interactive map or type latitude and longitude, and SHALL prefill the Complainant_Contact from the User_Profile.
10. WHEN the user submits an invalid case form, THE Client SHALL show every invalid field and SHALL NOT call `POST /cases`.
11. WHEN the form is valid and a non-expired Case_Token exists, THE Client SHALL call `POST /cases` with the case data and the `caseToken` field.
12. WHEN `POST /cases` returns HTTP 201, THE Client SHALL discard the Case_Token and navigate to the media upload step of the new Case.
13. IF `POST /cases` returns HTTP 403 `CASE_TOKEN_REQUIRED` or `CASE_TOKEN_INVALID`, THEN THE Client SHALL discard the Case_Token, keep the form values, and return the user to the code request step.
14. IF `POST /cases` returns HTTP 400, THEN THE Client SHALL keep the Case_Token, show the validation errors, and allow resubmission until the token expires.
15. WHEN the Case_Token expiry is reached, THE Client SHALL discard it and ask for a new code while keeping the form values.
16. THE Client SHALL NOT persist the Case_Token or the Verification_Code in browser storage.

### Requirement 11: Case Editing and Status Changes

**User Story:** As a Case_Owner or Staff_User, I want to correct case data and change the status, so that the information stays current.

#### Acceptance Criteria

1. WHERE the Session user is the Case_Owner and the Case status is `ACTIVO` or `EN_INVESTIGACION`, THE Client SHALL show the edit action.
2. WHEN the Case_Owner submits a valid edit, THE Client SHALL call `PUT /cases/{caseId}` with the Case_Data fields only and show the updated Case.
3. THE Client SHALL validate the edit form with the rules of Requirement 10 criterion 6 to 8.
4. IF `PUT /cases/{caseId}` returns HTTP 409, THEN THE Client SHALL show that a found or closed Case cannot be edited and hide the edit action.
5. WHERE the Session user is a Staff_User or the Case_Owner, THE Client SHALL show the status-change action with the four statuses and an optional note of 0 to 1000 characters.
6. WHEN the user submits a status change, THE Client SHALL call `PUT /cases/{caseId}/status` and refresh the Case and its history.
7. IF the selected status equals the current status, THEN THE Client SHALL disable the submit action.
8. IF the note exceeds 1000 characters, THEN THE Client SHALL show a field error and SHALL NOT call the API.
9. THE Client SHALL NOT show the edit action to a Staff_User who is not the Case_Owner.
10. WHEN the user opens the status-change or edit action, THE Client SHALL show a confirmation before sending status changes to `ENCONTRADO` or `CERRADO`.

### Requirement 12: Case Media Upload

**User Story:** As a Complainant, I want to upload a main photo and secondary media, so that the person can be identified.

#### Acceptance Criteria

1. THE Client SHALL let the Case_Owner and Staff_Users select image files of type JPEG or PNG with a size from 1 byte to 10,485,760 bytes.
2. IF a selected file has another type or exceeds the size limit, THEN THE Client SHALL show an error naming the file and SHALL NOT call the API.
3. WHEN the user uploads media, THE Client SHALL call `POST /cases/{caseId}/media-upload-url` with the content type and size and then send the file with HTTP PUT to the returned URL before it expires.
4. WHEN the PUT to the presigned URL succeeds, THE Client SHALL call `POST /cases/{caseId}/media` with one main photo key or 1 to 10 secondary media keys.
5. THE Client SHALL show the upload progress of each file as a percentage.
6. IF the presigned URL has expired or the PUT fails, THEN THE Client SHALL request a new URL once and repeat the upload, and SHALL show an error with a retry action when it fails again.
7. IF `POST /cases/{caseId}/media` returns an indexing failure for the main photo, THEN THE Client SHALL show that no face was detected and ask for a different photo.
8. THE Client SHALL NOT send the `Authorization` header to the presigned S3 URL.
9. THE Client SHALL show a preview of each selected image before the upload.
10. THE Client SHALL limit the number of secondary files in one confirmation to 10.

### Requirement 13: Sightings

**User Story:** As a Reporter, I want to report a possible sighting with photos and a location, and as a Case_Owner or Staff_User I want to review sightings, so that likely matches are acted on.

#### Acceptance Criteria

1. WHEN an authenticated user opens the sighting form of a Case, THE Client SHALL show fields for latitude (-90 to 90), longitude (-180 to 180), optional address (up to 300), description (5 to 3000), optional sighting time (not later than now), reporter email (up to 254), reporter phone in E.164, optional reporter name (up to 100), and 1 to 10 media files.
2. THE Client SHALL prefill the reporter email, phone, and name from the User_Profile.
3. THE Client SHALL let the user pick the location on an interactive map, use the browser location, or type latitude and longitude.
4. WHEN the user adds media, THE Client SHALL call `POST /sightings/media-upload-url`, upload each file to the returned URL with HTTP PUT, and keep the returned keys.
5. WHEN the user submits a valid sighting, THE Client SHALL call `POST /cases/{caseId}/sightings` with the keys and show a confirmation with the returned `sightingId`.
6. IF the sighting form is invalid, THEN THE Client SHALL show every invalid field and SHALL NOT call the API.
7. WHERE the Session user is a Staff_User or the Case_Owner, THE Client SHALL call `GET /cases/{caseId}/sightings` and list the Sightings newest first with media, Match_Score, likely-match indicator, location, description, and reporter data.
8. WHEN a Sighting has a likely match, THE Client SHALL highlight it with the accent color and a badge.
9. WHEN a Sighting media item has the status `VIDEO_PENDIENTE_REVISION_MANUAL`, `SIN_ROSTRO_DETECTADO`, `CASO_SIN_FOTO_PRINCIPAL`, or `ERROR_ANALISIS`, THE Client SHALL show a label that explains the status.
10. WHEN the Match_Score is null, THE Client SHALL show that the score is not available.
11. THE Client SHALL show each sighting location on the Case_Map defined in Requirement 9 criteria 10 to 30, with a Sighting_Marker in Bright Golden Yellow.
12. IF the API returns HTTP 403 for the sighting list, THEN THE Client SHALL show a message that the list is not available to the user.

### Requirement 14: Poster, PDF Report, and Publishing

**User Story:** As a Case_Owner or Staff_User, I want to obtain the poster and PDF report, and as a Case_Owner I want to publish and retry channels, so that the case reaches more people.

#### Acceptance Criteria

1. WHERE the Session user is a Staff_User or the Case_Owner, THE Client SHALL show the poster action that calls `GET /cases/{caseId}/poster` and displays the returned image with download and open actions.
2. WHERE the Session user is a Staff_User or the Case_Owner, THE Client SHALL show the report action that calls `GET /cases/{caseId}/report` and offers the `reportUrl` for download and opening, with the `pages`, `sightingsCount`, and `warnings` values.
3. IF poster or report generation returns an error with `step`, THEN THE Client SHALL show the step and message and a retry action.
4. WHILE the report is generating, THE Client SHALL show a progress indicator and allow up to 30 seconds before reporting a timeout.
5. WHERE the Session user is the Case_Owner and the Case status is `ACTIVO` or `EN_INVESTIGACION`, THE Client SHALL show the publish action with a selection of 1 to 3 Publish_Channels.
6. WHEN the Case_Owner submits the publish action, THE Client SHALL call `POST /cases/{caseId}/publish` with the selected channels and show one result per channel.
7. THE Client SHALL show the Publish_Result of each channel with status, reason, step, message, and timestamp.
8. WHERE the Publish_Result of a channel has status `failed` and the Session user is the Case_Owner, THE Client SHALL show a retry action for that channel.
9. WHEN the Case_Owner submits a retry, THE Client SHALL call `POST /cases/{caseId}/publish/{channel}/retry` and replace only the displayed result of that channel.
10. IF a publish or retry call returns HTTP 409, THEN THE Client SHALL show that found or closed Cases cannot be published and hide the publish actions.
11. THE Client SHALL NOT show the publish or retry actions to a Staff_User who is not the Case_Owner.
12. THE Client SHALL NOT retry a failed publication automatically.
13. THE Client SHALL show the poster QR code content as returned in the image and SHALL NOT construct poster data itself.

### Requirement 15: Administration

**User Story:** As an Administrator, I want to manage users and view statistics, so that I can control access and understand platform use.

#### Acceptance Criteria

1. WHERE the Session user is in the group `Administrador`, THE Client SHALL show the administration section, and THE Client SHALL NOT show it to other users.
2. WHEN an Administrator opens the user list, THE Client SHALL call `GET /admin/users` and show full name, email, phone, country, profile, status, and WhatsApp verification state for each user.
3. THE Client SHALL provide a `status` filter (`ENABLED`, `DISABLED`), a page size from 1 to 100 (default 50), and a load-more action that sends the returned `nextToken`.
4. WHEN an Administrator disables or enables a user, THE Client SHALL ask for confirmation and an optional reason of 0 to 500 characters, call `PUT /admin/users/{userSub}/status`, and update the displayed user.
5. IF the API returns `CANNOT_DISABLE_SELF` or `LAST_ADMIN`, THEN THE Client SHALL show the matching message and leave the displayed status unchanged.
6. IF the API returns HTTP 502 with a failing step, THEN THE Client SHALL show the step and leave the displayed status unchanged.
7. WHEN an Administrator opens the global statistics, THE Client SHALL call `GET /admin/stats` with a `from` and `to` range in `YYYY-MM-DD` format, defaulting to the last 30 days.
8. WHEN an Administrator opens the statistics of one user, THE Client SHALL call `GET /admin/users/{userSub}/stats` with the same range controls.
9. IF the selected range is longer than 92 days or `from` is later than `to`, THEN THE Client SHALL show a field error and SHALL NOT call the API.
10. THE Client SHALL show the statistics `casesCreated`, `statusChanges`, `publishAttempts` (total, per channel, per result), `sightingsReported`, `notifications` (per channel and result), `posterGenerations`, and `reportGenerations` as animated counters and charts.
11. THE Client SHALL NOT show the `document` field of any user.

### Requirement 16: Role-Based Access in the Client

**User Story:** As a user, I want to see only the screens and actions allowed for my profile, so that the interface is clear and safe to use.

#### Acceptance Criteria

1. WHEN a Session user opens a protected path without the required Profile_Group, THE Client SHALL navigate to the home screen of the user and show an access-denied message.
2. WHEN a user without a Session opens a protected path, THE Client SHALL navigate to the login screen and return to the requested path after sign-in.
3. WHERE a user belongs to both `Denunciante` and `Reportador`, THE Client SHALL show the union of the entries of both groups.
4. THE Client SHALL treat the server response as authoritative and SHALL show the API error when the server rejects an action that the client allowed.
5. THE Client SHALL show the user's own cases only to a Complainant, and all cases to Staff_Users and Reporters, as returned by the API.
6. THE Client SHALL provide a home screen for each Profile_Group with the actions permitted to it.

### Requirement 17: Privacy and Security in the Client

**User Story:** As a user, I want my personal data protected in the browser, so that it is used only for locating the person.

#### Acceptance Criteria

1. THE Client SHALL send API requests only over HTTPS.
2. THE Client SHALL keep Session tokens in browser storage scoped to the Client origin and SHALL remove them on sign-out.
3. THE Client SHALL show the personal data of a User_Profile only to the user who owns it and, without `document`, to an Administrator.
4. THE Client SHALL mask phone numbers in notifications and error messages by showing only the last 4 digits.
5. THE Client SHALL NOT show Complainant_Contact data, medical notes, or the official case number on the Portal.
6. WHEN the Session user is inactive for 30 minutes, THE Client SHALL ask the user to confirm continuing and SHALL sign out when the user does not confirm within 2 minutes.

### Requirement 18: Accessibility and Usability

**User Story:** As a user with different abilities, I want an accessible interface, so that I can use the Client with a keyboard or assistive technology.

#### Acceptance Criteria

1. THE Client SHALL let the user reach and activate every interactive control with the keyboard in a logical order and with a visible focus indicator.
2. THE Client SHALL provide semantic labels for icons, images, and form fields so that screen readers announce them.
3. THE Client SHALL show validation errors as text next to the affected field and not only by color.
4. THE Client SHALL size touch targets at no less than 44 by 44 logical pixels at the compact Breakpoint.
5. WHILE the user changes the browser text scale up to 200%, THE Client SHALL keep every control usable without clipped text.
6. WHEN an action completes or fails, THE Client SHALL show a snackbar or banner that remains visible for at least 4 seconds.
7. THE Client SHALL show a confirmation dialog before every destructive or hard-to-reverse action defined in this document.

### Requirement 19: Build, Deployment, and Operation

**User Story:** As an operator, I want clear build instructions and CORS-compatible hosting guidance, so that I can publish the Client.

#### Acceptance Criteria

1. THE Client SHALL include a README in `flutter_client/` with the commands to install dependencies, run in a browser, run tests, build for web, and deploy to the Hosting with the Deploy_Script.
2. THE Client SHALL document in the README that the API origin policy must allow the CloudFront_Origin, and the value to set in the deployment configuration.
3. THE Client SHALL document the Kapso sandbox note of Requirement 6 criterion 10 and 14.
4. WHEN `flutter build web` runs, THE Client SHALL produce a build without analyzer errors.
5. THE Client SHALL include `flutter analyze` and `flutter test` results with no failures as part of the acceptance of each task.
6. THE Client SHALL use a hash-free URL strategy by default and SHALL document the CloudFront rewrite rule defined in Requirement 20 criterion 3 so that direct paths load `index.html`.
7. THE README SHALL document the CORS configuration required by the Hosting defined in Requirement 20 criteria 8 and 9.
8. THE README SHALL document the Content-Security-Policy defined in Requirement 20 criterion 12 and the Tile_Provider configuration.

### Requirement 20: Static Hosting on Amazon S3 and Amazon CloudFront

**User Story:** As an operator, I want to publish the Client as a static website on S3 behind CloudFront, so that users reach it over HTTPS with correct routing, caching, and security.

#### Acceptance Criteria

1. THE Client SHALL produce a Build_Output that consists only of static files and that can be uploaded to an Amazon S3 bucket without any server-side runtime.
2. WHERE a build-time define sets the base href, THE Client SHALL write that value to the `<base href>` of `index.html`, and WHERE no define is set, THE Client SHALL use `/`.
3. WHEN a browser requests a deep-link path that has no matching file in the S3 bucket, THE Hosting SHALL return `/index.html` with HTTP 200, by CloudFront custom error responses that map HTTP 403 and HTTP 404 to `/index.html` with status 200, and THE README SHALL document this configuration.
4. WHERE the hash URL strategy is selected by a build-time define, THE Client SHALL route every screen through the URL fragment so that the Hosting needs no rewrite rule, and THE README SHALL document the define.
5. THE Deploy_Script SHALL upload Hashed_Assets with the header `Cache-Control: public, max-age=31536000, immutable`.
6. THE Deploy_Script SHALL upload the Entry_Files with the header `Cache-Control: no-cache, no-store, must-revalidate`.
7. THE Client SHALL be served only over HTTPS, and THE README SHALL document that the CloudFront distribution redirects HTTP to HTTPS and restricts S3 bucket access to the distribution (origin access control) with public access to the bucket blocked.
8. THE README SHALL document that the API Gateway CORS policy must allow the CloudFront_Origin with the methods and headers (`Authorization`, `Content-Type`) used by the routes in `api_gateway/routes.json`.
9. THE README SHALL document that each S3 bucket that receives presigned uploads (case media and sighting media) must allow the HTTP method PUT, the header `Content-Type`, and the CloudFront_Origin in its CORS configuration, and the Client SHALL NOT change any infrastructure.
10. THE Deploy_Script SHALL be a PowerShell script in `flutter_client/` that follows the conventions of the scripts in `install/` and runs, in order, `flutter build web --release` with the base href and configuration defines, `aws s3 sync` of the Build_Output to the bucket given by a parameter, the metadata upload of criteria 5 and 6, and a CloudFront invalidation of `/index.html`, `/flutter_service_worker.js`, `/flutter_bootstrap.js`, `/version.json`, and `/manifest.json`.
11. IF a Deploy_Script step fails, THEN THE Deploy_Script SHALL stop, print the failing step, and return a non-zero exit code.
12. THE README SHALL document a Content-Security-Policy that permits the origins of the API (`https://02hzhng6m8.execute-api.us-east-1.amazonaws.com`), Cognito (`https://cognito-idp.us-east-1.amazonaws.com`), the S3 presigned upload hosts, and the Tile_Provider hosts in `connect-src` and `img-src`, and that the policy accommodates the requirements of the Flutter web renderer.
13. THE Build_Output and the source files of the Client SHALL contain no secret, no AWS credential, no Cognito client secret, and no Tile_Provider API key.
14. THE Deploy_Script SHALL read the bucket name, the CloudFront distribution identifier, the AWS region, and the base href from parameters or from a configuration file with an example in the repository, and SHALL commit no real account values.
15. WHEN the Deploy_Script finishes successfully, THE Deploy_Script SHALL print the CloudFront_Origin URL of the deployed Client.
