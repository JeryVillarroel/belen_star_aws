# Requirements Document

## Introduction

The follow-up screen (`/cases/:id/follow-up`, `CaseFollowUpScreen`) shows the Case_Map and the Sighting_List of a case through `CaseMapSection`. Today, selecting a Sighting (by tapping a map marker or a list item) opens a small summary popup drawn over the map (`CaseMapView._popup`). That popup shows only the time, a truncated description, and the Match_Score. It covers part of the map and does not show who reported the Sighting, the photos or videos of the report, or the reporter's contact data.

This feature adds a Sighting_Detail_Panel below the Map_Area. When a Sighting is selected, the panel shows the reporter, the date and time on which the report was made, the media uploaded with that report, and the reporter's contact information. The panel never covers the map. The existing Summary_Popup and the Last_Seen summary card are not changed: they keep working as additional information alongside the new panel.

The data already exists in the client model `Sighting` (`reporter.name`, `reporter.email`, `reporter.phone`, `media[].url`, `media[].status`) and is returned by `GET /cases/{caseId}/sightings`. The Case_Map is already shown only to staff and the Case_Owner, so the panel inherits that visibility. All user-visible text uses the existing localization files (`app_es.arb`, `app_en.arb`).

## Glossary

- **Follow_Up_Screen**: The screen at `/cases/:id/follow-up` that hosts the Map_Area and the Sighting_List.
- **Map_Area**: The filter bar and the interactive Case_Map drawn by `CaseMapView`.
- **Sighting**: A report of a possible sighting of the missing person, modeled by `Sighting`.
- **Sighting_List**: The list of visible Sightings drawn by `CaseMapSightingList`.
- **Selected_Sighting**: The Sighting whose id equals `CaseMapState.selectedId`.
- **Sighting_Detail_Panel**: The new panel that shows the full detail of the Selected_Sighting. It is placed below the Map_Area.
- **Summary_Popup**: The existing small summary card that `CaseMapView` draws on top of the map when a Sighting is selected. This feature leaves it unchanged.
- **Last_Seen_Card**: The existing summary card that `CaseMapView` shows when the user taps the Last_Seen marker. This feature leaves it unchanged.
- **Report_Date**: The date and time on which the report of a Sighting was made (report creation time, `reportedAt` / report creation data of the Sighting), distinct from the sighting time.
- **Reporter**: The person who submitted a Sighting, modeled by `ReporterInfo` (name, email, phone).
- **Contact_Information**: The Reporter's email and phone number.
- **Report_Media**: The photos and videos uploaded with a Sighting, modeled by `SightingMedia` (url and analysis status).
- **Media_Status_Label**: The localized explanation of a Report_Media analysis status, produced by `sightingMediaStatusText`.
- **Case_Owner**: The complainant who owns the case.
- **Staff**: Users in the administrator or police groups.
- **Wide_Layout**: A viewport where `Breakpoint.mapBesideList` is true (map and Sighting_List side by side).
- **Narrow_Layout**: A viewport where `Breakpoint.mapBesideList` is false (map and Sighting_List stacked).

## Requirements

### Requirement 1: Show the panel when a Sighting is selected

**User Story:** As a Staff member or Case_Owner, I want to see the detail of a Sighting when I select it, so that I can evaluate the report without leaving the follow-up screen.

#### Acceptance Criteria

1. WHEN the user selects a Sighting by tapping a map marker, THE Follow_Up_Screen SHALL display the Sighting_Detail_Panel for that Sighting.
2. WHEN the user selects a Sighting by tapping a Sighting_List item, THE Follow_Up_Screen SHALL display the Sighting_Detail_Panel for that Sighting.
3. WHILE no Sighting is selected, THE Follow_Up_Screen SHALL hide the Sighting_Detail_Panel.
4. WHEN the user selects a different Sighting while the Sighting_Detail_Panel is shown, THE Sighting_Detail_Panel SHALL replace its content with the detail of the newly Selected_Sighting.
5. WHEN the user activates the close control of the Sighting_Detail_Panel, THE Follow_Up_Screen SHALL clear the selection and hide the Sighting_Detail_Panel.
6. WHEN the active time filter hides the Selected_Sighting, THE Follow_Up_Screen SHALL hide the Sighting_Detail_Panel.

### Requirement 2: Place the panel below the map without covering it

