# Requirements Document

## Introduction

This feature extends the Home_Page carousel delivered by the spec `missing-persons-carousel-home`. It adds four changes:

1. A Country_Filter combo box above the Carousel_View, with USA selected by default, that filters the public cases by country.
2. A new `country` field on every case (ISO 3166-1 alpha-2, for example `US`), stored by the Cases_Lambda, exposed by the public projection, accepted as an optional query parameter of `GET /public/cases`, and editable in the case form of the Client.
3. Auto_Advance of the Carousel_View: one item to the left every 5 seconds, with guardrails for hover, keyboard focus, dragging, and reduced motion.
4. Complete face photos in the Carousel_Item: `BoxFit.contain`, the same width for every item, over a neutral background.

The seeded USA test data (`seedTag` `test-data-usa-2026`) is also updated: texts in English and `country` set to `US`.

### Scope assumptions

- **Reverses a previous requirement.** Requirement 8.5 of `missing-persons-carousel-home` ("THE Carousel_View SHALL NOT advance automatically without user input") is intentionally replaced by Requirement 3 of this spec. Tests that assert "no auto-advance" must be updated.
- **Legacy cases.** A case stored without `country` is a Legacy_Case. When the Public_Cases_API receives a `country` parameter, it returns only the cases whose `country` equals that value, so a Legacy_Case never matches a specific country filter. When the request has no `country` parameter, the Public_Cases_API returns all Active_Cases as before, Legacy_Cases included. The Home_Page always sends `country`, so a Legacy_Case does not appear on the Home_Page until it receives a `country` value through an update.
- **Country list.** The Country_Filter and the case form offer a fixed list of country codes defined in the Client (at least `US`, and the countries already supported by the Info_Content_API). The Cases_Lambda accepts any code in the ISO 3166-1 alpha-2 format `^[A-Z]{2}$` and does not keep its own country list.
- **Zoom.** No zoom or other extra interaction is added to the Carousel_Item photo.
- **Deployment.** The Lambdas `cases` and `shared` must be redeployed. The seed and translation scripts need a valid AWS session, which is pending.
- **Unchanged.** The route `/cases/public/:id`, the authenticated `HomeScreen`, the Active_Case statuses, and the `limit=50` request without `lat` and `lon` remain as defined in `missing-persons-carousel-home`.

## Glossary

- **Client**: The Flutter web application `belen_star` in `flutter_client`.
- **Home_Page**: The public landing screen at `/`, implemented by `PortalPage`.
- **Portal_Bloc**: The `PortalBloc` that loads the public case list for the Home_Page.
- **Public_Cases_API**: The endpoint `GET /public/cases`, served by the Cases_Lambda.
- **Cases_Lambda**: The Lambda function `cases` in `lambdas/cases`.
- **Shared_Validation**: The module `lambdas/shared/validate.js`, including `validateCase`.
- **Public_Projection**: The function `publicProjection` in `lambdas/shared/geo.js`.
- **Active_Case**: A case with status `ACTIVO` or `EN_INVESTIGACION` returned by the Public_Cases_API.
- **Legacy_Case**: A stored case that has no `country` field.
- **Country_Code**: An uppercase ISO 3166-1 alpha-2 code matching `^[A-Z]{2}$`, for example `US`.
- **Selected_Country**: The Country_Code currently chosen in the Country_Filter. Its default is `US`.
- **Country_Filter**: The combo box above the Carousel_View that sets the Selected_Country.
- **Carousel_View**: The `CarouselView` section of the Home_Page that lists the Active_Cases.
- **Carousel_Item**: One Active_Case shown in the Carousel_View.
- **Auto_Advance**: The automatic movement of the Carousel_View by one Carousel_Item to the left.
- **Auto_Advance_Interval**: 5 seconds.
- **Auto_Advance_Timer**: The periodic timer of the Carousel_View that triggers the Auto_Advance.
- **Item_Photo**: The photo of the person inside a Carousel_Item.
- **Case_Form**: The Client screen used to create and edit a case.
- **Seed_Data**: The 5 test cases with `seedTag` `test-data-usa-2026` and their 16 sightings.
- **Seed_Scripts**: `aux_files/tools/seed-test-cases.js` and `aux_files/tools/translate-test-cases-en.js`.
- **Localization_Files**: `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`.
- **Visitor**: A person using the Client with or without a Session.

