# Belen Star

[Read in English](README.md)


## Inspiración y problema

Cuando un familiar o un ser querido se pierde por algún motivo, la velocidad para notificar la desaparición, la cantidad de personas que puedan ver esa notificación y la manera en que uno puede hacer seguimiento de los posibles avistamientos es esencial. He vivido de cerca esta situación y puedo atestiguar que, con la ayuda de la comunidad, sí se puede encontrar a un ser querido que ha desaparecido.

Hoy los avisos se dispersan en mensajes sueltos, los avistamientos llegan sin verificación y no existe un historial ordenado que ayude a la familia y a la policía a reconstruir por dónde pasó la persona.

## ¿Qué es Belen Star?

Belen Star es una plataforma que te ayudará a registrar casos de desaparición de personas, enviar avisos sobre personas desaparecidas a través de Facebook y WhatsApp, además de recibir reportes sobre posibles avistamientos que incluirán un análisis de reconocimiento facial para determinar una probabilidad de identificación positiva. También genera un mapa de seguimiento de estos avistamientos con un orden cronológico que ayuda a mejorar la trazabilidad sobre la ubicación de la persona que se ha extraviado. Incluye además un perfil que puede ser utilizado por la institución policial para dar seguimiento a estos casos y a los reportes que la comunidad pueda realizar al respecto.

### Perfiles de usuario

| Grupo | Qué hace |
|---|---|
| Denunciante | Crea y edita casos (con verificación por código de WhatsApp), genera cartel y PDF, publica y reintenta publicaciones. |
| Reportador | Consulta casos y reporta avistamientos con foto o video como evidencia. |
| Policía | Consulta casos y cambia su estado. |
| Administrador | Gestiona usuarios, estadísticas, contenido del sitio y el monitor de sincronización. |

Además existe un portal público (sin inicio de sesión) con los casos activos ordenados por cercanía y país, y con información de apoyo: contactos de emergencia, guía y preguntas frecuentes.

### Funciones principales

- **Registro de casos** con fotos, historial de cambios y estados.
- **Publicación** del cartel (PNG con código QR) en Facebook y WhatsApp, con resultado por canal (`success`, `failed`, `not_configured`) y reintento.
- **Avistamientos con reconocimiento facial**: Amazon Rekognition compara la foto del avistamiento con la del caso y marca `likelyMatch` según un umbral.
- **Mapa de seguimiento** cronológico, con detalle del avistamiento (reportante, contacto, fotos o videos).
- **Documentos PDF** de la ficha del caso y de los avistamientos, en español o inglés (parámetro `lang`).
- **Notificaciones** por correo (SES) y WhatsApp (Kapso) al denunciante.
- **Interfaz bilingüe** (es/en) y réplica opcional a Oracle para consulta y respaldo.

## Tecnologías utilizadas en Belen Star

| Área | Tecnología |
|---|---|
| Cliente | Flutter Web (Dart) con `flutter_bloc`, `go_router`, `dio`, `flutter_map`, `geolocator`, `fl_chart` |
| Backend | AWS Lambda (Node.js 20, una Lambda por área) y código común en `lambdas/shared` |
| API | Amazon API Gateway REST, generado como OpenAPI desde `routes.json` |
| Identidad | Amazon Cognito (grupos y triggers) |
| Datos | Amazon DynamoDB (8 tablas, con TTL en verificaciones) y Amazon S3 privado con URLs prefirmadas |
| Hosting web | S3 privado + Amazon CloudFront con Origin Access Control |
| IA | Amazon Rekognition (`IndexFaces`, `CompareFaces`) |
| Mensajería | Amazon SES (correo) y Kapso (WhatsApp) |
| Publicación | WhatsApp a través de Kapso, Facebook Graph API y carteles PNG con QR (`qrcode`) |
| Documentos | JasperReports en una Lambda Java 17 con Maven |
| Réplica | Oracle Autonomous Database 26ai (esquema `BELENSTAR`, mTLS), DynamoDB Streams, Secrets Manager, SQS (DLQ), CloudWatch, SNS y EventBridge Scheduler |
| Mapas | Mosaicos de OpenStreetMap, CARTO o un proveedor configurable |
| Seguridad y operación | IAM de mínimo privilegio, AWS CLI y scripts PowerShell de despliegue |
| Pruebas | `node --test` y `fast-check`, `bloc_test`, `mocktail`, `glados`, JUnit 5 |
| Desarrollo | Kiro IDE, specs en `.kiro/specs`, Mermaid y Markdown para la documentación |

