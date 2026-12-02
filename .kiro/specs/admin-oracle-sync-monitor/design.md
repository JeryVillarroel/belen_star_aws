# Design Document

## Overview

The Sync Monitor adds a read-only view of the Oracle replica to the Administrator profile. It has two halves that mirror the existing `admin/stats` feature exactly:

- **Admin_Lambda** gains three new routes (`GET /admin/sync/status`, `GET /admin/sync/cases`, `GET /admin/sync/errors`) that query the existing `V_SYNC_STATUS`, `V_CASE_SUMMARY` and `SYNC_ERROR_LOG` objects through the existing `lambdas/shared/oracleSync/connection.js` manager.
- **Flutter_Client** gains a new `Sync_Monitor_Screen` reachable from the Administrator navigation, built with the same repository/BLoC/screen layering already used by `AdminUsersScreen` and `AdminStatsScreen`.

No new infrastructure primitives are introduced: the feature reuses the Oracle connection pool, the Secrets Manager secrets, the Oracle wallet in S3, the `needGroup` guard, `recordActivity`/`buildEvent`, and the Flutter `ApiClient`/`Failure` machinery. The only new pieces are SQL text for the three views/table, request validation, response shaping, pagination, three route handlers, three repository methods, three BLoCs (or one BLoC with three sections) and one screen with three tables.

## Research

**Oracle connection and query shape.** `lambdas/shared/oracleSync/connection.js` already exposes `getConnection()` / `closeIfNeeded()` / `reset()` with retry and wallet handling baked in (`lambdas/shared/oracleSync/connection.js:1-200`). The monitor only needs a plain `connection.execute(sql, binds)` call; it does not need `apply.js`, `dlq.js` or `sequence.js`, which are write-path concerns. `errors.js` already classifies Oracle errors into `TRANSIENT`, `AUTH`, `PERMANENT_DATA`, `PERMANENT_DB` (`lambdas/shared/oracleSync/errors.js:1-40`); the monitor reuses `classify()` to decide between `ORACLE_UNAVAILABLE` (connection-time failures) and `ORACLE_QUERY_FAILED` (query-time failures after a connection was obtained).

**Existing views.** `database/oracle/003_views.sql` already defines `V_CASE_SUMMARY` (`CASE_ID, STATUS, PERSON_FULL_NAME, CREATED_AT, SIGHTINGS_COUNT, LIKELY_MATCH_COUNT, LAST_SIGHTING_AT`) and `V_SYNC_STATUS` (`ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, ROWS_ERRORED, LAST_RECONCILE_AT, LAST_RECONCILE_SUMMARY, PENDING_ERRORS`) (`database/oracle/003_views.sql:74-124`). `SYNC_ERROR_LOG` is defined with `ERROR_ID, SOURCE_TABLE, ITEM_KEY, ERROR_CODE, ERROR_MESSAGE, ATTEMPTS, CREATED_AT, STATE` and a check constraint on `STATE` (`database/oracle/001_schema.sql:152-165`), with an index on `(STATE, CREATED_AT)` (`database/oracle/002_indexes.sql:18-21`) that supports the required `CREATED_AT DESC` ordering with an optional state filter. No new SQL objects are needed; the design only adds `SELECT` statements against these three objects.

**Existing pagination pattern.** `admin/index.js` already implements exactly the pagination contract Requirement 3 and 4 ask for, in `listUsers` (`lambdas/admin/index.js:56-95`): read `limit + 1` rows, return `limit` of them, return a `nextToken` only when the extra row exists, encode/decode the token as base64url JSON of the last row's key columns, and validate the token shape (`encodeToken`/`decodeToken`, `lambdas/admin/index.js:30-54`). The monitor reuses this exact shape for `GET /admin/sync/cases` (key: `CASE_ID`) and `GET /admin/sync/errors` (key: `ERROR_ID`), adapted to a `WHERE key_col > :cursor` style pagination with a `FETCH NEXT :limit ROWS ONLY` clause instead of DynamoDB's `ExclusiveStartKey`, because Oracle paginates by row value, not by a key map.

