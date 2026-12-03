---
inclusion: always
---

# Belen Star: definiciones y arquitectura

Plataforma serverless en AWS para publicar y buscar personas desaparecidas. El idioma del proyecto (documentación, mensajes, specs) es español, con soporte `es` y `en` en el cliente y en los PDF/carteles.

Documentos de referencia (leerlos antes de cambios grandes):
- `INSTALL.md`: prerrequisitos, configuración, instalación y despliegue (backend y frontend) paso a paso. Mantenerlo actualizado si cambian los scripts de `install/` o `config.example.ps1`.
- `design/architecture.md`: diagramas y flujos completos.
- `design/description-tech.md`: inventario de tecnologías.
- `design/report-contract.md`: contrato del PDF y parámetro `lang`.
- `.kiro/specs/*`: requisitos, diseño y tareas de cada funcionalidad.

## Estructura del repositorio

| Carpeta | Contenido |
|---|---|
| `lambdas/<nombre>/` | Una Lambda por área (Node.js 20, CommonJS): `users`, `cases`, `sightings`, `poster`, `report`, `publisher`, `notifier`, `admin`, `info-content`, `auth_trigger`, `replicator`, `backfiller`, `reconciler`. `jasper-renderer` es Java 17 + Maven. |
| `lambdas/shared/` | Código común (`http`, `auth`, `db`, `validate`, `media`, `i18n`, `log`, `invoke`, `verification`, etc.). Toda lógica reutilizable va aquí. |
| `api_gateway/` | `routes.json` es la fuente de verdad de las rutas. `build-openapi.js` genera el OpenAPI y `validate-api.js` lo valida. |
| `cognito/` | User pool, app client y grupos. |
| `database/*.table.json` | Definiciones de tablas DynamoDB. `database/oracle/` tiene el DDL numerado (`001_schema.sql`, `002_indexes.sql`, ...) de la réplica. |
| `flutter_client/` | Cliente Flutter Web. |
| `install/` | Scripts PowerShell de despliegue (`deploy.ps1`, `deploy-web.ps1`, `destroy.ps1`, `validate.ps1`, `oracle-install.ps1`) y `install/lib/`. |
| `tests/` | Pruebas del backend con `node --test` y `fast-check`. Fakes en `tests/helpers/`. |
| `design/` | Documentación de arquitectura (Mermaid + Markdown). |
| `aux_files/` | Herramientas auxiliares y prompts. No son parte del producto. |

## Arquitectura

```
Flutter Web --JWT--> API Gateway REST (authorizer Cognito) --> Lambdas Node.js --> DynamoDB / S3
                                                                  |-> Rekognition (IndexFaces / CompareFaces)
                                                                  |-> notifier -> SES + Kapso (WhatsApp)
                                                                  |-> publisher -> poster -> Facebook / Kapso
                                                                  |-> report -> jasper-renderer (Java) -> S3
DynamoDB Streams (cases, sightings, history) -> replicator -> Oracle ADB (opcional)
```

- Frontend: S3 privado + CloudFront con OAC. Amplify no se usa.
- Las llamadas entre Lambdas son síncronas (`report` -> `jasper-renderer`, `publisher` -> `poster`) o asíncronas con `InvocationType: Event` (`notifier`, `publisher`). No hay colas en el flujo de negocio. La única cola es la DLQ de la réplica.
- Los archivos se suben directo a S3 con URL prefirmada y luego se confirman por API.
- La réplica a Oracle es opcional (`OracleSyncEnabled`). DynamoDB sigue siendo la fuente de verdad.
- TikTok está retirado de esta etapa. No implementar su publicación.

## Dominio

- **Grupos de Cognito:** `Administrador`, `Policia`, `Denunciante`, `Reportador`. Staff = Administrador + Policía. Los permisos se resuelven con `can(user, ACTIONS.*, item)` de `shared/auth`.
- **Entidades DynamoDB:** `cases`, `history`, `sightings`, `users`, `verifications` (TTL), `activity`, `phone-claims`, `site-content`.
- **Orden de comprobación del backend:** 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permiso de grupo, propiedad.
- **WhatsApp:** solo `GET/PUT /users/me` y `POST /users/me/whatsapp/code|verify` funcionan sin WhatsApp verificado.
- **Crear caso:** el Denunciante pide y confirma un código nuevo (`/cases/verification/request` y `/confirm`). La confirmación devuelve un `caseToken` de un solo uso (10 min) que `POST /cases` consume en una transacción.
- **Avistamientos:** `CompareFaces` contra la foto del caso. `likelyMatch` depende de un umbral.
- **Portal público:** `GET /public/cases` es la única ruta sin auth. Ordena por cercanía y filtra por país.

## Convenciones de backend (Node.js)

- CommonJS con `'use strict';`. Handlers envueltos con `wrap` de `shared/http`. Errores con `HttpError(status, mensaje, details, { code, extra })`. Respuestas con `res()`.
- CORS solo desde `process.env.CORS_ORIGIN`. Nunca abrir a `*`.
- Registrar logs con `safeLog` (`shared/log`), sin PII ni tokens.
- Nombres de tabla desde `T` de `shared/db`. Bucket y URLs prefirmadas desde `shared/media`.
- Cada acción relevante se registra con `buildEvent` / `recordActivity`.
- Sin dependencias nuevas salvo necesidad clara. Cada Lambda tiene su `package.json`.
- Mensajes al usuario pasan por `shared/i18n` (`resolveLang`) cuando existe versión `es`/`en`.
- Datos sensibles (`caseToken`, `codeHash`, `tokenHash`) nunca se replican a Oracle ni se registran.

