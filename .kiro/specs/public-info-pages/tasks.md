# Implementation Plan: Public Info Pages

## Overview

The plan builds the backend first (table, shared module, public `info-content` Lambda, admin routes, seed, deploy wiring), then the Flutter client (routing and guards, data layer, layout and source registry, ARB content, the eleven pages, shell wiring). The design uses concrete languages, so no language question applies: backend in JavaScript (Node, `fast-check`, existing test fakes) and client in Dart (Flutter, `glados`).

Property-test sub-tasks exist for all 27 Correctness Properties of the design. They are optional (`*`). Each property has its own sub-task.

Do not modify `requirements.md` or `design.md`.

## Tasks

- [x] 1. Backend content model and shared module
  - [x] 1.1 Create the Content_Table definition
    - Create `database/site-content.table.json` with name `__PREFIX__-site-content`, `PAY_PER_REQUEST`, SSE enabled, the `app` tag, string keys `pk` (HASH) and `sk` (RANGE), modeled on the existing table files
    - _Requirements: 19.1_

  - [x] 1.2 Implement `lambdas/shared/siteContent.js`
    - Export `CATEGORIES`, `LANGS`, `contactKey`, `contactToItem`, `itemToContact`, `validateContact`, `validateSiteConfig`, `publicContactsFor`
    - Validation: phone is 3–20 chars of digits, spaces, `+`, `-`, `(`, `)`; `url` and `sourceUrl` use `https`; email format; `verifiedAt` is a valid ISO 8601 date not later than today; at least one of `phone` or `url`; any valid ISO alpha-2 country code or `INTL` is accepted
    - `publicContactsFor` keeps only active contacts, filters by country ∪ `INTL` (or all when country is absent), strips `pk`, `sk`, `active`, and computes `version` as the maximum `updatedAt` of contributing items
    - Keep every function pure (no SDK calls)
    - _Requirements: 19.3, 19.4, 19.5, 19.6, 19.7, 20.4, 20.5, 20.7, 21.13_

  - [ ]* 1.3 Write property test for contact key encoding round trip
    - File: `tests/site-content-roundtrip.test.js` (`fast-check`)
    - **Property 13: Contact item key encoding and decoding round trip**
    - **Validates: Requirements 19.3, 19.4**

  - [ ]* 1.4 Write property test for write validation
    - File: `tests/site-content-validation.test.js`
    - **Property 14: Write validation accepts exactly the well-formed candidates**
    - **Validates: Requirements 19.7**

  - [ ]* 1.5 Write property test for country-code generality
    - File: `tests/site-content-countries.test.js`
    - **Property 23: The Content_Admin_API is not restricted to the Initial_Countries**
    - **Validates: Requirements 21.13**

