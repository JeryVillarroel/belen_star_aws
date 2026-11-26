# Requirements Document

## Introduction

The authenticated Home of the Flutter client currently shows one line of text per Profile_Group. This feature replaces that text with a profile-aware carousel of cases, reusing the Portal carousel built in the specs `missing-persons-carousel-home` and `portal-country-filter-autoplay` (Material 3 carousel, complete photo with `BoxFit.contain` and fixed width, auto-advance every 5 seconds, pause on hover, focus, drag and reduced motion).

The Home shows a different set of cases and different actions depending on the viewer:

- Denunciante: own cases in any status, a status label per card, and a "New case" button when the viewer may create a case.
- Administrador and Policia: all cases, status filter chips (Activo and En investigacion selected by default) and a likely-match sightings indicator per card.
- Reportador: active and in-investigation cases, with a direct "Report a sighting" action per card.

Every profile also gets a visible scope switch on the Home carousel with two options: "Default view" (the per-profile view above) and "All cases". For staff and Reportador, "All cases" shows every case in every status that the server returns. For a Denunciante, "All cases" shows the public active cases from the public endpoint, read-only and without any non-public data.

The server (`GET /cases`) is authoritative for which cases a viewer can read. Two backend gaps are closed: each list item gains a presigned `mainPhotoUrl`, and each list item gains a sighting summary used by the likely-match indicator. The Portal country combo does not apply to the Home.

## Glossary