## Arquitectura

Plataforma serverless en AWS:

```
Flutter Web --JWT--> API Gateway REST (authorizer Cognito) --> Lambdas Node.js --> DynamoDB / S3
                                                                  |-> Rekognition (IndexFaces / CompareFaces)
                                                                  |-> notifier -> SES + Kapso (WhatsApp)
                                                                  |-> publisher -> poster -> Facebook / WhatsApp (Kapso)
                                                                  |-> report -> jasper-renderer (Java) -> S3
DynamoDB Streams (cases, sightings, history) -> replicator -> Oracle ADB
```

Puntos clave:

- **Frontend:** bucket S3 privado detrás de CloudFront con OAC.
- **API:** 36 rutas definidas en `api_gateway/routes.json`. Solo `GET /public/cases` y `GET /public/info-content` son públicas. El resto valida el JWT de Cognito.
- **Orden de comprobación del backend:** 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permiso de grupo y propiedad.
- **Crear un caso:** el Denunciante confirma un código de WhatsApp nuevo y recibe un `caseToken` de un solo uso (10 minutos) que `POST /cases` consume en una transacción.
- **Archivos:** se suben directo a S3 con URL prefirmada y luego se confirman por API.
- **Llamadas entre Lambdas:** síncronas (`report` → `jasper-renderer`, `publisher` → `poster`) o asíncronas con `InvocationType: Event` (`notifier`, `publisher`). No hay colas en el flujo de negocio. La única cola es la DLQ de la réplica.
- **Réplica a Oracle 26ai:** DynamoDB sigue siendo la fuente de verdad. `replicator` aplica `MERGE` condicional por `LAST_SEQ`, `backfiller` hace la carga inicial y `reconciler` compara y repara diferencias. Los datos sensibles (`caseToken`, `codeHash`, `tokenHash`) no se replican.
- **Seguridad:** buckets privados con Block Public Access y solo TLS, CORS limitado a `CORS_ORIGIN`, logs sin datos personales y vistas `VR_*` enmascaradas.
- **Despliegue:** `install/deploy.ps1` (backend), `install/deploy-web.ps1` (frontend), `validate.ps1` y `destroy.ps1`. Los secretos se pasan por parámetro, variable de entorno o solicitud oculta.

## ¿Cómo se utilizó Kiro para desarrollar Belen Star?

- **Desarrollo guiado por specs (SDD):** cada funcionalidad o corrección tiene su carpeta en `.kiro/specs/<nombre>/` con requisitos (o `bugfix.md`), diseño y tareas. Se siguió ese orden y se mantuvo `tasks.md` actualizado.
- **Reglas de proyecto (steering):** una regla de definiciones y arquitectura fijó la estructura del repositorio, las convenciones de backend, API, Flutter y Oracle, y las reglas de seguridad. Así cada sesión partió con el mismo contexto.
- **Skills especializadas:** las skills de Flutter y Dart (`.agents/skills`, `.kiro/skills`) guiaron diseño, accesibilidad, pruebas y arquitectura del cliente.
- **Hooks:** se implementó un Kiro Hook que actualiza automáticamente la documentación de las tecnologías utilizadas cada vez que se modifican los archivos de despliegue.
- **Memories:** se crearon "memories" específicas para guardar las reglas de despliegue que, tras varias rondas de pruebas, funcionaron exactamente como se esperaba.
- **MCP:** se usaron servidores MCP, en concreto el servidor MCP de SQLcl y `aws-mcp`, para conectarse a la base de datos Oracle y a los servicios de AWS.
- **Reviewer:** se empleó Kiro Reviewer para detectar vulnerabilidades de seguridad en el código antes de subirlo al control de versiones. Fue un paso crítico, dado que algunos archivos de configuración podían contener información sensible o confidencial.
- **Extensiones:** la extensión "SQL Developer" de Oracle se instaló mediante un archivo `.vsix`.
- **Sesiones independientes por spec:** cada spec se trabajó en su propia sesión, lo que permitió avanzar en tecnologías distintas (Flutter, Node.js, Java, Oracle, scripts de AWS) sin mezclar contextos.
- **Utilitarios de despliegue:** con Kiro se construyeron scripts de PowerShell que despliegan y actualizan el software por etapas, con validación (`validate.ps1`) y verificación de que no haya secretos en la configuración.
- **Pruebas y documentación:** cada cambio de lógica llevó pruebas nuevas o actualizadas, y los diagramas Mermaid de `design/` se mantuvieron junto al código. Además, se utilizó un Kiro Hook para actualizar la documentación de Tecnologías utilizadas.

