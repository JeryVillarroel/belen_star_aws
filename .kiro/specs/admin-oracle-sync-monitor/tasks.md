# Implementation Plan: Admin Oracle Sync Monitor

## Overview

Implementation proceeds backend first (SQL, validation, handlers in `lambdas/admin/index.js`), then API Gateway and deployment wiring, then the Flutter client (failures, models, repository, routing, BLoC, screen). Backend uses JavaScript (Node.js Lambda, Jest, fast-check). The client uses Dart (flutter_test, bloc_test). Each step builds on the previous one and ends with the screen wired into the Administrator navigation.

## Tasks

- [x] 1. Implement Admin_Lambda monitor endpoints
  - [x] 1.1 Add Oracle SQL builders to `lambdas/shared/oracleSync/sql.js`
    - Add `sqlSyncStatus()`, `sqlSyncCases({ hasCursor, hasStatus })` and `sqlSyncErrors({ hasCursor, hasState })` with explicit column lists (no `SELECT *`, no `RAW_DOC`)
    - Interpolate only shape flags; every value goes through bind variables
    - _Requirements: 2.1, 3.2, 3.5, 3.6, 4.2, 4.3, 5.2_

  - [x] 1.2 Add validation, pagination and query plumbing to `lambdas/admin/index.js`
    - Implement `parseCasesQuery` and `parseErrorsQuery` (reuse `parseLimit`; validate `status`, `state`, single-field `nextToken` cursor; collect all invalid field names into one 400)
    - Implement `pageOf` (fetch `limit + 1`, emit `nextToken` only when an extra row exists) and row mappers
    - Implement `withTimeout` (20 s) and `runMonitorQuery` (SYNC_DISABLED 503, ORACLE_UNAVAILABLE 503, ORACLE_QUERY_FAILED 502, ORACLE_TIMEOUT 504, `closeIfNeeded()`, `queriedAt`, `recordActivity` without row contents, redacted `safeLog`)
    - _Requirements: 3.3, 3.4, 4.4, 5.1, 5.2, 5.5, 5.6, 6.3, 6.4, 6.5, 7.1, 7.2, 7.3, 7.4_

  - [x] 1.3 Add `syncStatus`, `syncCases`, `syncErrors` handlers and register routes in `ROUTES`
    - Apply `needGroup(event, 'Administrador')` in each handler
    - Wire handlers to the SQL builders and `runMonitorQuery`
    - _Requirements: 2.1, 3.1, 4.1, 6.1, 6.2_

  - [x] 1.4 Write property test for pagination invariant
    - **Property 4: Pagination size and continuation-token invariant**
    - **Validates: Requirements 3.3, 3.4, 4.4**

  - [x] 1.5 Write property test for exact-match filtering and binding
    - **Property 5: Exact-match filtering binds the value and never widens the result**
    - **Validates: Requirements 3.6, 4.3, 5.2**

  - [x] 1.6 Write property test for invalid input rejection
    - **Property 6: Invalid paging or filter input is rejected with the exact offending field names**
    - **Validates: Requirements 6.3**

  - [x] 1.7 Write property test for secret redaction
    - **Property 7: Every monitor response and log entry withholds secrets**
    - **Validates: Requirements 6.4**

  - [x] 1.8 Write property test for `queriedAt` freshness
    - **Property 8: Every monitor response carries a fresh `queriedAt`**
    - **Validates: Requirements 5.5**

  - [x] 1.9 Write unit tests for the monitor endpoints
    - Use `tests/helpers/fakeOracle.js`; cover happy paths, empty status, filter, cursor, last page, 403 per route
    - Cover 503 SYNC_DISABLED, 503 ORACLE_UNAVAILABLE, 502 ORACLE_QUERY_FAILED, 504 ORACLE_TIMEOUT, and `closeIfNeeded()` called once per request
    - _Requirements: 2.6, 3.2, 3.5, 4.2, 5.6, 6.2, 7.1, 7.2, 7.3, 7.4, 8.4_

- [x] 2. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 3. Wire API Gateway and deployment
  - [x] 3.1 Add the three routes to `api_gateway/routes.json`
    - `GET /admin/sync/status`, `/admin/sync/cases`, `/admin/sync/errors`, `fn: admin`, `auth: true`, fields `items`, `queriedAt`
    - Run `api_gateway/validate-api.js` and confirm it passes
    - _Requirements: 6.1, 8.6_

  - [x] 3.2 Update deployment scripts for the Admin_Lambda
    - When `OracleSyncEnabled` is true: grant wallet bucket and Oracle secrets read access, set Oracle environment variables and `ORACLE_SYNC_ENABLED=true`, package `oracledb`, raise timeout to fit a cold connection plus 20 s query within the 29 s API Gateway limit
    - When false: deploy without Oracle settings so existing admin routes are unchanged
    - _Requirements: 8.1, 8.2, 8.3_