**Existing error-code-to-message mapping.** `flutter_client/lib/core/network/failure.dart` already has one `Failure` subclass per API error code (`CannotDisableSelfFailure`, `LastAdminFailure`, etc., `failure.dart:205-225`) and `admin_users_screen.dart` already has an `adminFailureMessage()` switch that maps codes to localized strings (`admin_users_screen.dart:23-30`). The monitor follows the same pattern: four new `Failure` subclasses (`SyncDisabledFailure`, `OracleUnavailableFailure`, `OracleQueryFailedFailure`, `OracleTimeoutFailure`) and a `syncFailureMessage()` switch.

**Existing admin screen/BLoC pattern.** `AdminUsersScreen`/`AdminUsersBloc` and `AdminStatsScreen`/`AdminStatsBloc` (`flutter_client/lib/features/admin/presentation/*.dart`, `flutter_client/lib/features/admin/bloc/*.dart`) show the established shape: a `StatelessWidget` that creates a BLoC from `context.read<AdminRepository>()`, a `BlocBuilder`/`BlocConsumer` view, a `PageHeader`, filter `DropdownButtonFormField`s, `AppSkeletonList` while loading, `ErrorStateView` with retry, `EmptyStateView`, and `ListView.builder` with a trailing "load more" control driven by a `nextToken`. The Sync Monitor Screen follows the same shape with three sections instead of one list.

**Routing.** `RouteKind`, `routeTemplates`, `AppRoute`, `guards.dart`'s `_requiredGroups` map, `NavEntry` and `route_builders.dart` all follow one addition pattern per existing route (seen for `adminStats` across `route_codec.dart:22,57,122,254,352`, `guards.dart:44`, `nav_entries.dart:10,22`, `route_builders.dart:236-237`). The design adds one new `RouteKind.adminSync` / `NavEntry.adminSync` following the identical pattern.

## Architecture

```mermaid
flowchart LR
    subgraph Flutter_Client
        Nav[Administrator Nav] --> Screen[SyncMonitorScreen]
        Screen --> Bloc[SyncMonitorBloc]
        Bloc --> Repo[AdminRepository.syncStatus/syncCases/syncErrors]
        Repo --> Api[ApiClient]
    end
    Api -- HTTPS + Cognito JWT --> APIGW[API Gateway]
    subgraph Admin_Lambda
        APIGW --> Guard[needGroup Administrador]
        Guard --> Handler[syncStatus / syncCases / syncErrors]
        Handler --> Validate[validate limit/nextToken/status/state]
        Validate --> Conn[oracleSync/connection.getConnection]
        Handler --> Activity[recordActivity]
    end
    Conn --> Pool[(Oracle Connection Pool)]
    Pool --> ADB[(Oracle ADB: V_SYNC_STATUS, V_CASE_SUMMARY, SYNC_ERROR_LOG)]
    Handler -. ORACLE_KEEP_CONNECTION .-> Conn
```

Request flow for all three endpoints:

1. API Gateway invokes `Admin_Lambda` for `GET /admin/sync/{status|cases|errors}`.
2. `wrap()` runs `guardRequest`; `needGroup(event, 'Administrador')` rejects non-admins with 403 (existing helper, reused as-is).
3. The handler validates `limit`, `nextToken`, `status` (cases) or `state` (errors) and throws `HttpError(400, ..., [fields])` on the first invalid set found.
4. If `OracleSyncEnabled` is not `true` (checked via an environment flag set at deploy time), the handler throws `HttpError(503, ..., { code: 'SYNC_DISABLED' })` before touching Oracle.
5. The handler calls `oracleSync/connection.getConnection()`. Connection failures become `HttpError(503, ..., { code: 'ORACLE_UNAVAILABLE' })`.
6. The handler executes one bound `SELECT` with a 20 s statement timeout. Query failures become `HttpError(502, ..., { code: 'ORACLE_QUERY_FAILED' })`; a timeout becomes `HttpError(504, ..., { code: 'ORACLE_TIMEOUT' })`.
7. The handler shapes the response (`items`, optional `nextToken`, `queriedAt`), calls `closeIfNeeded()`, records one activity-log event without row contents, and returns.

