# Design Document

## Overview

This feature adds eleven static information pages to the Client (`flutter_client`) and a small, narrowly-scoped backend surface that keeps two pieces of that content editable without a redeploy: the emergency-contact directory and the support contact email.

The design has two halves that depend on each other only through one HTTP contract:

1. **Client (`flutter_client/lib/features/info/`)** — eleven routes, a shared page layout, and bilingual static content stored in the existing ARB files. Two of the eleven pages (Resources, Contact) also read from a backend endpoint.
2. **Backend** — one new DynamoDB table (`site-content`), one public read-only Lambda route (`GET /public/info-content`), four administrator-only routes on the existing `admin` Lambda, and a seed script.

Everything else (nine of the eleven pages, the footer, the hub, navigation) is pure, static Flutter code with no new backend dependency, matching Requirement 16.

### Key design decisions

| Decision | Rationale |
|---|---|
| Reuse `admin` Lambda for Content_Admin_API instead of a new function | The admin Lambda already has the `needGroup(event, 'Administrador')` pattern, `recordActivity` wiring, and IAM role; adding four routes avoids a new Lambda, role, and package to maintain. |
| New Lambda (`info-content`) for the public `Content_API` instead of adding it to `cases` | The `cases` Lambda's IAM role has no reason to gain read-only access to a new table, and `UNGUARDED_ROUTES` already isolates the "no auth" surface by route key, not by function. A dedicated function keeps the unauthenticated attack surface to its own role (read-only on `site-content`) and its own code, mirroring how `poster`/`report`/`publisher` are separate single-purpose functions. |
| Single DynamoDB table with three item shapes (`CONTACTS#<cc>`, `SITE#CONFIG`, `SOURCES#<key>`) | Matches the single-table pattern already used by every other table in `database/*.table.json` (`pk`/`sk` composite key, `PAY_PER_REQUEST`, SSE, `app` tag). One table avoids a second GSI-heavy table for what is a small, low-traffic content set. |
| Soft delete (`active=false`) instead of `DeleteItem` | Requirement 19.4/21.4 asks to keep verification history; this also lets `GET /public/info-content` use a single `Query` by `pk` and filter in code instead of needing a GSI on `active`. |
| Client-side 5-minute cache in `KeyValueStore`, keyed by `ETag` | Matches the existing offline/stale-while-revalidate pattern implied by Requirement 22 without adding a new package; `KeyValueStore` and `ApiClient` already exist and are reused unchanged. |
| One shared `InfoPageLayout` widget for all eleven pages | Requirement 15.4 asks for a single shared layout; this also makes the ARB-key-parity and "no string literal" static tests (Requirements 18.1, 24.7) cheap to write once. |

## Architecture

### Client architecture

```mermaid
graph TD
    subgraph "lib/features/info/"
        Hub[InfoHubPage /info]
        Pages["9 static pages\n/about /help/missing-person /how-it-works\n/prevention /safe-sharing /faq\n/privacy /terms"]
        Resources[ResourcesPage /resources]
        Contact[ContactPage /contact]
        Layout[InfoPageLayout]
        Repo[InfoContentRepository]
        Bloc[InfoContentCubit]
    end
    Hub --> Layout
    Pages --> Layout
    Resources --> Layout
    Contact --> Layout
    Resources --> Bloc
    Contact --> Bloc
    Bloc --> Repo
    Repo -->|ApiClient.call ApiRoutes.infoContent| API[(GET /public/info-content)]
    Repo -->|read/write| KV[(KeyValueStore)]

    subgraph "app_wiring"
        RouteBuilders[route_builders.dart]
        Shell[AppShell]
        Footer[InfoFooter]
    end
    RouteBuilders --> Hub
    RouteBuilders --> Pages
    RouteBuilders --> Resources
    RouteBuilders --> Contact
    Shell --> Footer
    Footer -.->|context.go| RouteBuilders
```

The feature follows the same three-layer shape as every other feature folder (`bloc/`, `data/`, `presentation/`), with one addition: because nine of the eleven pages have no bloc (they render only ARB strings), they are plain `StatelessWidget`s built directly by `route_builders.dart`, with no `data/` layer at all. Only Resources and Contact need `bloc/` (an `InfoContentCubit`) and `data/` (`InfoContentRepository`).

### Backend architecture

```mermaid
graph TD
    Visitor -->|GET /public/info-content| APIGW[API Gateway]
    Admin -->|GET/PUT/DELETE /admin/info-content/...| APIGW
    APIGW -->|auth:false, in UNGUARDED_ROUTES| InfoContentFn[info-content Lambda]
    APIGW -->|auth:true, Cognito authorizer| AdminFn[admin Lambda]
    InfoContentFn -->|Query pk=CONTACTS#cc / CONTACTS#INTL / SITE / SOURCES, read-only IAM| Table[(DynamoDB\n PREFIX-site-content)]
    AdminFn -->|needGroup Administrador\nGetItem/PutItem/UpdateItem, read-write IAM| Table
    AdminFn -->|recordActivity| Activity[(PREFIX-activity)]
    SeedScript[install/seed-site-content.ps1] -->|PutItem, idempotent| Table
    Deploy[install/deploy.ps1] -->|creates table, runs seed only if empty| Table
    Deploy -->|creates table, runs seed only if empty| SeedScript
```

`info-content` is deployed like `cases`/`sightings`/`poster` (own IAM role, own environment variables, own package in `$Build\info-content.zip`), following the existing `deploy.ps1` loop over `$functions`.

## Components and Interfaces

### 1. Client routing (`core/routing/`)

`RouteKind` gains eleven variants and `routeTemplates` gains eleven path entries. `AppRoute` gains eleven matching factory constructors (no parameters — none of the Info_Page paths carry an id). `publicRoutes` in `guards.dart` gains the same eleven kinds.