- [x] 2. Public Content_API Lambda
  - [x] 2.1 Implement `lambdas/info-content/index.js` and public-route plumbing
    - Implement `getInfoContent` and export `handler` with `wrap`, following the design: validate `country` (`^[A-Z]{2}$` or `INTL`) and `lang` (`es`/`en`) with `HttpError(400, 'Datos inválidos', fields)`
    - Read with `QueryCommand` by `pk` only (`CONTACTS#<cc>`, `CONTACTS#INTL`, or all `CONTACTS#` partitions when country is absent, `SITE`, `SOURCES`); never `ScanCommand`
    - Compute a SHA-256 `ETag` over the body, return 304 on matching `If-None-Match`, set `Cache-Control: public, max-age=300, stale-while-revalidate=86400`
    - Return 503 with a generic message on a table read error, logging only `err.name`
    - Add `GET /public/info-content` to `UNGUARDED_ROUTES` in `lambdas/shared/http.js`; ensure the CORS allowed methods include `DELETE` (needed by the admin delete route) without changing behavior of existing routes
    - Return no personal data
    - _Requirements: 20.2, 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9, 20.10, 20.12, 21.13_

  - [x] 2.2 Declare the new routes in `api_gateway/routes.json`
    - Add `GET /public/info-content` (`fn: info-content`, `auth: false`, optional `country` and `lang` query fields)
    - Add `GET /admin/info-content`, `PUT /admin/info-content/contacts/{countryCode}/{contactId}`, `DELETE /admin/info-content/contacts/{countryCode}/{contactId}`, `PUT /admin/info-content/config` (`fn: admin`, `auth: true`)
    - Add a throttling entry for the public route where the existing deployment defines throttling for public routes
    - Confirm `api_gateway/build-openapi.js` compiles the file
    - _Requirements: 20.1, 20.11, 21.1_

  - [ ]* 2.3 Write property test for the Content_API projection
    - File: `tests/info-content-projection.test.js`; call `publicContactsFor` and the handler with the in-memory fake extended with a `site-content` table in `tests/helpers/fakes.js`
    - **Property 16: Content_API returns exactly the active, correctly-scoped, field-stripped projection**
    - **Validates: Requirements 20.4, 20.5, 20.7, 23.8**

  - [ ]* 2.4 Write property test for query parameter validation
    - File: `tests/info-content-params.test.js`
    - **Property 17: Country and language query parameters are validated consistently**
    - **Validates: Requirements 20.6**

  - [ ]* 2.5 Write property test for ETag and conditional requests
    - File: `tests/info-content-etag.test.js`
    - **Property 18: ETag reflects the response body and conditional requests short-circuit**
    - **Validates: Requirements 20.8**

  - [ ]* 2.6 Write unit tests for the Content_API handler and route declarations
    - File: `tests/info-content-handler.test.js`
    - Cover: only `QueryCommand` calls are issued (no scan); 503 on table failure with no payload logged; 400 body shape; `Cache-Control` header; `GET /public/info-content` is in `UNGUARDED_ROUTES`; the five new routes exist in `routes.json` with the correct `auth` flag
    - _Requirements: 20.1, 20.2, 20.3, 20.8, 20.9, 20.10, 18.7_

- [x] 3. Content_Admin_API routes in the `admin` Lambda
  - [x] 3.1 Implement the four admin handlers in `lambdas/admin/index.js`
    - Add `getInfoContentAdmin`, `putContact`, `deleteContact`, `putConfig` to `ROUTES`; each calls `needGroup(event, 'Administrador')` first
    - `putContact` and `putConfig` validate with `validateContact` and `validateSiteConfig`, reply `HttpError(400, 'Datos inválidos', invalidFields)` before any write, set `updatedAt` to the request time, write with `PutCommand` and return the stored item; accept `isExample: false`
    - `deleteContact` uses `UpdateCommand` to set `active = false` (never `DeleteCommand`)
    - Call `recordActivity` for each write with the administrator identity, item key and time (e.g. `ADMIN_INFO_CONTACT_UPDATED`)
    - Add `TABLE_SITE_CONTENT` to the admin Lambda configuration used by tests
    - _Requirements: 19.8, 21.1, 21.2, 21.3, 21.4, 21.5, 21.12, 21.13_

  - [ ]* 3.2 Write property test for invalid-write rejection
    - File: `tests/admin-info-content-invalid.test.js`
    - **Property 15: Invalid writes are rejected with 400 and the exact invalid-field list**
    - **Validates: Requirements 19.8**

  - [ ]* 3.3 Write property test for non-administrator access
    - File: `tests/admin-info-content-authz.test.js`
    - **Property 19: Content_Admin_API routes are closed to non-administrators**
    - **Validates: Requirements 21.2**

  - [ ]* 3.4 Write property test for verbatim administrator writes
    - File: `tests/admin-info-content-write.test.js`
    - **Property 20: Valid administrator writes are stored verbatim with a fresh `updatedAt`**
    - **Validates: Requirements 21.3**

  - [ ]* 3.5 Write property test for soft delete
    - File: `tests/admin-info-content-delete.test.js`
    - **Property 21: Deleting a contact flips `active` without removing the item**
    - **Validates: Requirements 21.4**

  - [ ]* 3.6 Write unit test for activity recording
    - File: `tests/admin-info-content-activity.test.js`, mirroring `admin-user-status.test.js`
    - Assert `recordActivity` receives the administrator `sub`, the item key and a timestamp
    - _Requirements: 21.5, 18.7_

