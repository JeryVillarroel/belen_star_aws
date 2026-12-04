# Belen Star

[Leer en español](README_es.md)

## Inspiration and Problem

When a family member or loved one goes missing for any reason, the speed of reporting the disappearance, the number of people who can see that notice, and the way you can follow up on possible sightings are essential. I have lived this situation up close and can attest that, with the help of the community, a missing loved one can be found.

Today, notices are scattered across loose messages, sightings arrive unverified, and there is no ordered history to help the family and the police reconstruct where the person has been.

## What Is Belen Star?

Belen Star is a platform that helps you register missing person cases and send notices about missing people through Facebook and WhatsApp. It also receives reports of possible sightings, which include a facial recognition analysis to estimate the probability of a positive identification. It generates a tracking map of those sightings in chronological order, which improves traceability of the location of the missing person. It also includes a profile that police institutions can use to follow these cases and the reports the community submits about them.

### User profiles

| Group | What it does |
|---|---|
| Denunciante (Reporter of the case) | Creates and edits cases (verified with a WhatsApp code), generates posters and PDFs, publishes and retries publications. |
| Reportador (Sighting reporter) | Views cases and reports sightings with photo or video evidence. |
| Policía (Police) | Views cases and changes their status. |
| Administrador (Administrator) | Manages users, statistics, site content and the sync monitor. |

There is also a public portal (no login) with active cases sorted by proximity and country, plus supporting information: emergency contacts, guide and FAQ.

### Main features

- **Case registration** with photos, change history and statuses.
- **Publishing** the poster (PNG with QR code) to Facebook and WhatsApp, with a per-channel result (`success`, `failed`, `not_configured`) and retry.
- **Sightings with facial recognition:** Amazon Rekognition compares the sighting photo with the case photo and sets `likelyMatch` based on a threshold.
- **Chronological tracking map**, with sighting detail (reporter, contact, photos or videos).
- **PDF documents** of the case sheet and sightings, in Spanish or English (`lang` parameter).
- **Notifications** to the case owner by email (SES) and WhatsApp (Kapso).
- **Bilingual interface** (es/en) and an optional Oracle replica for querying and backup.

## Technologies Used in Belen Star

| Area | Technology |
|---|---|
| Client | Flutter Web (Dart) with `flutter_bloc`, `go_router`, `dio`, `flutter_map`, `geolocator`, `fl_chart` |
| Backend | AWS Lambda (Node.js 20, one Lambda per area) and shared code in `lambdas/shared` |
| API | Amazon API Gateway REST, generated as OpenAPI from `routes.json` |
| Identity | Amazon Cognito (groups and triggers) |
| Data | Amazon DynamoDB (8 tables, TTL on verifications) and private Amazon S3 with presigned URLs |
| Web hosting | Private S3 + Amazon CloudFront with Origin Access Control |
| AI | Amazon Rekognition (`IndexFaces`, `CompareFaces`) |
| Messaging | Amazon SES (email) and Kapso (WhatsApp) |
| Publishing | WhatsApp through Kapso, Facebook Graph API and PNG posters with QR (`qrcode`) |
| Documents | JasperReports in a Java 17 Lambda with Maven |
| Replica | Oracle Autonomous Database 26ai (`BELENSTAR` schema, mTLS), DynamoDB Streams, Secrets Manager, SQS (DLQ), CloudWatch, SNS and EventBridge Scheduler |
| Maps | OpenStreetMap, CARTO or configurable tile provider |
| Security and operations | Least-privilege IAM, AWS CLI and PowerShell deployment scripts |
| Testing | `node --test` and `fast-check`, `bloc_test`, `mocktail`, `glados`, JUnit 5 |
| Development | Kiro IDE, specs in `.kiro/specs`, Mermaid and Markdown for documentation |

## Architecture

Serverless platform on AWS:

```
Flutter Web --JWT--> API Gateway REST (Cognito authorizer) --> Node.js Lambdas --> DynamoDB / S3
                                                                  |-> Rekognition (IndexFaces / CompareFaces)
                                                                  |-> notifier -> SES + Kapso (WhatsApp)
                                                                  |-> publisher -> poster -> Facebook / WhatsApp (Kapso)
                                                                  |-> report -> jasper-renderer (Java) -> S3
DynamoDB Streams (cases, sightings, history) -> replicator -> Oracle ADB
```

Key points:

- **Frontend:** private S3 bucket behind CloudFront with OAC.
- **API:** 36 routes defined in `api_gateway/routes.json`. Only `GET /public/cases` and `GET /public/info-content` are public. All others validate the Cognito JWT.
- **Backend check order:** 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, group permission and ownership.
- **Creating a case:** the Denunciante confirms a fresh WhatsApp code and receives a single-use `caseToken` (10 minutes) that `POST /cases` consumes in a transaction.
- **Files:** uploaded directly to S3 with a presigned URL, then confirmed through the API.
- **Lambda-to-Lambda calls:** synchronous (`report` → `jasper-renderer`, `publisher` → `poster`) or asynchronous with `InvocationType: Event` (`notifier`, `publisher`). There are no queues in the business flow. The only queue is the replica DLQ.
- **Oracle 26ai replica:** DynamoDB remains the source of truth. `replicator` applies a conditional `MERGE` by `LAST_SEQ`, `backfiller` does the initial load and `reconciler` compares and repairs differences. Sensitive data (`caseToken`, `codeHash`, `tokenHash`) is never replicated.
- **Security:** private buckets with Block Public Access and TLS only, CORS limited to `CORS_ORIGIN`, logs without personal data and masked `VR_*` views.
- **Deployment:** `install/deploy.ps1` (backend), `install/deploy-web.ps1` (frontend), `validate.ps1` and `destroy.ps1`. Secrets are passed by parameter, environment variable or hidden prompt.

