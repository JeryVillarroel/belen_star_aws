# Reporte PDF con JasperReports

`GET /cases/{caseId}/report` genera un PDF con la ficha de la persona desaparecida y una ficha por avistamiento
(datos del reportante y miniaturas). Acceso: Staff (Administrador, Policía) y dueño del caso, igual que el afiche.

```
API Gateway -> Lambda Node `report` -> invokeSync -> Lambda Java `jasper-renderer` (alias live, SnapStart)
                 |  lee cases, sightings, users           |  lee fotos de S3, escribe reports/{caseId}.pdf
                 v                                        v
          URL prefirmada (900 s) <------------ { reportKey, pages, warnings }
```

## Respuesta de la API

200: `{ reportKey, reportUrl, expiresInSeconds: 900, sightingsCount, pages, warnings }`

Errores: 401, 403 (ni Staff ni dueño), 404 (caso inexistente), 405 (método distinto de GET).
Fallos de generación: `{ error, step, message }` con `step` `report_generation_failed` (500) o `report_store_failed` (502).
Cada llamada genera un PDF nuevo y registra el evento de actividad `REPORT_GENERATED` (`result`: `success` o `failed`),
que aparece en las estadísticas como `reportGenerations`.

## Contrato Node -> Java

Lo arma `lambdas/shared/reportData.js` (`buildReportPayload`) y lo consume `ReportHandler`.

```json
{
  "caseId": "uuid",
  "outputKey": "reports/{caseId}.pdf",
  "qr": "{\"v\":1,...}",
  "record": { "...campos de texto de la ficha...", "sightings": [ { "...campos del avistamiento..." } ] }
}
```

- `outputKey` debe cumplir `^reports/[A-Za-z0-9._-]+\.pdf$`.
- Todos los valores de `record` y de cada avistamiento son cadenas ya formateadas (fechas en `America/Guatemala`
  o `TZ_NAME`). Si falta alguno, Java usa cadena vacía.
- `record`: `caseId, caseShort, statusText, fullName, nicknames, ageText, gender, heightText, physicalText, marks,
  lastSeenText, address, clothing, circumstances, urgentMedication ("true"/"false"), medicalText, legalText,
  complainantText, contact, photoKey, sightingsCount, generatedAtText`.
- `sightings[]`: `number, seenAtText, reportedAtText, address, coordsText, description, matchText, likelyMatch
  ("true"/"false"), reporterName, reporterEmail, reporterPhone, mediaNote, thumb1..thumb4` (claves S3 de imágenes).
- Reportante: primero los datos del propio avistamiento, luego el perfil de la tabla `users`, luego "No disponible".
- Se incluyen hasta 100 avistamientos (los más recientes primero), con hasta 4 miniaturas cada uno. Los videos no se
  incluyen y se indican en `mediaNote`.

Salida de Java: `{ reportKey, pages, warnings }` o `{ error, step, message }` (nunca lanza).
`warnings` cuenta las imágenes que no se pudieron leer o decodificar; el PDF se genera igual con el recuadro en blanco.
`step`: `report_payload_invalid`, `report_generation_failed`, `report_store_failed`.

## Plantillas

`lambdas/jasper-renderer/src/main/reports/`

| Archivo | Contenido |
|---|---|
| `ficha_caso.jrxml` | Página 1: foto, datos, última vez visto, vestimenta, alerta de medicación urgente, QR. Luego un salto de página y el subreporte de avistamientos. |
| `avistamientos.jrxml` | Una ficha por avistamiento (texto a la izquierda, miniaturas 2x2 a la derecha). Sin datos muestra "Sin avistamientos reportados". |

Los `.jrxml` se compilan a `.jasper` en el build (`ReportCompiler`, fase `process-classes`). Para editar el diseño:
cambie el `.jrxml` y ejecute `mvn test` en `lambdas/jasper-renderer`; las pruebas dejan PDFs de muestra en
`target/test.pdf`, `target/test-sin-foto.pdf` y `target/test-20.pdf`. Las fuentes Noto Sans se toman de
`lambdas/poster/fonts` (las descarga `deploy.ps1`) y se incrustan con codificación `Identity-H`.

## Despliegue

`install/deploy.ps1` necesita JDK 17 o superior y Apache Maven. Configure `$JavaHome` en `install/config.ps1`
(o `JAVA_HOME`). La función Java usa runtime `java17`, 1536 MB, 60 s y SnapStart; el script publica una versión y
apunta el alias `live`, que es lo que invoca `report` (`FN_REPORT_RENDERER`).

Pruebas: `npm test` (Node) y `mvn test` en `lambdas/jasper-renderer` (Java, con `JAVA_HOME` en un JDK 17).
`install/validate.ps1` comprueba el endpoint de extremo a extremo (200 para dueño y Staff, 403 para otro usuario,
descarga del PDF).

## Límites conocidos

- API Gateway corta las respuestas a los 29 s. Con 20 avistamientos el renderizado local tarda cerca de 2 s;
  la lectura de imágenes desde S3 y el arranque en frío se suman en AWS.
- Java en Lambda usa fuentes embebidas y `java.awt.headless=true` (`JAVA_TOOL_OPTIONS`). Verifique el primer PDF
  desplegado, porque no se probó en el runtime de Lambda desde este equipo.