- [x] 4. Seed data, seed script, and deployment wiring
  - [x] 4.1 Create `database/seed/site-content.json`
    - Contacts only for `US`, `BO`, `INTL`, every one with `isExample: true`; include 911 and 1-800-THE-LOST (US), the Bolivia emergency and child-protection numbers, and 116 000 (`INTL`, EU child helpline), plus emotional-support entries with ES/EN names and notes
    - `config` with `contactEmail: null` and ES/EN `responseTimeText`
    - `sources` covering every source named in the research findings of `requirements.md`, with the consultation date set to the day of writing
    - `sourceName`, `sourceUrl` and `verifiedAt` may be absent on contacts
    - _Requirements: 9.5, 21.11, 23.9_

  - [x] 4.2 Implement `install/seed-site-content.ps1` and its Node helper
    - Add a small Node entry point under `install/lib/` that loads the seed file, validates every item with `validateContact` and `validateSiteConfig` from `lambdas/shared/siteContent.js`, and exits non-zero naming the invalid item and fields before writing it
    - The PowerShell script writes each item with `PutItem` (overwrite, so a second run is a no-op) using the prefix and region conventions of the other `install/*.ps1` scripts
    - _Requirements: 21.6, 21.7, 21.8_

  - [x] 4.3 Wire the table, Lambda, IAM and seed guard into deployment
    - `install/deploy.ps1`: add `site-content` to `$TableFiles`, add `info-content` to the `$functions` loop with its own package and `TABLE_SITE_CONTENT`, pass `TABLE_SITE_CONTENT` to `admin`, and after table creation run `install/seed-site-content.ps1` only when a `COUNT` scan of the table returns zero
    - `install/iam-policy.json` (or the per-function policy source used by the repo): `info-content` gets only `GetItem`/`Query` on the table; `admin` gets read and write on it
    - _Requirements: 19.2, 21.9, 21.10_

  - [ ]* 4.4 Write property test for seed idempotence
    - File: `tests/seed-site-content.test.js`, applying the seed logic to the in-memory fake twice
    - **Property 22: Re-running the Seed_Script is a no-op on table state**
    - **Validates: Requirements 21.7**

  - [ ]* 4.5 Write example tests for infrastructure and seed files
    - File: `tests/site-content-config.test.js`
    - Check: table JSON shape matches other table files; every seed contact has `isExample: true` and `countryCode` in `{US, BO, INTL}`; `site-content` is in `$TableFiles`; `TABLE_SITE_CONTENT` is passed to the right functions; the seed-only-if-empty guard exists; IAM actions for `info-content` are read-only
    - _Requirements: 19.1, 19.2, 21.9, 21.10, 21.11, 18.7_

- [x] 5. Checkpoint - Backend complete
  - Ensure all tests pass, ask the user if questions arise.

- [x] 6. Client routing and guards
  - [x] 6.1 Add Info_Page routes to `route_codec.dart`
    - Add the eleven `RouteKind` values before `notFound`, the eleven `routeTemplates` entries, matching `AppRoute` factory constructors, and `RouteCodec.parse` branches in the single-segment `case 1:` block (including `help/missing-person` and `how-it-works` as handled by the existing path logic); keep every existing route unchanged
    - Trailing slashes (`/about/`) resolve to the same kind
    - _Requirements: 1.1, 1.5, 1.7_

  - [x] 6.2 Add Info_Page kinds to `publicRoutes` in `guards.dart`
    - Add the eleven kinds; leave `decideRedirectFor` unchanged
    - _Requirements: 1.2, 1.3, 1.4, 1.7_

  - [ ]* 6.3 Write property test for the route round trip
    - Extend the generators in `test/core/routing/route_codec_property_test.dart`
    - **Property 1: Info_Page route round trip**
    - **Validates: Requirements 1.6**

  - [ ]* 6.4 Write property test for guard behavior
    - Extend `test/core/routing/route_guard_property_test.dart`
    - **Property 2: Info_Page routes never redirect, regardless of session or profile state**
    - **Validates: Requirements 1.3, 1.4**

  - [ ]* 6.5 Write unit tests for routes and guards
    - Cover each of the eleven paths parsing to its kind, trailing-slash parsing, membership in `publicRoutes`, and unchanged behavior of existing routes
    - _Requirements: 1.1, 1.2, 1.5, 1.7, 18.1_