## Components and Interfaces

### Admin_Lambda additions (`lambdas/admin/index.js`)

New route handlers, added to the existing `ROUTES` map alongside `listUsers`, `globalStats`, etc.:

```js
const ROUTES = {
  // ...existing routes...
  'GET /admin/sync/status': syncStatus,
  'GET /admin/sync/cases': syncCases,
  'GET /admin/sync/errors': syncErrors,
};
```

```js
async function syncStatus(event) {
  needGroup(event, 'Administrador');
  return runMonitorQuery(sqlSyncStatus(), {}, (rows) => ({ items: rows.map(mapSyncStatusRow) }));
}

async function syncCases(event) {
  needGroup(event, 'Administrador');
  const { limit, nextToken, status } = parseCasesQuery(event); // throws HttpError(400,...) on bad input
  const binds = { limit: limit + 1, ...(nextToken ? { cursor: nextToken.caseId } : {}), ...(status ? { status } : {}) };
  return runMonitorQuery(sqlSyncCases({ hasCursor: !!nextToken, hasStatus: !!status }), binds,
    (rows) => pageOf(rows, limit, 'caseId', mapCaseRow));
}

async function syncErrors(event) {
  needGroup(event, 'Administrador');
  const { limit, nextToken, state } = parseErrorsQuery(event);
  const binds = { limit: limit + 1, ...(nextToken ? { cursor: nextToken.errorId } : {}), ...(state ? { state } : {}) };
  return runMonitorQuery(sqlSyncErrors({ hasCursor: !!nextToken, hasState: !!state }), binds,
    (rows) => pageOf(rows, limit, 'errorId', mapErrorRow));
}
```

`runMonitorQuery(sql, binds, shapeFn)` is the shared plumbing used by all three handlers:

```js
async function runMonitorQuery(sql, binds, shapeFn) {
  if (String(process.env.ORACLE_SYNC_ENABLED) !== 'true') {
    throw new HttpError(503, 'La sincronización con Oracle está deshabilitada', [], { code: 'SYNC_DISABLED' });
  }
  const { getConnection, closeIfNeeded } = require('../shared/oracleSync/connection');
  const { classify } = require('../shared/oracleSync/errors');
  let conn;
  try {
    conn = await getConnection();
  } catch (err) {
    safeLog('sync_monitor_connect_failed', { name: err && err.name });
    throw new HttpError(503, 'No se pudo conectar a Oracle', [], { code: 'ORACLE_UNAVAILABLE' });
  }
  let result;
  try {
    result = await withTimeout(conn.execute(sql, binds), 20000);
  } catch (err) {
    await closeIfNeeded();
    if (err && err.code === 'ORACLE_MONITOR_TIMEOUT') {
      throw new HttpError(504, 'La consulta a Oracle superó el tiempo límite', [], { code: 'ORACLE_TIMEOUT' });
    }
    safeLog('sync_monitor_query_failed', { name: err && err.name, kind: classify(err) });
    throw new HttpError(502, 'Falló la consulta a Oracle', [], { code: 'ORACLE_QUERY_FAILED' });
  }
  await closeIfNeeded();
  const body = { ...shapeFn(result.rows || []), queriedAt: new Date().toISOString() };
  await recordActivity(buildEvent('ADMIN_SYNC_MONITOR_VIEWED', event.guard.user.sub, {}, body.queriedAt, crypto.randomUUID()));
  return res(200, body);
}
```

`withTimeout(promise, ms)` races the query against a timer and, on expiry, calls `connection.break()`/rejects with a tagged error (`ORACLE_MONITOR_TIMEOUT`) so the handler can map it to 504 without special-casing the Oracle driver's own timeout error shape — this keeps the Requirement 7.4 behavior independent of which underlying `oracledb` timeout mechanism is configured.

**Validation (`parseCasesQuery`, `parseErrorsQuery`)** reuse `parseLimit` already in `admin/index.js` and add:

