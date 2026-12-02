# Tecnologías de Belen Star, ordenadas por importancia

Fuentes: `design/architecture.md`, los `package.json`, el `pom.xml`, el `pubspec.yaml`, los scripts de `install/` (incluido `deploy-web.ps1`) y el esquema SQL de `database/oracle`.

## Núcleo de la aplicación

1. **Flutter (Dart, Flutter Web)**: es el cliente único, con portal público y app autenticada. Usa `flutter_bloc` para el estado y `go_router` para la navegación. Usa `dio` para las llamadas HTTP, `flutter_map` y `geolocator` para mapas y ubicación, `fl_chart` para gráficos, `file_picker` para subir fotos, `url_launcher` para abrir videos y `intl` para los idiomas. El mapa incluye un panel de detalle del avistamiento con datos del reportante, contacto y fotos o videos.
2. **AWS Lambda con Node.js 20**: es todo el backend de negocio. Cada Lambda cubre un área: `users`, `cases`, `sightings`, `poster`, `report`, `publisher`, `notifier`, `admin`, `auth_trigger`, `replicator`, `backfiller` y `reconciler`. El código común está en `lambdas/shared`.
3. **Amazon DynamoDB**: es la base de datos principal. Guarda casos, historial, avistamientos, usuarios, verificaciones (con TTL), actividad y teléfonos reclamados.
4. **Amazon API Gateway (REST)**: es la puerta de entrada. Genera la definición OpenAPI desde `routes.json` (25 rutas) y valida el JWT de Cognito en las rutas protegidas. `GET /public/cases` es pública.
5. **Amazon Cognito**: maneja registro, login y grupos (Administrador, Policía, Denunciante, Reportador). Usa triggers (`auth_trigger`) en PreSignUp, PostConfirmation, PreAuthentication y PostAuthentication.
6. **Amazon S3 (datos)**: guarda en un bucket privado las fotos, la evidencia y los carteles, y se accede con URLs prefirmadas. Otro bucket guarda el wallet de Oracle.
7. **Amazon CloudFront**: distribuye el frontend Flutter Web por HTTPS (redirige HTTP a HTTPS). Accede al bucket web con Origin Access Control (OAC). Devuelve `index.html` ante errores 403 y 404 para las rutas profundas de la SPA. Se invalida con `/*` en cada despliegue.
8. **Amazon S3 (hosting web)**: bucket privado, con Block Public Access activo y cifrado, que almacena el build de `flutter build web`. Solo CloudFront lo lee, mediante una política que restringe el acceso al ARN de la distribución. Los archivos con hash llevan `Cache-Control: immutable` y los archivos de entrada (`index.html`, `flutter_bootstrap.js`, etc.) llevan `no-cache`.

## Funciones diferenciadoras

9. **Amazon Rekognition**: reconoce rostros. `IndexFaces` indexa las fotos de los casos y `CompareFaces` compara las fotos de avistamientos.
10. **Kapso (WhatsApp)**: envía el código OTP de verificación, las notificaciones y las publicaciones por WhatsApp.
11. **Oracle Autonomous Database (26ai)**: es la réplica relacional de respaldo y consulta, con esquema `BELENSTAR`, vistas `V_*` y `VR_*`, y conexión mTLS con wallet. La sincronización es opcional. El cliente `oracledb` usa la versión 26.
12. **DynamoDB Streams**: capturan los cambios (`NEW_AND_OLD_IMAGES`) de casos, avistamientos e historial. Alimentan a la Lambda `replicator`, que hace un `MERGE` condicional en Oracle.
13. **JasperReports (Java 17 y Maven)**: genera los PDF de la ficha del caso y de los avistamientos desde plantillas `.jrxml`. Corre en la Lambda Java `jasper_renderer`, que invoca `report`. Usa PDFBox y el SDK de S3.
14. **Amazon SES**: envía las notificaciones por correo desde `notifier`.
15. **Mosaicos de mapa (OpenStreetMap, CARTO y proveedor configurable)**: `flutter_map` carga los mosaicos desde un proveedor definido en tiempo de compilación con `TILE_API_KEY`, `TILE_URL_LIGHT`, `TILE_URL_DARK` y `TILE_ATTRIBUTION`. Si faltan, usa los mosaicos de CARTO con datos de OpenStreetMap y api.thunderforest.com.

## Publicación y redes

16. **Facebook Graph API**: publica los carteles de casos en Facebook.
17. **Generación de carteles PNG con QR**: la Lambda `poster` crea el cartel con fuentes propias. La librería `qrcode` genera el código QR.

## Operación y sincronización

18. **AWS Secrets Manager**: guarda la contraseña del wallet y las credenciales de la aplicación para Oracle.
19. **Amazon SQS (DLQ)**: cola de errores permanentes de la replicación, sin datos personales.
20. **Amazon CloudWatch**: métricas EMF y alarmas de la sincronización.
21. **Amazon SNS**: avisa cuando salta una alarma de sincronización (`sync-alarms`).
22. **Amazon EventBridge Scheduler**: ejecuta el `reconciler` periódicamente. Este compara DynamoDB con Oracle y repara las diferencias.
23. **AWS IAM**: roles y políticas de mínimo privilegio, definidos en `install/iam-policy.json` y `trust-policy.json`.
24. **AWS CLI**: el despliegue del frontend lo usa para crear el bucket y la distribución, sincronizar con S3 e invalidar CloudFront.

## Herramientas de desarrollo y pruebas

25. **Kiro IDE**: entorno de desarrollo asistido por IA con el que se construyó el proyecto. Las especificaciones de cada funcionalidad están en `.kiro/specs` y las skills de Flutter y Dart en `.agents/skills`.
26. **PowerShell**: los scripts `install/deploy.ps1`, `install/deploy-web.ps1`, `destroy.ps1` y `oracle-install.ps1` despliegan la infraestructura y el frontend con AWS CLI. `deploy-web.ps1` compila Flutter Web con `--dart-define` y lo publica en S3 y CloudFront.
27. **Node.js `node --test` y `fast-check`**: pruebas unitarias y de propiedades del backend.
28. **Pruebas de Flutter**: `bloc_test`, `mocktail`, `http_mock_adapter`, `glados` y `fake_async`.
29. **JUnit 5**: pruebas de la Lambda Java.
30. **Mermaid y Markdown**: documentación de arquitectura en `design/`.

## Observaciones

- **Orden:** es un criterio propio, de lo que sostiene la aplicación a lo que la apoya.
- **Hosting de Flutter Web:** S3 privado detrás de CloudFront con OAC, desplegado con `install/deploy-web.ps1`. Amplify no se usa.
- **TikTok:** se retiró de esta etapa. No se implementa su publicación.
- **Versión de Oracle:** "26ai" no aparece explícita en el código. Solo se ve que el cliente `oracledb` es 26.x y que la base es Autonomous Database.
- **Servicios sin rastro:** no hay Bedrock, Textract ni Translate.