- [x] 7. Client data layer and state
  - [x] 7.1 Create the models in `lib/features/info/data/`
    - `emergency_contact.dart` (`EmergencyContact`), `site_config.dart` (`SiteConfig`), `source_entry.dart` (`SourceEntry`), `info_content_response.dart` (`InfoContentResponse`) with `fromJson`/`toJson`, built with the tolerant readers of `json_helpers.dart`; a missing envelope or non-list `contacts` raises a parse error that the repository treats as malformed
    - _Requirements: 9.10, 9.12, 19.4, 19.5, 19.6_

  - [x] 7.2 Implement the repository, route, and Built_In_Fallback
    - Add `ApiRoutes.infoContent = ApiRoute('GET', '/public/info-content', auth: false)` with `country` and `lang` query support
    - `lib/features/info/data/info_content_repository.dart`: `InfoContentRepository`, `ApiInfoContentRepository`, the pure `FetchStrategy` and `decideFetchStrategy`; store body, `ETag` and `version` in `KeyValueStore`, reuse for 5 minutes, revalidate with `If-None-Match`, serve stale offline with the cached date, 10-second timeout, fall back to cache and then to the fallback list; send no auth header or cookie
    - `builtin_fallback.dart`: `const` list of `INTL` contacts only, all `isExample: true` (including 116 000)
    - Read the base URL from the same configuration as other API calls; add no package
    - _Requirements: 9.2, 9.5, 9.12, 16.5, 22.1, 22.2, 22.3, 22.4, 22.5, 22.6_

  - [x] 7.3 Implement `InfoContentCubit`
    - File: `lib/features/info/bloc/info_content_cubit.dart`; states `loading`, `loaded`, `errorWithCache`, `errorWithFallback`; `fetch({country})` and a retry action
    - _Requirements: 9.11, 9.12, 11.2_

  - [ ]* 7.4 Write property test for the response round trip
    - File: `test/features/info/info_content_roundtrip_test.dart` (`glados`, 100 runs)
    - **Property 7: Content_API response round trip**
    - **Validates: Requirements 9.10**

  - [ ]* 7.5 Write property test for the fetch strategy
    - File: `test/features/info/fetch_strategy_test.dart`
    - **Property 24: Client fetch strategy is a deterministic function of cache age and connectivity**
    - **Validates: Requirements 22.2, 22.3, 22.4**

  - [ ]* 7.6 Write unit tests for the parser and serializer
    - Cover valid parsing, the round trip, a malformed envelope, and a malformed single contact degrading field by field
    - _Requirements: 9.10, 9.12, 18.5_

  - [ ]* 7.7 Write unit tests for the repository and cubit
    - Cover the cache window, `If-None-Match` revalidation, offline stale serving, fallback order, and cubit state transitions; assert no `Authorization` header is sent
    - _Requirements: 9.12, 22.2, 22.3, 22.4, 22.5, 18.6_