## Desafíos y logros de los que me siento orgulloso

Estoy muy orgulloso de haber podido integrar todas estas tecnologías en un solo proyecto. Eso también implica que tengo un conocimiento importante sobre ellas, además de que implementar Belen Star me obligó a aprender muchas cosas nuevas en el camino y con gran velocidad.
Creo que también he utilizado de manera eficiente a Kiro y las herramientas que ofrece para implementar una aplicación que mantenga mi visión sobre la funcionalidad y los objetivos.


## ¿Qué he aprendido?

Gracias a Kiro, el trabajo de desarrollo se sintió como trabajar con un equipo completo de expertos. El desarrollo con SDD permite un desarrollo de software ordenado y documentado que facilita la implementación, corrección y despliegue de aplicaciones. Implementar dentro de la aplicación utilitarios que realicen tareas como el despliegue y la actualización de software, con etapas de validación, es una excelente práctica.

La versatilidad de utilizar Skills para implementar tareas especializadas trabajando con múltiples tecnologías parecía ser muy complicado, pero con Kiro y sesiones independientes de "Specs" fue muy fácil de implementar.

## ¿Qué le espera a Belen Star?

Espero poder impulsar a Belen Star para que llegue a salir a producción y ayude a mejorar la posibilidad de encontrar a personas desaparecidas.
Aún hay desafíos para lograrlo, como la formalización del proyecto como una organización formal, la difusión para que se pueda utilizar la herramienta y otros temas relacionados, pero todo empieza con un primer paso, y este primer paso dado en el Kiroween 2026 es en realidad un salto que me impulsa para que Belen Star pueda ser una realidad.
Y como me gusta la parte técnica, también quiero mejorar la interfaz de usuario e implementar otras vías de notificación que mejoren el alcance de las publicaciones.

## Estructura del repositorio

| Carpeta | Contenido |
|---|---|
| `lambdas/` | Una Lambda por área (Node.js 20, CommonJS) y `jasper-renderer` (Java 17 + Maven). Código común en `lambdas/shared/`. |
| `api_gateway/` | `routes.json` (fuente de verdad de las rutas), generador y validador de OpenAPI. |
| `cognito/` | User pool, app client y grupos. |
| `database/` | Definiciones de tablas DynamoDB (`*.table.json`) y DDL numerado de Oracle en `database/oracle/`. |
| `flutter_client/` | Cliente Flutter Web. |
| `install/` | Scripts PowerShell de despliegue (`deploy.ps1`, `deploy-web.ps1`, `validate.ps1`, `destroy.ps1`, `oracle-install.ps1`). |
| `tests/` | Pruebas del backend con `node --test` y `fast-check`. |
| `design/` | Documentación de arquitectura (Mermaid + Markdown), en español e inglés. |
| `.kiro/specs/` | Requisitos, diseño y tareas de cada funcionalidad. |

## Primeros pasos

Los prerrequisitos, la configuración y el despliegue paso a paso del backend y del frontend están en [INSTALL.md](INSTALL.md) (inglés: [INSTALL_en.md](INSTALL_en.md)).

Ejecutar las pruebas del backend:

```powershell
npm install
npm test
```

Ejecutar las pruebas del cliente:

```powershell
cd flutter_client
flutter test
```

`install/validate.ps1` ejecuta pruebas de contrato y de extremo a extremo contra recursos reales de AWS. Úsalo solo en una cuenta que puedas dedicar a pruebas.

## Documentación

| Documento | Contenido |
|---|---|
| [design/architecture.md](design/architecture.md) | Diagramas y flujos detallados (crear caso, publicación, avistamientos, sincronización, despliegue). |
| [design/description-tech.md](design/description-tech.md) | Inventario de tecnologías ordenado por importancia. |
| [design/report-contract.md](design/report-contract.md) | Contrato del PDF y parámetro `lang`. |
| [design/project-overview.md](design/project-overview.md) | Descripción general del proyecto (contenido de este README). |

Versiones en inglés: los mismos archivos con el sufijo `_en`.

## Seguridad

- Los secretos, wallets, archivos `.env` e `install/.outputs.json` no se versionan. `install/config.ps1` no contiene secretos.
- No publiques datos personales (teléfono, correo, ubicación) en logs, issues ni capturas de pantalla.

## Licencia

Ver [LICENSE](LICENSE).