- [x] 4. Implement Flutter data layer
  - [x] 4.1 Add failures and API routes
    - Add `SyncDisabledFailure`, `OracleUnavailableFailure`, `OracleQueryFailedFailure`, `OracleTimeoutFailure` to `core/network/failure.dart`
    - Map the four error codes where existing coded failures are mapped in the network layer
    - Add `adminSyncStatus`, `adminSyncCases`, `adminSyncErrors` to `core/network/api_routes.dart`
    - _Requirements: 6.1, 7.5_

  - [x] 4.2 Add models to `core/models/admin_models.dart`
    - `SyncStatusRow`, `SyncedCaseRow`, `SyncErrorRow` with defensive `fromJson`, and `SyncPage<T>`
    - _Requirements: 2.2, 3.1, 4.5_

  - [x] 4.3 Extend `AdminRepository` and `ApiAdminRepository`
    - Add `syncStatus()`, `syncCases({status, limit, nextToken})`, `syncErrors({state, limit, nextToken})`, exposing `queriedAt`
    - _Requirements: 2.1, 3.3, 4.4, 5.5_

  - [x] 4.4 Write repository tests with a mocked `ApiClient`
    - Verify query parameters, pagination plumbing and failure mapping
    - _Requirements: 3.3, 4.3, 7.5_

- [x] 5. Add routing, navigation and localization
  - [x] 5.1 Add `RouteKind.adminSync` and `NavEntry.adminSync`
    - Update `route_codec.dart` (enum, templates, matcher, path segments), `guards.dart` (Administrador only), `nav_entries.dart`, `route_builders.dart`, `app_shell.dart` (icon `Icons.sync`, label)
    - _Requirements: 1.1, 1.2, 1.3_

  - [x] 5.2 Add Spanish and English localization strings
    - Navigation label, table headings, healthy/pending labels, empty state, refresh, filters, and four distinct error messages
    - _Requirements: 1.4, 2.4, 2.5, 2.6, 7.5_

- [x] 6. Implement BLoC and screen
  - [x] 6.1 Implement `features/admin/bloc/sync_monitor_bloc.dart`
    - Three independent sub-states (status, cases, errors) with filters, paging and failures
    - Events: `SyncStatusLoaded`, `SyncCasesLoaded`, `SyncCasesFilterChanged`, `SyncCasesLoadMore`, `SyncErrorsLoaded`, `SyncErrorsFilterChanged`, `SyncErrorsLoadMore`
    - _Requirements: 3.3, 3.6, 4.3, 5.3, 5.4_

  - [x] 6.2 Implement `features/admin/presentation/sync_monitor_screen.dart`
    - Three tables with skeleton loading, `ErrorStateView` retry, `EmptyStateView`, load-more, status/state filters, refresh control, local-time formatting, pending-errors badge with icon and text, `syncFailureMessage()`
    - Wire the screen into the route builder from task 5.1
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 3.1, 4.1, 4.5, 5.3, 5.4, 7.5_

  - [x] 6.3 Write property-style tests for row rendering and badge
    - **Property 1: Row count matches rendered item count**
    - **Property 2: Required columns are present in every rendered row**
    - **Property 3: Pending-errors badge is never color-only and matches the count**
    - **Validates: Requirements 2.1, 2.2, 2.4, 2.5, 3.1, 4.1, 4.5**

  - [x] 6.4 Write property-style test for error message mapping
    - **Property 9: Each unavailability error code maps to a distinct, non-generic localized message**
    - **Validates: Requirements 7.5**

  - [x] 6.5 Write widget tests for `SyncMonitorScreen`
    - Cover loading, populated, empty and each error state with retry; navigation visibility for Administrator vs other profiles
    - _Requirements: 1.1, 1.2, 1.3, 7.5, 8.5_

- [x] 7. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Each task references specific requirements for traceability
- Property tests validate universal correctness properties; unit tests validate examples and edge cases

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "4.1", "4.2", "5.2"] },
    { "id": 1, "tasks": ["1.2", "4.3"] },
    { "id": 2, "tasks": ["1.3", "4.4", "5.1", "6.1"] },
    { "id": 3, "tasks": ["1.4", "1.5", "1.6", "1.7", "1.8", "1.9", "3.1", "3.2", "6.2"] },
    { "id": 4, "tasks": ["2", "6.3", "6.4", "6.5"] },
    { "id": 5, "tasks": ["7"] }
  ]
}
```
