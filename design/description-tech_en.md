# Belen Star technologies, ordered by importance

Sources: `design/architecture.md`, the `package.json` files, `pom.xml`, `pubspec.yaml`, the `install/` scripts (including `deploy-web.ps1`) and the SQL schema in `database/oracle`.

## Application core

1. **Flutter (Dart, Flutter Web)**: the only client, with a public portal and an authenticated app. It uses `flutter_bloc` for state and `go_router` for navigation. It uses `dio` for HTTP calls, `flutter_map` and `geolocator` for maps and location, `fl_chart` for charts, `file_picker` to upload photos, `url_launcher` to open videos and `intl` for languages. The map includes a sighting detail panel with the reporter's data, contact details and photos or videos.
2. **AWS Lambda with Node.js 20**: the whole business backend. Each Lambda covers one area: `users`, `cases`, `sightings`, `poster`, `report`, `publisher`, `notifier`, `admin`, `auth_trigger`, `replicator`, `backfiller` and `reconciler`. Common code lives in `lambdas/shared`.
3. **Amazon DynamoDB**: the main database. It stores cases, history, sightings, users, verifications (with TTL), activity and claimed phone numbers.
4. **Amazon API Gateway (REST)**: the entry point. It generates the OpenAPI definition from `routes.json` (25 routes) and validates the Cognito JWT on protected routes. `GET /public/cases` is public.
5. **Amazon Cognito**: handles sign-up, login and groups (Administrador, Policía, Denunciante, Reportador). It uses triggers (`auth_trigger`) on PreSignUp, PostConfirmation, PreAuthentication and PostAuthentication.
6. **Amazon S3 (data)**: stores photos, evidence and posters in a private bucket, accessed through presigned URLs. A second bucket stores the Oracle wallet.
7. **Amazon CloudFront**: serves the Flutter Web frontend over HTTPS (redirects HTTP to HTTPS). It reaches the web bucket with Origin Access Control (OAC). It returns `index.html` on 403 and 404 errors for the SPA's deep routes. It is invalidated with `/*` on every deployment.
8. **Amazon S3 (web hosting)**: a private bucket, with Block Public Access enabled and encryption, that stores the `flutter build web` output. Only CloudFront reads it, through a policy that restricts access to the distribution ARN. Hashed files carry `Cache-Control: immutable` and entry files (`index.html`, `flutter_bootstrap.js`, etc.) carry `no-cache`.

## Differentiating features

9. **Amazon Rekognition**: face recognition. `IndexFaces` indexes case photos and `CompareFaces` compares sighting photos.
10. **Kapso (WhatsApp)**: sends the OTP verification code, notifications and WhatsApp posts.
11. **Oracle Autonomous Database (26ai)**: the relational backup and query replica, with the `BELENSTAR` schema, `V_*` and `VR_*` views, and an mTLS connection with a wallet. Synchronization is optional. The `oracledb` client uses version 26.
12. **DynamoDB Streams**: capture changes (`NEW_AND_OLD_IMAGES`) for cases, sightings and history. They feed the `replicator` Lambda, which runs a conditional `MERGE` into Oracle.
13. **JasperReports (Java 17 and Maven)**: generates the PDFs for the case record and sightings from `.jrxml` templates. It runs in the Java Lambda `jasper_renderer`, which `report` invokes. It uses PDFBox and the S3 SDK.
14. **Amazon SES**: sends email notifications from `notifier`.
15. **Map tiles (OpenStreetMap, CARTO and a configurable provider)**: `flutter_map` loads tiles from a provider defined at build time with `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK` and `TILE_ATTRIBUTION`. If they are missing, it uses CARTO tiles with OpenStreetMap data and api.thunderforest.com.

## Publishing and social networks

16. **Facebook Graph API**: publishes case posters on Facebook.
17. **PNG poster generation with QR**: the `poster` Lambda creates the poster with bundled fonts. The `qrcode` library generates the QR code.

## Operations and synchronization

18. **AWS Secrets Manager**: stores the wallet password and the application credentials for Oracle.
19. **Amazon SQS (DLQ)**: dead-letter queue for permanent replication errors, with no personal data.
20. **Amazon CloudWatch**: EMF metrics and synchronization alarms.
21. **Amazon SNS**: notifies when a synchronization alarm fires (`sync-alarms`).
22. **Amazon EventBridge Scheduler**: runs the `reconciler` periodically. The reconciler compares DynamoDB with Oracle and repairs differences.
23. **AWS IAM**: least-privilege roles and policies, defined in `install/iam-policy.json` and `trust-policy.json`.
24. **AWS CLI**: the frontend deployment uses it to create the bucket and the distribution, sync with S3 and invalidate CloudFront.

## Development and testing tools

25. **Kiro IDE**: the AI-assisted development environment used to build the project. The specs for each feature are in `.kiro/specs`, and the Flutter and Dart skills are in `.agents/skills`.
26. **PowerShell**: the scripts `install/deploy.ps1`, `install/deploy-web.ps1`, `destroy.ps1` and `oracle-install.ps1` deploy the infrastructure and the frontend with the AWS CLI. `deploy-web.ps1` builds Flutter Web with `--dart-define` and publishes it to S3 and CloudFront.
27. **Node.js `node --test` and `fast-check`**: unit and property-based tests for the backend.
28. **Flutter tests**: `bloc_test`, `mocktail`, `http_mock_adapter`, `glados` and `fake_async`.
29. **JUnit 5**: tests for the Java Lambda.
30. **Mermaid and Markdown**: architecture documentation in `design/`.

## Notes

- **Order:** this is our own criterion, from what sustains the application to what supports it.
- **Flutter Web hosting:** private S3 behind CloudFront with OAC, deployed with `install/deploy-web.ps1`. Amplify is not used.
- **TikTok:** removed from this stage. Its publishing is not implemented.
- **Oracle version:** "26ai" does not appear explicitly in the code. The only evidence is that the `oracledb` client is 26.x and that the database is Autonomous Database.
- **Services with no trace:** there is no Bedrock, Textract or Translate.
