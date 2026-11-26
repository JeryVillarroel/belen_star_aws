# Requirements Document

## Introduction

The Flutter web client `belen_star` in `flutter_client` ("Estrella de Belén" in Spanish, "Belen Star" in English) has a public Portal (`/`), public case detail pages (`/cases/public/:id`), and the sign-in, registration, and password-recovery screens. It has no pages that explain what the platform is, what a family should do when a person disappears, or how personal data is handled. This feature adds a set of static, public information pages to close that gap.

This document is written in English to stay consistent with the other specs in `.kiro/specs/`. The text shown to users is in Spanish (default) and English, like the rest of the Client.

### Findings from the workspace

- Routes are declared in `lib/core/routing/route_codec.dart` (`RouteKind`, `routeTemplates`, `RouteCodec.parse`). Public routes are the set `publicRoutes` in `lib/core/routing/guards.dart`. Any `RouteKind` outside that set requires a Session.
- Every screen is wrapped by `AppShell` (`lib/app_wiring/app_shell.dart`). An anonymous visitor sees only two navigation destinations (Portal and Sign in). A signed-in user sees the entries of `navEntriesFor(groups)`. The shell has no footer.
- Texts come from `lib/l10n/app_es.arb` and `app_en.arb` (Spanish default). Both ARB files are compiled by `flutter gen-l10n` (`l10n.yaml`).
- The platform registers cases (Complainant), reports sightings (Reporter), lets Police_Users and Administrators consult and change case status, publishes to Facebook, WhatsApp, and TikTok, validates faces with Amazon Rekognition, and verifies phones by WhatsApp through Kapso. Case statuses are `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, `CERRADO`.
- The Client has no country-specific emergency data. Users register with a country code (ISO 3166-1 alpha-2). Emergency numbers differ by country, so the pages cannot hard-code one number.
- The backend is deployed by PowerShell (`install/deploy.ps1`) and not by CDK. DynamoDB tables are JSON definitions in `database/*.table.json` with the placeholder `__PREFIX__`, listed in `$TableFiles` of `deploy.ps1` (today: cases, history, sightings, users, verifications, activity, phone-claims). Tables use `PAY_PER_REQUEST` billing and SSE. Each Lambda receives table names through environment variables such as `TABLE_USERS`.
- Routes are declared in `api_gateway/routes.json` (`method`, `path`, `fn`, `auth`, `summary`, optional `success` and `fields`) and compiled by `api_gateway/build-openapi.js` with a Cognito user-pool authorizer. The only unauthenticated route today is `GET /public/cases` (`auth: false`), served by the `cases` Lambda and listed in `UNGUARDED_ROUTES` in `lambdas/shared/http.js`.
- Administrator-only routes live in the `admin` Lambda (`lambdas/admin/index.js`) under `/admin/...` and call `needGroup(event, 'Administrador')`. The Cognito group `Administrador` already exists in `cognito/groups.json`.
- CORS is set by the `CORS_ORIGIN` environment variable in `lambdas/shared/http.js`, which allows the methods GET, POST, PUT, and OPTIONS.
- The existing `PUBLIC_CONTACT` environment variable is the phone number printed on case posters. It is a different value from the support email of the Contact page.
- The initial seed covers only the United States (`US`), Bolivia (`BO`), and the international category (`INTL`). Its phone numbers are example data marked with `isExample`, shown with a visible "example, not verified" badge, and replaced by real data through the Content_Admin_API without a redeploy. The text of the Info_Pages and their sources are written while the implementation tasks run, and the consultation date is set then. The Privacy policy and the Terms of use remain drafts.
- Because emergency numbers and the contact email must change without a new Client deployment, this feature adds backend resources: one DynamoDB table, one public read-only route, administrator routes, and a seed script.

### Content and copyright policy

All Info_Content rests on public information. The pages use facts, contact data, and links, and rephrase explanatory text in the authors' own words, without copying passages from the sources. Each page that uses a source shows the visible reference with the source name, the URL, and the consultation date.

### Findings from research

The proposed content follows guidance from public safety and child-protection organizations. Content was rephrased for compliance with licensing restrictions.

- There is no mandatory waiting period (24 or 48 hours) before reporting a missing person. Guidance from police and public-safety agencies says to report immediately, and to ask for a supervisor if told to wait. Sources: [Minnesota Department of Public Safety](https://dps.mn.gov/news/ojp/dont-wait-when-loved-one-goes-missing-file-report-right-away), [Search Investigations](https://www.searchinvestigations.org/blog/what-to-do-first-24-hours-missing-person). Some jurisdictions may differ, so the pages recommend contacting local authorities at once without citing a legal rule.
- Typical first steps are: search likely places quickly, call the local police, give a recent photo and description, keep the report number, and list medications and medical needs. Sources: [Crime Solvers Central checklist](https://www.crimesolverscentral.com/guides/child-is-missing), [Florida Themis Project checklist](https://floridathemisproject.org/files/1425311/themis-first-24-hours-missing-person-checklist.pdf).
- Dedicated child hotlines exist: 116 000 in all EU countries ([European Union](https://europa.eu/youreurope/citizens/travel/security-and-emergencies/emergency/index_en.htm)) and 1-800-THE-LOST in the United States ([NCMEC](https://ncmec.org/gethelpnow/isyourchildmissing)). The ICMEC defines a missing child as any person under 18 whose whereabouts are unknown ([ICMEC](https://www.icmec.org/global-missing-childrens-center/imcd/)).
- Publishing a missing-person post attracts scammers who demand ransom or money using details taken from the post. Sources: [FBI IC3](https://www.ic3.gov/PSA/2021/PSA210514), [Malwarebytes](https://www.malwarebytes.com/blog/news/2020/08/missing-person-alerts-can-be-a-prime-source-of-inspiration-for-scammers), [Missing People UK](https://www.missingpeople.org.uk/keeping-yourself-safe-online).
- When the person is found, posters and social posts should be taken down ([Essex Police](https://www.essex.police.uk/advice/advice-and-information/missing-person/missing-persons/when-missing-person-returns/)).
- Families live with "ambiguous loss" and benefit from psychosocial support ([IFRC Psychosocial Centre](https://mhpsshub.org/wp-content/uploads/2023/05/supporting_people_with_missing_family_members_2023-2.pdf), [ICRC](https://www.icrc.org/en/article/human-cost-not-knowing-families-search-missing-loved-ones-support-icrc)).

### Proposed set of pages

| # | Page | Path | Purpose |
|---|------|------|---------|
| 1 | Information hub | `/info` | Entry point that lists every page below with a one-line summary |
| 2 | About | `/about` | What the platform is, its mission, who it serves, what it does not do |
| 3 | What to do if someone goes missing | `/help/missing-person` | Step-by-step guide for a family member or friend, linked to the case registration flow |
| 4 | How it works | `/how-it-works` | The platform flow from registration to case resolution, by user role |
| 5 | Prevention and safety | `/prevention` | Preventive habits and preparedness for families |
| 6 | Safe sharing and privacy tips | `/safe-sharing` | How to share a case without exposing the family to scams or harm |
| 7 | Resources and support | `/resources` | Emergency contacts, hotlines, and emotional support |
| 8 | Frequently asked questions | `/faq` | Short answers to common questions |
| 9 | Contact | `/contact` | How to reach the platform team |
| 10 | Privacy policy | `/privacy` | How personal data and photos are processed |
| 11 | Terms of use | `/terms` | Rules for using the platform |

## Glossary

- **Client**: The Flutter web application `belen_star` in `flutter_client`.
- **Info_Page**: Any of the eleven public pages listed in "Proposed set of pages".
- **Info_Hub**: The Info_Page at `/info`.
- **Guide_Page**: The Info_Page at `/help/missing-person`.
- **Legal_Page**: The Privacy policy page or the Terms of use page.
- **Router**: The `GoRouter` created by `createAppRouter`, with the path rules in `route_codec.dart` and `guards.dart`.
- **Shell**: The `AppShell` widget that wraps every screen.
- **Info_Footer**: A footer shown by the Shell with links to the Info_Pages.
- **Info_Content**: The Spanish and English texts of the Info_Pages, stored in the Localization_Files.
- **Localization_Files**: `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`.
- **Emergency_Contact**: A phone number or web address of an authority or helpline, stored as one item of the Content_Table with a country code, category, name, language, tags, source, and verification date.
- **Contact_Email**: The support email address stored in the Site_Config item of the Content_Table.
- **Content_Table**: The DynamoDB table `__PREFIX__-site-content` that holds Emergency_Contacts and the Site_Config.
- **Site_Config**: The single Content_Table item that holds site-level settings, including the Contact_Email.
- **Content_API**: The public, read-only HTTP route `GET /public/info-content` served by a Lambda.
- **Content_Admin_API**: The administrator-only routes that create, update, and delete Emergency_Contacts and update the Site_Config.
- **Seed_Script**: A PowerShell script under `install/` that loads Emergency_Contacts and the Site_Config from a JSON file into the Content_Table.
- **Built_In_Fallback**: A small set of international (`INTL`) Emergency_Contacts compiled into the Client, each marked as an Example_Contact, used only when the Content_API cannot supply data.
- **Initial_Countries**: The countries covered by the initial seed: United States (`US`) and Bolivia (`BO`).
- **Example_Contact**: An Emergency_Contact whose `isExample` attribute is true, meaning its phone number is sample data that is not verified.
- **Source_Reference**: A visible citation made of the source name, the source URL, and the consultation date.
- **Reference_Registry**: The single list of Source_References that both language versions of the Info_Content use, identified by stable source keys.
- **Administrator**: A user in the Cognito group `Administrador`.
- **Complainant**: A user in the Cognito group `Denunciante`.
- **Reporter**: A user in the Cognito group `Reportador`.
- **Visitor**: A person using the Client with or without a Session.
- **Cookie_Free**: Storing no cookies and calling no third-party tracking service.

## Requirements

### Requirement 1: Public routes for the Info_Pages

**User Story:** As a Visitor, I want to open each information page by its address without signing in, so that I can read the information and share the link.

#### Acceptance Criteria

1. THE Router SHALL provide one route per Info_Page with the paths `/info`, `/about`, `/help/missing-person`, `/how-it-works`, `/prevention`, `/safe-sharing`, `/resources`, `/faq`, `/contact`, `/privacy`, and `/terms`.
2. THE Router SHALL treat every Info_Page route as a public route that needs no Session.
3. WHEN a Visitor without a Session opens an Info_Page path, THE Router SHALL show the Info_Page without redirecting to the login screen.
4. WHEN a Visitor with a Session opens an Info_Page path, THE Router SHALL show the Info_Page without redirecting to the onboarding screen or the home screen.
5. WHEN a Visitor opens a path with a trailing slash such as `/about/`, THE Router SHALL show the same Info_Page as `/about`.
6. FOR ALL Info_Page routes, formatting the route and then parsing the resulting location SHALL return the same route kind (round-trip property).
7. THE Router SHALL keep the existing behavior of every route that exists before this feature.

### Requirement 2: Navigation to the Info_Pages

**User Story:** As a Visitor, I want to find the information pages from any screen, so that I can reach help quickly.

#### Acceptance Criteria

1. THE Shell SHALL show the Info_Footer on every public screen, with a link to each of the eleven Info_Pages.
2. WHILE a Visitor has a Session, THE Shell SHALL show the Info_Footer on the screens that have a navigation entry.
3. THE Shell SHALL add one navigation destination named "Información" (Spanish) or "Information" (English) that opens the Info_Hub, for anonymous Visitors and for signed-in users.
4. WHEN a Visitor selects a link of the Info_Footer, THE Client SHALL open the linked Info_Page within 300 ms without reloading the browser page.
5. WHILE an Info_Page is open, THE Shell SHALL mark the destination "Información" as selected.
6. THE Portal SHALL show a visible link to the Guide_Page with the label "¿Qué hago si alguien desaparece?" (Spanish) or "What to do if someone goes missing" (English).
7. THE login screen and the registration screen SHALL show links to the Privacy policy page and the Terms of use page.
8. WHEN a Visitor opens an Info_Page, THE Client SHALL show a control that returns to the previous screen or to the Portal when no previous screen exists.

### Requirement 3: Information hub page

**User Story:** As a Visitor, I want one page that lists all the information available, so that I can choose what I need.

#### Acceptance Criteria

1. THE Info_Hub SHALL show one card per other Info_Page, with an icon, a title, and a one-sentence summary.
2. WHEN a Visitor selects a card of the Info_Hub, THE Client SHALL open the Info_Page of that card.
3. THE Info_Hub SHALL show the Guide_Page card first and mark it as the emergency entry.
4. THE Info_Hub SHALL show an emergency banner with the text "Si hay peligro inmediato, llama a los servicios de emergencia de tu país" (Spanish) or the English equivalent, and a link to the Resources and support page.

### Requirement 4: About page

**User Story:** As a Visitor, I want to know what Belen Star is, so that I can decide whether to trust and use it.

#### Acceptance Criteria

1. THE About page SHALL state the purpose of the platform: registering, tracking, and publicizing missing-person cases and collecting citizen sightings.
2. THE About page SHALL explain the origin of the name "Estrella de Belén" and "Belen Star" in one paragraph.
3. THE About page SHALL describe the four user roles Complainant, Reporter, Police_User, and Administrator in one sentence each.
4. THE About page SHALL state that the platform does not replace the police or any competent authority and that a Complainant must also report the disappearance to the authorities.
5. THE About page SHALL list the publishing channels Facebook, WhatsApp, and TikTok and state that the Complainant chooses what is published.
6. THE About page SHALL include links to the Guide_Page, the How it works page, and the Privacy policy page.
7. THE About page SHALL show the logo with the App_Name defined in the flutter-web-client spec.

### Requirement 5: Guide for a family member or friend (Guide_Page)

**User Story:** As a family member or friend of a missing person, I want clear steps to follow, so that I act quickly and do not lose useful information.

#### Acceptance Criteria

1. THE Guide_Page SHALL state at the top, in a highlighted block, that there is no required waiting time to report a disappearance and that the Visitor must contact the local police or emergency services immediately.
2. IF the missing person is a minor, an older adult, or a person with a medical, mental-health, or disability need, THEN THE Guide_Page SHALL state that the report is urgent and show a link to the Emergency_Contacts.
3. THE Guide_Page SHALL present the following ordered steps: search the home and nearby places; call the local police or emergency services; give a recent photo and a description; write down the report number and the officer's name; list medications and medical needs; check phone, messages, and social accounts of the person; tell relatives and friends; register the case in the platform.
4. THE Guide_Page SHALL list the information to prepare for the authorities: full name, nicknames, age, height, build, clothing, distinguishing marks, last place and time seen, recent photos, phone number, vehicle details, and medical needs.
5. THE Guide_Page SHALL list the actions to avoid: waiting for the person to return, changing the room or the personal items of the person, and posting the home address or the daily routine of the family.
6. THE Guide_Page SHALL explain that registering a case in the platform requires a Complainant account, a verified WhatsApp phone, and a one-time WhatsApp code.
7. WHEN a Visitor without a Session selects the action "Registrar un caso" (Spanish) or "Register a case" (English), THE Client SHALL open the login screen with the case registration path as the return location.
8. WHEN a Visitor with a Session in the group `Denunciante` selects the action "Registrar un caso", THE Client SHALL open the case registration screen.
9. THE Guide_Page SHALL explain what to do after the person is found: tell the police, update the case status in the platform, and remove posters and social posts.
10. THE Guide_Page SHALL show a checklist the Visitor can mark as done, and THE Client SHALL keep the marks only in memory during the visit.

### Requirement 6: How it works page

**User Story:** As a Visitor, I want to understand the platform flow, so that I know what happens after I register or report.

#### Acceptance Criteria

1. THE How it works page SHALL describe the flow in ordered stages: account and WhatsApp verification, case registration, photo and face validation, publication, sightings, follow-up, and resolution.
2. THE How it works page SHALL explain the four case statuses `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, and `CERRADO` with one sentence each.
3. THE How it works page SHALL explain how a Reporter submits a sighting with a location on the map and optional photo, and that a Match_Score is only a suggestion that the Complainant and the police review.
4. THE How it works page SHALL explain that the Portal shows active cases ordered by distance to the Visitor when the browser location is granted, and without distance when it is not granted.
5. THE How it works page SHALL show which actions each role can perform, as a table with the roles in columns.
6. THE How it works page SHALL link to the registration screen and to the Portal.

### Requirement 7: Prevention and safety page

**User Story:** As a family member, I want practical prevention tips, so that I am prepared before an emergency happens.

#### Acceptance Criteria

1. THE Prevention page SHALL list preparedness actions: keep recent photos and a physical description, save medical information, share location with trusted persons where the person agrees, and agree on a meeting point and a family contact list.
2. THE Prevention page SHALL list tips for children and teenagers: know their full name and a guardian's phone number, know whom to ask for help, and talk about online contacts.
3. THE Prevention page SHALL list tips for older adults and persons with cognitive conditions: carry an identification item with a contact number and inform neighbors.
4. THE Prevention page SHALL list tips for persons who travel or migrate: share the itinerary with a trusted contact and keep copies of identity documents.
5. THE Prevention page SHALL describe warning signs that need attention: sudden changes in routine, new unknown contacts, and statements about leaving.
6. THE Prevention page SHALL include a link to the Resources and support page.

### Requirement 8: Safe sharing and privacy tips page

**User Story:** As a Complainant or Reporter, I want guidance on sharing case information safely, so that the family is not exposed to scams or harassment.

#### Acceptance Criteria

1. THE Safe sharing page SHALL list the information that is shown in a public case and the information that is kept private, and the lists SHALL match the public case fields of the Client (name, age, photo, last seen address, last seen time, status).
2. THE Safe sharing page SHALL warn that scammers can use missing-person posts to demand ransom or money, and SHALL instruct the Visitor not to send money or personal data to unknown contacts and to report the contact to the authorities.
3. THE Safe sharing page SHALL instruct the Visitor to send tips about a person through the platform sighting form or to the police, and not through direct messages to the family.
4. THE Safe sharing page SHALL instruct the Visitor to verify a post by opening the case in the Portal before sharing it.
5. THE Safe sharing page SHALL instruct the Complainant to remove or update posts when the person is found.
6. THE Safe sharing page SHALL advise a Complainant to avoid publishing the home address, the daily routine, and details that the authorities ask to keep confidential.
7. THE Safe sharing page SHALL advise the Visitor to protect personal accounts with strong passwords and private settings while the case is public.

### Requirement 9: Resources and support page

**User Story:** As a family member, I want a list of authorities and support services, so that I know whom to call.

#### Acceptance Criteria

1. THE Resources page SHALL show a list of Emergency_Contacts grouped by country, with the name, the number or web address, and the category (police, emergency, child helpline, or emotional support).
2. THE Client SHALL read the Emergency_Contacts from the Content_API and SHALL NOT bundle them in an asset file, so that an Administrator can change the list without a Client deployment.
3. WHERE the Visitor has a Session with a country code in the profile, THE Resources page SHALL show the Emergency_Contacts of that country first.
4. IF the Content_API returns no Emergency_Contact for the country of the Visitor, THEN THE Resources page SHALL show a message that asks the Visitor to look up the local emergency number and SHALL show the international Emergency_Contacts.
5. THE Resources page SHALL cover the Initial_Countries (United States with code `US`, Bolivia with code `BO`) and the international category (`INTL`), SHALL include the child helplines 116 000 (European Union, category `INTL`) and 1-800-THE-LOST (United States) documented in the research findings, and SHALL show each with the country or region it belongs to. THE Built_In_Fallback SHALL contain only `INTL` Emergency_Contacts, each marked as an Example_Contact.
6. WHERE an Emergency_Contact stores a verification date and a Source_Reference, THE Resources page SHALL show them, and WHERE at least one Emergency_Contact stores a verification date, THE Resources page SHALL show a "Última revisión" (Spanish) or "Last reviewed" (English) date equal to the most recent verification date in the list.
7. WHEN a Visitor selects a phone number, THE Client SHALL open the phone dialer using a `tel:` link, and WHEN a Visitor selects a web address, THE Client SHALL open it in a new browser tab with `rel="noopener noreferrer"`.
8. THE Resources page SHALL include a section on emotional support for families, explaining ambiguous loss in plain language and listing the Emergency_Contacts of the category emotional support.
9. THE Resources page SHALL state that the platform does not operate any of the listed services.
10. FOR ALL valid Content_API responses, parsing then serializing then parsing SHALL produce an equivalent list of Emergency_Contacts (round-trip property).
11. WHILE the Client waits for the Content_API response, THE Resources page SHALL show a loading indicator and SHALL keep the static sections of the page visible.
12. IF the Content_API request fails, times out after 10 seconds, or returns a malformed body, THEN THE Resources page SHALL show the cached response from the last success when one exists, otherwise SHALL show the Built_In_Fallback, and in both cases SHALL show an error notice with a retry action and SHALL keep the other Info_Pages working.
13. WHERE the Visitor language is Spanish or English, THE Resources page SHALL show the contact name and notes in the Visitor language, and SHALL show the other available language when the item has no text in the Visitor language.
14. WHEN an Emergency_Contact has `isExample` equal to true, THE Resources page SHALL show a visible badge "Ejemplo, no verificado" (Spanish) or "Example, not verified" (English) next to that item.
15. WHILE the list shows at least one Example_Contact, THE Resources page SHALL show a notice that the marked numbers are examples that must not be relied on in an emergency and that the Visitor must look up the official number of the local authority.

### Requirement 10: Frequently asked questions page

**User Story:** As a Visitor, I want quick answers to common questions, so that I do not need to contact anyone.

#### Acceptance Criteria

1. THE FAQ page SHALL show questions grouped by topic: reporting, account and verification, sightings, privacy, and publication.
2. THE FAQ page SHALL show each answer in an expandable item that a Visitor opens and closes with the keyboard and the pointer.
3. THE FAQ page SHALL include the questions: "¿Hay que esperar 24 horas para denunciar?", "¿Quién puede registrar un caso?", "¿Por qué necesito verificar mi WhatsApp?", "¿Qué pasa con la foto que subo?", "¿Qué pasa si la persona aparece?", "¿Puedo reportar un avistamiento sin cuenta?", and "¿Cuánto cuesta usar la plataforma?" with the English equivalents.
4. THE FAQ page SHALL provide a search field that filters the questions by the typed text, ignoring case and accents.
5. WHEN the search text matches no question, THE FAQ page SHALL show a message and a link to the Contact page.
6. THE answers of the FAQ page SHALL be consistent with the behavior documented in the flutter-web-client and missing-persons-serverless-platform specs.

### Requirement 11: Contact page

**User Story:** As a Visitor, I want to know how to contact the platform team, so that I can ask a question or report a problem.

#### Acceptance Criteria

1. THE Contact page SHALL show the Contact_Email returned by the Content_API as a `mailto:` link.
2. IF the Content_API response has no Contact_Email, or the request fails and no cached response exists, THEN THE Contact page SHALL hide the email link and SHALL show a message that the email channel is temporarily unavailable.
3. THE Contact page SHALL contain no email address in any file under `lib/`, `assets/`, or `web/`, and THE Client SHALL NOT read a `CONTACT_EMAIL` build-time define.
4. THE Contact page SHALL state that the platform team does not take missing-person reports and SHALL link to the Guide_Page and the Resources page.
5. THE Contact page SHALL list the topics suited to the contact channel: technical problems, account questions, privacy requests, and removal of a case.
6. THE Contact page SHALL state the response time as a configurable text from the Localization_Files.
7. THE Contact page SHALL provide no form that sends data to a server.

### Requirement 12: Privacy policy page

**User Story:** As a Visitor, I want to know how my data and the data of a missing person are handled, so that I can give informed consent.

#### Acceptance Criteria

1. THE Privacy policy page SHALL describe the categories of data processed: account data, phone and WhatsApp verification data, case data, photos and face data, sighting data, and activity statistics.
2. THE Privacy policy page SHALL describe the purpose of each category and the parties that receive it: Amazon Web Services, Kapso for WhatsApp messages, and the publishing channels Facebook and TikTok.
3. THE Privacy policy page SHALL state which case fields are public and which are visible only to the Case_Owner, Police_Users, and Administrators.
4. THE Privacy policy page SHALL describe how a user can request access, correction, or removal of the data, and SHALL link to the Contact page.
5. THE Privacy policy page SHALL state the browser storage used by the Client (session tokens, language, and theme) and that the Client is Cookie_Free.
6. THE Privacy policy page SHALL show the effective date of the policy and the version, taken from the Localization_Files.
7. THE Privacy policy page SHALL show a notice that the text is a draft that needs legal review before publication, WHILE the Localization_Files hold the draft flag with the value true.
8. THE Privacy policy page SHALL state that photos of other persons are processed for facial matching only on the missing-person case.

### Requirement 13: Terms of use page

**User Story:** As a Visitor, I want to know the rules of use, so that I understand my responsibilities.

#### Acceptance Criteria

1. THE Terms of use page SHALL state that the platform provides information tools and not emergency or police services.
2. THE Terms of use page SHALL require a Complainant to register only true information about a real missing person for whom the Complainant has a family, legal, or close personal relationship.
3. THE Terms of use page SHALL prohibit false cases, false sightings, harassment, commercial use of case data, and requests for money from families.
4. THE Terms of use page SHALL state that a Complainant is responsible for the content published and that the platform can disable an account that breaks the terms.
5. THE Terms of use page SHALL state that the platform can change the status of or remove a case that is false or resolved.
6. THE Terms of use page SHALL show the effective date and version, and the legal-review notice of Requirement 12 criterion 7.
7. THE Terms of use page SHALL link to the Privacy policy page.

### Requirement 14: Localization

**User Story:** As a Visitor, I want to read the information in Spanish or English, so that I understand it.

#### Acceptance Criteria

1. THE Client SHALL store the static Info_Content in the Spanish and English Localization_Files and SHALL use no text literal in the Info_Page widgets.
2. WHILE the interface language is Spanish, THE Info_Pages SHALL show the Spanish text, and WHILE the interface language is English, THE Info_Pages SHALL show the English text.
3. WHEN the Visitor switches the language, THE Client SHALL show the Info_Page in the new language within 300 ms without reloading the page and without losing the scroll position.
4. FOR ALL localization keys used by the Info_Pages, THE Spanish Localization_File and THE English Localization_File SHALL contain the key.
5. THE Client SHALL provide a unit test that fails when a key used by an Info_Page exists in only one Localization_File.
6. WHEN an Info_Page is open, THE Client SHALL set the browser tab title to the page title followed by the App_Name.
7. THE Client SHALL keep the shared Spanish default of the flutter-web-client spec.

### Requirement 15: Layout, theme, and accessibility

**User Story:** As a Visitor on any device, I want readable and accessible pages, so that I can use them under stress.

#### Acceptance Criteria

1. THE Info_Pages SHALL use the light and dark themes and the brand palettes of the Client.
2. THE Info_Pages SHALL render without horizontal scrolling at widths from 320 px to 1920 px.
3. THE Info_Pages SHALL limit the text column to a width that gives lines of at most 80 characters on screens wider than 840 px.
4. THE Info_Pages SHALL use a single shared page layout widget with a title, an optional summary, and a list of sections, so that all pages have the same structure.
5. THE Info_Pages SHALL provide semantic headings in order (one page title, then section titles) and a semantic label for every icon that carries meaning.
6. THE Info_Pages SHALL reach a contrast ratio of at least 4.5:1 for body text in both themes.
7. WHEN a Visitor navigates with the keyboard, THE Info_Pages SHALL show a visible focus indicator on every link, button, and expandable item, and SHALL reach them in reading order.
8. WHERE the browser reports the reduced-motion preference, THE Info_Pages SHALL disable non-essential animations.
9. THE Info_Pages SHALL remain readable when the browser text size is scaled to 200 percent.
10. THE Info_Pages SHALL use a calm tone and plain language, and SHALL avoid alarming images.

### Requirement 16: Static pages and a single data dependency

**User Story:** As a developer, I want the pages to be static except for the editable contact data, so that they load fast and depend on the backend only where needed.

#### Acceptance Criteria

1. THE Info_Pages SHALL render without calling any API of the Platform, except that the Resources page and the Contact page SHALL call the Content_API.
2. WHEN a Visitor has no network connection after the Client loaded, THE Info_Pages already visited SHALL stay readable.
3. THE Info_Pages SHALL load no third-party script, font, or tracking resource other than the resources the Client already uses.
4. THE Client SHALL place the Info_Page code in a new feature folder `lib/features/info/` following the layered structure of the existing features.
5. THE Client SHALL add no new package dependency for the Info_Pages.
6. THE Client SHALL register the Info_Page builders in the same way as the existing route builders.

### Requirement 17: Search and share metadata

**User Story:** As a Visitor, I want to share a page link and see a meaningful title, so that others can find the same information.

#### Acceptance Criteria

1. WHEN a Visitor selects the action "Compartir" (Spanish) or "Share" (English) on an Info_Page, THE Client SHALL copy the page URL to the clipboard and show a confirmation message.
2. THE Client SHALL use the path URL strategy so that each Info_Page URL contains no `#` fragment, WHERE the existing deployment already does so.
3. THE Client SHALL add the Info_Page paths to the `sitemap` or the deployment documentation, WHERE a sitemap exists.

### Requirement 18: Tests and quality gates

**User Story:** As a developer, I want automated tests, so that the pages and routes do not break.

#### Acceptance Criteria

1. THE Client SHALL provide unit tests for the route parsing and formatting of every Info_Page path and for the guard rule that allows each path without a Session.
2. THE Client SHALL provide a property-based test of the round-trip in Requirement 1 criterion 6.
3. THE Client SHALL provide widget tests that open each Info_Page in Spanish and in English and check the page title.
4. THE Client SHALL provide a widget test that checks the Info_Footer links open the matching Info_Pages.
5. THE Client SHALL provide a unit test of the Emergency_Contact parser and serializer, including the round-trip of Requirement 9 criterion 10 and the malformed-body case of Requirement 9 criterion 12.
6. THE Client SHALL provide widget tests of the Resources page and the Contact page for the loading, success, empty-country, error-with-cache, and error-without-cache states.
7. THE backend SHALL provide unit tests of the Content_API handler and the Content_Admin_API handlers, covering Requirements 19, 20, and 21.
8. WHEN `flutter analyze` runs in `flutter_client`, THE Client SHALL report no issue related to the Info_Pages.
9. WHEN `flutter test` runs in `flutter_client`, THE Client SHALL pass all tests, including the existing ones.
10. WHEN the backend test suite runs, THE backend SHALL pass all tests, including the existing ones.

### Requirement 19: Content table and data model

**User Story:** As a content maintainer, I want emergency contacts and the contact email stored in DynamoDB, so that I can update them without a new deployment.

#### Acceptance Criteria

1. THE backend SHALL define the Content_Table in `database/site-content.table.json` with the name `__PREFIX__-site-content`, billing mode `PAY_PER_REQUEST`, server-side encryption enabled, the `app` tag, a partition key `pk` of type string, and a sort key `sk` of type string, following the other table definitions.
2. THE deployment script `install/deploy.ps1` SHALL create the Content_Table, SHALL list `site-content` in `$TableFiles`, and SHALL pass its name to the Lambdas in the environment variable `TABLE_SITE_CONTENT`.
3. THE Content_Table SHALL store each Emergency_Contact as one item with `pk` equal to `CONTACTS#<countryCode>`, where `<countryCode>` is an ISO 3166-1 alpha-2 code or the value `INTL` for international contacts, and `sk` equal to `<category>#<contactId>`.
4. THE Content_Table SHALL store for each Emergency_Contact the attributes `contactId`, `countryCode`, `category` (one of `POLICE`, `EMERGENCY`, `CHILD_HELPLINE`, `EMOTIONAL_SUPPORT`), `name` and `notes` per language (`es` and `en`), `phone` or `url` (at least one), `languages` (the languages the service answers in), `tags` (list of strings), `isExample` (boolean), `active` (boolean), and `updatedAt`, and THE Content_Table SHALL store the optional attributes `sourceName`, `sourceUrl`, and `verifiedAt` (date in ISO 8601 format), so that an Administrator can record the source and the verification date when the data is verified.
5. THE Content_Table SHALL store the Site_Config as one item with `pk` equal to `SITE` and `sk` equal to `CONFIG`, with the attributes `contactEmail`, `responseTimeText` per language, `updatedAt`, and `version`.
6. THE Content_Table SHALL store the Reference_Registry entries used by the data-driven content as items with `pk` equal to `SOURCES` and `sk` equal to `<sourceKey>`, with the attributes `sourceName`, `sourceUrl`, and `consultedAt`.
7. THE backend SHALL validate before writing that `phone` matches the pattern of an international or national dial string of 3 to 20 characters made of digits, spaces, `+`, `-`, and parentheses, that `url` uses the `https` scheme, that `email` has a valid address format, and that `verifiedAt`, when present, is a valid date not later than today.
8. IF a write fails validation, THEN THE backend SHALL reject it with the HTTP status 400 and the list of invalid fields, using the error format of the existing Lambdas.

### Requirement 20: Public read-only Content_API

**User Story:** As a Visitor, I want to read the current emergency contacts and contact email without signing in, so that I can get help at once.

#### Acceptance Criteria

1. THE backend SHALL declare in `api_gateway/routes.json` the route `GET /public/info-content` with `auth` equal to false, and THE route SHALL accept the optional query parameters `country` (ISO 3166-1 alpha-2) and `lang` (`es` or `en`).
2. THE backend SHALL add `GET /public/info-content` to `UNGUARDED_ROUTES` in `lambdas/shared/http.js`, and THE Content_API SHALL accept anonymous requests without a Session.
3. THE Content_API SHALL only read from the Content_Table and SHALL accept no method other than GET and OPTIONS on this path.
4. WHEN a valid request arrives, THE Content_API SHALL return the active Emergency_Contacts of the requested country when `country` is present, the international Emergency_Contacts, the Contact_Email, the response-time text, the referenced sources, and the maximum `updatedAt` as a `version` value.
5. WHEN `country` is absent, THE Content_API SHALL return the active Emergency_Contacts of all countries.
6. IF `country` or `lang` has an invalid value, THEN THE Content_API SHALL return the HTTP status 400 and the list of invalid fields.
7. THE Content_API SHALL omit inactive items and SHALL omit internal attributes (`pk`, `sk`, `active`) from the response.
8. THE Content_API SHALL return the header `Cache-Control: public, max-age=300, stale-while-revalidate=86400` and an `ETag`, and WHEN the request carries a matching `If-None-Match` value, THE Content_API SHALL return the HTTP status 304.
9. THE Content_API SHALL read from DynamoDB with queries by `pk` and SHALL NOT use a table scan.
10. IF the Content_Table read fails, THEN THE Content_API SHALL log the error without personal data and SHALL return the HTTP status 503 with a generic error message.
11. THE API Gateway stage SHALL apply a throttling limit to `GET /public/info-content`, WHERE the existing deployment defines throttling for public routes.
12. THE Content_API response SHALL contain no personal data of any user.

### Requirement 21: Updating the content without a redeploy

**User Story:** As an Administrator, I want to update emergency contacts and the contact email without redeploying, so that the information stays current.

#### Acceptance Criteria

1. THE backend SHALL declare in `api_gateway/routes.json` and implement in the `admin` Lambda the authenticated routes `GET /admin/info-content`, `PUT /admin/info-content/contacts/{countryCode}/{contactId}`, `DELETE /admin/info-content/contacts/{countryCode}/{contactId}`, and `PUT /admin/info-content/config`.
2. THE Content_Admin_API SHALL call the group check for `Administrador` before any read or write, and WHEN a user outside that group calls a route, THE Content_Admin_API SHALL return the HTTP status 403.
3. WHEN an Administrator updates an Emergency_Contact or the Site_Config with valid data, THE Content_Admin_API SHALL write the item, set `updatedAt` to the current time, and return the stored item.
4. WHEN an Administrator deletes an Emergency_Contact, THE Content_Admin_API SHALL set `active` to false instead of removing the item, so that the verification history stays available.
5. THE Content_Admin_API SHALL record each write in the activity log with the Administrator identity, the item key, and the time, following the existing activity recording of the `admin` Lambda.
6. THE backend SHALL provide the Seed_Script `install/seed-site-content.ps1` that reads a JSON file under `database/seed/site-content.json` and writes its items to the Content_Table, creating missing items and updating existing ones.
7. WHEN the Seed_Script runs twice with the same file, THE Content_Table SHALL hold the same items after the second run as after the first (idempotence property).
8. THE Seed_Script SHALL validate every item with the rules of Requirement 19 criterion 7 before writing and SHALL stop with an error message that names the invalid item when validation fails.
9. WHEN `install/deploy.ps1` finishes, THE deployment SHALL run the Seed_Script only if the Content_Table has no items, so that a redeploy does not overwrite values edited by an Administrator.
10. THE IAM policy of the `admin` Lambda SHALL allow read and write on the Content_Table, and THE IAM policy of the Content_API Lambda SHALL allow only read access on the Content_Table.
11. THE seed file SHALL contain Emergency_Contacts only for the Initial_Countries and for `INTL`, SHALL set `isExample` to true on every Emergency_Contact, and SHALL allow the source name, the source URL, and the verification date to be absent.
12. WHEN an Administrator updates an Emergency_Contact through the Content_Admin_API with `isExample` equal to false, THE Content_Admin_API SHALL store the item without the example mark, so that real data replaces the seed examples without a redeploy.
13. THE Content_Admin_API SHALL accept Emergency_Contacts for any valid ISO 3166-1 alpha-2 country code, so that countries beyond the Initial_Countries can be added without a redeploy.
14. THE Client SHALL provide no administrator screen for the content in this feature, and THE Administrator SHALL update the content with the Content_Admin_API or the Seed_Script.

### Requirement 22: Client data access and cache

**User Story:** As a Visitor, I want the contact data to load fast and stay available, so that I can see it under poor connectivity.

#### Acceptance Criteria

1. THE Client SHALL fetch the Content_API through one repository class in `lib/features/info/` that follows the layered structure of the existing features, with the country code of the profile as the `country` parameter when a Session exists.
2. WHEN the Content_API returns a successful response, THE Client SHALL store the body and the `version` in browser local storage and SHALL reuse the stored body for up to 5 minutes without a new request.
3. WHEN the stored body is older than 5 minutes, THE Client SHALL request the Content_API again with the stored `ETag` and SHALL replace the stored body when the response changes.
4. WHILE the browser has no network connection, THE Client SHALL serve the stored body, whatever its age, and SHALL show the date of the stored version.
5. THE Client SHALL send no authentication header and no cookie with the Content_API request.
6. THE Client SHALL read the Content_API base URL from the same configuration source as the other API calls.

### Requirement 23: Public sources and copyright

**User Story:** As a maintainer, I want every page to rest on public information and show its sources, so that the platform respects copyright and readers can verify the facts.

#### Acceptance Criteria

1. THE Info_Content SHALL contain only facts, contact data, links, and text written in the authors' own words, and SHALL contain no passage copied from a source.
2. THE Info_Content SHALL contain no quotation longer than 15 consecutive words taken from any single source.
3. WHEN an Info_Page states a fact taken from a public source, THE Info_Page SHALL show a "Fuentes" (Spanish) or "Sources" (English) section listing a Source_Reference for each source used on that page.
4. THE Source_Reference SHALL show the source name, the source URL as a link that opens in a new tab with `rel="noopener noreferrer"`, and the consultation date.
5. THE Reference_Registry SHALL define each source once with a stable source key, the name, the URL, and the consultation date, and THE Info_Pages in both languages SHALL refer to the same source keys.
6. FOR ALL source keys, THE Spanish and English versions of an Info_Page SHALL list the same set of source keys (consistency property).
7. THE Client SHALL provide a unit test that fails when an Info_Page uses a source key missing from the Reference_Registry, or when the two language versions of a page list different source keys.
8. THE Resources page SHALL show the Source_Reference of each Emergency_Contact stored in the Content_Table, as stated in Requirement 9 criterion 6.
9. THE Reference_Registry SHALL include at least the sources named in the research findings of this document.
10. THE Legal_Pages SHALL state that they are drafts based on common practice and not copied from another site, WHILE the draft flag of Requirement 12 criterion 7 is true.

### Requirement 24: Complete bilingual content and parity

**User Story:** As a Visitor, I want every page to be complete in Spanish and English, so that I get the same information in either language.

#### Acceptance Criteria

1. THE Client SHALL provide the final Spanish and English text for all eleven Info_Pages, including titles, summaries, section texts, steps, checklists, FAQ questions and answers, table headings, button labels, and notices, with no placeholder, "TODO", or lorem-ipsum text.
2. THE Client SHALL store all static Info_Content in `lib/l10n/app_es.arb` and `lib/l10n/app_en.arb`, using the key prefix `info` followed by the page name (for example `infoAboutTitle`), with an `@key` description entry for each key that has placeholders.
3. THE Client SHALL store repeated lists such as the Guide_Page steps, the FAQ items, and the Sources section titles as numbered ARB keys (for example `infoGuideStep1Title`), and the number of numbered keys per list SHALL be equal in both Localization_Files.
4. THE Spanish and English Localization_Files SHALL contain the same set of `info` keys and the same placeholder names for each key (parity property).
5. THE Client SHALL provide a unit test that parses both Localization_Files and fails with the list of missing keys when the `info` key sets differ, when a value is empty, or when a key has different placeholder names in the two files.
6. THE Client SHALL provide a unit test that fails when a value of an `info` key equals the value of the same key in the other language and the key is not on an explicit allow-list of identical values (names, numbers, and URLs).
7. THE Client SHALL provide a unit test that fails when an Info_Page widget file contains a string literal with letters outside of imports, route paths, and keys.
8. WHEN `flutter gen-l10n` runs, THE Client SHALL generate the localization classes without warnings about untranslated messages.
9. THE Info_Content in Spanish and English SHALL state the same facts, numbers, and contact data, and THE Spanish text SHALL use neutral Latin American Spanish.
10. WHERE the Content_API returns an Emergency_Contact with text in only one language, THE Resources page SHALL show the available text, as stated in Requirement 9 criterion 13.

## Out of scope

- Changes to Cognito groups, the existing case, sighting, and user routes, or the existing tables.
- An administrator screen in the Client for editing the content. Updates use the Content_Admin_API or the Seed_Script.
- A contact form that stores messages, a blog, or a news section.
- Country-specific legal text. The Privacy policy and Terms of use are drafts that need review by a qualified lawyer before release.
- A live directory of organizations. The Emergency_Contacts are curated by hand. The initial seed holds example data for the Initial_Countries only, and verification against official sources is optional and recorded with `sourceName`, `sourceUrl`, and `verifiedAt` when it happens.
- Emergency_Contacts for countries other than the Initial_Countries in the seed file.
- Automatic translation of Emergency_Contact text at runtime.
