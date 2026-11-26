# Requirements Document

## Introduction

The Home_Page of the Client (the Portal at `/`, `PortalPage`) shows the missing persons through a limit selector (`portal-limit`), a refresh button (`portal-refresh`), a pull-to-refresh gesture, a rotating single-card `PortalCarousel`, and a grid of `PortalCaseCard` widgets. The Visitor must choose how many results to see and must refresh by hand.

This feature replaces that view with a Carousel_View built on the Flutter `CarouselView` widget, with smooth animation configured through `itemExtent` and `shrinkExtent`. The Home_Page loads and shows every active case automatically, newest first, in descending order of registration. The limit selector and the refresh controls are removed. A Visitor opens the detail of a case by selecting its Carousel_Item.

### Scope assumptions

- The "home page" is the Portal at `/` (`RouteKind.portal`, `lib/features/portal/presentation/portal_page.dart`). The authenticated `HomeScreen` (`RouteKind.home`) is not changed.
- "Active cases" are the cases that `GET /public/cases` returns: status `ACTIVO` or `EN_INVESTIGACION`.
- **Ordering:** `GET /public/cases` orders by distance when `lat` and `lon` are sent, and by `createdAt` descending when they are not. To get the newest case first, the Home_Page requests the list without a location. The Home_Page no longer asks for the browser location, and distances are no longer shown on the Home_Page.
- **Volume:** `GET /public/cases` accepts `limit` from 1 to 50 and has no pagination. "All active cases" therefore means up to 50 cases, requested with `limit=50`. If the product needs more than 50 active cases on the Home_Page, the API needs pagination, which is outside this feature.
- The case detail keeps using the route `/cases/public/:id` and the existing `PortalCaseDetailPage`. That page reads the case from the list held by `PortalBloc`, so the Portal state must keep the loaded list.
- The unauthenticated Visitor keeps the login and register buttons and the Guide_Link on the Home_Page.
- Texts exist in `app_es.arb` and `app_en.arb`. The title `portalTitle` currently reads "Missing persons near you" and must stop referring to proximity.

## Glossary

- **Client**: The Flutter web application `belen_star` in `flutter_client`.
- **Home_Page**: The public landing screen at `/`, implemented by `PortalPage`.
- **Portal_Bloc**: The `PortalBloc` that loads the public case list for the Home_Page and the public case detail.
- **Public_Cases_API**: The endpoint `GET /public/cases`, which returns active cases with `limit` from 1 to 50.
- **Active_Case**: A case with status `ACTIVO` or `EN_INVESTIGACION` returned by the Public_Cases_API.
- **Carousel_View**: The Home_Page section built with the Flutter `CarouselView` widget that lists the Active_Cases.
- **Carousel_Item**: One Active_Case shown inside the Carousel_View, with photo, full name, and key facts.
- **Item_Extent**: The `itemExtent` property of the Carousel_View, the main-axis size of each Carousel_Item.
- **Shrink_Extent**: The `shrinkExtent` property of the Carousel_View, the minimum main-axis size a Carousel_Item shrinks to when it scrolls toward the edge.
- **Visitor**: A person using the Client with or without a Session.
- **Case_Detail**: The public detail screen of a case at `/cases/public/:id`.
- **Localization_Files**: `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`.

## Requirements

### Requirement 1: Carousel_View on the Home_Page

**User Story:** As a Visitor, I want the missing persons shown in a smooth carousel, so that I can browse the cases by swiping or scrolling.

#### Acceptance Criteria

1. THE Home_Page SHALL show the Active_Cases in a Carousel_View built with the Flutter `CarouselView` widget.
2. THE Carousel_View SHALL set the Item_Extent to a fixed positive value.
3. THE Carousel_View SHALL set the Shrink_Extent to a positive value smaller than the Item_Extent.
4. WHEN a Visitor scrolls the Carousel_View, THE Carousel_View SHALL animate the size of the Carousel_Items between the Item_Extent and the Shrink_Extent.
5. THE Carousel_View SHALL scroll horizontally.
6. WHEN a Visitor uses a pointer device on the web, THE Carousel_View SHALL scroll with mouse drag and with the horizontal scroll wheel.
7. THE Home_Page SHALL show the Carousel_View in place of the previous rotating single-card carousel and the previous grid of case cards.

