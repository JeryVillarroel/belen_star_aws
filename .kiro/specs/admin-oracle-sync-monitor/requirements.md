# Requirements Document

## Introduction

Belen Star replicates the DynamoDB tables `cases`, `sightings` and `history` into the `BELENSTAR` schema of an Oracle Autonomous Database (ADB) through the `replicator`, `backfiller` and `reconciler` Lambdas. Today the only way to inspect that replica or its health is the AWS console, `validate.ps1` or direct SQL access.

This feature adds a simple, read-only monitoring option to the Administrator profile. The Admin_Lambda queries the Oracle ADB directly, reusing the existing Oracle connection code (`lambdas/shared/oracleSync`) and the existing query views (`V_SYNC_STATUS`, `V_CASE_SUMMARY`, `SYNC_ERROR_LOG`). The Flutter_Client shows the main data in tables, in a new screen reachable from the Administrator navigation (alongside "Users" and "Statistics"), following the existing admin route, guard, repository and BLoC pattern.

Out of scope: writing to Oracle, triggering reconcile, backfill or DLQ replay, editing data, and any access for non-Administrator profiles.

## Glossary

- **Flutter_Client**: The Flutter application in `flutter_client` used by all user profiles.
- **Admin_Lambda**: The `admin` Lambda function behind the `/admin/*` API Gateway routes.
- **Sync_Monitor_Screen**: The new Flutter_Client screen that displays Oracle synchronization data in tables.
- **Oracle_ADB**: The Oracle Autonomous Database holding the replicated `BELENSTAR` schema.
- **Administrator**: A user who belongs to the Cognito group `Administrador`.
- **Sync_Status_Row**: One row of the `V_SYNC_STATUS` view: `ENTITY`, `LAST_SEQ`, `LAST_SYNC_AT`, `ROWS_APPLIED`, `ROWS_ERRORED`, `LAST_RECONCILE_AT`, `LAST_RECONCILE_SUMMARY`, `PENDING_ERRORS`.
- **Sync_Error_Row**: One row of `SYNC_ERROR_LOG`: `ERROR_ID`, `SOURCE_TABLE`, `ITEM_KEY`, `ERROR_CODE`, `ERROR_MESSAGE`, `ATTEMPTS`, `CREATED_AT`, `STATE`.
- **Synced_Case_Row**: One row of the `V_CASE_SUMMARY` view, representing a case replicated in Oracle_ADB.
- **API_Gateway**: The Amazon API Gateway REST API built from `api_gateway/routes.json`.
- **Oracle_Sync_Enabled**: The deployment setting `OracleSyncEnabled` set to `true`, meaning Oracle connection settings are present in the Admin_Lambda environment.
- **Page_Size**: The number of rows requested per page, an integer from 1 to 100 with a default of 25.

## Requirements

### Requirement 1: Navigation Entry

**User Story:** As an Administrator, I want a "Oracle sync" option in my navigation, so that I can reach the synchronization monitor without using the AWS console.

#### Acceptance Criteria

1. WHILE the signed-in user belongs to the group Administrador, THE Flutter_Client SHALL display a navigation entry that opens the Sync_Monitor_Screen at the path `/admin/sync`.
2. WHILE the signed-in user does not belong to the group Administrador, THE Flutter_Client SHALL omit the Sync_Monitor_Screen navigation entry.
3. IF a user who is not an Administrator opens the path `/admin/sync`, THEN THE Flutter_Client SHALL redirect the user using the same route-guard behavior applied to `/admin/users` and `/admin/stats`.
4. THE Flutter_Client SHALL provide the navigation label and all Sync_Monitor_Screen texts in both Spanish and English.

### Requirement 2: Sync Status Table

**User Story:** As an Administrator, I want to see the synchronization status per entity in a table, so that I can tell at a glance whether Oracle is up to date.

#### Acceptance Criteria

1. WHEN the Sync_Monitor_Screen opens, THE Flutter_Client SHALL request the synchronization status from the Admin_Lambda and display one table row per Sync_Status_Row.
2. THE Sync_Monitor_Screen SHALL display for each Sync_Status_Row the columns entity, last sync time, rows applied, rows errored, pending errors, last reconcile time and last reconcile summary.
3. THE Sync_Monitor_Screen SHALL display date and time values in the device's local time zone using the active locale format.
4. WHEN a Sync_Status_Row has `PENDING_ERRORS` greater than 0, THE Sync_Monitor_Screen SHALL mark that row with a visual indicator and a text label that does not rely on color alone.
5. WHEN a Sync_Status_Row has `PENDING_ERRORS` equal to 0, THE Sync_Monitor_Screen SHALL mark that row as healthy with a text label.
6. IF Oracle_ADB returns zero Sync_Status_Rows, THEN THE Sync_Monitor_Screen SHALL display an empty-state message stating that no synchronization has run yet.

### Requirement 3: Replicated Cases Table

**User Story:** As an Administrator, I want to browse the cases replicated in Oracle, so that I can verify the synchronized data.

#### Acceptance Criteria

1. WHEN the Administrator opens the cases section of the Sync_Monitor_Screen, THE Flutter_Client SHALL display a table with one row per Synced_Case_Row.
2. THE Admin_Lambda SHALL return Synced_Case_Rows ordered by most recently updated first.
3. WHEN the Administrator requests the next page, THE Flutter_Client SHALL request the next page of Synced_Case_Rows using the continuation token returned by the Admin_Lambda.
4. THE Admin_Lambda SHALL return at most Page_Size rows per response and SHALL return a continuation token only when more rows exist.
5. THE Admin_Lambda SHALL read case data only from the existing `V_*` views and SHALL NOT read the `RAW_DOC` column.
6. IF the Administrator filters the cases table by status, THEN THE Admin_Lambda SHALL return only Synced_Case_Rows whose status equals the requested value.