## Requirements

### Requirement 1: Country field on cases (backend)

**User Story:** As a case owner, I want each case to carry its country, so that the portal can show cases by country.

#### Acceptance Criteria

1. THE Shared_Validation SHALL accept an optional `country` field in a case payload.
2. WHEN a case payload contains a `country` that is a Country_Code, THE Cases_Lambda SHALL store the value on the case.
3. IF a case payload contains a `country` that is not a Country_Code, THEN THE Shared_Validation SHALL reject the payload with a validation error that names the field `country`.
4. WHEN a case payload has no `country`, THE Cases_Lambda SHALL create the case without a `country` field, as before this feature.
5. WHEN an update payload contains a valid `country`, THE Cases_Lambda SHALL replace the stored `country` of the case.
6. WHEN an update payload has no `country`, THE Cases_Lambda SHALL keep the stored `country` of the case unchanged.
7. THE Public_Projection SHALL include `country` in each public item when the case has a `country`.
8. WHERE a case has no `country`, THE Public_Projection SHALL omit the field `country` from the public item.
9. THE Public_Projection SHALL continue to omit complainant contact data, medical notes, and the official case number.
10. FOR ALL valid case payloads that contain a Country_Code, storing the case and then reading it through the Public_Projection SHALL return the same Country_Code (round-trip property).

### Requirement 2: Country filter on `GET /public/cases`

**User Story:** As a Visitor, I want the public list to be filtered by country, so that I see only the cases of the country I choose.

#### Acceptance Criteria

1. THE Public_Cases_API SHALL accept an optional query parameter `country`.
2. WHEN the request contains `country` with a Country_Code, THE Public_Cases_API SHALL return only the Active_Cases whose stored `country` equals that Country_Code.
3. WHEN the request contains `country` in lowercase letters and the value becomes a Country_Code when converted to uppercase, THE Public_Cases_API SHALL treat the value as the uppercase Country_Code.
4. IF the request contains a `country` that is not a Country_Code after the conversion in criterion 3, THEN THE Public_Cases_API SHALL respond with status 400 and a validation error that names the parameter `country`.
5. WHEN the request has no `country`, THE Public_Cases_API SHALL return all Active_Cases, including Legacy_Cases.
6. WHEN the request contains `country`, THE Public_Cases_API SHALL exclude every Legacy_Case from the response.
7. WHEN the request contains `country` together with `limit`, THE Public_Cases_API SHALL apply the country filter before the `limit`.
8. THE Public_Cases_API SHALL keep the ordering rules of `missing-persons-carousel-home`: descending `createdAt` without `lat` and `lon`, and ascending distance with them.
9. FOR ALL sets of stored cases and all Country_Codes, every item that the Public_Cases_API returns for `country=X` SHALL have `country` equal to X and a status of `ACTIVO` or `EN_INVESTIGACION` (filter invariant).
10. FOR ALL sets of stored cases and all Country_Codes, the number of items returned for `country=X` SHALL be less than or equal to the number returned without `country` (metamorphic property).
11. THE file `api_gateway/routes.json` SHALL describe the optional `country` query parameter of `GET /public/cases`.

### Requirement 3: Auto_Advance of the Carousel_View

**User Story:** As a Visitor, I want the carousel to move by itself, so that I can see more cases without interacting.

#### Acceptance Criteria

