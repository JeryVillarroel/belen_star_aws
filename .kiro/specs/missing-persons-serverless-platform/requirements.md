# Requirements Document

## Introduction

This document specifies the backend and deployment of a serverless AWS platform for registering, tracking, and disseminating missing person cases. A responsive Flutter web client consumes the platform through Amazon API Gateway (REST). The backend runs on AWS Lambda (Node.js), stores data in Amazon DynamoDB and media in Amazon S3, authenticates users with Amazon Cognito, validates faces with Amazon Rekognition, sends WhatsApp messages only through Kapso, and publishes to Facebook and TikTok through their official APIs. The platform uses no message queues (Amazon SQS is excluded); asynchronous work is done with direct asynchronous Lambda invocation.

The workspace already contains an initial skeleton (`api_gateway/routes.json`, `build-openapi.js`, `validate-api.js`, `cognito/*.json`, `database/*.table.json`, `install/*.ps1`, and the Lambdas `auth_trigger`, `cases`, `notifier`, `poster`, `publisher`, `sightings`, `shared`). These requirements reflect that skeleton. Existing identifiers are kept: statuses `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, `CERRADO`; Cognito groups `Administrador`, `Policia`, `Denunciante`, `Reportador`; police report states `NO_REPORTADO`, `EN_TRAMITE`, `REGISTRADO`.

The platform also covers user onboarding and administration. Sign-up and login use Amazon Cognito, and sign-up stores a User_Profile in a DynamoDB users table. Cognito does not send or require any SMS phone-number verification. Ownership and WhatsApp validity of the user's phone are verified only through Kapso with a one-time code sent by WhatsApp. Administrators can disable and enable users and view per-user and global transaction statistics. Statistics come from activity events written directly by the Lambdas to a DynamoDB activity table, without queues. Every user of every profile must verify the WhatsApp phone through Kapso as part of registration, and each verified phone belongs to exactly one user: the uniqueness is enforced by an atomic conditional write on a phone-claim item. Until the phone is verified, a user can call only the onboarding routes. After registration, a new one-time WhatsApp code is required only when a Complainant registers a new Case; the confirmed code yields a short-lived, single-use Case_Token that `POST /cases` consumes. The new Lambdas `users` and `admin`, and the new tables `{prefix}-users`, `{prefix}-verifications`, `{prefix}-activity`, and `{prefix}-phone-claims`, are additions to the skeleton.

## Glossary

- **Platform**: The complete serverless backend and deployment assets described in this document.
- **API_Gateway**: The Amazon API Gateway REST API that exposes every Platform capability, defined from `api_gateway/routes.json`.
- **Cases_Service**: The Lambda function in `lambdas/cases` that manages case registration, listing, status, history, media, and the public portal listing.
- **Sightings_Service**: The Lambda function in `lambdas/sightings` that registers sighting reports and runs facial validation.
- **Notifier_Service**: The Lambda function in `lambdas/notifier` that sends emails and WhatsApp messages.
- **Publisher_Service**: The Lambda function in `lambdas/publisher` that publishes cases to Facebook, WhatsApp, and TikTok.
- **Poster_Service**: The Lambda function in `lambdas/poster` that generates the summary image with QR code.
- **Auth_Trigger**: The Lambda function in `lambdas/auth_trigger` invoked by Cognito triggers.
- **Shared_Library**: The common modules in `lambdas/shared` (auth, db, http, invoke, kapso, media, validate).
- **Case**: A DynamoDB entity identified by a unique `caseId` representing one missing person.
- **Case_History**: The ordered list of events (creation, status changes) stored per Case in the history table.
- **Sighting**: A citizen report of a possible identification of the person in a Case.
- **Match_Score**: The highest Amazon Rekognition face similarity percentage computed for a Sighting.
- **Match_Threshold**: The configurable percentage (default 80) at or above which a Sighting is marked as a likely match.
- **Complainant_Contact**: The phone number (E.164) and email address of the person who registered the Case.
- **Administrator**: A user in the Cognito group `Administrador`.
- **Police_User**: A user in the Cognito group `Policia`.
- **Complainant**: A user in the Cognito group `Denunciante`.
- **Reporter**: A user in the Cognito group `Reportador`. A user may belong to both `Denunciante` and `Reportador`.
- **Staff_User**: An Administrator or a Police_User. Staff_Users access the Portal and the API to consult and capture information and to change Case status, but cannot create Cases, cannot modify Case data, cannot publish a Case, and cannot retry a failed publication.
- **Case_Owner**: The Complainant whose user identifier equals the `ownerSub` of a Case. Only the Case_Owner can modify Case data, publish the Case to the Publish_Channels, and retry a failed Publish_Channel.
- **Case_Data**: The fields supplied at Case registration under Requirement 1 criteria 2 to 6. Case_Data excludes `caseId`, `ownerSub`, status, creation timestamp, media keys, face identifier, and Publish_Results.
- **Publish_Channel**: One of the three publishing destinations `facebook`, `whatsapp`, or `tiktok`.
- **Publish_Result**: The per-channel record stored on a Case, containing the channel name, a status of `success`, `failed`, or `not_configured`, a reason (required for `failed` and `not_configured`), an attempt timestamp in UTC ISO 8601 format, and, for a `failed` result, a failing step identifier (for example `poster_generation_failed`, `facebook_publish_failed`) and a human-readable error message.
- **Kapso**: The external service used exclusively for sending WhatsApp messages. The Platform sends only plain text messages (message type `text`) and uses no WhatsApp message templates.
- **Kapso_Mode**: The deployment setting `KapsoMode` with the value `sandbox` (default; Kapso sandbox numbers) or `production` (a Meta production WhatsApp account).
- **Poster**: The generated PNG image summarizing a Case and containing a QR code.
- **QR_Payload**: The structured JSON data encoded in the Poster QR code (version, caseId, name, age, status, last-seen time, coordinates, portal URL, public contact).
- **Portal**: The public web view that shows active Cases rotating by proximity to a reference location.
- **Deployment_Scripts**: The PowerShell scripts in `install/` (`deploy.ps1`, `destroy.ps1`, `validate.ps1`) that use the AWS CLI.
- **API_Validator**: The validation routine (`api_gateway/validate-api.js` and `install/validate.ps1`) that checks REST responses.
- **Media_Bucket**: The private, encrypted Amazon S3 bucket that stores photos, videos, and Posters.
- **User_Pool**: The Amazon Cognito User Pool defined in `cognito/user-pool.json`.
- **Users_Service**: The Lambda function in `lambdas/users` that serves the `/users/me` routes, the WhatsApp verification routes, and the case verification routes (`POST /cases/verification/request` and `POST /cases/verification/confirm`).
- **Onboarding_Routes**: The four routes `GET /users/me`, `PUT /users/me`, `POST /users/me/whatsapp/code`, and `POST /users/me/whatsapp/verify`, which an authenticated, enabled user may call while `whatsappVerified` is false.
- **Phone_Claims_Table**: The DynamoDB table `{prefix}-phone-claims` with partition key `phone` (E.164), which holds at most one Phone_Claim per phone.
- **Phone_Claim**: The Phone_Claims_Table item `{phone, userSub, claimedAt}` created by a conditional write when a user verifies a phone through WhatsApp. A Phone_Claim gives that user exclusive use of the phone. A disabled user keeps the Phone_Claim.
- **Case_Token**: A single-use token of 32 random bytes encoded as 43 base64url characters, issued after a user confirms a Verification_Code with purpose `CASE_CREATION`. A Case_Token is valid for 10 minutes after issuance and is bound to one `userSub` and one phone.
- **Admin_Service**: The Lambda function in `lambdas/admin` that serves the `/admin/*` routes.
- **Users_Table**: The DynamoDB table `{prefix}-users` that stores one User_Profile per user, keyed by `userSub`.
- **User_Profile**: The Users_Table item of one user, with `userSub` (the Cognito `sub`), `fullName`, `email`, `phone` (E.164), `country`, optional `document`, `profile` (`Administrador`, `Policia`, `Denunciante`, or `Reportador`), `status` (`ENABLED` or `DISABLED`), `whatsappVerified` (boolean), optional `whatsappVerifiedAt`, `createdAt`, `updatedAt`, and optional `lastLoginAt`. All timestamps are UTC ISO 8601.
- **Verification_Code**: A 6-digit one-time numeric code sent by WhatsApp through Kapso, with a purpose of `WHATSAPP_VERIFY` (prove ownership of the phone number during onboarding) or `CASE_CREATION` (authorize one Case registration).
- **Verifications_Table**: The DynamoDB table `{prefix}-verifications` with partition key `userSub` and sort key `purpose`. Each item stores the hashed Verification_Code, the phone it was sent to, the expiry, the failed-attempt counter, the resend counters, and, for purpose `CASE_CREATION`, the hashed Case_Token with its expiry and used-timestamp.
- **Activity_Event**: An immutable item in the Activity_Table that records one transaction (`CASE_CREATED`, `STATUS_CHANGED`, `PUBLISH_ATTEMPT`, `SIGHTING_REPORTED`, `NOTIFICATION_SENT`, `POSTER_GENERATED`) or one administrative audit action (`ADMIN_USER_STATUS_CHANGED`).
- **Activity_Table**: The DynamoDB table `{prefix}-activity` that stores Activity_Events.
- **Statistics_Range**: The period defined by the `from` and `to` query parameters (dates in `YYYY-MM-DD` format, UTC, both inclusive).

## Requirements

### Requirement 1: Case Registration

**User Story:** As a Complainant, I want to register a missing person with a full profile, so that the case is stored and can be tracked.

#### Acceptance Criteria

1. WHEN an authenticated Complainant submits a valid case and a valid Case_Token (Requirement 22) to `POST /cases`, THE Cases_Service SHALL store the Case in DynamoDB with a generated unique `caseId`, status `ACTIVO`, the creator `ownerSub`, and a creation timestamp in UTC ISO 8601 format, and SHALL return HTTP 201 with the stored Case within 3 seconds.
2. THE Cases_Service SHALL accept identification data consisting of full name (1 to 200 characters), nicknames (0 to 10 entries, each 1 to 100 characters), age, birth date, gender, nationality (1 to 100 characters), and languages (0 to 10 entries, each 1 to 50 characters).
3. THE Cases_Service SHALL accept physical traits consisting of height in centimeters (integer from 20 to 260), build, hair, facial features, skin tone, and distinguishing marks (scars, moles, tattoos, glasses), where each text field is 0 to 500 characters.
4. THE Cases_Service SHALL accept disappearance context consisting of last-seen date and time, latitude, longitude, textual address (1 to 500 characters), clothing (1 to 1000 characters), and circumstances (0 to 2000 characters).
5. THE Cases_Service SHALL accept medical and vulnerability data consisting of urgent-medication flag (boolean), medication details (0 to 1000 characters), physical disabilities (0 to 1000 characters), cognitive conditions (0 to 1000 characters), and notes (0 to 2000 characters).
6. THE Cases_Service SHALL accept legal and contact data consisting of police report status, official case number (0 to 50 characters), and Complainant_Contact with the complainant full name (1 to 200 characters), phone, and email.
7. IF the submitted case omits the full name, age, gender, last-seen time, location, clothing, or Complainant_Contact, or any submitted field exceeds its maximum length, THEN THE Cases_Service SHALL return HTTP 400 with an error response listing every failed validation by field name, and SHALL NOT store the Case.
8. IF the submitted age is not an integer between 0 and 120, THEN THE Cases_Service SHALL return HTTP 400 with an error response identifying the age field, and SHALL NOT store the Case.
9. IF the submitted latitude is not a number from -90 to 90 or the longitude is not a number from -180 to 180, THEN THE Cases_Service SHALL return HTTP 400 with an error response identifying the invalid field, and SHALL NOT store the Case.
10. IF the submitted last-seen time is not a valid date and time or is more than 5 minutes after the current server time, THEN THE Cases_Service SHALL return HTTP 400 with an error response identifying the last-seen time field, and SHALL NOT store the Case.
11. IF the submitted complainant phone is not in E.164 format (a "+" followed by 8 to 15 digits, first digit 1 to 9) or the complainant email is not a valid address of at most 254 characters, THEN THE Cases_Service SHALL return HTTP 400 with an error response identifying the invalid field, and SHALL NOT store the Case.
12. IF the submitted police report status is not one of `NO_REPORTADO`, `EN_TRAMITE`, or `REGISTRADO`, THEN THE Cases_Service SHALL return HTTP 400 with an error response identifying the police report status field, and SHALL NOT store the Case.
13. WHEN a Case is created, THE Cases_Service SHALL set the WhatsApp-verified flag of the Complainant to true only if the Case_Token validated for the creation is bound to the creator's verified phone and the Complainant_Contact phone equals that phone, and SHALL set the flag to false in every other situation, regardless of any value submitted by the caller.
14. IF a caller other than a Staff_User or the Users_Service verification flows (Requirements 20 and 22) attempts to change the WhatsApp-verified flag, THEN THE Cases_Service SHALL return HTTP 403 and SHALL leave the flag unchanged.
15. WHEN a Case is created, THE Cases_Service SHALL write a `CREATED` entry to the Case_History and SHALL invoke the Notifier_Service asynchronously.
16. IF writing the `CREATED` entry to the Case_History or invoking the Notifier_Service fails after the Case is stored, THEN THE Cases_Service SHALL still return HTTP 201 with the stored Case, SHALL retain the stored Case, SHALL log the failure, and SHALL NOT retry the failed history write or notification.
17. WHERE automatic publishing is enabled in the deployment configuration, THE Cases_Service SHALL invoke the Publisher_Service asynchronously on behalf of the Case_Owner when a Case is created, requesting publication to Facebook, WhatsApp, and TikTok.
18. IF a user who is not a Complainant (including a Police_User, an Administrator, or a Reporter who is not also a Complainant) submits `POST /cases`, THEN THE Cases_Service SHALL return HTTP 403 and SHALL NOT store the Case, write a Case_History entry, or invoke the Notifier_Service or the Publisher_Service.
19. WHEN the automatic publishing invoked under criterion 17 completes, THE Publisher_Service SHALL record the per-channel publish result on the Case as defined in Requirement 6.
20. IF a Complainant whose User_Profile has `whatsappVerified` not equal to true, or has no User_Profile, submits `POST /cases`, THEN THE Shared_Library SHALL reject the request under Requirement 10 criterion 18 with HTTP 403 and the error code `WHATSAPP_NOT_VERIFIED`, and THE Cases_Service SHALL NOT store the Case, write a Case_History entry, or invoke the Notifier_Service or the Publisher_Service.
21. WHEN a request to `POST /cases` fails more than one check, THE Cases_Service SHALL return the response of the first failed check in this order: (1) HTTP 401 for a missing identity, (2) HTTP 403 `USER_DISABLED` for a disabled user (Requirement 21), (3) HTTP 403 `WHATSAPP_NOT_VERIFIED`, (4) HTTP 403 for a caller who is not a Complainant, (5) HTTP 403 `CASE_TOKEN_REQUIRED` when the `caseToken` field is missing, (6) HTTP 403 `CASE_TOKEN_INVALID` when the Case_Token fails the checks of Requirement 22 criterion 12, (7) HTTP 400 for an invalid payload.
22. THE Cases_Service SHALL require a Case_Token only for `POST /cases` and SHALL NOT require a Case_Token for status changes, Case data updates, media upload and confirmation, publishing, publish retries, Poster requests, Sightings, or any other action.
23. THE Cases_Service SHALL NOT store the `caseToken` field in the Case and SHALL NOT include it in any response, Case_History entry, or log entry.

### Requirement 2: Case Media Storage

**User Story:** As a Complainant, I want to upload a main photo and secondary media for my case, so that the person can be identified.

#### Acceptance Criteria

1. WHEN an authorized user requests `POST /cases/{caseId}/media-upload-url` for an existing Case with a declared content type of JPEG or PNG and a declared size of 1 byte to 10 MB (10,485,760 bytes), THE Cases_Service SHALL return a presigned S3 upload URL that expires 300 seconds after issuance and whose key is scoped to that Case upload prefix.
2. WHEN an authorized user confirms uploaded media with `POST /cases/{caseId}/media`, THE Cases_Service SHALL record on the Case one main photo key, or 1 to 10 secondary media keys, and SHALL return a success response containing the recorded keys.
3. WHEN a main photo is confirmed, THE Cases_Service SHALL index the face in the Amazon Rekognition collection configured for the Platform within 10 seconds and SHALL record the resulting face identifier on the Case.
4. IF a confirmed media key does not belong to the Case upload prefix, THEN THE Cases_Service SHALL return HTTP 400 and SHALL leave the Case's recorded media unchanged.
5. THE Media_Bucket SHALL block all public access and SHALL encrypt all stored objects at rest.
6. IF a user who is neither the Case owner nor a Staff_User requests an upload URL for a Case, THEN THE Cases_Service SHALL return HTTP 403 and SHALL NOT issue a presigned URL.
7. IF the requested Case does not exist or the confirmed key refers to an object that is not present in the Media_Bucket, THEN THE Cases_Service SHALL return HTTP 404 and SHALL leave the Case's recorded media unchanged.
8. IF Amazon Rekognition detects no face or does not complete indexing of the main photo within 10 seconds (including when a face identifier is produced after that time), THEN THE Cases_Service SHALL return an error response indicating the indexing failure and SHALL NOT record the main photo key or the face identifier on the Case.

### Requirement 3: Case Query and Tracking

**User Story:** As a Complainant, I want to query the current status and history of my cases, so that I can follow their progress.

#### Acceptance Criteria

1. WHEN an authenticated user requests `GET /cases/{caseId}` for an existing Case that the user is authorized to view, THE Cases_Service SHALL return HTTP 200 with the Case as a single DynamoDB entity.
2. WHEN a Staff_User requests `GET /cases`, THE Cases_Service SHALL return HTTP 200 with Cases from all owners, ordered by creation time with the newest first, and limited to Cases whose status equals the `status` query parameter when that parameter is provided.
3. WHEN a Complainant requests `GET /cases`, THE Cases_Service SHALL return HTTP 200 with only Cases whose `ownerSub` equals the caller identity, ordered by creation time with the newest first, and limited to Cases whose status equals the `status` query parameter when that parameter is provided.
4. WHEN a Staff_User, or the Complainant who owns the Case, requests `GET /cases/{caseId}/history` for an existing Case, THE Cases_Service SHALL return HTTP 200 with the Case_History entries in ascending timestamp order. Each entry SHALL contain event type, previous status, new status, note, author, and timestamp. If a Case has no history entries, THE Cases_Service SHALL return an empty list.
5. WHEN a request to `GET /cases` includes the `limit` query parameter with an integer value from 1 to 100 inclusive, THE Cases_Service SHALL return at most that number of Cases. WHEN the request omits `limit`, THE Cases_Service SHALL return at most 50 Cases.
6. IF the `limit` query parameter is not an integer, or is less than 1 or greater than 100, THEN THE Cases_Service SHALL return HTTP 400 and SHALL NOT return any Cases.
7. IF the requested `caseId` does not exist for `GET /cases/{caseId}` or `GET /cases/{caseId}/history`, THEN THE Cases_Service SHALL return HTTP 404.
8. IF a Complainant requests `GET /cases/{caseId}` or `GET /cases/{caseId}/history` for a Case whose `ownerSub` differs from the caller identity, THEN THE Cases_Service SHALL return HTTP 403 and SHALL NOT disclose any Case data.
9. IF the `status` query parameter of `GET /cases` is not one of the valid Case statuses defined in the Introduction, THEN THE Cases_Service SHALL return HTTP 400 and SHALL NOT return any Cases.
10. IF a request to any endpoint in this requirement has no valid authenticated identity, THEN THE Cases_Service SHALL return HTTP 401 and SHALL NOT return any Case data.

### Requirement 4: Case Status Updates

**User Story:** As a Police_User or the Complainant who owns a case, I want to change the status of the case, so that all parties see its current state.

#### Acceptance Criteria

1. WHEN an authorized user (a Staff_User or the Case_Owner) submits `PUT /cases/{caseId}/status` with status `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, or `CERRADO` and an optional note of 0 to 1000 characters, THE Cases_Service SHALL update the Case status to the submitted value and SHALL return HTTP 200 with the updated Case.
2. WHEN the status of a Case changes, THE Cases_Service SHALL write exactly one `STATUS_CHANGED` entry to the Case_History containing the previous status, the new status, the note (empty if none was submitted), the author identity, and the timestamp of the change.
3. WHEN the status of a Case changes, THE Cases_Service SHALL invoke the Notifier_Service asynchronously and SHALL return the HTTP 200 response without waiting for the Notifier_Service to finish.
4. IF the Notifier_Service invocation fails, THEN THE Cases_Service SHALL retain the new Case status and the `STATUS_CHANGED` Case_History entry and SHALL still return HTTP 200.
5. IF the submitted status is missing or is not one of `ACTIVO`, `EN_INVESTIGACION`, `ENCONTRADO`, or `CERRADO` (case-sensitive match), THEN THE Cases_Service SHALL return HTTP 400 with an error indicating the status is invalid, and SHALL leave the Case status and Case_History unchanged.
6. IF the submitted note exceeds 1000 characters, THEN THE Cases_Service SHALL return HTTP 400 with an error indicating the note is too long, and SHALL leave the Case status and Case_History unchanged.
7. IF a Reporter who is neither a Staff_User nor the Case_Owner requests a status change, THEN THE Cases_Service SHALL return HTTP 403 and SHALL leave the Case status and Case_History unchanged.
8. IF no Case exists for the submitted `caseId`, THEN THE Cases_Service SHALL return HTTP 404 and SHALL NOT write a Case_History entry or invoke the Notifier_Service.
9. IF the submitted status equals the current Case status, THEN THE Cases_Service SHALL return HTTP 200 with the unchanged Case and SHALL NOT write a Case_History entry or invoke the Notifier_Service.
10. IF a Complainant who is not the Case_Owner and is not a Staff_User requests a status change, THEN THE Cases_Service SHALL return HTTP 403 and SHALL leave the Case status and Case_History unchanged.
11. WHEN a Police_User submits a valid status change for any existing Case, THE Cases_Service SHALL apply the change regardless of the Case owner.
12. WHEN an Administrator submits a valid status change for any existing Case, THE Cases_Service SHALL apply the change regardless of the Case owner.
13. THE Cases_Service SHALL allow a status change only to the Case_Owner, Police_Users, and Administrators, and SHALL return HTTP 403 to every other caller, including a Reporter and a Complainant who is not the Case_Owner.

### Requirement 5: Automated Notifications

**User Story:** As a Complainant, I want to receive emails and WhatsApp messages about my case, so that I am informed without checking the portal.

#### Acceptance Criteria

1. WHEN the Notifier_Service receives a `CASE_CREATED` event, THE Notifier_Service SHALL send one confirmation email and one confirmation WhatsApp message to the Complainant_Contact of the Case, each containing the Case identifier, within 60 seconds of receiving the event.
2. WHEN the Notifier_Service receives a `STATUS_CHANGED` event, THE Notifier_Service SHALL send one email and one WhatsApp message to the Complainant_Contact of the Case, each containing the Case identifier, the new status label and the note (maximum 1000 characters), within 60 seconds of receiving the event.
3. THE Notifier_Service SHALL send every WhatsApp message through Kapso.
4. THE Notifier_Service SHALL send every email through Amazon SES using a verified sender address.
5. IF sending through one channel fails, THEN THE Notifier_Service SHALL log the error, including the Case identifier, the channel name and the failure reason, and SHALL still attempt the other channel.
6. THE Notifier_Service SHALL be invoked through asynchronous Lambda invocation and THE Platform SHALL use no message queue service.
7. IF the Complainant_Contact of the Case has no email address or no WhatsApp number, THEN THE Notifier_Service SHALL skip the channel with the missing value, log the skip with the Case identifier and the channel name, and still attempt the other channel.
8. IF the Notifier_Service receives an event whose type is not `CASE_CREATED`, `STATUS_CHANGED`, or `SIGHTING_REPORTED`, or whose Case cannot be found, THEN THE Notifier_Service SHALL send no message, log the event type and the Case identifier, and complete without changing any stored Case data.

### Requirement 6: Multichannel Publishing

**User Story:** As a Complainant who owns a case, I want to publish my case to the social networks and messaging channels of the Portal and to manually retry each channel that failed, so that the case reaches as many people as possible.

#### Acceptance Criteria

1. WHEN the Case_Owner submits `POST /cases/{caseId}/publish` with a list of 1 to 3 requested channels chosen from Facebook, WhatsApp, and TikTok, THE Publisher_Service SHALL generate the Poster and SHALL publish it with a descriptive text to each requested channel.
2. THE Publisher_Service SHALL publish to a Facebook Page using the official Facebook Graph API.
3. THE Publisher_Service SHALL publish to WhatsApp groups, channels, or broadcast destinations only through Kapso, using the destinations configured in the deployment configuration.
4. THE Publisher_Service SHALL publish to TikTok using the official TikTok Content Posting API.
5. WHEN the Publisher_Service finishes processing all requested channels, THE Publisher_Service SHALL return one result entry per requested channel, each stating the channel name and a status of `success`, `failed`, or `not_configured`. Each `failed` entry SHALL include a failure reason.
6. IF publishing to one channel fails or does not complete within 30 seconds, THEN THE Publisher_Service SHALL mark that channel as `failed` with a failure reason, SHALL continue with the remaining channels, and SHALL leave the results of the other channels unchanged.
7. IF the credentials of a requested channel are not configured, THEN THE Publisher_Service SHALL report that channel as `not_configured`, SHALL NOT attempt to publish to it, and SHALL continue with the remaining channels.
8. IF a caller who is not the Case_Owner (including an Administrator, a Police_User, a Reporter, and a Complainant who is not the Case_Owner) submits a request to `POST /cases/{caseId}/publish`, THEN THE Publisher_Service SHALL return HTTP 403 and SHALL NOT generate the Poster or publish to any channel.
9. IF the Case status is `ENCONTRADO` or `CERRADO`, THEN THE Publisher_Service SHALL reject the publish request with HTTP 409 and SHALL NOT generate the Poster or publish to any channel.
10. IF the publish request contains an empty channel list, a channel other than Facebook, WhatsApp, or TikTok, or a `caseId` that does not exist, THEN THE Publisher_Service SHALL reject the request with an error indicating the invalid input (HTTP 400 for the channel list, HTTP 404 for the unknown case) and SHALL NOT publish to any channel.
11. WHEN the Publisher_Service finishes processing the requested channels of an automatic publication (Requirement 1, criterion 17) or of a Case_Owner publish request, THE Publisher_Service SHALL store on the Case one Publish_Result per processed channel, overwriting the previous Publish_Result of that channel and leaving the Publish_Results of unprocessed channels unchanged.
12. WHEN the Case_Owner submits `POST /cases/{caseId}/publish/{channel}/retry` where `{channel}` is `facebook`, `whatsapp`, or `tiktok` and the stored Publish_Result of that channel has status `failed`, THE Publisher_Service SHALL generate the Poster, SHALL attempt publication to that single channel only, and SHALL return HTTP 200 with the new Publish_Result of that channel.
13. WHEN a retry completes, THE Publisher_Service SHALL replace only the Publish_Result of the retried channel on the Case with the new result (`success`, `failed` with a failure reason, or `not_configured` with a reason) and a new timestamp, and SHALL leave the Publish_Results of all other channels unchanged.
14. THE Publisher_Service SHALL retry a failed channel only in response to a retry request and SHALL perform no automatic retry of any failed publication.
15. IF the caller of a retry request is not the Case_Owner (including an Administrator, a Police_User, a Reporter, and a Complainant who is not the Case_Owner), THEN THE Publisher_Service SHALL return HTTP 403 and SHALL NOT generate the Poster, publish to any channel, or change any Publish_Result.
16. IF the Case status is `ENCONTRADO` or `CERRADO` when a retry request is received, THEN THE Publisher_Service SHALL return HTTP 409 and SHALL NOT generate the Poster, publish to any channel, or change any Publish_Result.
17. IF `{channel}` in a retry request is not `facebook`, `whatsapp`, or `tiktok`, or the stored Publish_Result of that channel is not `failed` (including `success`, `not_configured`, or no stored result), THEN THE Publisher_Service SHALL return HTTP 400 with an error identifying the channel and its current state, and SHALL NOT generate the Poster, publish to any channel, or change any Publish_Result.
18. IF the `caseId` of a retry request does not exist, THEN THE Publisher_Service SHALL return HTTP 404 and SHALL NOT publish to any channel.
19. IF a retry attempt fails or does not complete within 30 seconds, THEN THE Publisher_Service SHALL store a `failed` Publish_Result with a failure reason and a new timestamp for that channel, SHALL return HTTP 200 with that result, and SHALL keep the channel available for further manual retries.
20. WHEN a Case_Owner requests `GET /cases/{caseId}`, THE Cases_Service SHALL include the Publish_Results of the Case in the response so that the client can offer a retry option for each channel with status `failed`.
21. WHEN the Publisher_Service receives a retry request that fails more than one check, THE Publisher_Service SHALL evaluate the checks in this order and return the response of the first failed check: (1) HTTP 404 for an unknown `caseId`, (2) HTTP 403 for a caller who is not the Case_Owner, (3) HTTP 409 for a Case with status `ENCONTRADO` or `CERRADO`, (4) HTTP 400 for an invalid channel or a stored Publish_Result that is not `failed`.
22. THE Publisher_Service SHALL accept `POST /cases/{caseId}/publish` and `POST /cases/{caseId}/publish/{channel}/retry` only from the Case_Owner, and the retry route SHALL be limited to channels whose stored Publish_Result is `failed`.
23. IF Poster generation fails during a retry, THEN THE Publisher_Service SHALL NOT attempt publication to the channel, SHALL store a `failed` Publish_Result for that channel with the failing step identifier `poster_generation_failed`, a human-readable error message, and a new timestamp, and SHALL return HTTP 200 with that Publish_Result so that the client can display the error to the user.
24. THE Publisher_Service SHALL NOT regenerate a failed Poster automatically, and the Case_Owner SHALL be able to submit the retry request again for the same channel after regenerating the Poster manually under Requirement 11 criterion 12.

### Requirement 7: Public Portal Listing

**User Story:** As a citizen, I want to see active missing person cases near a location in a rotating view, so that I can help locate them.

#### Acceptance Criteria

1. WHEN an unauthenticated client requests `GET /public/cases` with valid parameters, THE Cases_Service SHALL return only Cases with status `ACTIVO` or `EN_INVESTIGACION` and SHALL return an empty list with HTTP 200 if no Cases match.
2. WHEN the request includes both `lat` and `lon` query parameters, THE Cases_Service SHALL order the Cases by ascending distance in kilometers from that reference location, SHALL include the distance in kilometers rounded to 1 decimal place in each item, and SHALL order Cases with equal distance by creation time, newest first.
3. WHEN the request omits both `lat` and `lon`, THE Cases_Service SHALL order the Cases by creation time, newest first, and SHALL omit the distance from each item.
4. WHEN the request includes the `limit` parameter, THE Cases_Service SHALL return at most `limit` items, where `limit` is an integer from 1 to 50, and SHALL return at most 20 items if `limit` is omitted.
5. THE Cases_Service SHALL exclude Complainant_Contact data, medical notes, and the official case number from each public item.
6. THE Cases_Service SHALL include in each public item a presigned URL for the main photo that remains valid for 15 minutes from the time of the response, or SHALL set the photo URL to null if the Case has no main photo.
7. IF `lat` is outside -90 to 90 or `lon` is outside -180 to 180, or either is not a number, THEN THE Cases_Service SHALL return HTTP 400 with an error indicating the invalid parameter and SHALL NOT return any Cases.
8. IF only one of `lat` or `lon` is provided, THEN THE Cases_Service SHALL return HTTP 400 with an error indicating that both parameters are required together.
9. IF `limit` is not an integer from 1 to 50, THEN THE Cases_Service SHALL return HTTP 400 with an error indicating the invalid `limit` value.
10. THE API_Gateway SHALL expose `GET /public/cases` without requiring authentication.

### Requirement 8: Sighting Reports

**User Story:** As a Reporter, I want to report a possible sighting with photos or videos and an exact location, so that the complainant and police can act on it.

#### Acceptance Criteria

1. WHEN an authenticated user requests `POST /sightings/media-upload-url`, THE Sightings_Service SHALL return a presigned S3 upload URL that expires 900 seconds after issuance and whose object key is under the prefix `sightings/pending/{userSub}/`.
2. WHEN an authenticated user submits a valid sighting to `POST /cases/{caseId}/sightings`, THE Sightings_Service SHALL store the Sighting with a unique `sightingId`, the reporter identity, and a creation timestamp, and SHALL return HTTP 201 with the stored `sightingId` in the response body.
3. THE Sightings_Service SHALL require each Sighting to include, and SHALL accept only valid values for, a latitude from -90 to 90 inclusive, a longitude from -180 to 180 inclusive, an optional address of up to 300 characters, an open description of 5 to 3000 characters, an optional sighting time that is a valid date-time not later than the submission time, a reporter email of up to 254 characters, a reporter phone, and between 1 and 10 media keys, together with an optional reporter name of up to 100 characters.
4. IF the sighting latitude or longitude is outside its range, or the reporter email or phone is not a valid format, or the description length is outside 5 to 3000 characters, or a required field is missing, or the sighting time is invalid, or the number of media keys is outside 1 to 10, THEN THE Sightings_Service SHALL return HTTP 400 with an error response identifying the invalid field, and SHALL NOT store the Sighting.
5. IF a media key does not start with `sightings/pending/{userSub}/` or contains `..`, THEN THE Sightings_Service SHALL return HTTP 400 with an error response identifying the invalid media key, and SHALL NOT store the Sighting.
6. IF the target Case does not exist, THEN THE Sightings_Service SHALL return HTTP 404 and SHALL NOT store the Sighting.
7. WHEN a Staff_User or the Case owner requests `GET /cases/{caseId}/sightings`, THE Sightings_Service SHALL return the Sightings of the Case ordered by creation timestamp descending, each with presigned media URLs that expire 900 seconds after issuance, and SHALL return an empty list when the Case has no Sightings.
8. IF a user who is neither the Case owner nor a Staff_User requests the Sighting list of a Case, THEN THE Sightings_Service SHALL return HTTP 403 and SHALL NOT return any Sighting data.
9. IF a request to any Sightings_Service endpoint in this requirement has no valid authentication, THEN THE Sightings_Service SHALL return HTTP 401 and SHALL NOT store or return any Sighting data.

### Requirement 9: AI Facial Validation

**User Story:** As a Police_User or Complainant, I want each sighting to be compared automatically against the case photo, so that likely matches are prioritized.

#### Acceptance Criteria

1. WHEN a Sighting is received, THE Sightings_Service SHALL compare each submitted image with the main photo of the Case using Amazon Rekognition and SHALL compute the Match_Score as the highest similarity found across all submitted images, expressed as a percentage from 0 to 100 rounded to 2 decimal places.
2. WHEN the comparison of all media items of a Sighting completes, THE Sightings_Service SHALL store on the Sighting the Match_Score, the per-media analysis details (media identifier, status, and similarity for each item), and the Match_Threshold value in effect at the time of the comparison.
3. WHEN the Match_Score is greater than or equal to the Match_Threshold, THE Sightings_Service SHALL mark the Sighting as a likely match.
4. IF the Match_Score is lower than the Match_Threshold, THEN THE Sightings_Service SHALL mark the Sighting as not a likely match.
5. THE Platform SHALL read the Match_Threshold from the deployment configuration as a number from 0 to 100, SHALL use the configured value unchanged as the effective Match_Threshold, and SHALL assume the configured value was validated at deployment.
6. IF no Match_Threshold is configured, THEN THE Platform SHALL use the default value of 80.
7. WHEN a media item is a video, THE Sightings_Service SHALL record the status `VIDEO_PENDIENTE_REVISION_MANUAL` for that item without computing a similarity, and SHALL exclude that item from the Match_Score calculation.
8. IF an image contains no detectable face, THEN THE Sightings_Service SHALL record the status `SIN_ROSTRO_DETECTADO` with similarity 0 for that image.
9. IF the Case has no main photo, THEN THE Sightings_Service SHALL record the status `CASO_SIN_FOTO_PRINCIPAL` for every media item, SHALL store the Sighting with a null Match_Score, and SHALL NOT mark the Sighting as a likely match.
10. IF Amazon Rekognition returns an error for one image, THEN THE Sightings_Service SHALL record the status `ERROR_ANALISIS` for that image, SHALL exclude that image from the Match_Score calculation, and SHALL continue analyzing the remaining media.
11. WHEN a Sighting is stored, THE Sightings_Service SHALL invoke the Notifier_Service asynchronously with a `SIGHTING_REPORTED` event.
12. IF the asynchronous invocation of the Notifier_Service fails, THEN THE Sightings_Service SHALL keep the stored Sighting unchanged and SHALL still return a successful response to the caller.
13. WHEN the Notifier_Service receives a `SIGHTING_REPORTED` event, THE Notifier_Service SHALL send one email and one WhatsApp message through Kapso to the Complainant_Contact and to each configured police email and phone, each including the Match_Score (or an indication that it is not available when null), the likely-match indicator, the location, and the description.
14. IF Kapso fails to deliver a message to a recipient, THEN THE Notifier_Service SHALL continue sending to the remaining recipients.

### Requirement 10: User Profiles and Authorization

**User Story:** As an Administrator, I want users organized in four profiles with distinct permissions, so that each person can do only what the role allows.

#### Acceptance Criteria

1. THE Platform SHALL define one Cognito User Pool, one app client, and exactly four groups named `Administrador`, `Policia`, `Denunciante`, and `Reportador` from the files in `cognito/`.
2. THE API_Gateway SHALL protect every route marked `auth: true` in `api_gateway/routes.json` with a Cognito User Pool authorizer, and SHALL leave every route not marked `auth: true` accessible without a token.
3. IF a request to a protected route carries a missing, malformed, expired, or invalidly signed token, THEN THE API_Gateway SHALL reject the request with HTTP 401 without invoking the target Lambda function.
4. WHEN a request passes the Cognito authorizer, THE Shared_Library SHALL read the caller's user identifier and group list from the claims injected by the authorizer and SHALL make both available to the handler.
5. WHEN a new user completes sign-up with a profile of `Denunciante` or `Reportador`, THE Auth_Trigger SHALL assign the user to the group matching the selected profile.
6. IF a sign-up selects no profile or a profile that is not `Denunciante` or `Reportador`, THEN THE Auth_Trigger SHALL leave the user in no privileged group and SHALL assign the user to `Denunciante` by default.
7. IF a sign-up requests the group `Administrador` or `Policia`, THEN THE Auth_Trigger SHALL deny assignment to that group, SHALL NOT add the user to either group, and SHALL complete the sign-up with the default group `Denunciante`.
8. WHEN an operator runs `cognito/assign-group.ps1` with an existing user name and one of the four group names, THE Deployment_Scripts SHALL add that user to the group and exit with code 0.
9. IF `cognito/assign-group.ps1` is run with a user or group that does not exist, THEN THE Deployment_Scripts SHALL make no membership change, display an error indicating which value was not found, and exit with a non-zero code.
10. WHERE a user belongs to both `Denunciante` and `Reportador`, THE Platform SHALL grant the union of the permissions of both groups.
11. THE Platform SHALL grant `Administrador`, `Policia`, and `Reportador` users read access to all Cases, SHALL restrict Case creation to Complainants as defined in Requirement 1, SHALL restrict modification of Case_Data to the Case_Owner as defined in Requirement 18 (Staff_Users cannot modify Case_Data), SHALL restrict status changes to the Case_Owner, Police_Users, and Administrators as defined in Requirement 4, SHALL restrict publishing and publishing retries to the Case_Owner as defined in Requirement 6 (Staff_Users cannot publish or retry), and SHALL grant `Denunciante` users access only to Cases whose owner identifier equals the caller's user identifier.
12. IF an authenticated user's groups do not include a group required by the requested action, THEN THE Platform SHALL reject the request with HTTP 403 and SHALL NOT modify any data.
13. IF a `Denunciante` requests a Case owned by another user, THEN THE Platform SHALL reject the request with HTTP 403 and SHALL NOT return any data from that Case.
14. THE User_Pool SHALL configure email as the only auto-verified attribute, SHALL NOT configure SMS-based phone-number verification, SMS multi-factor authentication, or an SMS delivery role, and SHALL NOT require `phone_number_verified` for sign-in. Phone ownership SHALL be verified only as defined in Requirement 20.
15. THE Platform SHALL allow the Onboarding_Routes to every authenticated user whose status is `ENABLED`, regardless of the value of `whatsappVerified`, and SHALL restrict every route whose path starts with `/admin` to the `Administrador` group.
16. IF a caller who is not in the group `Administrador` requests a route whose path starts with `/admin`, THEN THE Platform SHALL return HTTP 403 and SHALL NOT return or modify any data.
17. THE Platform SHALL grant Administrators no permission to create Cases, modify Case_Data, publish, or retry a publication, and SHALL grant the user-administration permissions of Requirement 21 only to the group `Administrador`.
18. WHILE the User_Profile of an authenticated caller has `whatsappVerified` not equal to true, or the caller has no User_Profile, THE Shared_Library SHALL reject every request to a route with `auth: true` that is not an Onboarding_Route with HTTP 403 and the error code `WHATSAPP_NOT_VERIFIED` before the handler executes, for every profile (`Administrador`, `Policia`, `Denunciante`, and `Reportador`), and the handler SHALL NOT read or modify any data.
19. THE Shared_Library SHALL evaluate the checks of an authenticated request in this order: (1) HTTP 401 for a missing identity, (2) HTTP 403 `USER_DISABLED` (Requirement 21 criterion 15), (3) HTTP 403 `WHATSAPP_NOT_VERIFIED` (criterion 18), (4) the group and ownership checks of the handler.
20. THE Platform SHALL NOT apply the gate of criterion 18 to routes whose `auth` is not true.
21. WHEN the `whatsappVerified` flag of a User_Profile becomes true (Requirement 20 criterion 10), THE Shared_Library SHALL allow that user to call every route permitted to the user's groups from the next request on.

### Requirement 11: Poster Generation with QR Code

**User Story:** As a Police_User, I want a ready-made image with the key case data and a QR code, so that I can share it on social networks and the portal.

#### Acceptance Criteria

1. WHEN a Staff_User or the Case_Owner requests `GET /cases/{caseId}/poster` for an existing Case, THE Poster_Service SHALL generate a PNG Poster containing the main photo, name, age, last-seen date and place, distinguishing marks, clothing, a public contact phone, and a QR code, and SHALL complete generation within 10 seconds.
2. THE Poster_Service SHALL encode in the QR code the QR_Payload as structured JSON containing the version, caseId, name, age, status, last-seen time, latitude, longitude, portal URL, and public contact, and the encoded JSON SHALL NOT exceed 1,000 bytes.
3. THE Poster_Service SHALL exclude private data, including Complainant_Contact and medical details other than the urgent-medication warning, from both the Poster image and the QR_Payload.
4. WHERE the Case requires urgent medication, THE Poster_Service SHALL display an urgent-medication warning on the Poster in a dedicated text block of at least 24 pixels in height, placed above the QR code.
5. WHEN the Poster is generated, THE Poster_Service SHALL store the PNG in the Media_Bucket under `posters/{caseId}.png`, overwriting any existing Poster for that Case, and SHALL return a presigned URL that expires 3,600 seconds after issue.
6. THE Poster_Service SHALL render text using fonts bundled with the Lambda package so that rendering does not depend on system fonts.
7. IF the Case does not exist, THEN THE Poster_Service SHALL return HTTP 404, SHALL NOT write any object to the Media_Bucket, and SHALL return an error indicating the Case was not found.
8. FOR ALL valid Cases, decoding the QR code of the generated Poster SHALL produce a QR_Payload equal to the payload built from the Case data (round-trip property).
9. IF the main photo cannot be retrieved or the PNG cannot be stored in the Media_Bucket, THEN THE Poster_Service SHALL return HTTP 502 with an error indicating the failed step and SHALL NOT return a presigned URL.
10. IF the requester is neither a Staff_User nor the Case_Owner, THEN THE Poster_Service SHALL return HTTP 403 and SHALL NOT generate or store a Poster.
11. THE Poster_Service SHALL allow `GET /cases/{caseId}/poster` to a Staff_User and to the Case_Owner.
12. WHEN the Case_Owner requests `GET /cases/{caseId}/poster` after a Poster generation failure, THE Poster_Service SHALL attempt generation again as a manual regeneration and SHALL return the result under criteria 1 to 9.
13. IF Poster generation fails, THEN THE Poster_Service SHALL include in the error response the failing step identifier (`poster_generation_failed`, or the step named under criterion 9) and a human-readable message.
14. THE Poster_Service SHALL generate a Poster only in response to a request and SHALL perform no automatic regeneration after a failure.

### Requirement 12: REST API Exposure

**User Story:** As a frontend developer, I want every capability exposed by a documented REST API, so that the Flutter web client can use it.

#### Acceptance Criteria

1. THE API_Gateway SHALL be an Amazon API Gateway REST API generated from `api_gateway/routes.json` by `api_gateway/build-openapi.js`.
2. THE API_Gateway SHALL expose exactly one route for each of the following 25 capabilities: case registration, case listing, case detail, case data update (`PUT /cases/{caseId}`, mapped to the Cases_Service with `auth: true`), case status update, case history, media upload URL, media confirmation, poster, publish, publish retry (`POST /cases/{caseId}/publish/{channel}/retry`, mapped to the Publisher_Service with `auth: true`), sightings creation, sightings listing, sighting media upload URL, public portal listing, own profile read (`GET /users/me`), own profile update (`PUT /users/me`), WhatsApp code request (`POST /users/me/whatsapp/code`), WhatsApp code confirmation (`POST /users/me/whatsapp/verify`) (these four mapped to the Users_Service with `auth: true`), user listing (`GET /admin/users`), user status update (`PUT /admin/users/{userSub}/status`), global statistics (`GET /admin/stats`), per-user statistics (`GET /admin/users/{userSub}/stats`) (these four mapped to the Admin_Service with `auth: true`), case verification code request (`POST /cases/verification/request`), and case verification code confirmation (`POST /cases/verification/confirm`) (these two mapped to the Users_Service with `auth: true`).
3. THE API_Gateway SHALL map each route to the Lambda named in the `fn` field of its route entry through Lambda proxy integration.
4. WHEN the API_Gateway receives a request carrying an `Origin` header equal to the origin configured in the deployment configuration, THE API_Gateway SHALL return a JSON body with an `Access-Control-Allow-Origin` header equal to that origin.
5. WHEN the API_Gateway receives an OPTIONS preflight request for any route from the configured origin, THE API_Gateway SHALL respond with the allowed methods and headers for that route and an `Access-Control-Allow-Origin` header equal to the configured origin.
6. IF a request fails validation, THEN THE Platform SHALL return a client-error response with a JSON body containing an error message string and an array of validation errors, and SHALL NOT modify stored data.
7. IF an unexpected error occurs in a Lambda, THEN THE Platform SHALL return HTTP 500 with a JSON body containing a generic error message that excludes stack traces, internal identifiers, and exception text, and SHALL write the error details to the Lambda log.
8. WHEN `api_gateway/build-openapi.js` runs, THE Platform SHALL generate an OpenAPI definition whose set of HTTP method and path pairs equals the set in `api_gateway/routes.json`, with no additional and no missing pairs.
9. IF `api_gateway/routes.json` is missing, is not valid JSON, or contains a route entry without a method, path, or `fn` field, THEN `api_gateway/build-openapi.js` SHALL exit with a non-zero status, write an error message identifying the problem, and SHALL NOT produce an OpenAPI definition.
10. THE API_Gateway SHALL mark every route of the ten capabilities added in criterion 2 (`/users/me*`, `/admin/*`, and `/cases/verification/*`) with `auth: true` in `api_gateway/routes.json`, so that a request without a valid token is rejected with HTTP 401.

### Requirement 13: Data Storage in DynamoDB

**User Story:** As a platform operator, I want case, history, and sighting data stored in encrypted DynamoDB tables, so that queries are efficient and data is protected.

#### Acceptance Criteria

1. WHEN the Platform is deployed, THE Platform SHALL create the tables `{prefix}-cases`, `{prefix}-history`, `{prefix}-sightings`, `{prefix}-users`, `{prefix}-verifications`, `{prefix}-activity`, and `{prefix}-phone-claims` from the definitions in `database/*.table.json`, each with on-demand billing and server-side encryption enabled.
2. THE cases table SHALL use `caseId` as partition key and SHALL provide the indexes `status-createdAt-index` and `ownerSub-createdAt-index`, each returning items sorted by `createdAt` in ascending or descending order as requested by the query.
3. THE sightings table SHALL provide the index `caseId-createdAt-index`, returning all sightings of one `caseId` sorted by `createdAt`.
4. THE history table SHALL use `caseId` as partition key and a time-based attribute as sort key, so that a single query by `caseId` returns all events of that case in ascending time order.
5. WHEN a Case is created, THE Cases_Service SHALL write the Case using a conditional write that succeeds only if no item with the same `caseId` exists.
6. IF a Case is created with a `caseId` that already exists, THEN THE Cases_Service SHALL reject the creation, return an error indicating a duplicate `caseId`, and leave the existing Case unchanged.
7. WHEN the Platform is deployed, THE Platform SHALL replace every occurrence of the `__PREFIX__` placeholder in the table definitions with the configured prefix before creating the tables, so that no table name or index definition contains the literal text `__PREFIX__`.
8. IF the configured prefix is empty or the table definitions still contain `__PREFIX__` after replacement, THEN THE Platform SHALL abort deployment before creating any table and report an error indicating the invalid prefix.
9. THE Users_Table SHALL use `userSub` as partition key and SHALL provide the indexes `email-index` (partition key `email`), `phone-index` (partition key `phone`), and `status-createdAt-index` (partition key `status`, sort key `createdAt`, returning items in ascending or descending order as requested).
10. THE Verifications_Table SHALL use `userSub` as partition key and `purpose` (`WHATSAPP_VERIFY` or `CASE_CREATION`) as sort key, and SHALL enable DynamoDB time-to-live on the attribute `ttl` (epoch seconds), so that each record is removed after its `ttl` has passed.
11. THE Activity_Table SHALL use `userSub` as partition key and `eventKey` (the creation timestamp in UTC ISO 8601 followed by `#` and a unique `eventId`) as sort key, so that one query returns the Activity_Events of one user for a time range in ascending order.
12. THE Activity_Table SHALL provide the index `day-eventKey-index` (partition key `day` in `YYYY-MM-DD` format UTC, sort key `eventKey`), so that the Activity_Events of one day of all users can be read with one query.
13. THE Activity_Table SHALL store for each Activity_Event the attributes `eventType`, `userSub`, `day`, `eventKey`, and the type-specific attributes defined in Requirement 21.
14. WHEN the Platform is deployed, THE Platform SHALL create the tables of criteria 9 to 12 and 15 with on-demand billing and server-side encryption enabled.
15. THE Phone_Claims_Table SHALL use `phone` (E.164) as partition key and SHALL store for each Phone_Claim the attributes `userSub` and `claimedAt` (UTC ISO 8601), so that at most one Phone_Claim exists per phone.

### Requirement 14: Automated Deployment and Teardown

**User Story:** As an operator on Windows, I want to deploy and remove the whole platform with scripts, so that the environment is reproducible.

#### Acceptance Criteria

1. WHEN an operator runs `install/deploy.ps1` and `install/config.ps1` exists with all required values, THE Deployment_Scripts SHALL create or update the S3 bucket, DynamoDB tables, Rekognition collection, IAM roles and policies, Cognito resources, Lambda functions, and API Gateway using the AWS CLI, and SHALL exit with exit code 0 only after every resource is created or updated.
2. THE Deployment_Scripts SHALL read all environment-specific values from `install/config.ps1`, created from `install/config.example.ps1`.
3. IF `install/config.ps1` is missing or a required value in it is empty, THEN THE Deployment_Scripts SHALL stop before creating or modifying any AWS resource, SHALL print the name of the missing file or value, and SHALL exit with a non-zero exit code.
4. THE Deployment_Scripts SHALL exclude `install/config.ps1` and secrets from version control, so that `git status` does not list `install/config.ps1` as untracked or modified after it is created.
5. THE Deployment_Scripts SHALL use the IAM policy in `install/iam-policy.json` and the trust policy in `install/trust-policy.json` and SHALL grant Lambda roles only the permissions those files define.
6. WHEN `install/deploy.ps1` runs a second time with the same configuration, THE Deployment_Scripts SHALL update the existing resources, SHALL create no additional resource of any type listed in criterion 1, and SHALL exit with exit code 0.
7. WHEN an operator runs `install/destroy.ps1`, THE Deployment_Scripts SHALL prompt for confirmation, and SHALL remove all resources created by `install/deploy.ps1` only if the operator enters the confirmation value shown in the prompt.
8. IF the operator does not confirm within the prompt, or enters any value other than the confirmation value, THEN THE Deployment_Scripts SHALL remove no resource, SHALL print a message that teardown was cancelled, and SHALL exit with a non-zero exit code.
9. IF an AWS CLI command fails during deployment or teardown, THEN THE Deployment_Scripts SHALL stop executing further steps, SHALL print the name of the failing step and the error message returned by the AWS CLI, SHALL leave already-created resources in place, and SHALL exit with a non-zero exit code.
10. THE Deployment_Scripts SHALL provision no Amazon SQS queues or other message queue resources.
11. WHEN deployment completes successfully, THE Deployment_Scripts SHALL print the API base URL, the User Pool identifier, and the app client identifier.
12. WHEN `install/deploy.ps1` runs, THE Deployment_Scripts SHALL also create or update the Lambda functions `users` and `admin`, the Cognito triggers PreSignUp, PostConfirmation, PreAuthentication, and PostAuthentication bound to the Auth_Trigger, and the time-to-live setting of the Verifications_Table, and SHALL treat the secret used to hash Verification_Codes, and the Kapso API key and Kapso phone number identifier of the selected Kapso_Mode, as required values of `install/config.ps1`. The Deployment_Scripts SHALL require no Kapso template identifier.
13. WHEN `install/destroy.ps1` removes the resources, THE Deployment_Scripts SHALL also remove the Lambda functions `users` and `admin` and the tables `{prefix}-users`, `{prefix}-verifications`, `{prefix}-activity`, and `{prefix}-phone-claims`.
14. WHEN `install/deploy.ps1` runs, THE Deployment_Scripts SHALL read the parameter `KapsoMode` of `install/config.ps1`, SHALL use `sandbox` when the parameter is empty or absent, and SHALL accept only the values `sandbox` and `production`.
15. IF `KapsoMode` has a value other than `sandbox` or `production`, THEN THE Deployment_Scripts SHALL stop `install/deploy.ps1` with an error message before making any AWS call.
16. WHEN `install/deploy.ps1` validates the Kapso credentials, THE Deployment_Scripts SHALL validate only `KapsoSandboxApiKey` and `KapsoSandboxPhoneNumberId` when Kapso_Mode is `sandbox`, and only `KapsoProductionApiKey` and `KapsoProductionPhoneNumberId` when Kapso_Mode is `production`.
17. WHEN `install/deploy.ps1` configures the Lambda functions that send WhatsApp messages, THE Deployment_Scripts SHALL pass them the environment settings `KAPSO_MODE`, `KAPSO_API_KEY` and `KAPSO_PHONE_NUMBER_ID` (taken from the selected Kapso_Mode), `KAPSO_BASE_URL`, and `KAPSO_MESSAGE_LANG` with the value `es` (default) or `en`.

### Requirement 15: REST Service Validation

**User Story:** As a developer, I want automated checks that confirm the REST services respond correctly, so that regressions are detected after each deployment.

#### Acceptance Criteria

1. WHEN an operator runs `install/validate.ps1`, THE API_Validator SHALL call each route defined in `api_gateway/routes.json` on the deployed API exactly once per check and SHALL report a pass or fail result per route, identified by HTTP method and path.
2. WHEN the API_Validator calls a route with valid credentials and a valid payload, THE API_Validator SHALL verify that the HTTP status code equals the status code defined for that route in `api_gateway/routes.json`, that the response `Content-Type` is `application/json`, and that every required response field defined for that route is present.
3. WHEN the API_Validator calls a protected route without a token, THE API_Validator SHALL verify that the response has HTTP status 401, for every protected route in `api_gateway/routes.json`.
4. WHEN the API_Validator calls `GET /public/cases` without a token, THE API_Validator SHALL verify that the response has HTTP status 200.
5. WHEN the API_Validator sends an invalid payload to `POST /cases`, `PUT /cases/{caseId}/status`, or `POST /cases/{caseId}/sightings`, THE API_Validator SHALL verify that the response has HTTP status 400 and that the body contains an error list with at least 1 entry.
6. WHEN the API_Validator requests a Case owned by another user using a Complainant token, THE API_Validator SHALL verify that the response has HTTP status 403.
7. IF any check fails, THEN THE API_Validator SHALL complete all remaining checks, list every failed check with its route, expected result, and actual result, and exit with a non-zero exit code.
8. IF a route does not respond within 30 seconds or the connection fails, THEN THE API_Validator SHALL record that check as failed with a reason indicating timeout or connection failure and SHALL continue with the remaining checks.
9. WHEN all checks pass, THE API_Validator SHALL exit with exit code 0.
10. THE Platform SHALL provide unit-level tests of the Shared_Library validators that cover at least 1 valid input and every invalid-input rule defined in Requirements 1, 4, and 8, and each test SHALL report pass or fail.
11. FOR ALL valid Case inputs, validating, then serializing, then validating the serialized result SHALL produce a Case whose field values are equal to those of the original Case (round-trip property).
12. WHEN the API_Validator calls the ten routes added by Requirements 19 to 22 with valid credentials and a valid payload, THE API_Validator SHALL verify the status code, the `application/json` content type, and the required response fields defined for each route in `api_gateway/routes.json`.
13. WHEN the API_Validator calls `GET /admin/users`, `PUT /admin/users/{userSub}/status`, `GET /admin/stats`, or `GET /admin/users/{userSub}/stats` with a Complainant token, THE API_Validator SHALL verify that the response has HTTP status 403.
14. WHEN the API_Validator sends an invalid payload to `PUT /users/me`, `POST /users/me/whatsapp/verify`, `POST /cases/verification/confirm`, or `PUT /admin/users/{userSub}/status`, or an invalid date range to `GET /admin/stats`, THE API_Validator SHALL verify that the response has HTTP status 400 and that the body contains an error list with at least 1 entry.
15. THE Platform SHALL provide unit-level tests of the Shared_Library validators that cover at least 1 valid input and every invalid-input rule defined in Requirements 19, 20, 21, and 22, and each test SHALL report pass or fail.
16. FOR ALL valid User_Profile inputs, validating, then serializing, then validating the serialized result SHALL produce a User_Profile whose field values are equal to those of the original (round-trip property).
17. WHEN the API_Validator calls `POST /cases` with the token of a user whose `whatsappVerified` is false, THE API_Validator SHALL verify HTTP status 403 with the error code `WHATSAPP_NOT_VERIFIED`, and WHEN it calls any other protected route that is not an Onboarding_Route with that token, THE API_Validator SHALL verify the same status and error code.
18. WHEN the API_Validator calls `POST /cases` with a verified Complainant token and no `caseToken`, THE API_Validator SHALL verify HTTP status 403 with the error code `CASE_TOKEN_REQUIRED`, and WHEN it calls `POST /cases` with a malformed or already used `caseToken`, THE API_Validator SHALL verify HTTP status 403 with the error code `CASE_TOKEN_INVALID`.
19. WHEN the API_Validator calls `POST /cases/verification/request` or `POST /cases/verification/confirm` with a verified token of a user who is not a Complainant, THE API_Validator SHALL verify HTTP status 403.
20. WHEN the API_Validator calls an Onboarding_Route with the token of a user whose `whatsappVerified` is false, THE API_Validator SHALL verify that the response status is not 403 `WHATSAPP_NOT_VERIFIED`.

### Requirement 16: Project Structure and Design Records

**User Story:** As a maintainer, I want a fixed directory structure and recorded chat messages, so that automated deployment and the design history are traceable.

#### Acceptance Criteria

1. THE Platform SHALL organize its sources in the directories `lambdas/`, `database/`, `api_gateway/`, `cognito/`, `install/`, `design/chat_messages/spanish`, `design/chat_messages/english`, and `aux_files/`, all located directly under the repository root.
2. THE Platform SHALL store the Node.js source of each Lambda in its own subdirectory of `lambdas/`, with the entry point in a file named `index.js` inside that subdirectory.
3. WHERE a Lambda has third-party dependencies, THE Platform SHALL include a `package.json` file in that Lambda's subdirectory listing each dependency.
4. WHEN a message is sent to the Kiro chat, THE Platform SHALL store the message text unmodified, encoded in UTF-8, as one text file in `design/chat_messages/spanish`, named with a sequential nine-digit zero-padded number starting at `000000001.txt` and increasing by 1 for each subsequent message, with no gaps or duplicates.
5. WHEN a Spanish chat message file is stored, THE Platform SHALL store its English translation, encoded in UTF-8, in `design/chat_messages/english` with the same file name as the Spanish file.
6. IF the file name for a new chat message already exists in `design/chat_messages/spanish`, THEN THE Platform SHALL leave the existing file unchanged, use the next unused sequential number for the new message, and report the conflict to the user.
7. THE Platform SHALL store each auxiliary file in a category subdirectory of `aux_files/` (for example `aux_files/prompts/`), and SHALL NOT place auxiliary files directly in the root of `aux_files/`.

### Requirement 17: Security and Privacy

**User Story:** As a Complainant, I want my personal data and that of the missing person protected, so that the information is used only for locating the person.

#### Acceptance Criteria

1. THE Platform SHALL encrypt data at rest in every DynamoDB table (cases, history, sightings) and in the Media_Bucket, with 100% of stored items and objects encrypted.
2. WHEN a client sends a request to any Platform API endpoint over plain HTTP, THE Platform SHALL reject the request without processing it and SHALL NOT return any case, sighting, or media data in the response.
3. THE Platform SHALL accept API requests only over HTTPS.
4. THE Platform SHALL store credentials for Kapso, Facebook, and TikTok only in deployment configuration and Lambda environment settings, and SHALL contain zero credential values in source files committed to version control.
5. THE Platform SHALL write zero credentials (API keys, access tokens, secrets) and zero unmasked contact data (phone numbers, email addresses) to any log entry.
6. THE Platform SHALL grant each Lambda an IAM policy that lists only the AWS actions and resources that Lambda uses, with no wildcard (`*`) in the actions or resources of any Lambda policy, except for actions that do not support resource-level permissions, currently `rekognition:CompareFaces`.
7. THE Platform SHALL expose media in the Media_Bucket only through presigned URLs that expire within 15 minutes of issuance.
8. IF a client requests a media object using an expired presigned URL or without a presigned URL, THEN THE Platform SHALL deny access, SHALL return an error indicating access is denied, and SHALL NOT return any part of the object.
9. THE Platform SHALL return the personal data of a User_Profile (full name, email, phone, country, document) only to the user who owns the profile and, except for the `document` field, to an Administrator through the `/admin` routes, and SHALL NOT include it in any other response, in any public Portal item, or in any QR_Payload.
10. THE Platform SHALL store each Verification_Code and each Case_Token only as a keyed hash (HMAC-SHA-256 using a secret from the Lambda environment settings) and SHALL NOT write any Verification_Code or Case_Token, in plain text or hashed, to any log entry, or any Verification_Code or hash to any API response. THE Users_Service SHALL return a Case_Token in plain text only once, in the response of `POST /cases/verification/confirm`.
11. THE Platform SHALL store the secret used to hash Verification_Codes only in deployment configuration and Lambda environment settings, and SHALL contain zero occurrences of it in source files committed to version control.
12. THE Platform SHALL compare a submitted Verification_Code or Case_Token with the stored hash in constant time.
13. THE Platform SHALL write zero full phone numbers, zero email addresses, and zero document values of User_Profiles to any log entry, using masked values (last 4 digits of the phone, first character and domain of the email) where an identifier is needed.
14. THE Platform SHALL grant the Users_Service and the Admin_Service IAM policies that list only the DynamoDB tables, indexes, Cognito actions (`AdminDisableUser`, `AdminEnableUser`, `AdminUserGlobalSignOut`, `ListUsersInGroup`, `AdminGetUser`, `AdminListGroupsForUser` for the Admin_Service), and Lambda actions they use, with no wildcard (`*`) in actions or resources.
15. THE Platform SHALL limit access to the Phone_Claims_Table to the Users_Service (read, conditional write, and delete of Phone_Claims), the Auth_Trigger (read), and the Admin_Service (no access), and SHALL limit the Cases_Service access to the Verifications_Table to the item operations needed to validate and consume a Case_Token, with no wildcard (`*`) in actions or resources.

### Requirement 18: Case Data Modification

**User Story:** As a Complainant, I want to correct or complete the data of my own case, so that the information used to find the person stays accurate.

#### Acceptance Criteria

1. WHEN the Case_Owner submits a valid `PUT /cases/{caseId}` for an existing Case with status `ACTIVO` or `EN_INVESTIGACION`, THE Cases_Service SHALL replace the Case_Data with the submitted values and SHALL return HTTP 200 with the updated Case.
2. THE Cases_Service SHALL validate a `PUT /cases/{caseId}` payload with the same validation rules as Requirement 1 criteria 2 to 12.
3. WHEN a Case is updated, THE Cases_Service SHALL preserve the `caseId`, `ownerSub`, status, creation timestamp, media keys, face identifier, and Publish_Results unchanged, regardless of any value submitted for those fields.
4. WHEN a Case is updated, THE Cases_Service SHALL write exactly one `CASE_UPDATED` entry to the Case_History containing the author identity, the names of the changed fields, and the timestamp of the change.
5. WHEN a Case is updated, THE Cases_Service SHALL keep the WhatsApp-verified flag of the Complainant as stored, regardless of any submitted value.
6. IF a caller other than the Case_Owner (including an Administrator, a Police_User, a Reporter, and a Complainant who is not the Case_Owner) submits `PUT /cases/{caseId}`, THEN THE Cases_Service SHALL return HTTP 403 and SHALL leave the Case and the Case_History unchanged.
7. IF no Case exists for the submitted `caseId`, THEN THE Cases_Service SHALL return HTTP 404 and SHALL NOT write a Case_History entry.
8. IF the payload fails validation, THEN THE Cases_Service SHALL return HTTP 400 with an error response listing every failed validation by field name, and SHALL leave the Case and the Case_History unchanged.
9. IF the Case status is `ENCONTRADO` or `CERRADO`, THEN THE Cases_Service SHALL return HTTP 409 and SHALL leave the Case and the Case_History unchanged.
10. WHEN a request to `PUT /cases/{caseId}` fails more than one check, THE Cases_Service SHALL return the response of the first failed check in this order: HTTP 401 for a missing identity, HTTP 404 for an unknown Case, HTTP 403 for a caller who is not the Case_Owner, HTTP 409 for a closed or found Case, HTTP 400 for an invalid payload.
11. IF writing the `CASE_UPDATED` entry fails after the Case is updated, THEN THE Cases_Service SHALL still return HTTP 200 with the updated Case and SHALL log the failure.

### Requirement 19: User Registration, Login, and Profile Storage

**User Story:** As a new user, I want to register and sign in with Amazon Cognito while my personal data is stored in the platform, so that the platform knows who I am and which profile I have.

#### Acceptance Criteria

1. THE User_Pool SHALL require the sign-up attributes `name`, `email`, `phone_number`, `custom:country`, and `custom:profile`, and SHALL accept the optional attribute `custom:document`.
2. WHEN a user submits a sign-up, THE Auth_Trigger (PreSignUp) SHALL validate the attributes with these rules: full name 1 to 200 characters, email a valid address of at most 254 characters, phone in E.164 format (a "+" followed by 8 to 15 digits, first digit 1 to 9), country two uppercase letters (ISO 3166-1 alpha-2), document 0 to 50 characters.
3. IF any sign-up attribute is invalid, THEN THE Auth_Trigger (PreSignUp) SHALL reject the sign-up with a message that names every invalid attribute, and SHALL NOT create the Cognito user or any User_Profile.
4. IF the sign-up email already exists in the Users_Table (looked up in `email-index`, case-insensitive), THEN THE Auth_Trigger (PreSignUp) SHALL reject the sign-up with a message indicating that the email is already registered, and SHALL NOT create the Cognito user.
5. WHEN a user is confirmed in the User_Pool, THE Auth_Trigger (PostConfirmation) SHALL assign the group as defined in Requirement 10 criteria 5 to 7 and SHALL create the User_Profile in the Users_Table within 5 seconds, with `userSub` equal to the Cognito `sub`, `profile` equal to the assigned group, `status` equal to `ENABLED`, `whatsappVerified` equal to false, and `createdAt` and `updatedAt` equal to the current time.
6. THE Auth_Trigger (PostConfirmation) SHALL write the User_Profile using a conditional write that succeeds only if no item with the same `userSub` exists.
7. IF a User_Profile with the same `userSub` already exists when PostConfirmation runs, THEN THE Auth_Trigger SHALL leave the existing User_Profile unchanged and SHALL complete the confirmation successfully.
8. IF writing the User_Profile fails, THEN THE Auth_Trigger (PostConfirmation) SHALL retry the write up to 2 more times with a 200 ms pause, and SHALL log the failure and complete the confirmation if all attempts fail, so that the user can still sign in.
9. WHEN an authenticated user requests `GET /users/me` and a User_Profile exists for the caller identity, THE Users_Service SHALL return HTTP 200 with that User_Profile.
10. IF an authenticated user requests `GET /users/me` and no User_Profile exists, THEN THE Users_Service SHALL create the User_Profile from the validated claims of the token (criteria 2 and 5 rules) and return HTTP 200 with it, IF the claims are missing or invalid, THEN THE Users_Service SHALL return HTTP 404 with the error code `PROFILE_NOT_FOUND`, and IF a Phone_Claim of another user exists for the phone in the claims, THEN THE Users_Service SHALL return HTTP 409 with the error code `PHONE_ALREADY_VERIFIED` and SHALL NOT create the User_Profile.
11. WHEN an authenticated user submits a valid `PUT /users/me` with any of `fullName`, `phone`, `country`, and `document`, THE Users_Service SHALL update only the submitted fields, set `updatedAt` to the current time, and return HTTP 200 with the updated User_Profile.
12. THE Users_Service SHALL validate `PUT /users/me` with the rules of criterion 2.
13. IF the `PUT /users/me` payload fails validation, THEN THE Users_Service SHALL return HTTP 400 with an error response listing every failed validation by field name, and SHALL leave the User_Profile unchanged.
14. WHEN a `PUT /users/me` changes the `phone` to a value different from the stored one, THE Users_Service SHALL, in one DynamoDB transaction, update the User_Profile with `whatsappVerified` equal to false and without `whatsappVerifiedAt`, and delete the Phone_Claim of the previous phone when that Phone_Claim belongs to the caller, so that the previous phone becomes available to other users and the caller must verify the new phone again.
15. THE Users_Service SHALL preserve `userSub`, `email`, `profile`, `status`, `whatsappVerified`, `whatsappVerifiedAt`, `createdAt`, and `lastLoginAt` unchanged on `PUT /users/me`, regardless of any value submitted for those fields.
16. THE Users_Service SHALL identify the User_Profile only from the authenticated caller identity and SHALL NOT read or update any other user's profile on `/users/me` routes.
17. WHEN a user signs in successfully, THE Auth_Trigger (PostAuthentication) SHALL set `lastLoginAt` of the User_Profile to the current time, and IF that write fails, THEN THE Auth_Trigger SHALL log the failure and still complete the sign-in.
18. IF a user whose User_Profile `status` is `DISABLED` attempts to sign in, THEN THE Auth_Trigger (PreAuthentication) SHALL reject the sign-in.
19. IF a request to a `/users/me` route has no valid authenticated identity, THEN THE Users_Service SHALL return HTTP 401 and SHALL NOT return any profile data.
20. THE User_Pool SHALL allow sign-in with email and password and token refresh through the app client defined in `cognito/app-client.json`.
21. FOR ALL valid sign-up attribute sets, building a User_Profile, serializing it to JSON, parsing the JSON, and validating it SHALL produce a User_Profile equal to the original (round-trip property).
22. IF the sign-up phone has a Phone_Claim in the Phone_Claims_Table, THEN THE Auth_Trigger (PreSignUp) SHALL reject the sign-up with a message containing the error code `PHONE_ALREADY_VERIFIED` (the HTTP 409 conflict of the Platform) and SHALL NOT create the Cognito user or any User_Profile.
23. IF a Phone_Claim of another user exists for the phone of the new User_Profile when PostConfirmation runs, THEN THE Auth_Trigger SHALL still create the User_Profile with `whatsappVerified` equal to false, SHALL NOT create or change any Phone_Claim, and the Users_Service SHALL return HTTP 409 `PHONE_ALREADY_VERIFIED` on the verification of that phone until the user changes the phone under criterion 14.
24. IF a `PUT /users/me` changes the `phone` to a phone that has a Phone_Claim of another user, THEN THE Users_Service SHALL return HTTP 409 with the error code `PHONE_ALREADY_VERIFIED`, SHALL leave the User_Profile and every Phone_Claim unchanged, and SHALL NOT release the Phone_Claim of the previous phone.
25. THE Platform SHALL treat the registration of a user as complete only when the User_Profile has `whatsappVerified` equal to true, and WHILE the registration is not complete, THE Platform SHALL allow the user only the Onboarding_Routes as defined in Requirement 10 criteria 15 and 18.
26. THE Users_Service SHALL return `whatsappVerified` in the User_Profile of `GET /users/me` so that the client can direct a user with `whatsappVerified` equal to false to the verification of Requirement 20.

### Requirement 20: WhatsApp Number Verification through Kapso

**User Story:** As a registering user of any profile, I want to prove that my phone number is a valid WhatsApp number that only I own, so that I can complete my registration and use the platform.

#### Acceptance Criteria

1. WHEN an authenticated user whose User_Profile has `whatsappVerified` equal to false submits `POST /users/me/whatsapp/code`, THE Users_Service SHALL generate a 6-digit Verification_Code (digits 0 to 9, leading zeros allowed) with a cryptographically secure random generator and SHALL send it through Kapso as a plain text WhatsApp message (message type `text`, without a template) to the `phone` of the User_Profile.
2. THE Users_Service SHALL send the Verification_Code only through Kapso and SHALL NOT use Amazon SNS, Amazon SES, or Cognito to deliver it.
3. WHEN the Verification_Code is accepted by Kapso for delivery, THE Users_Service SHALL store in the Verifications_Table, under the key `userSub` and `purpose` equal to `WHATSAPP_VERIFY`, the keyed hash of the code, the phone, the expiry (10 minutes after issuance), a failed-attempt counter of 0, and `ttl` equal to 1 hour after issuance, and SHALL return HTTP 200 with `expiresAt` and `resendAvailableAt` in UTC ISO 8601 format and without the code.
4. WHEN a new Verification_Code is issued, THE Users_Service SHALL invalidate the previous Verification_Code of the same user.
5. IF the user requests a new code less than 60 seconds after the previous request, THEN THE Users_Service SHALL return HTTP 429 with the error code `RESEND_TOO_SOON` and the number of seconds to wait, and SHALL NOT send a message.
6. IF the user has requested 5 codes within the previous 60 minutes, THEN THE Users_Service SHALL return HTTP 429 with the error code `CODE_REQUEST_LIMIT_EXCEEDED` and the number of seconds until the next request is allowed, and SHALL NOT send a message.
7. IF Kapso reports that the phone number is not a registered WhatsApp number, or returns the error code 131030 (recipient not in the allowed list, meaning the number has not joined the sandbox), THEN THE Users_Service SHALL return HTTP 422 with the error code `WHATSAPP_NUMBER_INVALID`, SHALL store no Verification_Code, and SHALL NOT count the request against the limits of criteria 5 and 6.
8. IF Kapso is unavailable, returns an error other than an invalid WhatsApp number, or does not answer within 10 seconds, THEN THE Users_Service SHALL return HTTP 502 with the error code `WHATSAPP_PROVIDER_ERROR`, SHALL store no Verification_Code, and SHALL NOT count the request against the limits of criteria 5 and 6.
9. IF the User_Profile already has `whatsappVerified` equal to true, THEN THE Users_Service SHALL return HTTP 409 with the error code `ALREADY_VERIFIED` for `POST /users/me/whatsapp/code`, and SHALL NOT send a message.
10. WHEN an authenticated user submits `POST /users/me/whatsapp/verify` with a `code` of exactly 6 digits that equals the active Verification_Code, whose expiry has not passed, and whose stored phone equals the current `phone` of the User_Profile, THE Users_Service SHALL, in one DynamoDB transaction, create the Phone_Claim of the phone with a conditional write that succeeds only if no Phone_Claim exists for that phone or the existing Phone_Claim has the same `userSub`, set `whatsappVerified` to true and `whatsappVerifiedAt` to the current time, and delete the Verification_Code record, and SHALL return HTTP 200 with the updated User_Profile.
11. IF the submitted code is not exactly 6 digits or the field is missing, THEN THE Users_Service SHALL return HTTP 400 with an error response identifying the `code` field, and SHALL NOT count it as a failed attempt.
12. IF the submitted code is well-formed but wrong, THEN THE Users_Service SHALL increment the failed-attempt counter, and return HTTP 400 with the error code `CODE_INCORRECT` and the number of attempts remaining.
13. IF the failed-attempt counter reaches 5, THEN THE Users_Service SHALL invalidate the Verification_Code, return HTTP 429 with the error code `CODE_ATTEMPTS_EXCEEDED`, and require a new code request.
14. IF the Verification_Code has expired or no active Verification_Code exists, THEN THE Users_Service SHALL return HTTP 400 with the error code `CODE_EXPIRED` or `CODE_NOT_FOUND` respectively, and SHALL leave `whatsappVerified` unchanged.
15. IF the conditional write of criterion 10 fails because a Phone_Claim of another user exists for the phone, THEN THE Users_Service SHALL return HTTP 409 with the error code `PHONE_ALREADY_VERIFIED` on `POST /users/me/whatsapp/verify`, SHALL cancel the whole transaction, and SHALL leave `whatsappVerified`, the Verification_Code record, and every Phone_Claim unchanged.
16. THE Users_Service SHALL NOT call any Cognito API to verify the phone number and SHALL NOT read or write the Cognito attribute `phone_number_verified`.
17. THE Platform SHALL require `whatsappVerified` equal to true for every protected route other than the Onboarding_Routes and for every profile, as defined in Requirement 10 criterion 18, and SHALL permit `POST /cases` only to a Complainant who also presents a valid Case_Token (Requirement 1 criterion 21 and Requirement 22).
18. THE Users_Service SHALL permit a user of every profile (`Administrador`, `Policia`, `Denunciante`, and `Reportador`) to request and confirm the Verification_Code of purpose `WHATSAPP_VERIFY` while the user's status is `ENABLED`.
19. THE Platform SHALL use no message queue for sending or checking Verification_Codes.
20. THE Phone_Claims_Table SHALL guarantee that each phone is claimed by at most one user, and the Users_Service SHALL create a Phone_Claim only through the conditional write of criterion 10, so that two simultaneous verifications of the same phone by different users result in exactly one Phone_Claim and one HTTP 409 `PHONE_ALREADY_VERIFIED`.
21. WHILE a user has `status` equal to `DISABLED`, THE Platform SHALL keep the Phone_Claim of that user, so that no other user can claim the phone.
22. WHEN a User_Profile is deleted from the Users_Table, THE Platform SHALL delete the Phone_Claim whose `userSub` equals that User_Profile `userSub`, and SHALL NOT delete a Phone_Claim of another user.
23. IF a user whose status is `DISABLED` calls any route, THEN THE Shared_Library SHALL apply Requirement 21 criterion 15, so that a disabled user cannot change the phone or release the Phone_Claim.
24. WHILE Kapso_Mode is `sandbox`, THE Users_Service SHALL prefix the text of the Verification_Code message with `[SANDBOX] `.
25. THE Users_Service SHALL write the Verification_Code to no log entry.
26. THE Platform SHALL document that, in sandbox mode, the recipient must first join the Kapso sandbox and send a message to it, and that free text messages are delivered only within the 24-hour window after the last message received from the recipient, in both sandbox and production modes.

### Requirement 21: Administrator User Management and Transaction Statistics

**User Story:** As an Administrator, I want to disable and enable users and to view statistics of their transactions, so that I can control access and understand platform usage.

#### Acceptance Criteria

1. WHEN an Administrator requests `GET /admin/users`, THE Admin_Service SHALL return HTTP 200 with User_Profiles (excluding the `document` field), limited to those whose `status` equals the `status` query parameter when provided, ordered by `createdAt` newest first when `status` is provided.
2. THE Admin_Service SHALL accept for `GET /admin/users` the `limit` query parameter as an integer from 1 to 100 (default 50) and an opaque `nextToken` query parameter, and SHALL return `nextToken` in the response when more items exist.
3. IF the `limit` is not an integer from 1 to 100, or `status` is not `ENABLED` or `DISABLED`, or `nextToken` is invalid, THEN THE Admin_Service SHALL return HTTP 400 and SHALL NOT return any user.
4. WHEN an Administrator submits `PUT /admin/users/{userSub}/status` with `status` equal to `DISABLED` for an enabled user, THE Admin_Service SHALL, in this order, call Cognito `AdminDisableUser`, call Cognito `AdminUserGlobalSignOut`, set `status` to `DISABLED` and `updatedAt` in the Users_Table, and write one `ADMIN_USER_STATUS_CHANGED` Activity_Event, and SHALL return HTTP 200 with the updated User_Profile.
5. WHEN an Administrator submits `PUT /admin/users/{userSub}/status` with `status` equal to `ENABLED` for a disabled user, THE Admin_Service SHALL call Cognito `AdminEnableUser`, set `status` to `ENABLED` and `updatedAt` in the Users_Table, write one `ADMIN_USER_STATUS_CHANGED` Activity_Event, and return HTTP 200 with the updated User_Profile.
6. THE `ADMIN_USER_STATUS_CHANGED` Activity_Event SHALL contain the acting Administrator `userSub` as `actorSub`, the target `userSub`, the previous status, the new status, an optional reason of 0 to 500 characters submitted in the request, and the timestamp.
7. IF the submitted `status` is missing or not `ENABLED` or `DISABLED` (case-sensitive), or the reason exceeds 500 characters, THEN THE Admin_Service SHALL return HTTP 400 with an error response identifying the field, and SHALL change nothing.
8. IF the target user does not exist in the User_Pool, THEN THE Admin_Service SHALL return HTTP 404 and SHALL change nothing.
9. IF the target user exists in the User_Pool but has no User_Profile, THEN THE Admin_Service SHALL create the User_Profile from the Cognito attributes with `profile` equal to the first of `Administrador`, `Policia`, `Denunciante`, `Reportador` that matches a group of the user, before applying the status change.
10. IF the submitted status equals the current status of the target user, THEN THE Admin_Service SHALL return HTTP 200 with the unchanged User_Profile and SHALL NOT call Cognito or write an Activity_Event.
11. IF an Administrator submits `DISABLED` for the Administrator's own `userSub`, THEN THE Admin_Service SHALL return HTTP 409 with the error code `CANNOT_DISABLE_SELF` and SHALL change nothing.
12. IF the target user is the only enabled member of the group `Administrador` (counted with Cognito `ListUsersInGroup`), THEN THE Admin_Service SHALL return HTTP 409 with the error code `LAST_ADMIN` for a `DISABLED` request and SHALL change nothing.
13. IF a Cognito call or the Users_Table update fails during a status change, THEN THE Admin_Service SHALL attempt to revert the steps already completed, SHALL return HTTP 502 with the name of the failing step, and SHALL log the failure.
14. WHEN a request to `PUT /admin/users/{userSub}/status` fails more than one check, THE Admin_Service SHALL return the response of the first failed check in this order: HTTP 401, HTTP 403, HTTP 400, HTTP 404, HTTP 409.
15. WHILE a User_Profile has `status` equal to `DISABLED`, THE Shared_Library SHALL reject every authenticated request of that user to any route (except routes whose `auth` is not true) with HTTP 403 and the error code `USER_DISABLED`, and the handler SHALL NOT execute. A caller without a User_Profile SHALL be treated as enabled.
16. WHILE a user is disabled, THE Platform SHALL leave the Cases, Sightings, and Publish_Results of that user unchanged.
17. WHEN an Administrator requests `GET /admin/stats` or `GET /admin/users/{userSub}/stats` with the query parameters `from` and `to` in `YYYY-MM-DD` format, THE Admin_Service SHALL return HTTP 200 with the counts of Activity_Events whose day is within the Statistics_Range (all users for `/admin/stats`, only the target user for the per-user route).
18. WHEN `from` and `to` are omitted, THE Admin_Service SHALL use the last 30 days ending today (UTC) as the Statistics_Range.
19. IF `from` or `to` is not a valid date, `from` is later than `to`, or the Statistics_Range is longer than 92 days, THEN THE Admin_Service SHALL return HTTP 400 with an error response identifying the parameter, and SHALL NOT return any count.
20. IF the target user of `GET /admin/users/{userSub}/stats` does not exist in the Users_Table, THEN THE Admin_Service SHALL return HTTP 404.
21. THE statistics response SHALL contain `from`, `to`, and the following counts: `casesCreated`; `statusChanges`; `publishAttempts` with a total and a count per channel (`facebook`, `whatsapp`, `tiktok`) and per result (`success`, `failed`, `not_configured`); `sightingsReported`; `notifications` with a count per channel (`email`, `whatsapp`) and per result (`sent`, `failed`, `skipped`); and `posterGenerations` with a count per result (`success`, `failed`). Counts with no events SHALL be 0.
22. THE Platform SHALL write one Activity_Event to the Activity_Table, attributed to the stated `userSub`, for each of these transactions: a stored Case (Cases_Service, the creator); a Case status change that is not a no-op (Cases_Service, the author); a publish or retry attempt per channel with channel and result (Publisher_Service, the requester); a stored Sighting (Sightings_Service, the reporter); a notification attempt per channel with result (Notifier_Service, the Case_Owner); a Poster generation with result (Poster_Service, the requester).
23. THE Platform SHALL write each Activity_Event with a direct DynamoDB write by the Lambda that performs the transaction, and SHALL use no message queue.
24. IF writing an Activity_Event fails, THEN THE Lambda SHALL log the failure and SHALL return the response of the transaction unchanged.
25. THE Platform SHALL NOT count Verification_Code messages of Requirements 20 and 22 as notifications.
26. THE Admin_Service SHALL compute the statistics by reading the Activity_Table with `userSub` and an `eventKey` range for the per-user route, and with `day-eventKey-index` for the global route.
27. IF a caller who is not in the group `Administrador` requests a route of this requirement, THEN THE Admin_Service SHALL return HTTP 403 and SHALL NOT return or modify any data.

### Requirement 22: Case Registration Verification through Kapso

**User Story:** As a Complainant, I want to confirm a new WhatsApp code each time I register a case, so that only I can register cases with my verified phone.

#### Acceptance Criteria

1. WHEN an authenticated Complainant whose User_Profile has `whatsappVerified` equal to true submits `POST /cases/verification/request`, THE Users_Service SHALL generate a 6-digit Verification_Code (digits 0 to 9, leading zeros allowed) with a cryptographically secure random generator and SHALL send it through Kapso as a plain text WhatsApp message (message type `text`, without a template) to the `phone` of the User_Profile.
2. WHEN Kapso accepts the Verification_Code for delivery, THE Users_Service SHALL store in the Verifications_Table, under the key `userSub` and `purpose` equal to `CASE_CREATION`, the keyed hash of the code, the phone, the expiry (10 minutes after issuance), a failed-attempt counter of 0, and `ttl` equal to 1 hour after issuance, and SHALL return HTTP 200 with `expiresAt` and `resendAvailableAt` in UTC ISO 8601 format and without the code.
3. WHEN a new Verification_Code of purpose `CASE_CREATION` is issued, THE Users_Service SHALL invalidate the previous Verification_Code and any unused Case_Token of the same user and purpose.
4. IF the user requests a new case code less than 60 seconds after the previous case code request, THEN THE Users_Service SHALL return HTTP 429 with the error code `RESEND_TOO_SOON` and the number of seconds to wait, and SHALL NOT send a message.
5. IF the user has requested 5 case codes within the previous 60 minutes, THEN THE Users_Service SHALL return HTTP 429 with the error code `CODE_REQUEST_LIMIT_EXCEEDED` and the number of seconds until the next request is allowed, and SHALL NOT send a message.
6. IF Kapso reports that the phone number is not a registered WhatsApp number, or returns the error code 131030 (recipient not in the allowed list), THEN THE Users_Service SHALL return HTTP 422 with the error code `WHATSAPP_NUMBER_INVALID`, and IF Kapso is unavailable, returns another error, or does not answer within 10 seconds, THEN THE Users_Service SHALL return HTTP 502 with the error code `WHATSAPP_PROVIDER_ERROR`, and in both cases THE Users_Service SHALL store no Verification_Code and SHALL NOT count the request against the limits of criteria 4 and 5.
7. IF a user who is not a Complainant (including a Reporter who is not also a Complainant, a Police_User, and an Administrator) calls `POST /cases/verification/request` or `POST /cases/verification/confirm`, THEN THE Users_Service SHALL return HTTP 403, SHALL send no message, and SHALL store nothing.
8. WHEN an authenticated Complainant submits `POST /cases/verification/confirm` with a `code` of exactly 6 digits that equals the active Verification_Code of purpose `CASE_CREATION`, whose expiry has not passed, and whose stored phone equals the current `phone` of the User_Profile, THE Users_Service SHALL generate a Case_Token with a cryptographically secure random generator, SHALL store only its keyed hash with the token expiry (10 minutes after confirmation) on the same Verifications_Table item, SHALL delete the stored code hash, and SHALL return HTTP 200 with `caseToken` and `expiresAt`.
9. IF the submitted code is not exactly 6 digits or the field is missing, THEN THE Users_Service SHALL return HTTP 400 with an error response identifying the `code` field and SHALL NOT count it as a failed attempt.
10. IF the submitted code is well-formed but wrong, THEN THE Users_Service SHALL increment the failed-attempt counter and return HTTP 400 with the error code `CODE_INCORRECT` and the number of attempts remaining, IF the counter reaches 5, THEN THE Users_Service SHALL invalidate the Verification_Code and return HTTP 429 with the error code `CODE_ATTEMPTS_EXCEEDED`, and IF the code has expired or no active code exists, THEN THE Users_Service SHALL return HTTP 400 with the error code `CODE_EXPIRED` or `CODE_NOT_FOUND` respectively.
11. THE Cases_Service SHALL read the `caseToken` of `POST /cases` from a body field of 43 base64url characters and SHALL NOT accept the Case_Token from any other source.
12. WHEN `POST /cases` carries a `caseToken`, THE Cases_Service SHALL accept the token only if all of these conditions hold: the keyed hash of the token equals the stored hash (constant-time comparison) of the item of the caller with `purpose` equal to `CASE_CREATION`, the token expiry has not passed, the token has no used-timestamp, the phone bound to the token equals the current `phone` of the caller's User_Profile, and the User_Profile has `whatsappVerified` equal to true.
13. IF the `caseToken` field is missing, THEN THE Cases_Service SHALL return HTTP 403 with the error code `CASE_TOKEN_REQUIRED`, and IF the token fails any condition of criterion 12 (including an expired, already used, malformed, or foreign token), THEN THE Cases_Service SHALL return HTTP 403 with the error code `CASE_TOKEN_INVALID`, and in both cases THE Cases_Service SHALL NOT store the Case, write a Case_History entry, or invoke the Notifier_Service or the Publisher_Service.
14. WHEN the Cases_Service stores a Case, THE Cases_Service SHALL consume the Case_Token and write the Case in one DynamoDB transaction whose token condition requires that the token hash matches, the token has no used-timestamp, and the token expiry has not passed, so that one Case_Token authorizes the creation of at most one Case, including when two requests with the same token arrive at the same time (one request succeeds and the other returns HTTP 403 `CASE_TOKEN_INVALID`).
15. IF a `POST /cases` request fails payload validation, THEN THE Cases_Service SHALL leave the Case_Token unconsumed and valid until its expiry.
16. WHEN the Complainant needs to register another Case, THE Platform SHALL require a new Verification_Code request and confirmation, because a consumed Case_Token cannot authorize a second Case.
17. THE Platform SHALL require a Case_Token only for `POST /cases`, and SHALL require no Case_Token for status changes, Case data updates, publishing, publish retries, Sightings, or any other action.
18. THE Users_Service SHALL apply to the Verification_Codes of purpose `CASE_CREATION` the same format (6 digits), expiry (10 minutes), resend interval (60 seconds), request limit (5 per 60 minutes), attempt limit (5), keyed-hash storage, and constant-time comparison as Requirement 20 and Requirement 17, and SHALL count the limits of each purpose separately.
19. WHEN a Complainant changes the `phone` (Requirement 19 criterion 14), THE Users_Service SHALL invalidate the Verification_Code and the unused Case_Token of purpose `CASE_CREATION` of that user.
20. THE Platform SHALL use no message queue for sending or checking Verification_Codes and Case_Tokens.