- `status`: optional, must be one of the known `CaseStatus` values used elsewhere in the codebase; invalid → add `'status'` to the 400 field list.
- `state`: optional, must be one of `PENDIENTE`, `REPROCESADO`, `DESCARTADO` (the same set as the `SYNC_ERROR_LOG` check constraint); invalid → add `'state'` to the 400 field list.
- `nextToken`: optional, decoded the same way as `decodeToken` (base64url JSON), but holding a single numeric cursor field (`caseId` or `errorId`) instead of a DynamoDB key map; malformed → add `'nextToken'` to the 400 field list.
- All invalid fields found are collected into one `HttpError(400, 'Datos inválidos', fields)`, matching the existing `bad(fields)` helper's multi-field behavior.

**SQL (`lambdas/shared/oracleSync/sql.js` additions).** Three new named queries are added next to the existing MERGE/INSERT statement builders, built with string templates that only ever interpolate a pre-validated `true`/`false` shape flag (whether a cursor/filter clause is present), never a value — every value flows through `binds`:

```sql
-- sqlSyncStatus()
SELECT ENTITY, LAST_SEQ, LAST_SYNC_AT, ROWS_APPLIED, ROWS_ERRORED,
       LAST_RECONCILE_AT, LAST_RECONCILE_SUMMARY, PENDING_ERRORS
  FROM V_SYNC_STATUS
 ORDER BY ENTITY

-- sqlSyncCases({ hasCursor, hasStatus })
SELECT CASE_ID, STATUS, PERSON_FULL_NAME, CREATED_AT,
       SIGHTINGS_COUNT, LIKELY_MATCH_COUNT, LAST_SIGHTING_AT
  FROM V_CASE_SUMMARY
 WHERE 1 = 1
   [AND STATUS = :status]              -- only when hasStatus
   [AND CASE_ID < :cursor]             -- only when hasCursor (CASE_ID ordering is stable since it is the PK)
 ORDER BY CASE_ID DESC
 FETCH NEXT :limit ROWS ONLY

-- sqlSyncErrors({ hasCursor, hasState })
SELECT ERROR_ID, SOURCE_TABLE, ITEM_KEY, ERROR_CODE, ERROR_MESSAGE, ATTEMPTS, CREATED_AT, STATE
  FROM SYNC_ERROR_LOG
 WHERE 1 = 1
   [AND STATE = :state]                -- only when hasState
   [AND ERROR_ID < :cursor]            -- only when hasCursor
 ORDER BY CREATED_AT DESC, ERROR_ID DESC
 FETCH NEXT :limit ROWS ONLY
```

`V_CASE_SUMMARY` has no explicit `RAW_DOC` column (Requirement 3.5), so selecting only its named columns already satisfies that requirement; the design keeps an explicit column list (no `SELECT *`) so a future view change cannot silently reintroduce it.

**Routes (`api_gateway/routes.json`)** — three entries added next to the existing `/admin/*` routes:

```json
{ "method": "GET", "path": "/admin/sync/status", "fn": "admin", "auth": true, "summary": "Estado de sincronización con Oracle", "success": 200, "fields": ["items", "queriedAt"] },
{ "method": "GET", "path": "/admin/sync/cases",  "fn": "admin", "auth": true, "summary": "Casos replicados en Oracle", "success": 200, "fields": ["items", "queriedAt"] },
{ "method": "GET", "path": "/admin/sync/errors", "fn": "admin", "auth": true, "summary": "Errores de sincronización con Oracle", "success": 200, "fields": ["items", "queriedAt"] }
```

### Flutter_Client additions

**Routing** (mirroring `adminStats` wiring exactly):

- `RouteKind.adminSync` added to `route_codec.dart`'s enum, `routeTemplates` (`/admin/sync`), the path matcher, and `pathSegmentsOf`.
- `guards.dart`: `RouteKind.adminSync: {ProfileGroup.administrador}`.
- `NavEntry.adminSync('/admin/sync')` added to `nav_entries.dart`, included in the Administrador `NavEntry` set.
- `route_builders.dart`: `RouteKind.adminSync: (context, route) => shell(route, const SyncMonitorScreen())`.
- `app_shell.dart`: icon (`Icons.sync`) and label (`l10n.navSync`) for `NavEntry.adminSync`.