1. WHILE the Carousel_View shows two or more Carousel_Items and no pause condition applies, THE Carousel_View SHALL advance one Carousel_Item to the left every Auto_Advance_Interval.
2. WHEN the Carousel_View is at the last Carousel_Item and the Auto_Advance_Interval elapses, THE Carousel_View SHALL move back to the first Carousel_Item.
3. WHILE the mouse pointer is over the Carousel_View, THE Carousel_View SHALL pause the Auto_Advance.
4. WHILE keyboard focus is on the Carousel_View or on any Carousel_Item, THE Carousel_View SHALL pause the Auto_Advance.
5. WHILE a Visitor is dragging the Carousel_View, THE Carousel_View SHALL pause the Auto_Advance.
6. WHEN every pause condition ends, THE Carousel_View SHALL restart a full Auto_Advance_Interval before the next advance.
7. WHERE the Visitor prefers reduced motion (`reduceMotion` is true), THE Carousel_View SHALL NOT advance automatically.
8. WHILE the Carousel_View shows fewer than two Carousel_Items, THE Carousel_View SHALL NOT advance automatically.
9. WHEN the Selected_Country changes and the list reloads, THE Carousel_View SHALL return to the first Carousel_Item and restart the Auto_Advance_Interval.
10. WHEN the Carousel_View is disposed, THE Carousel_View SHALL cancel the Auto_Advance_Timer.
11. THE Carousel_View SHALL keep the manual scroll by mouse drag, scroll wheel, touch, and keyboard.
12. WHERE `reduceMotion` is false, THE Carousel_View SHALL animate each Auto_Advance with a scroll animation shorter than the Auto_Advance_Interval.
13. FOR ALL item counts of two or more and all numbers of elapsed intervals N with no pause condition, the index of the first visible Carousel_Item SHALL equal N modulo the item count (timing and loop property).

### Requirement 4: Country_Filter on the Home_Page

**User Story:** As a Visitor, I want to choose a country above the carousel, so that I see the missing persons of that country.

#### Acceptance Criteria

1. THE Home_Page SHALL show the Country_Filter above the Carousel_View.
2. WHEN the Home_Page opens, THE Country_Filter SHALL show `US` as the Selected_Country.
3. WHEN the Home_Page opens, THE Portal_Bloc SHALL request the Active_Cases with `country` set to `US`, `limit` set to 50, and without `lat` and `lon`.
4. WHEN a Visitor selects a country in the Country_Filter, THE Portal_Bloc SHALL receive a country-selection event and request the Active_Cases with `country` set to the selected Country_Code.
5. THE Portal_Bloc state SHALL hold the Selected_Country.
6. WHEN a Visitor selects the Selected_Country again, THE Portal_Bloc SHALL NOT send a new request to the Public_Cases_API.
7. WHILE the Portal_Bloc loads the Active_Cases after a country change, THE Home_Page SHALL show the loading skeleton in place of the Carousel_View and SHALL keep the Country_Filter visible and enabled.
8. WHEN the Public_Cases_API returns no Active_Case for the Selected_Country, THE Home_Page SHALL show the localized empty message that names the Selected_Country.
9. IF the Public_Cases_API request fails, THEN THE Home_Page SHALL show the failure message and a retry button, and THE retry button SHALL request the Active_Cases for the Selected_Country.
10. WHEN a response arrives for a country that is no longer the Selected_Country, THE Portal_Bloc SHALL discard that response.
11. WHEN the Case_Detail opens from the Carousel_View, THE Case_Detail SHALL find the case in the list held for the Selected_Country.
12. WHEN a Visitor opens the Case_Detail path directly and the Portal_Bloc holds no list, THE Portal_Bloc SHALL request the Active_Cases for the default `US`, and THE Case_Detail SHALL show the case when the list contains it.
13. FOR ALL lists of cases with mixed Country_Codes, the Carousel_Items shown for the Selected_Country X SHALL be exactly the cases of the list whose `country` equals X, in the original order (Client filter property).

### Requirement 5: Country field in the Case_Form

**User Story:** As a case owner, I want to choose the country when I create or edit a case, so that the case appears under the right country on the Home_Page.

#### Acceptance Criteria

1. THE Case_Form SHALL show a country combo box.
2. WHEN a Visitor opens the Case_Form to create a case, THE country combo box SHALL show `US` as its value.
3. WHEN a Visitor opens the Case_Form to edit a case that has a `country`, THE country combo box SHALL show that Country_Code.
4. WHEN a Visitor opens the Case_Form to edit a Legacy_Case, THE country combo box SHALL show `US` and THE Case_Form SHALL send `country` with the next save.
5. WHEN a Visitor saves the Case_Form, THE Client SHALL send the selected Country_Code in the field `country` of the request payload.
6. THE country combo box SHALL offer the same country list as the Country_Filter.
7. FOR ALL Country_Codes in the country list, the case payload built by the Client SHALL pass Shared_Validation (round-trip property between the Client list and the validator).

### Requirement 6: Carousel photo presentation