## Convenciones de API

- Agregar o cambiar una ruta se hace en `api_gateway/routes.json` (`method`, `path`, `fn`, `auth`, `summary`, opcionales `success`, `fields`, `query`) y se regenera el OpenAPI. No editar el OpenAPI generado a mano.
- Toda ruta nueva lleva `auth: true`, salvo decisión explícita.

## Convenciones del cliente Flutter

- Dart SDK `^3.14`, Flutter Web. Estado con `flutter_bloc` (+ `equatable`), navegación con `go_router`, HTTP con `dio`, mapas con `flutter_map` + `latlong2`.
- Estructura por feature en `lib/features/<feature>/{bloc,data,presentation}`. Código transversal en `lib/core/` (`network`, `auth`, `config`, `routing`, `theme`, `storage`, `validation`, `widgets`, `layout`, `util`). El cableado está en `lib/app_wiring/`.
- Rutas de API centralizadas en `core/network/api_routes.dart`. Errores mapeados con `failure_mapper`. Los logs pasan por `log_redactor`.
- Textos en `lib/l10n/app_es.arb` y `app_en.arb`. No dejar strings visibles en el código. Cada texto nuevo va en ambos idiomas.
- Configuración de compilación por `--dart-define` (API, Cognito, `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK`, `TILE_ATTRIBUTION`). Nunca poner secretos en el código.
- Pruebas con `bloc_test`, `mocktail`, `http_mock_adapter`, `glados`, `fake_async`. Reflejar la estructura de `lib/` en `test/`.
- Para diseño, accesibilidad y pruebas visuales usar las skills de `.agents/skills` y `.kiro/skills` (`flutter-*`, `dart-*`).

## Convenciones de Oracle

- Esquema `BELENSTAR`. DDL en archivos numerados en `database/oracle/`. Vistas `V_*` (internas) y `VR_*` (enmascaradas, para `BELENSTAR_READER`).
- La réplica usa `MERGE ... WHERE t.LAST_SEQ < s.LAST_SEQ`. Errores permanentes van a la DLQ sin PII.
- Conexión con mTLS: wallet en S3 y credenciales en Secrets Manager.

## Despliegue y operación

- `install/.outputs.json` es local y no se versiona. `install/config.ps1` se versiona sin secretos ni datos personales; los valores sensibles se pasan por parámetro, variable de entorno o solicitud. Usar `config.example.ps1` como plantilla.
- IAM de mínimo privilegio en `install/iam-policy.json` y `trust-policy.json`. Ajustarlos al agregar permisos AWS.
- `destroy.ps1` elimina recursos AWS y no toca Oracle.
- El frontend se despliega con `install/deploy-web.ps1` (build con `--dart-define`, sync a S3, invalidación de CloudFront). Archivos con hash: `Cache-Control: immutable`. Entrada (`index.html`, `flutter_bootstrap.js`): `no-cache`.
- Scripts en PowerShell. No asumir bash.

## Pruebas

- Backend: `npm test` (`node --test "tests/**/*.test.js"`). Pruebas de propiedades con `fast-check`. Usar los fakes de `tests/helpers/` (`fakes.js`, `fakeOracle.js`) en lugar de llamar a AWS.
- Cambio de lógica en `lambdas/` implica prueba nueva o actualizada en `tests/`.
- Lambda Java: JUnit 5. Cliente: `flutter test`.
- `install/validate.ps1` ejecuta las pruebas de contrato y de extremo a extremo contra AWS. No lo ejecutar sin confirmación, porque usa recursos reales.

## Seguridad

- Wallets, `.env`, `*.pem`, `*.key`, `deploy.config.ps1` e `install/.outputs.json` están en `.gitignore`. No leerlos para mostrarlos ni escribirlos en código, logs o specs.
- `install/config.ps1` se versiona sin secretos ni datos personales (solo vacíos o marcadores de `ALLOWED_PLACEHOLDERS`). Los secretos se resuelven en ejecución por parámetro, variable de entorno o solicitud oculta. `install/lib/check-config-secrets.ps1` valida esa regla.
- Buckets privados con Block Public Access, solo TLS y acceso por URL prefirmada u OAC.
- Datos personales (teléfono, correo, ubicación) no aparecen en logs, DLQ ni vistas `VR_*`.
- Antes de desplegar, destruir o tocar datos reales, pedir confirmación al usuario.

## Flujo de trabajo con specs

- Cada funcionalidad nueva o corrección tiene su carpeta en `.kiro/specs/<nombre>/` (`requirements.md` o `bugfix.md`, `design.md`, `tasks.md`). Seguir ese orden y mantener `tasks.md` actualizado.
- Los archivos temporales de raíz (`test_out_*.txt`, `tmp_edit.ps1`, `hs_err_pid*.log`) no son parte del producto. No usarlos como referencia.