## How Was Kiro Used to Develop Belen Star?

- **Spec-driven development (SDD):** each feature or fix has its folder in `.kiro/specs/<name>/` with requirements (or `bugfix.md`), design and tasks. That order was followed and `tasks.md` was kept up to date.
- **Project rules (steering):** a definitions and architecture rule set the repository structure, the backend, API, Flutter and Oracle conventions, and the security rules. Every session started with the same context.
- **Specialized skills:** the Flutter and Dart skills (`.agents/skills`, `.kiro/skills`) guided design, accessibility, testing and client architecture.
- **Hooks:** a Kiro Hook was implemented to automatically update the documentation regarding the technologies used whenever deployment files were modified.
- **Memories:** specific "memories" were created to store deployment rules, which, following several rounds of testing, functioned exactly as intended.
- **MCP:** MCP servers, specifically the SQLcl MCP server and `aws-mcp`, were used to connect to the Oracle database and AWS services.
- **Reviewer:** Kiro Reviewer was employed to scan for security vulnerabilities in the code prior to version control. This was a critical step, given that some configuration files potentially contained sensitive or confidential information.
- **Extensions:** the Oracle "SQL Developer" extension was installed using a `.vsix` file.
- **Independent session per spec:** each spec was worked in its own session, which allowed progress across different technologies (Flutter, Node.js, Java, Oracle, AWS scripts) without mixing contexts.
- **Deployment utilities:** with Kiro, PowerShell scripts were built that deploy and update the software in stages, with validation (`validate.ps1`) and a check that configuration holds no secrets.
- **Tests and documentation:** every logic change came with new or updated tests, and the Mermaid diagrams in `design/` were kept next to the code. A Kiro Hook was also used to keep the Technologies Used documentation up to date.

## Challenges and Achievements I Am Proud Of

I am very proud of having integrated all these technologies into a single project. That also means I now have solid knowledge of them, and building Belen Star forced me to learn many new things along the way, and quickly.
I also believe I have used Kiro and the tools it offers efficiently to build an application that stays true to my vision of its functionality and goals.

## What Have I Learned?

Thanks to Kiro, software development felt like working with a full team of experts. Developing with SDD produces orderly, documented software that makes it easier to implement, fix and deploy applications. 

Creating additional tools or scripts, separate from the application, helps in managing tasks such as software deployment and updates; furthermore, these should include validation stages as part of their implementation—I believe this is an excellent practice.

Using Skills to implement specialized tasks across multiple technologies seemed like it would be very complicated, but with Kiro and independent "Specs" sessions it was very easy to implement.

## What Is Next for Belen Star?

I hope to push Belen Star into production so it helps improve the chances of finding missing people.
There are still challenges to get there, such as formalizing the project as an organization and spreading the word so the tool can be used, among other related matters. But everything starts with a first step, and this first step taken at Kiroween 2026 is really a leap that drives me to make Belen Star a reality.
I also enjoy software development, so I want to improve the user interface and add other notification channels that expand the reach of the posts.

## Repository Structure

| Folder | Content |
|---|---|
| `lambdas/` | One Lambda per area (Node.js 20, CommonJS) and `jasper-renderer` (Java 17 + Maven). Shared code in `lambdas/shared/`. |
| `api_gateway/` | `routes.json` (source of truth for routes), OpenAPI generator and validator. |
| `cognito/` | User pool, app client and groups. |
| `database/` | DynamoDB table definitions (`*.table.json`) and the numbered Oracle DDL in `database/oracle/`. |
| `flutter_client/` | Flutter Web client. |
| `install/` | PowerShell deployment scripts (`deploy.ps1`, `deploy-web.ps1`, `validate.ps1`, `destroy.ps1`, `oracle-install.ps1`). |
| `tests/` | Backend tests with `node --test` and `fast-check`. |
| `design/` | Architecture documentation (Mermaid + Markdown), in Spanish and English. |
| `.kiro/specs/` | Requirements, design and tasks of each feature. |

## Getting Started

Prerequisites, configuration and step-by-step deployment of the backend and the frontend are described in [INSTALL_en.md](INSTALL_en.md) (Spanish: [INSTALL.md](INSTALL.md)).

Run the backend tests:

```powershell
npm install
npm test
```

Run the client tests:

```powershell
cd flutter_client
flutter test
```

`install/validate.ps1` runs contract and end-to-end tests against real AWS resources. Run it only on an account you are willing to use for testing.

## Documentation

| Document | Content |
|---|---|
| [design/architecture_en.md](design/architecture_en.md) | Detailed diagrams and flows (create case, publishing, sightings, sync, deployment). |
| [design/description-tech_en.md](design/description-tech_en.md) | Technology inventory ordered by importance. |
| [design/report-contract_en.md](design/report-contract_en.md) | PDF contract and `lang` parameter. |
| [design/project-overview_en.md](design/project-overview_en.md) | Project overview (this README content). |

Spanish versions: the same files without the `_en` suffix.

## Security

- Secrets, wallets, `.env` files and `install/.outputs.json` are not versioned. `install/config.ps1` holds no secrets.
- Do not publish personal data (phone, email, location) in logs, issues or screenshots.

## License

See [LICENSE](LICENSE).