**User Story:** As a Visitor, I want to see the complete face photo, so that I can recognize the person without a cropped image.

#### Acceptance Criteria

1. THE Carousel_Item SHALL draw the Item_Photo with `BoxFit.contain`, so that the complete image is visible.
2. THE Carousel_Item SHALL draw the Item_Photo with the same width for every Carousel_Item.
3. THE Carousel_Item SHALL keep the aspect ratio of the Item_Photo undistorted.
4. THE Carousel_Item SHALL draw the Item_Photo over a neutral background color that fills the photo area.
5. THE neutral background SHALL keep a text contrast ratio of at least 4.5:1 for any text drawn over it, in both the light and the dark theme.
6. WHERE an Active_Case has no photo or the photo fails to load, THE Carousel_Item SHALL show the localized no-photo placeholder on the same neutral background.
7. THE Carousel_Item SHALL NOT offer a zoom or any other extra interaction on the Item_Photo.
8. WHILE the Carousel_Item is shrunk toward the Shrink_Extent, THE Carousel_Item SHALL keep its content free of overflow errors.

### Requirement 7: Backward compatibility

**User Story:** As an operator, I want existing clients and stored cases to keep working, so that the release does not break current data.

#### Acceptance Criteria

1. WHEN a client sends a case payload without `country`, THE Cases_Lambda SHALL process the payload with the same result as before this feature.
2. WHEN a client calls the Public_Cases_API without `country`, THE Public_Cases_API SHALL return the same Active_Cases and the same order as before this feature.
3. WHEN the Client parses a public item without `country`, THE Client SHALL parse the item without error and keep the `country` value empty.
4. THE database table definition of the cases table in `database/` SHALL NOT require a new attribute, a new key, or a new index for `country`.
5. IF filtering by `country` needs more than a scan-time filter on the existing access pattern, THEN THE design SHALL document the access pattern and THE database JSON SHALL describe any added index.
6. THE Client SHALL ignore an unknown `country` code in a public item without error.
7. THE Client SHALL show a Country_Code that is not in its list by name equal to the code itself.

### Requirement 8: Seeded test data in English with country

**User Story:** As a developer, I want the test cases to be in English and to carry `country: "US"`, so that the demo matches the default Country_Filter.

#### Acceptance Criteria

1. THE Seed_Data SHALL contain texts in English: person descriptions, clothing, marks, addresses, and sighting descriptions.
2. THE translation script `translate-test-cases-en.js` SHALL update the 5 Seed_Data cases and their 16 sightings to English through DynamoDB UPDATE operations.
3. THE translation script SHALL set `country` to `US` on each of the 5 Seed_Data cases through an UPDATE operation.
4. THE seed script `seed-test-cases.js` SHALL create new Seed_Data cases with English texts and `country` set to `US`.
5. WHEN the translation script runs a second time, THE translation script SHALL leave the Seed_Data unchanged (idempotence property).
6. THE translation script SHALL update only the items whose `seedTag` is `test-data-usa-2026`.
7. WHEN the translation script cannot match an item, THE translation script SHALL log the skipped item and continue.
8. WHEN the Home_Page opens with the default `US` filter after the translation script has run, THE Carousel_View SHALL show the 5 Seed_Data cases.
9. FOR ALL Seed_Data cases, the stored `country` SHALL be a Country_Code equal to `US` after the translation script has run.

### Requirement 9: Accessibility

**User Story:** As a Visitor who uses a keyboard or a screen reader, I want to operate the country filter and the moving carousel, so that I can use the Home_Page without a mouse.

#### Acceptance Criteria

1. THE Country_Filter SHALL expose the localized label `portalCountryLabel` as its visible label and as its semantic label.
2. WHEN a Visitor focuses the Country_Filter and presses Enter, Space, or an arrow key, THE Country_Filter SHALL open its list of countries.
3. WHEN a Visitor moves through the list with the arrow keys and presses Enter, THE Country_Filter SHALL select the highlighted country.
4. THE Country_Filter SHALL be reachable by keyboard focus in the page order before the Carousel_View.
5. THE Country_Filter SHALL show a visible focus indicator.
6. WHEN the Selected_Country changes, THE Home_Page SHALL announce the number of shown cases to assistive technology through a polite live region.
7. WHILE keyboard focus is inside the Carousel_View, THE Carousel_View SHALL keep the Auto_Advance paused, so that the focused Carousel_Item does not move away.
8. WHERE the Visitor prefers reduced motion, THE Carousel_View SHALL keep all Carousel_Items reachable by manual scroll and keyboard.
9. THE Carousel_View SHALL keep the semantic label `portalCarouselLabel` and the Carousel_Item semantic labels defined by `missing-persons-carousel-home`.