### Requirement 2: Carousel_Item content

**User Story:** As a Visitor, I want each carousel item to show the person's photo and main facts, so that I can recognize a case at a glance.

#### Acceptance Criteria

1. THE Carousel_Item SHALL show the photo of the Active_Case.
2. WHERE an Active_Case has no photo or the photo fails to load, THE Carousel_Item SHALL show the localized no-photo placeholder.
3. THE Carousel_Item SHALL show the full name of the Active_Case.
4. WHERE an Active_Case has an age, THE Carousel_Item SHALL show the age.
5. WHERE an Active_Case has a last seen date, THE Carousel_Item SHALL show the last seen date in the local time of the Visitor.
6. WHERE an Active_Case has a last seen address, THE Carousel_Item SHALL show the last seen address.
7. THE Carousel_Item SHALL show the status of the Active_Case with the localized status label.
8. WHILE the Carousel_Item is shrunk toward the Shrink_Extent, THE Carousel_Item SHALL keep its content free of overflow errors.

### Requirement 3: Automatic loading of all Active_Cases

**User Story:** As a Visitor, I want every active case shown without choosing anything, so that I see all the missing persons as soon as I open the app.

#### Acceptance Criteria

1. WHEN the Home_Page opens, THE Portal_Bloc SHALL request the Active_Cases from the Public_Cases_API with `limit` set to 50.
2. WHEN the Home_Page opens, THE Portal_Bloc SHALL request the Active_Cases without the `lat` and `lon` parameters.
3. THE Home_Page SHALL NOT request the browser location of the Visitor.
4. WHILE the Portal_Bloc loads the Active_Cases, THE Home_Page SHALL show a loading skeleton in place of the Carousel_View.
5. WHEN the Public_Cases_API returns at least one Active_Case, THE Home_Page SHALL show every returned Active_Case as a Carousel_Item.
6. WHEN the Public_Cases_API returns no Active_Case, THE Home_Page SHALL show the localized empty message.
7. IF the Public_Cases_API request fails, THEN THE Home_Page SHALL show the failure message and a retry button.
8. WHEN a Visitor selects the retry button, THE Portal_Bloc SHALL request the Active_Cases again.

### Requirement 4: Newest-first ordering

**User Story:** As a Visitor, I want the most recent case first, so that I see the newest reports before older ones.

#### Acceptance Criteria

1. THE Carousel_View SHALL list the Carousel_Items in the order in which the Public_Cases_API returns the Active_Cases.
2. THE Public_Cases_API SHALL return the Active_Cases in descending order of registration date when the request has no `lat` and `lon`.
3. WHEN the Carousel_View first appears with at least one Carousel_Item, THE Carousel_View SHALL show the first Carousel_Item, which is the most recently registered Active_Case, at the start position.
4. FOR ALL lists of Active_Cases returned by the Public_Cases_API, the position of each Active_Case in the Carousel_View SHALL equal its position in the returned list (order-preservation property).

### Requirement 5: Removal of the limit selector and the refresh controls

**User Story:** As a Visitor, I want the list to appear without extra controls, so that the home page stays simple.

#### Acceptance Criteria

1. THE Home_Page SHALL NOT show the results limit selector (`portal-limit`) or its label.
2. THE Home_Page SHALL NOT show the refresh button (`portal-refresh`).
3. THE Home_Page SHALL NOT offer the pull-to-refresh gesture.
4. THE Portal_Bloc SHALL NOT expose a user event that changes the limit of the Home_Page list.
5. THE Localization_Files SHALL NOT keep the localized text `portalLimitLabel` once no screen uses it.
6. THE Home_Page SHALL keep the retry button of the failure state, which is not a refresh control for the loaded list.

### Requirement 6: Navigation to the Case_Detail

**User Story:** As a Visitor, I want to select a carousel item to see the case, so that I can read the details and report a sighting.

#### Acceptance Criteria