- [x] 8. Presentation helper logic
  - [x] 8.1 Implement pure helpers in `lib/features/info/presentation/`
    - `groupContacts(contacts, viewerCountry)` (viewer country first, no loss), `lastReviewed(contacts)` (maximum `verifiedAt` or null), `localizedText(es, en, lang)` (requested language, else the other), and `hasExampleContacts(contacts)`
    - _Requirements: 9.1, 9.3, 9.6, 9.13, 9.15, 24.10_

  - [ ]* 8.2 Write property test for grouping
    - File: `test/features/info/contact_grouping_test.dart`
    - **Property 5: Emergency_Contacts are grouped by country without loss**
    - **Validates: Requirements 9.1, 9.3**

  - [ ]* 8.3 Write property test for the last reviewed date
    - File: `test/features/info/last_reviewed_test.dart`
    - **Property 6: "Last reviewed" date equals the maximum verification date**
    - **Validates: Requirements 9.6**

  - [ ]* 8.4 Write property test for language fallback
    - File: `test/features/info/localized_text_test.dart`
    - **Property 8: Displayed contact text falls back to the other language only when needed**
    - **Validates: Requirements 9.13, 24.10**

- [x] 9. Shared layout and Reference_Registry
  - [x] 9.1 Implement `InfoSourceRef` and `InfoReferenceRegistry`
    - Files: `info_source_ref.dart` and the registry in `lib/features/info/presentation/`; one entry per source named in the research findings, with stable keys, name, URL and consultation date (date of writing)
    - Add a `SourcesSection` widget rendering name, link (new tab, `rel="noopener noreferrer"`) and date
    - _Requirements: 23.3, 23.4, 23.5, 23.9_

  - [x] 9.2 Implement `InfoPageLayout` and `InfoSection`
    - File: `info_page_layout.dart`; title as semantic h1, section titles as semantic h2, optional summary and `heroBanner`, back control (previous screen or Portal), "Compartir"/"Share" action copying the page URL and showing a confirmation, sources section, text column capped for lines of at most 80 characters above 840 px, scaling-safe layout, reduced-motion respect, visible focus, theme-based colors, and a browser tab title of page title followed by the App_Name
    - Use only localized strings from ARB (shared `info` keys added in task 10.1)
    - _Requirements: 2.8, 14.6, 15.1, 15.2, 15.3, 15.4, 15.5, 15.7, 15.8, 15.9, 17.1, 23.3_

  - [ ]* 9.3 Write property test for source keys
    - File: `test/features/info/source_registry_test.dart`
    - **Property 27: Every cited source key exists in the Reference_Registry**
    - **Validates: Requirements 23.5, 23.6, 23.7**

