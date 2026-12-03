# PDF report with JasperReports

`GET /cases/{caseId}/report` generates a PDF with the missing person's record and one sheet per sighting
(reporter data and thumbnails). Access: Staff (Administrador, Policía) and the case owner, the same as the poster.

```
API Gateway -> Node Lambda `report` -> invokeSync -> Java Lambda `jasper-renderer` (alias live, SnapStart)
                 |  reads cases, sightings, users          |  reads photos from S3, writes reports/{caseId}.pdf
                 v                                         v
          Presigned URL (900 s) <------------ { reportKey, pages, warnings }
```

## API response

200: `{ reportKey, reportUrl, expiresInSeconds: 900, sightingsCount, pages, warnings }`

Errors: 401, 403 (neither Staff nor owner), 404 (case does not exist), 405 (method other than GET).
Generation failures: `{ error, step, message }` with `step` set to `report_generation_failed` (500) or `report_store_failed` (502).
Each call generates a new PDF and records the `REPORT_GENERATED` activity event (`result`: `success` or `failed`),
which appears in the statistics as `reportGenerations`.

## Language (`lang`)

`GET /cases/{caseId}/poster` and `GET /cases/{caseId}/report` accept the `lang` query parameter with the values
`es` or `en`. It controls the language of labels, error messages and date format of the poster and the PDF.

Resolution order (`langFromEvent` in `lambdas/poster/index.js` and `lambdas/report/index.js`, values normalized
with `resolveLang` from `lambdas/shared/i18n.js`):

1. `queryStringParameters.lang`, if not empty.
2. First tag of the `Accept-Language` header (the remaining tags and the `q` values are ignored; the header name is
   case-insensitive).
3. The event's `lang` field, for direct invocation (for example, the publisher calling the poster).
4. `es` by default.

Normalization: `en`, `EN`, `en-US` and `en_GB` give `en`. Any other value (empty, `fr`, `es-MX`, non-string) gives `es`.
An unsupported `lang` value in the query results in `es` and does not fall through to `Accept-Language`.
Dates: `en` uses `en-US` and `es` uses `es-GT`.

## Node -> Java contract

Built by `lambdas/shared/reportData.js` (`buildReportPayload`) and consumed by `ReportHandler`.

```json
{
  "caseId": "uuid",
  "outputKey": "reports/{caseId}.pdf",
  "qr": "{\"v\":1,...}",
  "lang": "es",
  "record": { "...text fields of the record...", "sightings": [ { "...sighting fields..." } ] }
}
```

- `outputKey` must match `^reports/[A-Za-z0-9._-]+\.pdf$`.
- `lang` (`es` or `en`) goes at the top level, next to `caseId`, `outputKey` and `qr`. `buildReportPayload` always
  sends it already resolved. `ReportHandler` uses `input.lang`; if missing it uses `record.lang`. If both are missing,
  empty or not `es`/`en` (`en-XX` is accepted as `en`, case-insensitive), `ReportService` uses `es`. It selects the
  PDF labels (`ReportLabels`) and the locale; the values in `record` already arrive formatted in the requested language.
- All values in `record` and in each sighting are already formatted strings (dates in `America/Guatemala`
  or `TZ_NAME`). If any is missing, Java uses an empty string.
- `record`: `caseId, caseShort, statusText, fullName, nicknames, ageText, gender, heightText, physicalText, marks,
  lastSeenText, address, clothing, circumstances, urgentMedication ("true"/"false"), medicalText, legalText,
  complainantText, contact, photoKey, sightingsCount, generatedAtText`.
- `sightings[]`: `number, seenAtText, reportedAtText, address, coordsText, description, matchText, likelyMatch
  ("true"/"false"), reporterName, reporterEmail, reporterPhone, mediaNote, thumb1..thumb4` (S3 keys of images).
- Reporter: first the data on the sighting itself, then the profile from the `users` table, then "Not available".
- Up to 100 sightings are included (most recent first), with up to 4 thumbnails each. Videos are not
  included and are noted in `mediaNote`.

Java output: `{ reportKey, pages, warnings }` or `{ error, step, message }` (it never throws).
`warnings` counts the images that could not be read or decoded; the PDF is still generated with a blank box.
`step`: `report_payload_invalid`, `report_generation_failed`, `report_store_failed`.

## Templates

`lambdas/jasper-renderer/src/main/reports/`

| File | Content |
|---|---|
| `ficha_caso.jrxml` | Page 1: photo, data, last seen, clothing, urgent medication alert, QR. Then a page break and the sightings subreport. |
| `avistamientos.jrxml` | One sheet per sighting (text on the left, 2x2 thumbnails on the right). With no data it shows "No sightings reported". |

The `.jrxml` files are compiled to `.jasper` during the build (`ReportCompiler`, `process-classes` phase). To edit the design:
change the `.jrxml` and run `mvn test` in `lambdas/jasper-renderer`; the tests leave sample PDFs in
`target/test.pdf`, `target/test-sin-foto.pdf` and `target/test-20.pdf`. The Noto Sans fonts are taken from
`lambdas/poster/fonts` (`deploy.ps1` downloads them) and embedded with `Identity-H` encoding.

## Deployment

`install/deploy.ps1` needs JDK 17 or later and Apache Maven. Set `$JavaHome` in `install/config.ps1`
(or `JAVA_HOME`). The Java function uses the `java17` runtime, 1536 MB, 60 s and SnapStart; the script publishes a version and
points the `live` alias to it, which is what `report` invokes (`FN_REPORT_RENDERER`).

Tests: `npm test` (Node) and `mvn test` in `lambdas/jasper-renderer` (Java, with `JAVA_HOME` pointing to a JDK 17).
`install/validate.ps1` checks the endpoint end to end (200 for owner and Staff, 403 for another user,
PDF download).

## Known limits

- API Gateway cuts responses at 29 s. With 20 sightings, local rendering takes about 2 s;
  reading images from S3 and the cold start add to that in AWS.
- Java on Lambda uses embedded fonts and `java.awt.headless=true` (`JAVA_TOOL_OPTIONS`). Check the first deployed
  PDF, because it was not tested on the Lambda runtime from this machine.