```dart
enum RouteKind {
  // ... existing values unchanged ...
  infoHub, infoAbout, infoGuide, infoHowItWorks, infoPrevention,
  infoSafeSharing, infoResources, infoFaq, infoContact, infoPrivacy, infoTerms,
  notFound, // stays last
}

const Map<RouteKind, String> routeTemplates = {
  // ... existing entries unchanged ...
  RouteKind.infoHub: '/info',
  RouteKind.infoAbout: '/about',
  RouteKind.infoGuide: '/help/missing-person',
  RouteKind.infoHowItWorks: '/how-it-works',
  RouteKind.infoPrevention: '/prevention',
  RouteKind.infoSafeSharing: '/safe-sharing',
  RouteKind.infoResources: '/resources',
  RouteKind.infoFaq: '/faq',
  RouteKind.infoContact: '/contact',
  RouteKind.infoPrivacy: '/privacy',
  RouteKind.infoTerms: '/terms',
  RouteKind.notFound: '/not-found',
};
```

`RouteCodec.parse`'s `switch (segs.length)` grows one `case 1` and one `case 2` branch (`/help/missing-person`, `/how-it-works` are single segments with a hyphen, not two segments — every Info_Page path is exactly one path segment after inspecting the table above, so **all eleven new routes are added to the existing `case 1:` block**, keyed by `segs[0]`). This keeps `_segmentsOf` and `parse` as simple additions with no new branching structure, preserving Requirement 1.7 (existing routes untouched).

`guards.dart`:

```dart
const Set<RouteKind> publicRoutes = {
  RouteKind.portal, RouteKind.publicCase, RouteKind.login, RouteKind.register,
  RouteKind.forgotPassword,
  RouteKind.infoHub, RouteKind.infoAbout, RouteKind.infoGuide, RouteKind.infoHowItWorks,
  RouteKind.infoPrevention, RouteKind.infoSafeSharing, RouteKind.infoResources,
  RouteKind.infoFaq, RouteKind.infoContact, RouteKind.infoPrivacy, RouteKind.infoTerms,
};
```

No change to `decideRedirectFor`: because the function already returns `null` for any `isPublicRoute(kind)` before checking `signedIn`, adding the eleven kinds to `publicRoutes` is the only change needed to satisfy Requirement 1.3/1.4.

### 2. `lib/features/info/presentation/info_page_layout.dart`

The one shared structural widget required by Requirement 15.4:

```dart
class InfoSection {
  const InfoSection({required this.title, required this.body, this.icon});
  final String title;
  final Widget body; // pre-built, localized content (text, lists, tables)
  final IconData? icon;
}

class InfoPageLayout extends StatelessWidget {
  const InfoPageLayout({
    super.key,
    required this.title,
    this.summary,
    required this.sections,
    this.sources = const <InfoSourceRef>[],
    this.heroBanner, // e.g. the Guide_Page emergency block, the Info_Hub banner
  });
  final String title;      // page title — also sets the semantic h1 and tab title
  final String? summary;
  final List<InfoSection> sections; // each becomes a semantic h2
  final List<InfoSourceRef> sources; // renders "Fuentes"/"Sources" section (Req 23.3)
  final Widget? heroBanner;
}
```

`InfoPageLayout` is responsible for the cross-cutting Requirement 15 concerns in one place: constraining text width to 80 characters past 840px (Req 15.3), ordered semantic headings (Req 15.5), the back control (Req 2.8), the "Compartir" action (Req 17.1), and the Sources section (Req 23.3/23.4). Every page builds its content as a list of `InfoSection`s and hands it to this widget, so none of the eleven page files re-implements layout.

### 3. `lib/features/info/presentation/info_source_ref.dart` and the Reference_Registry

```dart
class InfoSourceRef extends Equatable {
  const InfoSourceRef({required this.key, required this.name, required this.url, required this.consultedAt});
  final String key;      // stable key, e.g. 'mn-dps-dont-wait'
  final String name;
  final String url;
  final String consultedAt; // ISO 8601 date, e.g. '2025-01-15'
}

/// The single Reference_Registry (Requirement 23.5). Both language ARB files
/// reference these same keys; the registry itself is not translated (name/url/date
/// are language-independent facts).
class InfoReferenceRegistry {
  const InfoReferenceRegistry._();
  static const Map<String, InfoSourceRef> all = {
    'mn-dps-dont-wait': InfoSourceRef(
      key: 'mn-dps-dont-wait',
      name: 'Minnesota Department of Public Safety',
      url: 'https://dps.mn.gov/news/ojp/dont-wait-when-loved-one-goes-missing-file-report-right-away',
      consultedAt: '2025-01-15',
    ),
    // ... one entry per source cited in requirements.md "Findings from research" ...
  };
}
```

Each Info_Page widget declares which source keys it uses as a `const List<String>`, e.g. `const _guidePageSourceKeys = ['mn-dps-dont-wait', 'search-investigations-24h'];`. A static test (Requirement 23.7) reads this same list from both the Spanish-locale and English-locale build of each page (they are the same Dart list — language never changes which sources are cited) and the Reference_Registry, and fails if a key is missing from the registry. Because the citation list is Dart code shared by both languages rather than ARB content, **key parity between languages is true by construction**; the test instead guards against a key that does not exist in `InfoReferenceRegistry.all`.

### 4. Backend data model helpers (`lambdas/shared/siteContent.js`)

New shared module, following the existing style of `lambdas/shared/*.js` (pure functions, no AWS SDK imports at module scope beyond what's needed):

```js
'use strict';
// Pure item <-> domain mapping and validation for the Content_Table (Req 19).

const CATEGORIES = ['POLICE', 'EMERGENCY', 'CHILD_HELPLINE', 'EMOTIONAL_SUPPORT'];
const LANGS = ['es', 'en'];

function contactKey(countryCode, category, contactId) {
  return { pk: `CONTACTS#${countryCode}`, sk: `${category}#${contactId}` };
}

// Pure: item (DynamoDB attributes) -> public domain object, or the reverse.
function contactToItem(contact) { /* ... */ }
function itemToContact(item) { /* ... */ }