- [x] 10. Localization content (final ES and EN)
  - [x] 10.1 Write shared keys and the Hub, About, and Guide content
    - Edit `lib/l10n/app_es.arb` and `app_en.arb` with the `info` prefix: shared labels (Información/Information, share, back, sources, last reviewed, example badge and notice, retry, footer link labels, legal draft notice, effective date and version), then Hub, About (purpose, name origin, four roles, limits, channels), and Guide (highlighted no-wait block, urgent cases, eight ordered steps as numbered keys, preparation list, actions to avoid, account and WhatsApp requirement, after-found steps, "Registrar un caso"/"Register a case")
    - Neutral Latin American Spanish; own-words text, no quotation over 15 words; no placeholder text; `@key` entries for keys with placeholders; run `flutter gen-l10n`
    - Add Portal link text "¿Qué hago si alguien desaparece?" / "What to do if someone goes missing" and login/register links to Privacy and Terms
    - _Requirements: 2.3, 2.6, 2.7, 3.1, 3.3, 3.4, 4.1, 4.2, 4.3, 4.4, 4.5, 5.1, 5.2, 5.3, 5.4, 5.5, 5.6, 5.9, 14.1, 23.1, 23.2, 24.1, 24.2, 24.3, 24.9_

  - [x] 10.2 Write How it works, Prevention, and Safe sharing content
    - Stages, four case statuses, sighting and Match_Score explanation, Portal distance ordering, role-by-action table headings and cells; Prevention lists (preparedness, children and teenagers, older adults, travel or migration, warning signs); Safe sharing (public vs private fields matching name, age, photo, last seen address, last seen time and status; scam warning; tips via sighting form or police; verify in Portal; remove posts when found; avoid home address and routine; account protection)
    - Same ARB conventions and `flutter gen-l10n` as 10.1
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 7.1, 7.2, 7.3, 7.4, 7.5, 8.1, 8.2, 8.3, 8.4, 8.5, 8.6, 8.7, 14.1, 23.1, 23.2, 24.1, 24.2, 24.3, 24.9_

  - [x] 10.3 Write Resources, FAQ, and Contact content
    - Resources: category names, region labels, ambiguous-loss explanation, no-service-operated statement, empty-country message, error notice, example notice; FAQ: five topic groups and the seven required questions with answers consistent with the flutter-web-client and missing-persons-serverless-platform specs, as numbered keys, plus no-results message; Contact: topics, no-reports statement, channel-unavailable message, default response-time text
    - Same ARB conventions and `flutter gen-l10n`
    - _Requirements: 9.1, 9.4, 9.8, 9.9, 9.12, 9.14, 9.15, 10.1, 10.3, 10.5, 10.6, 11.2, 11.4, 11.5, 11.6, 14.1, 23.1, 23.2, 24.1, 24.2, 24.3, 24.9_

  - [x] 10.4 Write Privacy and Terms content
    - Privacy: data categories, purposes and recipients (AWS, Kapso, Facebook, TikTok), public vs restricted case fields, access/correction/removal requests with Contact link, browser storage and Cookie_Free statement, effective date, version, `infoLegalDraft` flag set to true, facial matching limited to the missing-person case; Terms: information tools not emergency services, true-information duty and relationship requirement, prohibited conduct, responsibility and account disabling, status change or removal of cases, effective date and version, link to Privacy; draft-not-copied statement
    - Same ARB conventions and `flutter gen-l10n` with no untranslated-message warnings
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.6, 12.7, 12.8, 13.1, 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 14.1, 23.10, 24.1, 24.8, 24.9_

  - [ ]* 10.5 Write localization parity and translation tests
    - File: `test/features/info/info_arb_test.dart`: parity of `info` keys, non-empty values, equal placeholder names (failing with the list of missing keys), equal counts for numbered key lists, and identical-value detection with an explicit allow-list
    - **Property 25: Localization key parity between Spanish and English**
    - **Property 26: No accidental identical translation outside the allow-list**
    - **Validates: Requirements 14.4, 14.5, 24.3, 24.4, 24.5, 24.6**