### Requirement 4: Sync Errors Table

**User Story:** As an Administrator, I want to see recent synchronization errors in a table, so that I can diagnose failed replication.

#### Acceptance Criteria

1. WHEN the Administrator opens the errors section of the Sync_Monitor_Screen, THE Flutter_Client SHALL display a table with one row per Sync_Error_Row.
2. THE Admin_Lambda SHALL return Sync_Error_Rows ordered by `CREATED_AT` descending.
3. WHERE the Administrator selects a state filter of `PENDIENTE`, `REPROCESADO` or `DESCARTADO`, THE Admin_Lambda SHALL return only Sync_Error_Rows with that `STATE`.
4. THE Admin_Lambda SHALL return at most Page_Size Sync_Error_Rows per response and SHALL return a continuation token only when more rows exist.
5. THE Sync_Monitor_Screen SHALL display for each Sync_Error_Row the columns source table, item key, error code, error message, attempts, created time and state.

### Requirement 5: Direct Oracle Query and Refresh

**User Story:** As an Administrator, I want the monitor to query Oracle directly and refresh on demand, so that I see the current state of the replica.

#### Acceptance Criteria

1. WHEN the Admin_Lambda receives a monitor request, THE Admin_Lambda SHALL execute a read-only query against Oracle_ADB using the existing shared Oracle connection manager and the application credentials stored in Secrets Manager.
2. THE Admin_Lambda SHALL bind every client-supplied filter and paging value as a query bind variable.
3. WHEN the Administrator activates the refresh control, THE Flutter_Client SHALL request the currently visible section again and replace the displayed rows.
4. WHILE a monitor request is in progress, THE Flutter_Client SHALL display a loading indicator on the affected table.
5. THE Admin_Lambda SHALL return the time at which the query ran as a `queriedAt` timestamp in each monitor response.
6. WHEN a monitor request completes, THE Admin_Lambda SHALL release or reuse the Oracle connection according to the existing `ORACLE_KEEP_CONNECTION` setting.

### Requirement 6: Administrator-Only Access

**User Story:** As a platform owner, I want the monitor endpoints restricted to administrators, so that replicated case data is not exposed to other profiles.

#### Acceptance Criteria

1. THE API_Gateway SHALL expose the monitor endpoints `GET /admin/sync/status`, `GET /admin/sync/cases` and `GET /admin/sync/errors` as authenticated routes served by the Admin_Lambda, defined in `api_gateway/routes.json`.
2. IF a caller who does not belong to the group Administrador invokes a monitor endpoint, THEN THE Admin_Lambda SHALL respond with HTTP 403.
3. IF a monitor request contains an invalid `limit`, `nextToken`, `status` or `state` value, THEN THE Admin_Lambda SHALL respond with HTTP 400 and the names of the invalid fields.
4. THE Admin_Lambda SHALL exclude secrets, connection strings, wallet contents and stack traces from every monitor response and log entry.
5. THE Admin_Lambda SHALL record each monitor request in the existing activity log using the existing logging helper, without logging row contents.

### Requirement 7: Unavailability and Error Handling

**User Story:** As an Administrator, I want clear messages when Oracle is unavailable or sync is disabled, so that I understand why no data appears.

#### Acceptance Criteria

1. IF Oracle_Sync_Enabled is false, THEN THE Admin_Lambda SHALL respond to monitor requests with HTTP 503 and the error code `SYNC_DISABLED`.
2. IF the Admin_Lambda cannot connect to Oracle_ADB, THEN THE Admin_Lambda SHALL respond with HTTP 503 and the error code `ORACLE_UNAVAILABLE`.
3. IF an Oracle query fails after a successful connection, THEN THE Admin_Lambda SHALL respond with HTTP 502 and the error code `ORACLE_QUERY_FAILED`.
4. IF the Oracle query does not complete within 20 seconds, THEN THE Admin_Lambda SHALL abort the query and respond with HTTP 504 and the error code `ORACLE_TIMEOUT`.
5. WHEN the Flutter_Client receives the error code `SYNC_DISABLED`, `ORACLE_UNAVAILABLE`, `ORACLE_QUERY_FAILED` or `ORACLE_TIMEOUT`, THE Sync_Monitor_Screen SHALL display a distinct localized message for that code and a retry control.

### Requirement 8: Deployment and Test Integration

**User Story:** As a developer, I want the monitor wired into the existing deployment and test setup, so that it works after `deploy.ps1` and stays verified.

#### Acceptance Criteria

1. WHERE Oracle_Sync_Enabled is true, THE deployment scripts SHALL grant the Admin_Lambda read access to the Oracle wallet bucket and the Oracle secrets, and SHALL set the Oracle environment variables that the shared connection manager requires.
2. WHERE Oracle_Sync_Enabled is true, THE deployment scripts SHALL package the `oracledb` dependency with the Admin_Lambda and SHALL set its timeout to a value that accommodates a cold Oracle connection and the 20-second query limit within the API Gateway 29-second limit.
3. WHERE Oracle_Sync_Enabled is false, THE deployment scripts SHALL deploy the Admin_Lambda without Oracle settings and the existing admin routes SHALL continue to work unchanged.
4. THE Admin_Lambda test suite SHALL cover each monitor endpoint using the in-memory Oracle double in `tests/helpers/fakeOracle.js` or an equivalent injected connection.
5. THE Flutter_Client test suite SHALL cover the Sync_Monitor_Screen loading, populated table, empty and error states.
6. THE `api_gateway/validate-api.js` check SHALL pass with the three new routes included.