// Pure: returns [] when valid, otherwise the list of invalid field names (Req 19.7/19.8).
function validateContact(candidate) { /* phone pattern, https url, email format, verifiedAt <= today */ }
function validateSiteConfig(candidate) { /* contactEmail format, responseTimeText per language */ }

// Pure projection used by both the public Content_API and the admin API's GET (Req 20.4/20.5/20.7).
function publicContactsFor(allItems, countryCode) { /* filters active, country ∪ INTL, strips pk/sk/active */ }

module.exports = {
  CATEGORIES, LANGS, contactKey, contactToItem, itemToContact,
  validateContact, validateSiteConfig, publicContactsFor,
};
```

Keeping this logic pure and separate from `lambdas/info-content/index.js` and `lambdas/admin/index.js` is what makes it property-testable with `fast-check` independent of DynamoDB (see Testing Strategy), the same separation already used by `lambdas/shared/geo.js` (`orderPublic`) and `lambdas/shared/stats.js` (`aggregate`).

### 5. `lambdas/info-content/index.js` (new Lambda)

```js
'use strict';
const { QueryCommand } = require('@aws-sdk/lib-dynamodb');
const { wrap, res, HttpError } = require('../shared/http');
const { doc } = require('../shared/db');
const { publicContactsFor, LANGS } = require('../shared/siteContent');
const crypto = require('node:crypto');

const ISO_CC = /^[A-Z]{2}$/;

async function getInfoContent(event) {
  const qs = event.queryStringParameters || {};
  const country = qs.country;
  const lang = qs.lang;
  const bad = [];
  if (country !== undefined && country !== 'INTL' && !ISO_CC.test(country)) bad.push('country');
  if (lang !== undefined && !LANGS.includes(lang)) bad.push('lang');
  if (bad.length) throw new HttpError(400, 'Datos inválidos', bad);

  let items;
  try {
    items = await queryAllPks(country ? [`CONTACTS#${country}`, 'CONTACTS#INTL'] : null, 'CONTACTS#');
  } catch (err) {
    throw new HttpError(503, 'Servicio no disponible'); // Req 20.10, no personal data logged by wrap()
  }
  const [config, sources] = await Promise.all([readSiteConfig(), readSources()]);
  const body = publicContactsFor(items, country, config, sources);
  const etag = `"${crypto.createHash('sha256').update(JSON.stringify(body)).digest('hex')}"`;
  if (event.headers && (event.headers['If-None-Match'] === etag || event.headers['if-none-match'] === etag)) {
    return { statusCode: 304, headers: { ETag: etag, 'Cache-Control': 'public, max-age=300, stale-while-revalidate=86400' }, body: '' };
  }
  return res(200, body, { ETag: etag, 'Cache-Control': 'public, max-age=300, stale-while-revalidate=86400' });
}