- [x] 11. Info_Page widgets
  - [x] 11.1 Implement `InfoHubPage`
    - Guide card first and marked as the emergency entry, one card per other page with icon, title, one-sentence summary and navigation, emergency banner with link to Resources
    - _Requirements: 3.1, 3.2, 3.3, 3.4_

  - [x] 11.2 Implement `AboutPage`
    - Sections per Requirement 4, links to Guide, How it works and Privacy, logo with the App_Name
    - _Requirements: 4.1, 4.2, 4.3, 4.4, 4.5, 4.6, 4.7_

  - [x] 11.3 Implement `GuidePage`
    - Highlighted no-wait block, urgent-case link to Resources, ordered steps, preparation list, actions to avoid, account requirements, after-found steps, in-memory checklist (toggle state kept in widget state only), "Registrar un caso" action that goes to login with the case registration return location when anonymous and to case registration for `Denunciante`; source keys list `const`
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 5.5, 5.6, 5.7, 5.8, 5.9, 5.10, 23.3_

  - [x] 11.4 Implement `HowItWorksPage`
    - Ordered stages, status explanations, sighting explanation, Portal ordering explanation, role-by-action table (roles as columns, readable at 320 px), links to registration and Portal
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6_

  - [x] 11.5 Implement `PreventionPage`
    - Five lists and a link to Resources; declare cited source keys
    - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 23.3_

  - [x] 11.6 Implement `SafeSharingPage`
    - Public and private field lists, scam warning, tip channel, verification, post removal, avoid-list, account protection; declare cited source keys
    - _Requirements: 8.1, 8.2, 8.3, 8.4, 8.5, 8.6, 8.7, 23.3_

  - [x] 11.7 Implement `ResourcesPage`
    - Consume `InfoContentCubit`; loading indicator with static sections visible; contacts grouped by country with viewer country first; name and notes via `localizedText`; `tel:` links and external links in a new tab with `rel="noopener noreferrer"`; example badge per `isExample`; example notice when any example contact; "Última revisión"/"Last reviewed" date; Source_Reference per contact; empty-country message with INTL contacts; error notice with retry on cache or fallback; ambiguous-loss section and emotional-support list; platform-does-not-operate statement
    - _Requirements: 9.1, 9.3, 9.4, 9.5, 9.6, 9.7, 9.8, 9.9, 9.11, 9.12, 9.13, 9.14, 9.15, 23.3, 23.8_

  - [x] 11.8 Implement `FaqPage` with search normalizer
    - Five topic groups, expandable items operable by keyboard and pointer, search field using a pure `normalizeForSearch` (case and accent folding, idempotent), no-results message with link to Contact
    - _Requirements: 10.1, 10.2, 10.3, 10.4, 10.5, 10.6_

  - [x] 11.9 Implement `ContactPage`
    - Consume `InfoContentCubit`; `mailto:` link only when a non-empty `contactEmail` is available from a response or cache, otherwise the unavailable message; no-reports statement with links to Guide and Resources; topics list; response-time text from ARB; no form; no email literal in code
    - _Requirements: 11.1, 11.2, 11.3, 11.4, 11.5, 11.6, 11.7_

  - [x] 11.10 Implement `PrivacyPage` and `TermsPage`
    - Sections per Requirements 12 and 13, effective date and version from ARB, legal-draft notice shown while the draft flag is true, links to Contact and Privacy, source keys declared where facts are cited
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.6, 12.7, 12.8, 13.1, 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 23.3, 23.10_

  - [ ]* 11.11 Write widget tests for static pages in ES and EN
    - File: `test/features/info/info_pages_widget_test.dart`: open each of the eleven pages in both locales and check the page title and key fixed content (About roles, Guide steps, role table, FAQ question set, Privacy and Terms sections, legal-draft notice)
    - _Requirements: 3.1, 4.3, 5.3, 6.5, 10.3, 12.7, 14.2, 18.3_

  - [ ]* 11.12 Write property test for the Guide checklist
    - File: `test/features/info/guide_checklist_test.dart`
    - **Property 4: Guide_Page checklist state reflects toggle parity**
    - **Validates: Requirements 5.10**

  - [ ]* 11.13 Write property test for the example badge
    - File: `test/features/info/example_badge_test.dart`
    - **Property 9: The example badge is shown exactly for example contacts**
    - **Validates: Requirements 9.14**

  - [ ]* 11.14 Write property test for the example notice
    - File: `test/features/info/example_notice_test.dart`
    - **Property 10: The example-data notice is shown exactly when the list contains an example contact**
    - **Validates: Requirements 9.15**

  - [ ]* 11.15 Write property test for FAQ search
    - File: `test/features/info/faq_search_test.dart`
    - **Property 11: FAQ search matches are accent- and case-insensitive, and the normalizer is idempotent**
    - **Validates: Requirements 10.4**

  - [ ]* 11.16 Write property test and state tests for Contact and Resources
    - File: `test/features/info/contact_resources_states_test.dart`: Contact email-link property plus widget tests of loading, success, empty-country, error-with-cache and error-without-cache for Resources and Contact
    - **Property 12: Contact page shows the email link exactly when a usable Contact_Email is available**
    - **Validates: Requirements 11.1, 11.2, 18.6**