**User Story:** As a user, I want the detail to appear under the map, so that I keep the map fully visible while I read the report.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL be laid out below the Map_Area in the vertical order of the screen.
2. WHILE the Sighting_Detail_Panel is shown, THE Map_Area SHALL keep its full height, with no part of the map, markers, zoom controls, or attribution text covered by the Sighting_Detail_Panel. The Summary_Popup keeps its existing position over the map.
3. WHILE the Sighting_Detail_Panel is shown in the Wide_Layout, THE Sighting_Detail_Panel SHALL occupy the width of the map column, below the Map_Area, and THE Sighting_List SHALL stay in its own column beside the map.
4. WHILE the Sighting_Detail_Panel is shown in the Narrow_Layout, THE Sighting_Detail_Panel SHALL be placed between the Map_Area and the Sighting_List.
5. WHEN the Sighting_Detail_Panel appears, THE Follow_Up_Screen SHALL keep the vertical scroll position of the Map_Area unchanged so that the map does not jump.
6. WHEN the Sighting_Detail_Panel appears in the Narrow_Layout, THE Follow_Up_Screen SHALL scroll the Sighting_Detail_Panel into view if any part of it is outside the viewport.

### Requirement 3: Keep the existing popup and Last_Seen card

**User Story:** As a user, I want the quick summary on the map to keep working next to the new detail panel, so that I get a fast overview on the map and the full detail below it.

#### Acceptance Criteria

1. WHEN a Sighting is selected, THE Case_Map SHALL draw the Summary_Popup over the map for that Sighting, with the same content and behavior as before this feature.
2. WHEN a Sighting is selected, THE Follow_Up_Screen SHALL show the Summary_Popup and the Sighting_Detail_Panel at the same time.
3. WHEN the user taps the Last_Seen marker, THE Case_Map SHALL show the existing Last_Seen_Card, with the same content and behavior as before this feature.
4. WHEN a Sighting marker is selected, THE Case_Map SHALL show the selected state on the marker and SHALL keep centering the map on the Sighting when the selection comes from the Sighting_List.
5. WHEN the user dismisses the Summary_Popup using its existing dismiss behavior, THE Follow_Up_Screen SHALL apply the same selection change to the Sighting_Detail_Panel as to the marker and the Sighting_List item, as defined in Requirement 10.

### Requirement 4: Show the Sighting information

**User Story:** As a user, I want the panel to repeat the key facts of the Sighting, so that I understand the context of the report.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL display the sighting time in local time, with the UTC ISO value available as a tooltip, using the same time display as the Sighting_List.
2. THE Sighting_Detail_Panel SHALL display the complete description of the Sighting without truncation.
3. IF the Sighting has an empty description, THEN THE Sighting_Detail_Panel SHALL display the localized text "no description".
4. THE Sighting_Detail_Panel SHALL display the Match_Score, or the localized "score not available" text when the Match_Score is null.
5. WHERE the Sighting is a likely match, THE Sighting_Detail_Panel SHALL display the likely-match badge.
6. THE Sighting_Detail_Panel SHALL display the coordinates of the Sighting with five decimal places.
7. WHERE the Sighting has a non-empty address, THE Sighting_Detail_Panel SHALL display the address.

### Requirement 5: Show who reported the Sighting

**User Story:** As a Staff member or Case_Owner, I want to know who reported the Sighting, so that I can judge the source and follow up with that person.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL display a Reporter section.
2. WHERE the Reporter has a non-empty name, THE Sighting_Detail_Panel SHALL display the Reporter name in the Reporter section.
3. IF the Reporter has no name, THEN THE Sighting_Detail_Panel SHALL display the localized text "name not provided" in the Reporter section.
4. THE Sighting_Detail_Panel SHALL display the Report_Date, with date and time, in the Reporter section under a localized label that identifies it as the date on which the report was made, separate from the sighting time.
5. THE Sighting_Detail_Panel SHALL format the Report_Date in local time according to the active locale (Spanish or English), with the UTC ISO value available as a tooltip.
6. IF the Sighting has no Report_Date, THEN THE Sighting_Detail_Panel SHALL display the localized text "report date not available" under the Report_Date label.

### Requirement 6: Show the Reporter's contact information

**User Story:** As a Staff member or Case_Owner, I want the Reporter's email and phone number in the panel, so that I can contact that person quickly.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL display a Contact_Information section.
2. WHERE the Reporter has a non-empty phone number, THE Sighting_Detail_Panel SHALL display the phone number in the Contact_Information section.
3. WHERE the Reporter has a non-empty email, THE Sighting_Detail_Panel SHALL display the email in the Contact_Information section.
4. IF the Reporter has neither phone number nor email, THEN THE Sighting_Detail_Panel SHALL display the localized text "contact information not available" in the Contact_Information section.
5. WHEN the user activates the copy control next to the phone number, THE Sighting_Detail_Panel SHALL copy the phone number to the clipboard and show a localized confirmation message.
6. WHEN the user activates the copy control next to the email, THE Sighting_Detail_Panel SHALL copy the email to the clipboard and show a localized confirmation message.
7. THE Sighting_Detail_Panel SHALL render the phone number and the email as selectable text.

### Requirement 7: Show the photos and videos of the report