- **Client**: The Flutter application in `flutter_client/`.
- **Home**: The authenticated screen at route `AppRoute.home` (`HomeScreen`), reached through `NavEntry.home`.
- **Home_Bloc**: The Client bloc that loads and holds the cases shown on the Home.
- **Home_Carousel**: The carousel of cases on the Home, built on the shared carousel widget extracted from the Portal carousel.
- **Shared_Carousel**: The reusable carousel widget (auto-advance, pause rules, fixed photo width, complete photo) used by both the Portal and the Home.
- **Home_Card**: One item of the Home_Carousel.
- **Cases_API**: The `cases` Lambda, route `GET /cases` in `lambdas/cases/index.js`.
- **Profile_Group**: One of Administrador, Policia, Denunciante, Reportador, as defined in `lib/core/domain/profile_group.dart`.
- **Viewer**: The signed-in user as defined in `profile_group.dart` (sub, groups, whatsappVerified).
- **Home_Mode**: The single mode derived from the Viewer groups: `staff`, `reporter`, `complainant`, or `none`.
- **Staff_Mode**: Home_Mode for a Viewer in Administrador or Policia.
- **Reporter_Mode**: Home_Mode for a Viewer in Reportador and not in Administrador or Policia.
- **Complainant_Mode**: Home_Mode for a Viewer in Denunciante and not in Administrador, Policia or Reportador.
- **Case_Status**: One of `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, `CERRADO`.
- **Status_Chip**: A selectable filter chip for one Case_Status in Staff_Mode.
- **Default_Status_Set**: The Case_Status values `ACTIVO` and `EN_INVESTIGACION`.
- **Main_Photo_URL**: The presigned `mainPhotoUrl` returned for a case, or null when the case has no main photo.
- **Sighting_Summary**: The per-case fields `sightingCount` (integer) and `likelyMatchCount` (integer) returned by Cases_API for each list item.
- **Likely_Match_Indicator**: The badge on a Home_Card in Staff_Mode showing that the case has at least one sighting with `likelyMatch` true.
- **Sightings_Index**: The DynamoDB global secondary index `caseId-createdAt-index` of the sightings table.
- **Sighting_Scan_Bound**: The maximum number of most recent sightings read per case to compute the Sighting_Summary (value 20).
- **Report_Sighting_Route**: The route `AppRoute.sightingNew(caseId)` (`/cases/:id/sightings/new`).
- **Scope_Switch**: The labeled segmented button on the Home carousel that selects the Home_Scope.
- **Home_Scope**: One of `defaultView` (Default_View) or `allCases` (All_Cases_View). It is held in the Home_Bloc state and is not persisted.
- **Default_View**: The Home_Scope that shows the per-profile view of Requirements 2, 3 and 4.
- **All_Cases_View**: The Home_Scope that shows all cases as defined in Requirement 13.
- **Public_Cases_API**: The existing public route `GET /public/cases`, which returns only the public projection of active cases.
- **Public_Case_Detail_Route**: The route `/cases/public/{id}` (`AppRoute.publicCase`).
- **Home_Card_Item**: The common view model of a Home_Card, built either from a `CaseRecord` or from a `PublicCase`.
- **Card_Facts**: The text of a carousel card below the photo: full name, status, and the other case facts shown by the card.
- **Guide_Link**: The existing link from the Home to the information guide (`AppRoute.infoGuide`).
- **Sign_Out_Action**: The existing `sign-out` action of the Home app bar.

## Requirements

### Requirement 1: Home mode precedence

**User Story:** As a user who belongs to several groups, I want the Home to follow the same rule as the server, so that I see the cases I am allowed to read and no others.

#### Acceptance Criteria

1. WHEN the Viewer belongs to Administrador or Policia, THE Client SHALL select Staff_Mode regardless of the other groups of the Viewer.
2. WHEN the Viewer belongs to Reportador and to neither Administrador nor Policia, THE Client SHALL select Reporter_Mode.
3. WHEN the Viewer belongs to Denunciante and to none of Administrador, Policia and Reportador, THE Client SHALL select Complainant_Mode.
4. WHEN the Viewer belongs to no recognized Profile_Group, THE Client SHALL select the mode `none` and show the existing no-group message without requesting cases.
5. FOR ALL sets of Profile_Group values, THE Client SHALL select a Home_Mode that equals the first matching rule in the order staff, reporter, complainant, none.
6. FOR ALL sets of Profile_Group values, THE Client SHALL request all cases only when Cases_API grants all cases to the same set, that is when the set contains Administrador, Policia or Reportador.

### Requirement 2: Denunciante Home

**User Story:** As a Denunciante, I want to see my own cases in a carousel, so that I can follow them and open any of them quickly.

#### Acceptance Criteria

1. WHILE Home_Mode is Complainant_Mode and Home_Scope is Default_View, THE Home_Bloc SHALL request `GET /cases` without a `status` filter.
2. WHILE Home_Mode is Complainant_Mode and Home_Scope is Default_View, THE Home_Carousel SHALL show one Home_Card for each case returned, in the order returned by Cases_API.
3. WHILE Home_Mode is Complainant_Mode and Home_Scope is Default_View, THE Home_Card SHALL show the localized label of the Case_Status of the case.
4. WHEN the user taps a Home_Card, THE Client SHALL navigate to `AppRoute.caseDetail` of the case of that card.
5. WHERE `canCreateCase(viewer)` is true, THE Home SHALL show a "New case" button that navigates to `AppRoute.caseNew`.
6. WHEN `canCreateCase(viewer)` is false, THE Home SHALL show no "New case" button.

### Requirement 3: Administrador and Policia Home

**User Story:** As an Administrador or a Policia officer, I want to filter all cases by status and see which ones have likely sightings, so that I can prioritize follow-up.

#### Acceptance Criteria

1. WHILE Home_Mode is Staff_Mode and Home_Scope is Default_View, THE Home SHALL show one Status_Chip for each of Activo, En investigacion, Encontrado and Cerrado.
2. WHEN the Home opens in Staff_Mode, THE Home SHALL show the Status_Chip of each Default_Status_Set value as selected and the other Status_Chip values as not selected.
3. WHEN the user selects or deselects a Status_Chip, THE Home_Carousel SHALL show only cases whose Case_Status is among the selected Status_Chip values.
4. WHEN the user deselects the last selected Status_Chip, THE Home SHALL show the empty message of Staff_Mode and request no cases.
5. WHILE Home_Mode is Staff_Mode and Home_Scope is Default_View, THE Home_Bloc SHALL request one `GET /cases` call for each selected Case_Status with the `status` parameter set, and merge the results ordered by `createdAt` descending.
6. WHILE Home_Mode is Staff_Mode, WHEN a case has `likelyMatchCount` greater than zero, THE Home_Card SHALL show the Likely_Match_Indicator with the localized text "Likely match" and the count.
7. WHILE Home_Mode is Staff_Mode, WHEN a case has `likelyMatchCount` equal to zero, THE Home_Card SHALL show no Likely_Match_Indicator.
8. WHEN the user taps a Home_Card in Staff_Mode, THE Client SHALL navigate to `AppRoute.caseDetail` of the case of that card.

### Requirement 4: Reportador Home

**User Story:** As a Reportador, I want to see open cases and report a sighting directly from each card, so that I can report quickly.

#### Acceptance Criteria

1. WHILE Home_Mode is Reporter_Mode and Home_Scope is Default_View, THE Home_Bloc SHALL request `GET /cases` once for `ACTIVO` and once for `EN_INVESTIGACION`, and merge the results ordered by `createdAt` descending.
2. WHILE Home_Mode is Reporter_Mode and Home_Scope is Default_View, THE Home_Carousel SHALL show only cases whose Case_Status is `ACTIVO` or `EN_INVESTIGACION`.
3. WHILE Home_Mode is Reporter_Mode, THE Home_Card SHALL show a "Report a sighting" button.
4. WHEN the user activates the "Report a sighting" button of a Home_Card, THE Client SHALL navigate to the Report_Sighting_Route of the case of that card.
5. WHEN the user taps a Home_Card outside the "Report a sighting" button in Reporter_Mode, THE Client SHALL navigate to `AppRoute.caseDetail` of the case of that card.

### Requirement 5: No leakage of other users' cases to a Denunciante

**User Story:** As a Denunciante, I want that nobody else's cases are ever shown to me, so that the privacy of other families is protected.

#### Acceptance Criteria

1. THE Cases_API SHALL return only cases whose `ownerSub` equals the `sub` of the caller WHEN the caller belongs to neither Administrador, Policia nor Reportador.
2. WHILE Home_Mode is Complainant_Mode, THE Client SHALL send no request parameter that selects an owner, and SHALL send no request to a route other than `GET /cases` (Default_View) and the Public_Cases_API (All_Cases_View).
3. IF a response in Complainant_Mode and Default_View contains a case whose `ownerSub` differs from the `sub` of the Viewer, THEN THE Home_Bloc SHALL discard that case and not show it.
4. FOR ALL lists of cases returned to the Home_Bloc in Complainant_Mode and Default_View, THE Home_Carousel SHALL show only cases whose `ownerSub` equals the `sub` of the Viewer.
5. THE Cases_API SHALL apply the owner restriction on the server for every request, independently of any client parameter.
6. WHILE Home_Mode is Complainant_Mode and Home_Scope is All_Cases_View, THE Home_Carousel SHALL show only the public projection of cases returned by the Public_Cases_API and no other case data of other users.

### Requirement 6: Presigned main photo in the case list

**User Story:** As a Home user, I want each card to show the case photo, so that I can recognize the person.

#### Acceptance Criteria

1. WHEN a case in the `GET /cases` result has `media.mainPhotoKey`, THE Cases_API SHALL include in that list item the field `mainPhotoUrl` with a presigned GET URL for that key.
2. WHEN a case in the `GET /cases` result has no `media.mainPhotoKey`, THE Cases_API SHALL include in that list item the field `mainPhotoUrl` with the value null.
3. THE Cases_API SHALL generate `mainPhotoUrl` with the same presigning function and expiry as `GET /cases/{caseId}`.
4. IF presigning fails for one list item, THEN THE Cases_API SHALL return that item with `mainPhotoUrl` null and SHALL still return the other items with status 200.
5. THE Cases_API SHALL keep all other fields of each list item, the ordering and the `limit` and `status` semantics unchanged.
6. WHEN the Client receives a list item, THE Client SHALL parse `mainPhotoUrl` into the media information of the case.

### Requirement 7: Sighting summary in the case list

**User Story:** As an Administrador or a Policia officer, I want the list to tell me which cases have likely-match sightings, so that I do not open each case to find out.

#### Acceptance Criteria

1. WHEN the caller of `GET /cases` belongs to Administrador or Policia, THE Cases_API SHALL include in each list item the Sighting_Summary.
2. THE Cases_API SHALL compute `likelyMatchCount` as the number of sightings with `likelyMatch` true among the Sighting_Scan_Bound most recent sightings of the case read from the Sightings_Index.
3. THE Cases_API SHALL compute `sightingCount` as the number of sightings of the case read within the same Sighting_Scan_Bound.
4. WHEN the caller does not belong to Administrador or Policia, THE Cases_API SHALL omit the Sighting_Summary from the list items.
5. IF reading sightings fails for one case, THEN THE Cases_API SHALL return that item without the Sighting_Summary and SHALL still return the other items with status 200.
6. THE Cases_API SHALL read the sightings of the listed cases with one query per case, run in parallel, limited to the items of the response page.
7. THE Client SHALL treat a missing Sighting_Summary as no likely match.

### Requirement 8: Reuse of the Portal carousel

**User Story:** As a maintainer, I want one carousel implementation, so that Portal and Home behave the same and are fixed in one place.

#### Acceptance Criteria

1. THE Client SHALL provide the Shared_Carousel as a generic widget that receives the items, an item builder and a selection callback.
2. THE Portal carousel (`PortalCarouselView`) SHALL render through the Shared_Carousel with no change in its observable behavior.
3. THE Home_Carousel SHALL render through the Shared_Carousel.
4. THE Home_Carousel SHALL advance automatically every 5 seconds and loop to the first item after the last item.
5. WHILE the pointer hovers over the Home_Carousel, or focus is inside the Home_Carousel, or the user drags the Home_Carousel, or reduced motion is enabled, THE Home_Carousel SHALL not advance automatically.
6. THE Home_Card SHALL show the complete photo with `BoxFit.contain` in a box of fixed width, equal for every card.
7. WHEN a case has no Main_Photo_URL or the photo fails to load, THE Home_Card SHALL show the existing photo placeholder.
8. THE Home SHALL not show the Portal country combo and SHALL not send a `country` parameter.

### Requirement 9: Loading, empty and error states

**User Story:** As a user, I want clear feedback while the cases load or when something goes wrong, so that I know what is happening.

#### Acceptance Criteria

1. WHILE the Home_Bloc loads cases, THE Home SHALL show a skeleton placeholder with the size of the Home_Carousel.
2. WHEN the load succeeds with no cases in Complainant_Mode and Default_View, THE Home SHALL show the localized message "You have no cases yet".
3. WHEN the load succeeds with no cases in Staff_Mode and Default_View, THE Home SHALL show the localized message "No cases match the selected statuses".
4. WHEN the load succeeds with no cases in Reporter_Mode and Default_View, THE Home SHALL show the localized message "There are no open cases to report".
5. IF the load fails, THEN THE Home SHALL show a localized error message and a "Retry" button.
6. WHEN the user activates the "Retry" button, THE Home_Bloc SHALL repeat the load for the current Home_Mode and selected statuses.
7. IF the load of one status fails in a multi-request load, THEN THE Home_Bloc SHALL enter the failure state and SHALL not show a partial list.

### Requirement 10: Guide and sign-out access

**User Story:** As a user, I want the guide and sign-out options to remain on the Home, so that adding the carousel does not remove existing features.

#### Acceptance Criteria

1. THE Home SHALL show the Sign_Out_Action in the app bar for every Home_Mode.
2. WHEN the user activates the Sign_Out_Action, THE Client SHALL dispatch `SignedOut` and navigate to the Portal.
3. THE Home SHALL show the Guide_Link for every Home_Mode, including the mode `none`.
4. WHEN the user activates the Guide_Link, THE Client SHALL navigate to `AppRoute.infoGuide`.
5. THE Home SHALL show the description text of the Profile_Group of the Viewer above the Home_Carousel.

### Requirement 11: Localization and accessibility

**User Story:** As a Spanish or English speaker using assistive technology, I want the Home usable in my language and with keyboard and screen reader.

#### Acceptance Criteria

1. THE Client SHALL provide every new Home string in the Spanish and English ARB files with the same keys.
2. THE Home_Card SHALL expose a semantic label with the full name, the localized Case_Status and, in Staff_Mode when present, the likely-match count.
3. THE Home_Carousel SHALL expose a semantic container label that is localized.
4. THE Status_Chip, the "New case" button, the "Report a sighting" button and the "Retry" button SHALL be reachable and operable with the keyboard.
5. THE Status_Chip SHALL expose its selected state to assistive technology.
6. WHEN the Home is shown at a text scale of 2.0, THE Home_Card SHALL render without a layout overflow.

### Requirement 12: Verification

**User Story:** As a maintainer, I want automated tests for the new behavior, so that regressions are caught.

#### Acceptance Criteria

1. THE Client SHALL include bloc tests of the Home_Bloc for loading, success, empty, failure, retry, status selection and the ownership filter.
2. THE Client SHALL include one widget test for each Home_Mode, covering the visible controls, the card content and the navigation targets.
3. THE Client SHALL include a property test that, for any set of Profile_Group values, the selected Home_Mode follows the order staff, reporter, complainant, none.
4. THE Cases_API test suite SHALL include tests that every list item contains `mainPhotoUrl`, that the value is non-null exactly when `media.mainPhotoKey` is present, and that the Sighting_Summary is present only for Administrador and Policia.
5. THE Client SHALL keep the existing Portal carousel tests passing after the extraction of the Shared_Carousel.
6. THE Client SHALL include bloc tests of the Home_Bloc for the Scope_Switch in every Home_Mode, covering the request plan, the privacy filter and the failure state of the All_Cases_View.
7. THE Client SHALL include a widget test of the Scope_Switch and of the read-only public card of a Denunciante.
8. THE Client SHALL include property tests for the All_Cases_View request plan and for the mapping of a public case into a Home_Card_Item.

### Requirement 13: Scope switch to view all cases

**User Story:** As a user of any profile, I want a switch on the Home carousel to view all cases, so that I can browse every case I am allowed to see without leaving the Home.

#### Acceptance Criteria

1. THE Home SHALL show the Scope_Switch above the Home_Carousel for every Home_Mode except `none`, as a segmented button with the two options "Default view" and "All cases".
2. WHEN the Home opens, THE Home_Bloc SHALL set the Home_Scope to Default_View.
3. THE Home_Bloc SHALL keep the Home_Scope in its state and SHALL not persist it across sessions or restarts.
4. WHEN the user selects an option of the Scope_Switch, THE Home_Bloc SHALL set the Home_Scope to that option and reload the cases for the new Home_Scope.
5. WHILE Home_Mode is Staff_Mode and Home_Scope is All_Cases_View, THE Home_Bloc SHALL request `GET /cases` once for each of the four Case_Status values, merge the results ordered by `createdAt` descending, and apply no status restriction.
6. WHILE Home_Mode is Staff_Mode and Home_Scope is All_Cases_View, THE Home SHALL show all four Status_Chip values as selected.
7. WHILE Home_Mode is Reporter_Mode and Home_Scope is All_Cases_View, THE Home_Bloc SHALL request `GET /cases` once for each of the four Case_Status values, merge the results ordered by `createdAt` descending, and show every case returned in every status.
8. WHILE Home_Mode is Complainant_Mode and Home_Scope is All_Cases_View, THE Home_Bloc SHALL request the Public_Cases_API once with `limit` 50 and no `country` parameter, and SHALL send no request to `GET /cases`.
9. WHILE Home_Mode is Complainant_Mode and Home_Scope is All_Cases_View, THE Home_Carousel SHALL show only cases whose status is `ACTIVO` or `EN_INVESTIGACION`, in the order returned by the Public_Cases_API.
10. WHILE Home_Mode is Complainant_Mode and Home_Scope is All_Cases_View, WHEN the user taps a Home_Card, THE Client SHALL navigate to the Public_Case_Detail_Route of the case of that card.
11. WHILE Home_Mode is Complainant_Mode and Home_Scope is All_Cases_View, THE Home_Card SHALL show no owner-only action, no Likely_Match_Indicator, no contact data and no medical data.
12. WHEN the Home_Bloc maps a `PublicCase` into a Home_Card_Item, THE Home_Bloc SHALL copy only the case identifier, full name, status and photo URL, and mark the item as read-only and public.
13. WHEN the user returns the Scope_Switch to Default_View, THE Home_Bloc SHALL reload the Default_View of the current Home_Mode with the status selection kept in the state.
14. IF the load of the All_Cases_View fails in any request, THEN THE Home SHALL show the failure state with the "Retry" button and no partial list.
15. WHEN the load of the All_Cases_View succeeds with no cases, THE Home SHALL show the localized message "There are no cases to show".
16. THE Scope_Switch SHALL show its labels in Spanish and English from the ARB files, expose a semantic label and the selected state of each option, and be operable with the keyboard.
17. WHEN the user changes the Scope_Switch while a load is in progress, THE Home_Bloc SHALL apply only the result of the latest selection.

### Requirement 14: Carousel card fits its width and keeps the facts readable

**User Story:** As a user, I want the card photo to fit the card without distortion and the case facts to stay visible, so that I can read the case data at any screen width or text size.

#### Acceptance Criteria

1. THE Shared_Carousel card SHALL show the photo with `BoxFit.contain` so that the photo is inscribed in its box without distortion.
2. THE Shared_Carousel card SHALL set the height of the photo box to the smaller of the card photo width multiplied by 0.75 and `kPortalPhotoMaxHeight` (200 logical pixels).
3. THE Shared_Carousel SHALL preserve the behavior of criteria 1 and 2 for the Portal items (`PortalCarouselItem`) and for the Home_Card.
4. WHILE the viewport width is 1280 logical pixels, THE Card_Facts SHALL be visible and not covered by the photo within the fixed carousel height.
5. WHILE the text scale is 1.5, THE Card_Facts SHALL be visible and not covered by the photo within the fixed carousel height.
6. THE Client SHALL include a widget test that asserts the Card_Facts are visible and not overlapped by the photo at a viewport width of 1280 logical pixels, and another at a text scale of 1.5.