const handler = wrap(async (event) => getInfoContent(event));
module.exports = { handler, getInfoContent };
```

`GET /public/info-content` is added to `UNGUARDED_ROUTES` in `lambdas/shared/http.js` next to `GET /public/cases`, so `wrap()` skips `guardRequest` for it exactly like the existing public route (Requirement 20.2). `queryAllPks` issues one `QueryCommand` per requested `pk` value (never a `ScanCommand`), satisfying Requirement 20.9.

### 6. `admin` Lambda additions (`lambdas/admin/index.js`)

Four new route handlers added to the existing `ROUTES` map, next to `listUsers`/`putStatus`/`globalStats`/`userStats`:

```js
const ROUTES = {
  'GET /admin/users': listUsers,
  'PUT /admin/users/{userSub}/status': putStatus,
  'GET /admin/stats': globalStats,
  'GET /admin/users/{userSub}/stats': userStats,
  'GET /admin/info-content': getInfoContentAdmin,
  'PUT /admin/info-content/contacts/{countryCode}/{contactId}': putContact,
  'DELETE /admin/info-content/contacts/{countryCode}/{contactId}': deleteContact,
  'PUT /admin/info-content/config': putConfig,
};
```

Each handler starts with `needGroup(event, 'Administrador')`, exactly like `listUsers`/`globalStats`/`userStats` do today — a caller outside that group gets `HttpError(403, ...)` before any table access, satisfying Requirement 21.2. `putContact` validates with `validateContact` from `shared/siteContent.js` (Requirement 19.7/19.8), writes with `PutCommand`, sets `updatedAt`, and calls `recordActivity` with an event type `ADMIN_INFO_CONTACT_UPDATED` (mirroring `ADMIN_USER_STATUS_CHANGED`). `deleteContact` performs an `UpdateCommand` setting `active = false` (never `DeleteCommand`), satisfying Requirement 21.4.

### 7. `install/seed-site-content.ps1` and `database/seed/site-content.json`

Follows the shape of other `install/*.ps1` helper scripts: reads the JSON seed file, calls `validateContact`/`validateSiteConfig` (via a small Node helper script, reusing `lambdas/shared/siteContent.js`, the same way `install/lib/prefix.js` is a Node helper invoked from PowerShell) before any write, and performs `PutCommand` per item — writing the same item twice is a no-op `PutItem` overwrite, which is what makes the script idempotent (Requirement 21.7). `deploy.ps1`'s step 3 (`DynamoDB`) is extended: after creating the `site-content` table, if `dynamodb scan` on it returns zero items, the script invokes `install/seed-site-content.ps1` (Requirement 21.9).

### 8. `InfoContentRepository` (`lib/features/info/data/info_content_repository.dart`)

```dart
abstract class InfoContentRepository {
  /// Cached-first read with the 5-minute/ETag/offline rules of Requirement 22.
  Future<InfoContentResult> fetch({String? countryCode});
}

class ApiInfoContentRepository implements InfoContentRepository {
  ApiInfoContentRepository({required ApiClient api, required KeyValueStore store, required Clock clock});
  // Decision logic extracted into a pure function (see decideFetchStrategy below)
  // for property testing independent of Dio/KeyValueStore.
}

/// Pure decision: given the cache state and now, what should happen next.
enum FetchStrategy { serveFreshCache, fetchWithEtag, fetchFresh, serveStaleOffline }

FetchStrategy decideFetchStrategy({
  required DateTime? cachedAt,
  required DateTime now,
  required bool hasNetwork,
}) {
  if (!hasNetwork) return cachedAt == null ? FetchStrategy.fetchFresh : FetchStrategy.serveStaleOffline;
  if (cachedAt == null) return FetchStrategy.fetchFresh;
  final age = now.difference(cachedAt);
  return age <= const Duration(minutes: 5) ? FetchStrategy.serveFreshCache : FetchStrategy.fetchWithEtag;
}
```

`ApiInfoContentRepository` calls `ApiClient.call(ApiRoutes.infoContent, query: {...})`; `ApiRoutes.infoContent` is added as `const ApiRoute('GET', '/public/info-content', auth: false)`, following the exact pattern of `ApiRoutes.publicCases`, which is what guarantees no `Authorization` header is attached (`AuthInterceptor` only adds the header when `route.auth == true`), satisfying Requirement 22.5 for free.

### 9. `InfoContentCubit` (`lib/features/info/bloc/info_content_cubit.dart`)

A small state machine (`loading` → `loaded` / `errorWithCache` / `errorWithFallback`) consumed by both `ResourcesPage` and `ContactPage`, so the loading/error/retry behavior (Requirement 9.11, 9.12, 11.2) is implemented once.

### 10. `Emergency_Contact` model (`lib/features/info/data/emergency_contact.dart`)

```dart
class EmergencyContact extends Equatable {
  const EmergencyContact({
    required this.contactId, required this.countryCode, required this.category,
    required this.nameEs, required this.nameEn, this.notesEs, this.notesEn,
    this.phone, this.url, required this.languages, required this.tags,
    required this.isExample, this.sourceName, this.sourceUrl, this.verifiedAt,
  });
  factory EmergencyContact.fromJson(Map<String, dynamic> json) => EmergencyContact(
    contactId: str(json['contactId']), countryCode: str(json['countryCode']),
    category: str(json['category']), nameEs: str(json['name']?['es']),
    nameEn: str(json['name']?['en']), notesEs: strOrNull(json['notes']?['es']),
    notesEn: strOrNull(json['notes']?['en']), phone: strOrNull(json['phone']),
    url: strOrNull(json['url']), languages: stringList(json['languages']),
    tags: stringList(json['tags']), isExample: boolOr(json['isExample']),
    sourceName: strOrNull(json['sourceName']), sourceUrl: strOrNull(json['sourceUrl']),
    verifiedAt: strOrNull(json['verifiedAt']),
  );
  Map<String, dynamic> toJson() => compact({ /* inverse mapping */ });
  // ... fields ...
}
```

Built with the existing `json_helpers.dart` tolerant readers (`str`, `strOrNull`, `boolOr`, `stringList`, `compact`), exactly like every model in `core/models/`, so a malformed field degrades to a safe default instead of throwing (Requirement 9.12's "malformed body" case is handled at the parsing layer: an unparseable *response envelope* — not JSON at all, or missing the `contacts` list — is what triggers the fallback-to-cache/built-in path in the repository; a malformed *individual contact* inside an otherwise valid envelope degrades field-by-field instead of discarding the whole response).

### 11. `Built_In_Fallback` (`lib/features/info/data/builtin_fallback.dart`)

A `const List<EmergencyContact>` of `INTL` contacts only, each with `isExample: true` — the 116 000 (EU child helpline) and a small set of other international numbers named in the requirements. Used only when `InfoContentRepository.fetch` cannot produce cached or fresh data (Requirement 9.5, 9.12).

### 12. Navigation additions (`app_wiring/app_shell.dart`, new `info_footer.dart`)

`AppShell` adds one `NavEntry`-equivalent destination for anonymous and signed-in Visitors alike ("Información" → `/info`), and renders a new `InfoFooter` widget below `ResponsiveShell`'s content region on every screen (both the anonymous destinations list and the signed-in `navEntriesFor(groups)` list gain this entry — unlike the existing `NavEntry` enum, which is keyed by `ProfileGroup`, the Información destination is unconditional, so it is added directly in `_destinationsFor` rather than through `nav_entries.dart`).

```dart
class InfoFooter extends StatelessWidget {
  const InfoFooter({super.key});
  // Renders 11 TextButton/Link entries, one per RouteKind.infoXxx, using
  // routeTemplates + AppLocalizations for labels. Shown by AppShell beneath `child`.
}
```

### 13. Route builder registration (`app_wiring/route_builders.dart`)

Eleven new entries in the map returned by `buildRouteBuilders`, each wrapping its page in `shell(route, ...)` like every existing entry:

```dart
RouteKind.infoHub: (context, route) => shell(route, const InfoHubPage()),
RouteKind.infoAbout: (context, route) => shell(route, const AboutPage()),
RouteKind.infoGuide: (context, route) => shell(route, const GuidePage()),
RouteKind.infoHowItWorks: (context, route) => shell(route, const HowItWorksPage()),
RouteKind.infoPrevention: (context, route) => shell(route, const PreventionPage()),
RouteKind.infoSafeSharing: (context, route) => shell(route, const SafeSharingPage()),
RouteKind.infoResources: (context, route) => shell(
  route,
  BlocProvider(
    create: (c) => InfoContentCubit(repository: deps.infoContent)..fetch(country: /* viewer country or null */ null),
    child: const ResourcesPage(),
  ),
),
RouteKind.infoFaq: (context, route) => shell(route, const FaqPage()),
RouteKind.infoContact: (context, route) => shell(
  route,
  BlocProvider(
    create: (c) => InfoContentCubit(repository: deps.infoContent)..fetch(),
    child: const ContactPage(),
  ),
),
RouteKind.infoPrivacy: (context, route) => shell(route, const PrivacyPage()),
RouteKind.infoTerms: (context, route) => shell(route, const TermsPage()),
```

`AppDependencies` gains one field, `infoContent` (an `InfoContentRepository`), built in `AppDependencies.create` the same way `portal`/`admin`/`users` are built from the shared `ApiClient api`.

## Data Models

### Client model: `EmergencyContact` — see Component 10 above.

### Client model: `SiteConfig`

```dart
class SiteConfig extends Equatable {
  const SiteConfig({this.contactEmail, required this.responseTimeTextEs, required this.responseTimeTextEn, this.version});
  factory SiteConfig.fromJson(Map<String, dynamic> json) => SiteConfig(
    contactEmail: strOrNull(json['contactEmail']),
    responseTimeTextEs: str(json['responseTimeText']?['es']),
    responseTimeTextEn: str(json['responseTimeText']?['en']),
    version: strOrNull(json['version']),
  );
  final String? contactEmail;
  final String responseTimeTextEs;
  final String responseTimeTextEn;
  final String? version;
}
```

### Client model: `InfoContentResponse`

```dart
class InfoContentResponse extends Equatable {
  const InfoContentResponse({
    required this.contacts, required this.config, required this.sources, this.version,
  });
  factory InfoContentResponse.fromJson(Map<String, dynamic> json) => InfoContentResponse(
    contacts: mapList(json['contacts']).map(EmergencyContact.fromJson).toList(),
    config: SiteConfig.fromJson(asMap(json['config'])),
    sources: mapList(json['sources']).map(SourceEntry.fromJson).toList(),
    version: strOrNull(json['version']),
  );
  Map<String, dynamic> toJson() => { /* inverse */ };
  final List<EmergencyContact> contacts;
  final SiteConfig config;
  final List<SourceEntry> sources;
  final String? version; // max updatedAt across all returned items (Req 20.4)
}
```

### Backend/DynamoDB item shapes (Content_Table, `__PREFIX__-site-content`)

```json
// database/site-content.table.json (modeled on phone-claims.table.json / users.table.json)
{
  "TableName": "__PREFIX__-site-content",
  "BillingMode": "PAY_PER_REQUEST",
  "AttributeDefinitions": [
    { "AttributeName": "pk", "AttributeType": "S" },
    { "AttributeName": "sk", "AttributeType": "S" }
  ],
  "KeySchema": [
    { "AttributeName": "pk", "KeyType": "HASH" },
    { "AttributeName": "sk", "KeyType": "RANGE" }
  ],
  "SSESpecification": { "Enabled": true },
  "Tags": [{ "Key": "app", "Value": "__PREFIX__" }]
}
```

Item shapes stored under that key schema (Requirement 19.3–19.6):

| Item | `pk` | `sk` | Attributes |
|---|---|---|---|
| Emergency_Contact | `CONTACTS#<countryCode\|INTL>` | `<category>#<contactId>` | `contactId, countryCode, category, name.es, name.en, notes.es, notes.en, phone?, url?, languages[], tags[], isExample, active, updatedAt, sourceName?, sourceUrl?, verifiedAt?` |
| Site_Config | `SITE` | `CONFIG` | `contactEmail, responseTimeText.es, responseTimeText.en, updatedAt, version` |
| Reference_Registry entry | `SOURCES` | `<sourceKey>` | `sourceName, sourceUrl, consultedAt` |