**User Story:** As a Staff member or Case_Owner, I want to see the photos and videos that came with the report, so that I can compare them with the missing person.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL display a Report_Media section.
2. WHEN the Selected_Sighting has Report_Media items with a non-empty url, THE Sighting_Detail_Panel SHALL display one item per Report_Media in the order returned by the API.
3. WHEN the Selected_Sighting has a photo, THE Sighting_Detail_Panel SHALL display the photo as a thumbnail.
4. WHEN the user activates a photo thumbnail, THE Sighting_Detail_Panel SHALL open the photo at a larger size in a dialog that has a close control.
5. WHEN the Selected_Sighting has a video, THE Sighting_Detail_Panel SHALL display a video item with a video icon and a control that opens the video.
6. THE Sighting_Detail_Panel SHALL treat a Report_Media item as a video when its url path ends with one of the extensions `.mp4`, `.mov`, `.webm`, `.m4v`, or `.avi`, compared without regard to letter case and ignoring the query string.
7. IF a photo thumbnail fails to load, THEN THE Sighting_Detail_Panel SHALL display a broken-image icon in place of that thumbnail and keep the other items visible.
8. WHERE a Report_Media item has a non-empty status, THE Sighting_Detail_Panel SHALL display the Media_Status_Label next to that item.
9. IF the Selected_Sighting has no Report_Media items with a non-empty url, THEN THE Sighting_Detail_Panel SHALL display the localized text "no photos or videos in this report" in the Report_Media section.
10. THE Sighting_Detail_Panel SHALL provide a semantic label for each Report_Media item that includes its position and the total count, for example "Photo 1 of 3".

### Requirement 8: Access control and privacy

**User Story:** As the platform owner, I want the Reporter's personal data shown only to authorized users, so that contact data is not exposed to the public.

#### Acceptance Criteria

1. WHERE the viewer is not Staff and not the Case_Owner, THE Follow_Up_Screen SHALL NOT render the Sighting_Detail_Panel, because the Case_Map is not shown to that viewer.
2. WHEN the sightings request returns a forbidden or not-available failure, THE Follow_Up_Screen SHALL show the existing not-available message and SHALL NOT render the Sighting_Detail_Panel.
3. THE Sighting_Detail_Panel SHALL use only data already present in the `Sighting` objects loaded for the Case_Map and SHALL NOT make an additional network request to fetch Reporter data.
4. THE Follow_Up_Screen SHALL NOT write Reporter name, email, or phone number to application logs.

### Requirement 9: Accessibility, localization, and responsiveness

**User Story:** As a user of any device and language, I want the panel to be readable and operable, so that I can use it on a phone, a tablet, or a desktop.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL read all user-visible labels from the localization files in Spanish and English.
2. THE Sighting_Detail_Panel SHALL expose its title as a live region so that a screen reader announces the newly Selected_Sighting.
3. THE Sighting_Detail_Panel SHALL give each interactive control a touch target of at least 44 by 44 logical pixels.
4. WHILE the platform reduced-motion setting is on, THE Sighting_Detail_Panel SHALL appear without animation.
5. WHILE the platform reduced-motion setting is off, THE Sighting_Detail_Panel SHALL appear with an animation that lasts at most 300 ms.
6. WHILE the viewport width is 320 logical pixels or more, THE Sighting_Detail_Panel SHALL render without horizontal overflow, wrapping long descriptions, emails, and addresses.
7. THE Sighting_Detail_Panel SHALL use the app theme tokens for colors, so that it renders correctly in light and dark themes.
8. THE Sighting_Detail_Panel SHALL be reachable by keyboard, with a visible focus state on every interactive control.

### Requirement 10: Selection state consistency

**User Story:** As a user, I want the panel, the map marker, and the list item to agree on the selected Sighting, so that I never see conflicting information.

#### Acceptance Criteria

1. THE Sighting_Detail_Panel SHALL show the Sighting whose id equals `CaseMapState.selectedId`.
2. WHEN a Sighting is selected, THE Sighting_List SHALL mark the matching item as selected, and THE Case_Map SHALL mark the matching marker as selected.
3. WHEN the Sighting_Detail_Panel is closed, THE Sighting_List SHALL clear the selected mark on the item, THE Case_Map SHALL clear the selected mark on the marker, and THE Case_Map SHALL hide the Summary_Popup of that Sighting.
4. WHILE a Sighting is selected, THE Summary_Popup and THE Sighting_Detail_Panel SHALL show the same Sighting.
5. WHEN the sightings are reloaded, THE Follow_Up_Screen SHALL clear the selection, hide the Sighting_Detail_Panel, and hide the Summary_Popup.
6. FOR ALL Sightings in the visible list, selecting the Sighting and then closing the panel SHALL leave the Case_Map state equal to the state before the selection, except for the camera position (round-trip property).