**API routes (`core/network/api_routes.dart`)**:

```dart
static const ApiRoute adminSyncStatus = ApiRoute('GET', '/admin/sync/status');
static const ApiRoute adminSyncCases  = ApiRoute('GET', '/admin/sync/cases');
static const ApiRoute adminSyncErrors = ApiRoute('GET', '/admin/sync/errors');
```

**Models (`core/models/admin_models.dart` additions)**: `SyncStatusRow`, `SyncErrorRow`, `SyncedCaseRow`, each with a `fromJson` factory following the existing `AdminUser`/`AdminStats` style (defensive string/int coercion via `json_helpers.dart`'s `str`/`asMap`/`mapList`).

**Repository (`features/admin/data/admin_repository.dart` additions)** to the existing `AdminRepository` interface and `ApiAdminRepository` implementation:

```dart
Future<List<SyncStatusRow>> syncStatus();
Future<SyncPage<SyncedCaseRow>> syncCases({String? status, int limit = 25, String? nextToken});
Future<SyncPage<SyncErrorRow>> syncErrors({String? state, int limit = 25, String? nextToken});
```

`SyncPage<T>` is a small generic analogous to `AdminUsersPage`, holding `items` and `nextToken`.

**BLoC (`features/admin/bloc/sync_monitor_bloc.dart`)**: one BLoC owning three independent sub-states (`status`, `cases`, `errors`), each with its own `loading`/`loaded`/`failure` status, selected filters, and page size — following `AdminUsersState`'s shape three times over, so refreshing or paging one table never disturbs the other two (Requirement 5.3, 5.4). Events: `SyncStatusLoaded`, `SyncCasesLoaded`, `SyncCasesFilterChanged`, `SyncCasesLoadMore`, `SyncErrorsLoaded`, `SyncErrorsFilterChanged`, `SyncErrorsLoadMore`.

**Screen (`features/admin/presentation/sync_monitor_screen.dart`)**: a `SyncMonitorScreen` (creates the BLoC) plus a `SyncMonitorView`, structured as three `BorderedCard`-based tables stacked in a scroll view (status table unpaginated and small; cases and errors tables paginated with the same "load more" control used in `AdminUsersScreen`). Each table independently shows `AppSkeletonList` while loading, `ErrorStateView` with a retry button mapped through `syncFailureMessage()` on failure, and `EmptyStateView` when empty (Requirement 2.6). The status table's "pending errors" badge reuses the same icon+text badge pattern as `_UserStatusBadge` (Requirement 2.4, 2.5).

**Failures (`core/network/failure.dart` additions)**:

```dart
final class SyncDisabledFailure extends Failure {
  const SyncDisabledFailure({super.status = 503, super.code = 'SYNC_DISABLED', required super.message});
}
final class OracleUnavailableFailure extends Failure {
  const OracleUnavailableFailure({super.status = 503, super.code = 'ORACLE_UNAVAILABLE', required super.message});
}
final class OracleQueryFailedFailure extends Failure {
  const OracleQueryFailedFailure({super.status = 502, super.code = 'ORACLE_QUERY_FAILED', required super.message});
}
final class OracleTimeoutFailure extends Failure {
  const OracleTimeoutFailure({super.status = 504, super.code = 'ORACLE_TIMEOUT', required super.message});
}
```

mapped in the existing HTTP-error-to-`Failure` translation function (`core/network/api_client.dart`, wherever the other coded failures such as `CannotDisableSelfFailure` are mapped), alongside a `syncFailureMessage(l10n, failure)` switch in the new screen file mirroring `adminFailureMessage`.

## Data Models

```mermaid
classDiagram
    class SyncStatusRow {
      +String entity
      +int lastSeq
      +DateTime? lastSyncAt
      +int rowsApplied
      +int rowsErrored
      +DateTime? lastReconcileAt
      +String? lastReconcileSummary
      +int pendingErrors
    }
    class SyncedCaseRow {
      +String caseId
      +String status
      +String personFullName
      +DateTime createdAt
      +int sightingsCount
      +int likelyMatchCount
      +DateTime? lastSightingAt
    }
    class SyncErrorRow {
      +int errorId
      +String sourceTable
      +String itemKey
      +String errorCode
      +String errorMessage
      +int attempts
      +DateTime createdAt
      +String state
    }
    class SyncPage~T~ {
      +List~T~ items
      +String? nextToken
    }
    SyncPage~T~ --> SyncedCaseRow
    SyncPage~T~ --> SyncErrorRow
```

`SyncStatusRow` is never paginated (`V_SYNC_STATUS` has one row per entity, a small fixed set: `cases`, `sightings`, `history`). `SyncedCaseRow` and `SyncErrorRow` are always returned inside a page with `items` and an optional `nextToken`, plus the response-level `queriedAt` string (ISO 8601, UTC) that both pages and the status response carry per Requirement 5.5.

The `nextToken` for cases/errors decodes to `{ "caseId": "..." }` / `{ "errorId": 123 }` — a single-field cursor, simpler than the multi-attribute DynamoDB key map `admin/index.js` uses today, because Oracle pagination only needs one monotonic sort key per query (`CASE_ID` descending, or `(CREATED_AT, ERROR_ID)` descending).

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Row count matches rendered item count

*For any* list of `SyncStatusRow`, `SyncedCaseRow` or `SyncErrorRow` values of any length (including zero), rendering that list in its table SHALL produce exactly one rendered row per item in the list.

**Validates: Requirements 2.1, 3.1, 4.1**

### Property 2: Required columns are present in every rendered row

*For any* `SyncStatusRow`, its rendered row SHALL contain a representation of entity, last sync time, rows applied, rows errored, pending errors, last reconcile time and last reconcile summary. *For any* `SyncErrorRow`, its rendered row SHALL contain a representation of source table, item key, error code, error message, attempts, created time and state.

**Validates: Requirements 2.2, 4.5**

### Property 3: Pending-errors badge is never color-only and matches the count

*For any* `SyncStatusRow`, if `pendingErrors > 0` the rendered badge SHALL include both a non-default icon and a text label distinct from the healthy label; if `pendingErrors == 0` the rendered badge SHALL include the healthy icon and the healthy text label.

**Validates: Requirements 2.4, 2.5**

### Property 4: Pagination size and continuation-token invariant

*For any* requested `limit` between 1 and 100 and *for any* total number of matching rows `N` available from Oracle (as produced by a mocked connection), the `cases` and `errors` handlers SHALL return exactly `min(limit, N)` items, and SHALL include a `nextToken` in the response if and only if `N > limit`.

**Validates: Requirements 3.3, 3.4, 4.4**

### Property 5: Exact-match filtering binds the value and never widens the result

*For any* set of `SyncedCaseRow` fixtures and *for any* requested `status` value, the rows returned by the `cases` handler SHALL be exactly the subset whose `STATUS` equals the requested value, and the SQL text executed SHALL contain a bind placeholder for `status` rather than the literal value. *For any* set of `SyncErrorRow` fixtures and *for any* requested `state` value among `PENDIENTE`, `REPROCESADO`, `DESCARTADO`, the rows returned by the `errors` handler SHALL be exactly the subset whose `STATE` equals the requested value, under the same binding rule.

**Validates: Requirements 3.6, 4.3, 5.2**

### Property 6: Invalid paging or filter input is rejected with the exact offending field names

*For any* value supplied for `limit`, `nextToken`, `status` or `state` that falls outside its valid domain (non-integer or out-of-range `limit`; malformed or wrong-shape `nextToken`; `status`/`state` outside their known enumerations), the handler SHALL respond with HTTP 400 and a `details` list containing exactly the names of the fields that are invalid, and SHALL NOT execute any Oracle query.

**Validates: Requirements 6.3**

### Property 7: Every monitor response and log entry withholds secrets

*For any* successful monitor response or any error raised while handling a monitor request (connection failure, query failure, timeout, or validation failure), the serialized response body and every argument passed to the logging helper SHALL NOT contain the wallet password, the Oracle connection string, wallet file contents, or a stack trace.

**Validates: Requirements 6.4**

### Property 8: Every monitor response carries a fresh `queriedAt`

*For any* successful call to the status, cases or errors handler, the response body SHALL include a `queriedAt` field that parses as a valid ISO 8601 timestamp no earlier than the call's start time and no later than its return time.

**Validates: Requirements 5.5**

### Property 9: Each unavailability error code maps to a distinct, non-generic localized message

*For any* of the four error codes `SYNC_DISABLED`, `ORACLE_UNAVAILABLE`, `ORACLE_QUERY_FAILED`, `ORACLE_TIMEOUT`, the Flutter_Client's message mapping function SHALL return a localized string that is both non-empty and different from the generic server-error message, and the Sync_Monitor_Screen SHALL offer a retry control for that failure.

**Validates: Requirements 7.5**

### Reflection on Redundancy

Initial analysis produced 11 candidate properties. Two consolidations were made before finalizing the 9 above:

- The pagination invariant for cases (Requirement 3.4) and for errors (Requirement 4.4) is the identical universal statement — `returned length == min(limit, N)` and `token present iff N > limit` — differing only in which table it is applied to. These were merged into **Property 4**, parameterized over both endpoints, instead of writing the same property twice.
- The exact-match filter property for `status` on cases (Requirement 3.6) and for `state` on errors (Requirement 4.3) share the same shape (`filter by exact field match, bound not interpolated`). They were kept as two clauses of **Property 5** rather than fully separate properties, since they exercise two different handler functions and SQL statements, but are stated together to make the shared invariant explicit and avoid drifting apart during implementation. The bind-variable requirement from Requirement 5.2 (which is itself a cross-cutting universal statement about every filter/paging value, not just these two) was folded into the same property rather than stated a third time.
- Properties 1 and 2 (row-count and column-presence) remain separate because row-count is a structural invariant independent of field content, while column-presence is about content; collapsing them would hide a count-correct-but-content-missing regression.

## Error Handling

| Condition | Detected by | HTTP status | Response `code` | Flutter mapping |
|---|---|---|---|---|
| Caller not in `Administrador` | `needGroup` (existing) | 403 | — | `ForbiddenFailure` (existing) |
| `limit`/`nextToken`/`status`/`state` invalid | handler validation | 400 | — (field names in `details`) | `ValidationFailure` (existing) |
| `OracleSyncEnabled` is false | env var check | 503 | `SYNC_DISABLED` | `SyncDisabledFailure` (new) |
| Cannot obtain an Oracle connection | `getConnection()` throws | 503 | `ORACLE_UNAVAILABLE` | `OracleUnavailableFailure` (new) |
| Query fails after connecting | `conn.execute()` throws | 502 | `ORACLE_QUERY_FAILED` | `OracleQueryFailedFailure` (new) |
| Query exceeds 20 s | `withTimeout()` fires | 504 | `ORACLE_TIMEOUT` | `OracleTimeoutFailure` (new) |
| Any other unexpected error | `wrap()` catch-all (existing) | 500 | — | `ServerFailure` (existing) |

All error paths funnel through `safeLog`, which already redacts sensitive fields (existing behavior reused, not re-implemented); the monitor's own `safeLog` calls pass only `{ name, kind }`/`{ step }`-shaped metadata, matching the pattern already used by `putStatus`'s `fail502`, never the raw Oracle error object, its `message`, or its `stack`.

On the client, every monitor-triggering widget (status table, cases table, errors table) shows its own `ErrorStateView` with a retry button bound to re-dispatching the corresponding "loaded" event, so a failure in one table does not block the other two (Requirement 7.5, and consistent with Requirement 5.3/5.4's per-section independence).

## Testing Strategy

**Unit and integration tests (Admin_Lambda, Jest, following the existing `tests/admin-*.test.js` style and `tests/helpers/fakeOracle.js`)**:

- `GET /admin/sync/status` happy path: fakeOracle seeded with `SYNC_CONTROL`-shaped rows, assert the three entities are returned with `PENDING_ERRORS` computed correctly, and an empty-fixture case asserts the empty-state-triggering empty `items` array (Requirement 2.6).
- `GET /admin/sync/cases` and `GET /admin/sync/errors`: one example each for "no filter", "with filter", "with cursor", "last page has no `nextToken`" (Requirement 3.2, 3.5, 4.2).
- 403 for a non-admin caller, once per route (Requirement 6.2).
- 503 `SYNC_DISABLED` when the env flag is unset/false (Requirement 7.1).
- 503 `ORACLE_UNAVAILABLE` via an injected connection manager whose `getConnection()` rejects (Requirement 7.2).
- 502 `ORACLE_QUERY_FAILED` via a fakeOracle configured to throw on `execute()` (Requirement 7.3).
- 504 `ORACLE_TIMEOUT` via a fake timer / injected `withTimeout` that fires before the query resolves (Requirement 7.4).
- Connection `closeIfNeeded()` is invoked exactly once per request regardless of success or failure, honoring `ORACLE_KEEP_CONNECTION` (Requirement 5.6), verified with a spy on the connection manager.
- `api_gateway/validate-api.js` run to confirm the three new routes are well-formed and reachable (Requirement 8.6).

**Property-based tests (Admin_Lambda, using the same PBT library already adopted elsewhere in the repository for this codebase's JS tests — `fast-check` — configured for a minimum of 100 runs per property)**:

- Property 4 (pagination invariant): generate random `(limit ∈ [1,100], N ∈ [0,300])` pairs, seed fakeOracle with `N` rows, assert `items.length === Math.min(limit, N)` and `nextToken` presence matches `N > limit`, for both the cases and errors endpoints.
- Property 5 (exact-match filtering + binding): generate random row sets with random `STATUS`/`STATE` values and a random requested filter value, assert the returned set equals the exact-match subset, and assert the SQL text template has no filter value substituted into it (inspect the bind object, not the SQL string).
- Property 6 (invalid-input rejection): generate random malformed `limit` (non-numeric, negative, > 100, decimal), `nextToken` (random bytes, random JSON shapes), `status`/`state` (random strings outside the enumeration) and assert a 400 with the exact field name(s) and no Oracle call made (spy asserting `execute` was never invoked).
- Property 7 (secret redaction): generate random Oracle-shaped errors carrying a planted "secret-looking" string (fake wallet password, fake connection string, fake stack trace) in their `message`/`stack`, run each handler path that can throw, assert none of the planted strings appear in the response body or in any `safeLog` call arguments.
- Property 8 (`queriedAt` freshness): generate random valid requests, capture `Date.now()` immediately before and after the call, assert `queriedAt` parses and falls within that window.

Each property test is tagged with a comment such as `// Feature: admin-oracle-sync-monitor, Property 4: pagination size and continuation-token invariant`.

**Flutter_Client tests (widget/unit, `flutter_test` + `bloc_test`, following the existing `admin_users_screen_test.dart`-style conventions)**:

- Widget tests for `SyncMonitorScreen`: loading (skeletons), populated (three tables with rows), empty (empty-state message for status), and each of the four error codes showing its distinct message and a retry button that re-dispatches the load event (Requirement 7.5, 8.5).
- Property-based widget tests (using the Dart PBT library already used elsewhere in `flutter_client`, if one is adopted, otherwise expressed as data-driven unit tests over the pure row-mapping and badge functions with ≥100 generated `SyncStatusRow`/`SyncedCaseRow`/`SyncErrorRow` instances) for Properties 1, 2, 3 and 9, since these are pure functions of model instances (list → rendered row count; row → text content; row → badge; code → message) and do not require pumping a full widget tree for every iteration — only the pure mapping functions are exercised 100+ times, with one or two pumped-widget examples confirming the mapping is actually wired into the tree.
- Repository tests for `syncStatus`/`syncCases`/`syncErrors` against a mocked `ApiClient`, confirming query parameters and pagination plumbing match the Admin_Lambda contract.