`countryCode` is also stored as a plain attribute (not only encoded in `pk`) so `itemToContact` can reconstruct the full domain object without string-parsing the key — the same approach `cases.table.json`-driven items use with their GSIs (attributes are both keys and plain fields).

### Seed file shape (`database/seed/site-content.json`)

```json
{
  "contacts": [
    { "countryCode": "US", "category": "POLICE", "contactId": "us-911",
      "name": { "es": "Emergencias (911)", "en": "Emergency services (911)" },
      "phone": "911", "languages": ["en", "es"], "tags": ["emergency"], "isExample": true }
  ],
  "config": { "contactEmail": null, "responseTimeText": { "es": "...", "en": "..." } },
  "sources": [ { "sourceKey": "ncmec-is-your-child-missing", "sourceName": "NCMEC", "sourceUrl": "https://ncmec.org/gethelpnow/isyourchildmissing", "consultedAt": "2025-01-15" } ]
}
```

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Reflection on redundant candidates

Before listing final properties, several prework candidates were merged:

- Property "trailing slash normalizes" (1.5) is subsumed by the round-trip property (1.6): if `parse(format(route)).kind == kind` holds for all Info_Page routes and `format` never emits a trailing slash, then parsing `path + '/'` reaching the same kind is a corollary already exercised by the existing `RouteCodec` trailing-slash handling in `parse` (`segs.removeLast()` when the last segment is empty) — no separate property needed.
- "isExample badge visible" (9.14) and "example notice shown when ≥1 Example_Contact" (9.15) are kept as two small, independent properties rather than merged into the broader grouping property (9.1/9.3), because they are boolean-flag-driven and cheap to state precisely; folding them into the larger rendering property would make that property's statement harder to read without reducing total test count meaningfully.
- "Resources page shows Source_Reference of each contact" (23.8) is folded into the Content_API projection property (20.4/20.7) rather than stated separately, since it is a direct consequence of the projection preserving `sourceName`/`sourceUrl`/`verifiedAt` on every returned contact.
- "Content_API contact with text in only one language shows available text" (24.10) and "Visitor language shows contact text, falling back" (9.13) are the same property, stated once.
- "400 on invalid write" (19.8) and "403-for-non-admin across the 4 admin routes" (21.2) are kept separate from the validator property (19.7) and the write property (21.3) respectively, because they assert the *HTTP-layer* consequence (status code, field list, order of checks) of the *pure* validator/group-check decision, which is a distinct, worth-stating guarantee about the handler wiring, not just the pure function.
- "Seed_Script validates before writing" (21.8) is not a separate property: it is the 19.7 validator property applied at a different call site, so the validator's own property test is the only test needed; the script's behavior of refusing to write an invalid item is covered by an example-based test of the script calling the shared validator (already proven correct).