1. WHEN a Visitor selects a Carousel_Item, THE Client SHALL navigate to the Case_Detail path `/cases/public/{caseId}` of the selected Active_Case.
2. WHEN the Case_Detail opens after a selection from the Carousel_View, THE Case_Detail SHALL show the selected Active_Case without a second request to the Public_Cases_API.
3. WHEN a Visitor opens the Case_Detail path directly and the Portal_Bloc holds no list, THE Portal_Bloc SHALL request the Active_Cases and THE Case_Detail SHALL show the case when the list contains it.
4. IF the requested case is not in the loaded list, THEN THE Case_Detail SHALL show the localized not-available message and a link back to the Home_Page.
5. THE Case_Detail SHALL keep the "Report a sighting" action and the back link of the existing screen.

### Requirement 7: Home_Page header and texts

**User Story:** As a Visitor, I want a clear title and the existing entry points, so that I understand the page and can still sign in or read the guide.

#### Acceptance Criteria

1. THE Home_Page SHALL show a localized title that does not refer to proximity.
2. THE Localization_Files SHALL define the new title and every new text in both Spanish and English.
3. WHILE a Visitor has no Session, THE Home_Page SHALL show the login button and the register button.
4. WHILE a Visitor has a Session, THE Home_Page SHALL hide the login button and the register button.
5. THE Home_Page SHALL show the Guide_Link to the page `/info/guide`.
6. THE Home_Page SHALL NOT show the "distances are not shown" note.
7. THE Localization_Files SHALL define the text `infoHowItWorksPortalBody` so that it describes the new ordering: newest registered case first, without distance.

### Requirement 8: Accessibility and motion

**User Story:** As a Visitor who uses assistive technology or prefers reduced motion, I want the carousel to remain usable, so that I can open any case.

#### Acceptance Criteria

1. THE Carousel_View SHALL expose the localized label `portalCarouselLabel` as a semantic container label.
2. THE Carousel_Item SHALL expose the full name of the Active_Case as its semantic label and SHALL be reachable by keyboard focus.
3. WHEN a Visitor activates a focused Carousel_Item with the Enter key or the Space key, THE Client SHALL navigate to the Case_Detail of that Active_Case.
4. WHERE the Visitor prefers reduced motion, THE Carousel_View SHALL scroll without animated size transitions between the Item_Extent and the Shrink_Extent.
5. THE Carousel_View SHALL NOT advance automatically without user input.

### Requirement 9: Responsive layout

**User Story:** As a Visitor on any device, I want the carousel to fit my screen, so that I can read each case on a phone, a tablet, or a desktop.

#### Acceptance Criteria

1. WHILE the viewport width is below 600 logical pixels, THE Carousel_View SHALL use an Item_Extent that lets one Carousel_Item and part of the next Carousel_Item show at the same time.
2. WHILE the viewport width is 600 logical pixels or more, THE Carousel_View SHALL show at least two Carousel_Items at the same time.
3. THE Carousel_View SHALL have a fixed height that shows the photo, the full name, and the facts of a Carousel_Item without overflow at text scale factors from 1.0 to 1.5.
4. WHEN the viewport is resized, THE Carousel_View SHALL rebuild without a layout error.

### Requirement 10: Test coverage updates

**User Story:** As a developer, I want the tests to match the new view, so that the change stays verified.

#### Acceptance Criteria

1. THE Client test suite SHALL remove or replace the tests that assert the limit selector, the refresh button, pull-to-refresh, the rotating `PortalCarousel`, and the case card grid.
2. THE Client test suite SHALL include a widget test that the Home_Page renders a `CarouselView` with one Carousel_Item per returned Active_Case.
3. THE Client test suite SHALL include a widget test that selecting a Carousel_Item navigates to `/cases/public/{caseId}`.
4. THE Client test suite SHALL include a test that the Portal_Bloc calls the Public_Cases_API with `limit` 50 and without `lat` and `lon`.
5. THE Client test suite SHALL include a property-based test for Requirement 4.4 that generates lists of cases and asserts that the order shown equals the order returned.
6. THE Client test suite SHALL include widget tests for the loading, empty, and failure states of the Home_Page.