- [x] 12. App wiring and navigation
  - [x] 12.1 Add `infoContent` to `AppDependencies`
    - Build `ApiInfoContentRepository` from the shared `ApiClient`, `KeyValueStore` and clock in `AppDependencies.create`, like `portal`, `admin` and `users`
    - _Requirements: 16.6, 22.1, 22.6_

  - [x] 12.2 Register the eleven route builders in `route_builders.dart`
    - Add entries wrapped with `shell(route, ...)`; Resources and Contact get a `BlocProvider<InfoContentCubit>` that fetches with the Session country code when present and without it otherwise
    - _Requirements: 9.3, 16.1, 16.6, 22.1_

  - [x] 12.3 Add `InfoFooter` and the "Información" destination to `AppShell`
    - New `info_footer.dart` with eleven links using `routeTemplates` and ARB labels that navigate with `context.go`; show it under the content on public screens and on signed-in screens with a navigation entry; add the unconditional "Información"/"Information" destination (anonymous and signed-in) pointing to `/info`; mark it selected for any Info_Page path
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5_

  - [x] 12.4 Add Portal, login, and registration links
    - Portal: visible link to the Guide_Page; login and registration screens: links to Privacy and Terms
    - _Requirements: 2.6, 2.7_

  - [ ]* 12.5 Write property test for the selected destination
    - File: `test/app_wiring/info_destination_selected_test.dart`
    - **Property 3: The "Información" destination is selected while any Info_Page is open**
    - **Validates: Requirements 2.5**

  - [ ]* 12.6 Write widget tests for footer and navigation
    - Each footer link opens its page; "Información" destination present for anonymous users and every `ProfileGroup`; Portal, login and registration links work
    - _Requirements: 2.1, 2.3, 2.6, 2.7, 18.4_

- [x] 13. Static quality checks and documentation
  - [ ]* 13.1 Write static source tests
    - File: `test/features/info/info_static_test.dart`: no string literal with letters in `lib/features/info/**/*.dart` outside imports, route paths and ARB keys; no email address under `lib/`, `assets/`, `web/`; no `CONTACT_EMAIL` define; no third-party script or font added; no new dependency in `pubspec.yaml`
    - _Requirements: 11.3, 14.1, 16.3, 16.5, 24.7_

  - [x] 13.2 Add the Info_Page paths to the sitemap or deployment documentation
    - Update an existing sitemap if present, otherwise the deployment documentation, with the eleven paths; confirm path URL strategy is already used and make no change if so
    - _Requirements: 17.2, 17.3_

- [x] 14. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Property tests validate universal correctness properties, one sub-task per design property (1–27)
- Test files named per task are separate so tasks in the same wave do not write to the same file
- Tasks 10.1–10.4 each edit both ARB files and are therefore scheduled in different waves

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2"] },
    { "id": 1, "tasks": ["1.3", "1.4", "1.5", "2.1", "3.1", "4.1"] },
    { "id": 2, "tasks": ["2.2", "4.2"] },
    { "id": 3, "tasks": ["2.3", "2.4", "2.5", "2.6", "3.2", "3.3", "3.4", "3.5", "3.6", "4.3", "4.4"] },
    { "id": 4, "tasks": ["4.5"] },
    { "id": 5, "tasks": ["5"] },
    { "id": 6, "tasks": ["6.1", "7.1", "9.1", "10.1"] },
    { "id": 7, "tasks": ["6.2", "7.2", "8.1", "9.2", "10.2"] },
    { "id": 8, "tasks": ["6.3", "6.4", "6.5", "7.3", "7.4", "7.5", "7.6", "8.2", "8.3", "8.4", "9.3", "10.3"] },
    { "id": 9, "tasks": ["7.7", "10.4"] },
    { "id": 10, "tasks": ["10.5", "11.1", "11.2", "11.3", "11.4", "11.5", "11.6", "11.7", "11.8", "11.9", "11.10", "12.1"] },
    { "id": 11, "tasks": ["11.11", "11.12", "11.13", "11.14", "11.15", "11.16", "12.2", "12.3", "12.4"] },
    { "id": 12, "tasks": ["12.5", "12.6", "13.1", "13.2"] },
    { "id": 13, "tasks": ["14"] }
  ]
}
```