### Property 1: Info_Page route round trip

*For any* `RouteKind` among the eleven Info_Page kinds, formatting the corresponding `AppRoute` and then parsing the resulting location string returns an `AppRoute` with the same `kind`.

**Validates: Requirements 1.6**

### Property 2: Info_Page routes never redirect, regardless of session or profile state

*For any* `RouteKind` among the eleven Info_Page kinds, *for any* combination of `signedIn` (true/false), `groups` (any subset of `ProfileGroup`), and `whatsappVerified` (true/false/null), `decideRedirectFor` applied to that route's formatted location returns `null`.

**Validates: Requirements 1.3, 1.4**

### Property 3: The "Información" destination is selected while any Info_Page is open

*For any* `RouteKind` among the eleven Info_Page kinds and *for any* destination list that includes the "Información" entry, `selectedIndexFor` applied to that route's path resolves to the index of the "Información" destination.

**Validates: Requirements 2.5**

### Property 4: Guide_Page checklist state reflects toggle parity

*For any* finite sequence of checklist-step toggle actions (each action identifies one of the Guide_Page's fixed steps), the set of steps shown as checked after replaying the sequence equals the set of steps toggled an odd number of times.

**Validates: Requirements 5.10**

### Property 5: Emergency_Contacts are grouped by country without loss

*For any* list of `EmergencyContact` values (with arbitrary `countryCode` values) and *for any* viewer country code, the Resources page's rendered grouping (a) contains every input contact exactly once, and (b) places all contacts whose `countryCode` equals the viewer's country before any contact whose `countryCode` does not.

**Validates: Requirements 9.1, 9.3**

### Property 6: "Last reviewed" date equals the maximum verification date

*For any* list of `EmergencyContact` values with optional `verifiedAt` dates, the Resources page shows a "last reviewed" date if and only if at least one contact has a non-null `verifiedAt`, and when shown, that date equals the maximum `verifiedAt` across the list.

**Validates: Requirements 9.6**

### Property 7: Content_API response round trip

*For any* valid `InfoContentResponse` value, serializing it to JSON and parsing the result back produces an equivalent `InfoContentResponse`.

**Validates: Requirements 9.10**

### Property 8: Displayed contact text falls back to the other language only when needed

*For any* `EmergencyContact` with `nameEs`/`nameEn` (and `notesEs`/`notesEn`) independently present or absent, and *for any* requested display language (`es` or `en`), the text shown equals the requested language's text when it is non-empty, otherwise the other language's text.

**Validates: Requirements 9.13, 24.10**

### Property 9: The example badge is shown exactly for example contacts

*For any* `EmergencyContact`, the Resources page shows the "Ejemplo, no verificado" / "Example, not verified" badge for that item if and only if its `isExample` attribute is `true`.

**Validates: Requirements 9.14**

### Property 10: The example-data notice is shown exactly when the list contains an example contact

*For any* list of `EmergencyContact` values, the Resources page shows the example-data notice if and only if at least one item has `isExample == true`.

**Validates: Requirements 9.15**

### Property 11: FAQ search matches are accent- and case-insensitive, and the normalizer is idempotent

*For any* FAQ question text and *for any* query string, the question is included in the filtered results if and only if the accent- and case-normalized query is a substring of the accent- and case-normalized question text. *For any* string, normalizing it twice produces the same result as normalizing it once.

**Validates: Requirements 10.4**

### Property 12: Contact page shows the email link exactly when a usable Contact_Email is available

*For any* `SiteConfig` (possibly absent, possibly with a null or empty `contactEmail`) and *for any* fetch outcome (success or failure with or without a cached previous value), the Contact page shows the `mailto:` link if and only if a non-null, non-empty `contactEmail` is available from a successful response or a valid cache entry; otherwise it shows the "channel unavailable" message.

**Validates: Requirements 11.1, 11.2**

### Property 13: Contact item key encoding and decoding round trip

*For any* valid `countryCode` (ISO 3166-1 alpha-2, or `INTL`), `category` (one of the four allowed values), and `contactId`, converting an `EmergencyContact`-shaped object to a DynamoDB item and back (`contactToItem` then `itemToContact`) produces an equivalent contact, and the derived `pk`/`sk` match the patterns `CONTACTS#<countryCode>` and `<category>#<contactId>`.

**Validates: Requirements 19.3, 19.4**

### Property 14: Write validation accepts exactly the well-formed candidates

*For any* candidate Emergency_Contact or Site_Config attribute set, `validateContact`/`validateSiteConfig` returns an empty invalid-field list if and only if every present `phone` matches the 3–20 character dial-string pattern, every present `url` uses the `https` scheme, every present `email` has a valid address format, and every present `verifiedAt` is a valid ISO 8601 date no later than the current date; otherwise it returns the non-empty list of exactly the fields that violate a rule.

**Validates: Requirements 19.7**

### Property 15: Invalid writes are rejected with 400 and the exact invalid-field list

*For any* candidate write to `PUT /admin/info-content/contacts/{countryCode}/{contactId}` or `PUT /admin/info-content/config` that `validateContact`/`validateSiteConfig` rejects, the handler responds with HTTP 400 and a `details` array equal to the validator's invalid-field list, using the same error body shape as the existing Lambdas (`{ error, details, code? }`).

**Validates: Requirements 19.8**

### Property 16: Content_API returns exactly the active, correctly-scoped, field-stripped projection

*For any* set of stored Content_Table items (a mix of `CONTACTS#*` items with varying `active` flags, plus one `SITE#CONFIG` item and some `SOURCES#*` items) and *for any* requested `country` (present, absent, or `INTL`):
- every returned contact is `active == true` and has `countryCode` equal to the requested country or `INTL` (or, when `country` is absent, every active contact is returned);
- no returned contact object contains the keys `pk`, `sk`, or `active`;
- the returned `version` equals the maximum `updatedAt` across every item that contributed to the response.

**Validates: Requirements 20.4, 20.5, 20.7, 23.8**

### Property 17: Country and language query parameters are validated consistently

*For any* string value supplied as the `country` query parameter, the Content_API accepts it if and only if it is a two-letter uppercase ISO 3166-1 alpha-2 code or the literal `INTL`; *for any* string supplied as `lang`, it accepts it if and only if it is `es` or `en`. Rejected values produce HTTP 400 with the corresponding field name in `details`.

**Validates: Requirements 20.6**

### Property 18: ETag reflects the response body and conditional requests short-circuit

*For any* two response bodies, they produce the same `ETag` if and only if they are equal as JSON values; and *for any* request whose `If-None-Match` header equals the `ETag` the Content_API would otherwise compute for the current data, the Content_API returns HTTP 304 instead of 200.

**Validates: Requirements 20.8**

### Property 19: Content_Admin_API routes are closed to non-administrators

*For any* one of the four Content_Admin_API routes and *for any* authenticated caller whose Cognito groups do not include `Administrador`, the route returns HTTP 403 without writing to the Content_Table.

**Validates: Requirements 21.2**

### Property 20: Valid administrator writes are stored verbatim with a fresh `updatedAt`

*For any* valid Emergency_Contact or Site_Config payload submitted by an Administrator, after the write the Content_Table holds an item equal to the submitted payload except that `updatedAt` equals the request time, and the handler's response body equals that stored item.

**Validates: Requirements 21.3**

### Property 21: Deleting a contact flips `active` without removing the item

*For any* existing Emergency_Contact item, after `DELETE /admin/info-content/contacts/{countryCode}/{contactId}` the item is still retrievable from the Content_Table by the same key, with every attribute unchanged except `active`, which is `false`.

**Validates: Requirements 21.4**

### Property 22: Re-running the Seed_Script is a no-op on table state

*For any* valid seed file, applying the Seed_Script to an empty table and then applying it again to the resulting table leaves the table in the same state (same items, same attribute values) as applying it once.

**Validates: Requirements 21.7**

### Property 23: The Content_Admin_API is not restricted to the Initial_Countries

*For any* syntactically valid ISO 3166-1 alpha-2 country code (not limited to `US`/`BO`) paired with otherwise-valid Emergency_Contact fields, `validateContact` accepts the write.

**Validates: Requirements 21.13**

### Property 24: Client fetch strategy is a deterministic function of cache age and connectivity

*For any* combination of `cachedAt` (absent or a past `DateTime`), `now`, and `hasNetwork`, `decideFetchStrategy` returns exactly one of `serveFreshCache` (cache present and no more than 5 minutes old, network available), `fetchWithEtag` (cache present and older than 5 minutes, network available), `fetchFresh` (no cache, network available or offline with no cache to serve), or `serveStaleOffline` (cache present, no network) — and the same inputs always yield the same decision.

**Validates: Requirements 22.2, 22.3, 22.4**

### Property 25: Localization key parity between Spanish and English

*For all* ARB keys with the `info` prefix present in either `app_es.arb` or `app_en.arb`, the key is present in both files, its value is non-empty in both, and the set of `{placeholder}` names in its value is identical in both files.

**Validates: Requirements 14.4, 24.4, 24.5**

### Property 26: No accidental identical translation outside the allow-list

*For all* `info`-prefixed ARB keys not on the explicit identical-value allow-list, the Spanish value differs from the English value.

**Validates: Requirements 24.6**

### Property 27: Every cited source key exists in the Reference_Registry

*For all* source keys referenced by any Info_Page's citation list, the key exists in `InfoReferenceRegistry.all`.

**Validates: Requirements 23.5, 23.6, 23.7**

## Error Handling

### Client

| Condition | Handling |
|---|---|
| `GET /public/info-content` network error, timeout (>10s), or malformed envelope | `InfoContentRepository.fetch` falls back in order: (1) cached response from last success, regardless of age, shown with its cached date; (2) if no cache exists, the `Built_In_Fallback` (`INTL` examples only). Both paths show an error notice with a retry (`actionRetry`) that re-invokes `fetch`. Other Info_Pages, which do not depend on the Content_API, are unaffected because each is an independent `StatelessWidget` with no shared mutable state (Requirement 9.12). |
| Malformed individual contact inside an otherwise valid envelope | `EmergencyContact.fromJson` uses `json_helpers.dart` tolerant readers; a missing/wrong-typed field degrades to `''`/`null`/`false`/`[]` rather than throwing, so one bad item never discards the rest of the list. |
| `Contact_Email` absent or fetch failed with no cache | `ContactPage` hides the `mailto:` link and shows the "channel unavailable" message (Requirement 11.2), driven by Property 12. |
| Offline after first load (no Content_API dependency for the other 9 pages) | Already-rendered static pages stay fully readable because their content is compiled ARB text with no runtime fetch (Requirement 16.2). |
| Session expires while viewing an Info_Page | No special handling needed: Info_Pages are public, so `App._onSessionExpired`'s redirect-to-login logic (which already skips when already on `/login`) never fires for them because nothing on the page depends on a Session. |

### Backend

| Condition | Handling |
|---|---|
| Content_Table read fails in `info-content` Lambda | Caught, logged via `safeLog` with no item payload (only `err.name`, matching the existing `unexpected_error` pattern in `shared/http.js`), responds `503` with a generic message (Requirement 20.10). |
| Invalid `country`/`lang` query parameter | `HttpError(400, 'Datos inválidos', [field])`, matching the existing error body shape used by every other Lambda (Requirement 20.6). |
| Invalid write to Content_Admin_API | `HttpError(400, 'Datos inválidos', invalidFields)` before any `PutCommand`/`UpdateCommand` is issued (Requirement 19.8). |
| Non-administrator calls a Content_Admin_API route | `needGroup(event, 'Administrador')` throws `HttpError(403, ...)` before any table access, identical to the existing `listUsers`/`globalStats` pattern (Requirement 21.2). |
| Seed_Script encounters an invalid item | Stops immediately (non-zero exit) with a message naming the invalid item's key and the invalid fields, before writing anything from that item (Requirement 21.8). It reuses the same `validateContact`/`validateSiteConfig` functions as the Lambda, invoked through a small Node entry point, so the acceptance rule can never drift between the seed path and the API path. |
| `deploy.ps1` re-run against a table that already has items | Skips the Seed_Script entirely (checked via one `dynamodb scan ... --select COUNT` or equivalent before invoking it), so an Administrator's edits are never overwritten by a redeploy (Requirement 21.9). |

## Testing Strategy

This feature mixes pure, input-varying logic (routing, content filtering/grouping, validation, caching decisions, localization parity) with static content and infrastructure wiring. Both property-based tests and example-based/unit tests are used, matching the project's existing dual approach (`glados` on the Flutter side, `fast-check` on the Node side — both libraries are already dev dependencies, so no new package is introduced).

### Property-based tests

Each property above is implemented as exactly one property-based test, with a minimum of 100 iterations (`ExploreConfig(numRuns: 100)` for `glados`, default `fast-check` run count which already exceeds 100). Each test is tagged with a comment referencing its design property, following the existing convention in `models_json_roundtrip_test.dart`:

```dart
// Feature: public-info-pages, Property 7: Content_API response round trip
// **Validates: Requirements 9.10**
```

```js
// Feature: public-info-pages, Property 14: Write validation accepts exactly the well-formed candidates
// Validates: Requirements 19.7
```

Client-side properties (1–12, 24–26) live under `flutter_client/test/features/info/` using `glados`, mirroring `test/core/routing/route_codec_property_test.dart`'s generator style (custom `Generator<T>` extensions on `Any`). Properties 1–3 extend the existing generators in `route_codec_property_test.dart`/`route_guard_property_test.dart` rather than duplicating them, by adding the eleven new `RouteKind` values to the existing `anyRoute` generator's `switch`.

Backend properties (13–23) live under `tests/info-content.test.js` and `tests/admin-info-content.test.js` using `fast-check`, calling the pure functions in `lambdas/shared/siteContent.js` directly for properties 13/14/16/17/18/22/23, and calling the Lambda handlers with the existing in-memory DynamoDB fake (`tests/helpers/fakes.js`'s `createPlatformDynamo`, extended with a `site-content` table) for properties 15/19/20/21 — no real AWS call is made, consistent with every existing Lambda test.

### Unit and example-based tests

| Area | Tests |
|---|---|
| Route declarations | `routeTemplates` contains the eleven paths; each parses to the expected `RouteKind`; each is in `publicRoutes`. |
| Navigation | `InfoFooter` renders eleven links that each `context.go` to the matching path (widget test, extends the pattern of existing footer-less shell tests); "Información" destination present for both anonymous and each `ProfileGroup`. |
| Per-page static content | One widget test per page asserting fixed required text/structure (About's four role sentences, Guide_Page's ordered step list, How-it-works' role table, Prevention's four audience lists, Safe-sharing's public/private field lists matching `CaseRecord`'s public fields, FAQ's fixed question set, Privacy/Terms' fixed sections) — run once per supported locale (`es`, `en`) per Requirement 18.3. |
| Resources/Contact states | Widget tests for loading, success, empty-country (fallback message + INTL contacts), error-with-cache, error-without-cache (Requirement 18.6). |
| Localization scanning | Static test walking `lib/features/info/**/*.dart` failing on any string literal containing a letter outside of import paths, route path literals, and ARB key identifiers (Requirement 18.1, 24.7 — reuses the AST/regex approach already implied by existing `core/config` static tests like `no_committed_key_test.dart`). |
| `flutter analyze` / `flutter test` | Existing CI commands; this feature must not introduce new warnings or failing tests (Requirement 18.8, 18.9). |
| `database/site-content.table.json` schema | Example test asserting the JSON matches the `pk`/`sk`/`PAY_PER_REQUEST`/SSE/`app`-tag shape used by every other table file. |
| `install/deploy.ps1` wiring | Example check that `site-content` is in `$TableFiles`, `TABLE_SITE_CONTENT` is passed to the Lambdas that need it, and the seed-only-if-empty guard exists. |
| `install/iam-policy.json` | Example check that the `info-content` function's policy grants only read actions (`GetItem`/`Query`) on `__PREFIX__-site-content`, and the `admin` function's policy grants read and write actions on the same table. |
| Seed file content | Example test that every contact in `database/seed/site-content.json` has `isExample: true` and `countryCode` in `{US, BO, INTL}`. |
| Backend route declarations | Example test (extending the existing `api_routes_coverage_test.dart` pattern on the Dart side, and a parallel check on the Node side) that `GET /public/info-content` and the four `/admin/info-content/...` routes exist in `api_gateway/routes.json` with the right `auth` flag, and that `GET /public/info-content` is listed in `UNGUARDED_ROUTES`. |
| `info-content` Lambda uses `Query`, never `Scan` | Mock-based test asserting the DynamoDB client receives only `QueryCommand` calls for this handler. |
| Activity recording on admin writes | Example test (one write) asserting `recordActivity` is called with the administrator's `sub`, the item key, and a timestamp, mirroring the existing `admin-user-status.test.js` assertions. |

### Out of scope for PBT (and why)

Per the workflow's PBT-applicability guidance, the following Requirement areas are intentionally covered only by example/integration/documentation checks, not property tests: visual/accessibility properties (contrast, line width, focus order, reduced motion — Requirement 15, verified by the existing `contrast_test.dart`-style golden/manual checks); timing behavior (300ms navigation, scroll-position preservation — Requirements 2.4, 14.3); `flutter gen-l10n` warning-free generation and translation-quality/factual-equivalence (Requirements 24.8, 24.9 — not machine-checkable against an oracle); IAM policy documents, stage throttling, and deploy script step ordering (Requirements 20.11, 21.9, 21.10 — static configuration, not input-varying logic); copyright/quotation-length compliance (Requirements 23.1, 23.2 — a human-authorship constraint, not a function of program input).