### Requirement 10: Localization

**User Story:** As a Spanish-speaking or English-speaking Visitor, I want the country texts in my language, so that I can understand the filter.

#### Acceptance Criteria

1. THE Localization_Files SHALL define `portalCountryLabel` in Spanish and in English.
2. THE Localization_Files SHALL define the localized name of every country in the country list in Spanish and in English.
3. THE Localization_Files SHALL define the empty message for a Selected_Country in Spanish and in English, with the country name as a parameter.
4. THE Localization_Files SHALL define the live-region announcement of the number of shown cases in Spanish and in English.
5. THE Localization_Files SHALL define the label of the country combo box of the Case_Form in Spanish and in English.
6. WHEN the Visitor changes the app language, THE Country_Filter SHALL show the country names in the new language and SHALL keep the Selected_Country.
7. THE Client SHALL contain no hardcoded user-facing country text outside the Localization_Files.
8. FOR ALL keys that this feature adds, the Spanish and English files SHALL contain the same set of keys with the same placeholders (parity property).

### Requirement 11: Test coverage

**User Story:** As a developer, I want automated tests for the new behavior, so that the change stays verified.

#### Acceptance Criteria

1. THE Backend test suite SHALL include a property-based test for Requirement 2.9 and 2.10 that generates sets of cases with mixed or missing `country` values and asserts the filter invariant and the metamorphic relation.
2. THE Backend test suite SHALL include a property-based test for Requirement 1.10 that asserts the Country_Code round trip through storage and the Public_Projection.
3. THE Backend test suite SHALL include unit tests for the validation of `country` in `validateCase` and in the `country` query parameter, with valid, lowercase, empty, too long, numeric, and non-string values.
4. THE Client test suite SHALL include a property-based test for Requirement 4.13 that generates lists of cases with mixed Country_Codes and asserts the filtered result and its order.
5. THE Client test suite SHALL include a property-based test for Requirement 3.13 that uses fake async (`FakeAsync` or `tester.pump` with durations) to assert the first visible index after N intervals, including the loop to the first item.
6. THE Client test suite SHALL include widget tests with fake async for each Auto_Advance guardrail: pause on hover, pause on keyboard focus, pause while dragging, no advance with `reduceMotion`, restart after the pause, and no pending timer after dispose.
7. THE Client test suite SHALL update or remove every existing test that asserts that the Carousel_View does not advance automatically.
8. THE Client test suite SHALL include Portal_Bloc tests for the default `US` request, the country-change request, the repeated-selection no-op, the discard of a stale response, and the loading, empty, and error states.
9. THE Client test suite SHALL include widget tests for the Country_Filter label, default value, keyboard operation, and change of language.
10. THE Client test suite SHALL include widget tests that the Item_Photo uses `BoxFit.contain` over a neutral background, and that every Carousel_Item has the same photo width.
11. THE Client test suite SHALL include a widget test that the Case_Form shows `US` by default and sends `country` in the payload.
12. THE property-based tests SHALL run at least 100 iterations each.
13. THE Seed_Scripts SHALL include a dry-run option or a pure mapping function that a test can use to assert the idempotence in Requirement 8.5 without AWS access.

### Requirement 12: Deployment

**User Story:** As an operator, I want the backend changes to reach the deployed API, so that the Client filter works against the real service.

#### Acceptance Criteria

1. THE release SHALL redeploy the Lambda `cases` and the shared layer or shared code that contains `validate.js` and `geo.js`.
2. THE Client release SHALL ship after the Lambda redeploy, so that the Public_Cases_API accepts `country` before the Client sends it.
3. IF the Public_Cases_API does not yet support `country`, THEN THE Client SHALL still show the returned Active_Cases after applying the Client filter of Requirement 4.13 as a fallback.
