# Guía de instalación y despliegue de Belen Star

Esta guía lleva desde un equipo sin configurar hasta la plataforma funcionando en AWS: prerrequisitos, configuración, despliegue del backend, despliegue del frontend, creación de usuarios y validación. Todos los comandos son de PowerShell y se ejecutan desde la raíz del repositorio, salvo que se indique otra carpeta.

Documentos relacionados:
- `install/README-oracle-sync.md`: sincronización opcional DynamoDB → Oracle (guía operativa completa).
- `flutter_client/README.md`: variables `--dart-define`, CSP y notas del cliente.
- `design/architecture.md`: arquitectura y flujos.

## Resumen del proceso

| Paso | Qué se hace | Comando principal |
|---|---|---|
| 1 | Instalar prerrequisitos y credenciales de AWS | (sección 1 y 2) |
| 2 | Preparar servicios externos (SES, Kapso) | (sección 3) |
| 3 | Instalar dependencias del repositorio | `npm install` |
| 4 | Crear `install\config.ps1` | (sección 5) |
| 5 | Desplegar el backend | `.\install\deploy.ps1` |
| 6 | Desplegar el frontend | `.\install\deploy-web.ps1` |
| 7 | Ajustar CORS y portal con la URL de CloudFront | editar `config.ps1` y repetir el paso 5 |
| 8 | Crear usuarios y asignar perfiles | `.\cognito\assign-group.ps1` |
| 9 | Validar | `.\install\validate.ps1` |

Los scripts son idempotentes: se pueden ejecutar varias veces y reutilizan los recursos existentes.

## 1. Prerrequisitos

### 1.1 Software local

| Herramienta | Versión | Para qué |
|---|---|---|
| Windows PowerShell 5.1 o PowerShell 7 | 5.1 o superior | Ejecutar los scripts de `install\` |
| AWS CLI | v2 | Crear y actualizar todos los recursos |
| Node.js y npm | 20 o superior | Empaquetar las Lambdas, generar el OpenAPI y ejecutar las pruebas |
| JDK | 17 o superior | Compilar la Lambda Java de reportes (`jasper-renderer`) |
| Apache Maven | 3.9 o superior | Compilar y empaquetar `jasper-renderer` |
| `tar` | incluido en Windows 10+ | Crear los ZIP de las Lambdas |
| Flutter SDK (canal estable, Dart `^3.14`) | estable | Compilar el cliente web (`flutter config --enable-web`) |
| Git | cualquiera | Clonar el repositorio |

Pester es opcional: solo se necesita para las pruebas de `flutter_client\tool\tests` y de `install\deploy-web.Tests.ps1`.

Verifique las versiones:

```powershell
$PSVersionTable.PSVersion
aws --version
node --version; npm --version
java -version
mvn --version
flutter --version
```

`deploy.ps1` se detiene antes de llamar a AWS si falta `aws`, `node` o `mvn`, o si el JDK es menor que 17. El JDK se toma de `$JavaHome` en `config.ps1` o, si está vacío, de la variable de entorno `JAVA_HOME`.

### 1.2 Cuenta de AWS y permisos

- Una cuenta de AWS y una región donde estén disponibles Cognito, Rekognition y SES. El valor por defecto es `us-east-1`.
- Un usuario o rol con permisos para crear y modificar: S3, DynamoDB, Cognito, IAM (roles y políticas inline), Lambda, API Gateway, Rekognition, CloudFront, CloudWatch Logs y STS. Con la sincronización Oracle activa también: Secrets Manager, SQS, SNS, CloudWatch (alarmas) y EventBridge Scheduler.
- `deploy.ps1` crea un rol por Lambda con las políticas de `install\iam-policy.json` y `install\trust-policy.json`.

### 1.3 Servicios externos

| Servicio | Obligatorio | Qué se necesita |
|---|---|---|
| Amazon SES | Sí, para correo | Remitente (`$SesFrom`) verificado. En sandbox de SES también hay que verificar cada destinatario (`$PoliceEmails`). |
| Kapso (WhatsApp) | Sí | API key y phone number id. Modo `sandbox` (número de pruebas) o `production` (cuenta de Meta conectada en Kapso). |
| Facebook (Página) | No | `$FbPageId` y `$FbPageToken`, necesarios para publicar carteles en Facebook. El ID se da por `-FbPageId`, `FB_PAGE_ID` o `$FbPageId` de `config.ps1`; el token por `-FbPageToken`, `FB_PAGE_TOKEN` o solicitud oculta. Sin ellos `publisher` responde `not_configured` y `deploy.ps1` muestra una advertencia con el nombre de lo que falta. |
| Proveedor de mosaicos del mapa | No | Sin clave se usan los mosaicos CARTO. |
| Oracle Autonomous Database | No | Solo con sincronización a Oracle. Ver `install/README-oracle-sync.md`. |

TikTok está retirado de esta etapa. Las variables `$TiktokAccessToken` y `$TiktokPostMode` de `config.example.ps1` pueden quedar como están.

## 2. Credenciales de AWS

Configure el AWS CLI con un perfil o variables de entorno. No guarde credenciales en el repositorio.

```powershell
aws configure --profile belen-star
aws sts get-caller-identity --profile belen-star
```

Si usa un perfil con nombre, escriba ese nombre en `$Profile` de `install\config.ps1`. Con el perfil vacío se usa el predeterminado.

## 3. Preparar SES y Kapso

1. **SES:** en la consola de SES de la región elegida, verifique la dirección o el dominio de `$SesFrom`. Si la cuenta está en sandbox, verifique también cada correo de `$PoliceEmails` o solicite salir del sandbox.
2. **Kapso:** cree la cuenta y obtenga el API key y el phone number id.
   - En modo `sandbox`, cada número que reciba mensajes debe unirse antes al sandbox de Kapso y escribirle al número. Los mensajes de texto libre solo se entregan dentro de las 24 horas posteriores al último mensaje del destinatario.
   - En modo `production`, conecte la cuenta de WhatsApp Business de Meta en Kapso.
3. **Clave interna HMAC:** genere un secreto de al menos 32 caracteres. No viene de AWS ni de Kapso. No lo escriba en `config.ps1`; pásela por `-VerificationHmacSecret`, `VERIFICATION_HMAC_SECRET` o escríbala cuando `deploy.ps1` la pida (también puede generarla ese menú):

```powershell
[Convert]::ToBase64String((1..48 | % { Get-Random -Max 256 }))
```

## 4. Obtener el código e instalar dependencias

```powershell
git clone <url-del-repositorio> belen_star_aws
cd belen_star_aws
npm install
cd flutter_client
flutter pub get
cd ..
```

`npm install` en la raíz instala `oracledb`, `fast-check`, `jsqr` y `qrcode`. Lo usan las pruebas y el instalador de Oracle. `deploy.ps1` instala por su cuenta las dependencias de cada Lambda al empaquetarlas.

## 5. Configurar `install\config.ps1`

Copie la plantilla. `install\config.ps1` se versiona, así que solo lleva valores no sensibles. Los secretos y los datos personales no se escriben en el archivo: se resuelven en ejecución (ver "Secretos y datos personales en ejecución" más abajo).

```powershell
Copy-Item install\config.example.ps1 install\config.ps1
```

Edite `install\config.ps1`. Estos son los valores que debe revisar (las filas marcadas "en ejecución" no se escriben en el archivo):

| Variable | Obligatoria | Descripción |
|---|---|---|
| `$Region` | Sí | Región de AWS. |
| `$Prefix` | Sí | Prefijo de todos los recursos. Solo minúsculas, números y guiones (`^[a-z0-9][a-z0-9-]*$`). |
| `$Profile` | No | Perfil del AWS CLI. |
| `$CorsOrigin` | Sí | Origen permitido del frontend. En el primer despliegue deje `'*'`; en el paso 7 se cambia a la URL de CloudFront. |
| `$PortalUrl` | No | URL pública del portal. Se actualiza igual que `$CorsOrigin`. |
| `$PublicContact` | No | Teléfono público que aparece en el cartel. |
| `$SesFrom`, `$PoliceEmails`, `$PolicePhones` | Según uso | Datos personales, en ejecución: remitente SES y destinatarios de alertas (teléfonos en formato E.164). En el archivo solo van vacíos o marcadores. |
| `$KapsoMode` | Sí | `'sandbox'` o `'production'`. |
| `$KapsoSandboxPhoneNumberId` | Con `sandbox` | Si queda vacío, `deploy.ps1` lo pide por consola. La API key va en ejecución (`KAPSO_SANDBOX_API_KEY`). |
| `$KapsoProductionPhoneNumberId` | Con `production` | Igual. La API key va en ejecución (`KAPSO_PRODUCTION_API_KEY`). |
| `$VerificationHmacSecret` | Sí, en ejecución | Secreto de la sección 3 (32 caracteres o más). Ver la tabla de abajo. |
| `$ValidationWhatsappPhone` | Sí, en ejecución | Teléfono E.164 de pruebas que usa `validate.ps1` (`VALIDATION_WHATSAPP_PHONE` o solicitud). |
| `$JavaHome` | Según entorno | Ruta del JDK 17+ (vacío = `JAVA_HOME`). |
| `$ReportTimeZone` | No | Zona horaria de las fechas del PDF. Por defecto `America/Guatemala`. |
| `$AutoPublish` | No | `'true'` publica cada caso nuevo de forma automática. |
| `$MatchThreshold` | No | Umbral (%) para marcar una coincidencia facial como probable. Por defecto `80`. |
| `$TileUrlLight`, `$TileUrlDark`, `$TileAttribution` | No | Mapa. La clave `$TileApiKey` va en ejecución (`-TileApiKey` o `TILE_API_KEY`). |
| `$OracleSyncEnabled` | No | `'false'` por defecto. Ver `install/README-oracle-sync.md`. |

### Secretos y datos personales en ejecución

`install\config.ps1` se versiona y no debe contener secretos ni datos personales. Cada valor sensible se resuelve en este orden: parámetro del script, variable de entorno y solicitud oculta por consola (o valor vacío si es opcional). Los valores no se escriben en disco, en `.outputs.json` ni en logs.

| Variable | Parámetro | Variable de entorno | Rotación |
|---|---|---|---|
| `$FbPageToken` | `-FbPageToken` | `FB_PAGE_TOKEN` | Manual, en Meta (ver abajo). |
| `$VerificationHmacSecret` | `-VerificationHmacSecret` | `VERIFICATION_HMAC_SECRET` | Manual: secreto nuevo y redespliegue. |
| `$KapsoSandboxApiKey` | `-KapsoApiKey` | `KAPSO_SANDBOX_API_KEY` | Nueva clave en Kapso y redespliegue. |
| `$KapsoProductionApiKey` | `-KapsoApiKey` | `KAPSO_PRODUCTION_API_KEY` | Nueva clave en Kapso y redespliegue. |
| `$TiktokAccessToken` | `-TiktokAccessToken` | `TIKTOK_ACCESS_TOKEN` | Sin uso en esta etapa (TikTok retirado). |
| `$TileApiKey` | `-TileApiKey` (`deploy-web.ps1`) | `TILE_API_KEY` | Nueva clave en el proveedor y `deploy-web.ps1`. |
| `$OracleWalletPassword` | `-OracleWalletPassword` | `ORACLE_WALLET_PASSWORD` | `install/README-oracle-sync.md`, sección 2.2. |
| `$OracleAdminPassword` | `-OracleAdminPassword` | `ORACLE_ADMIN_PASSWORD` | Se cambia en la consola de Oracle Cloud. |
| `$OracleAppPassword` | `-OracleAppPassword` | `ORACLE_APP_PASSWORD` | `install/README-oracle-sync.md`, sección 2.1. |
| `$OracleReaderPassword` | `-OracleReaderPassword` | `ORACLE_READER_PASSWORD` | Igual que la anterior, con `-ResetPassword`. |

**Facebook y redespliegues.** `$FbPageId` no es secreto: parámetro `-FbPageId` > variable `FB_PAGE_ID` > `config.ps1` > solicitud opcional. `update-function-configuration` reemplaza todo el entorno de la Lambda, por eso `deploy.ps1` lee en memoria el `FB_PAGE_ID` y el `FB_PAGE_TOKEN` que ya tiene `publisher` (sin mostrarlos ni guardarlos) y los conserva si no se proporcionan de nuevo (Enter en la solicitud). Si tras la fusión alguno sigue vacío, `deploy.ps1` emite una advertencia que nombra la variable y cómo proporcionarla, también en sesiones no interactivas. La consulta usa `lambda:GetFunctionConfiguration` con las credenciales de quien despliega; `install/iam-policy.json` define solo los roles de ejecución de las Lambdas y no cambia.

Los datos personales (`$PoliceEmails`, `$PolicePhones`, `$WhatsappBroadcastTo`, `$ValidationWhatsappPhone`, `$SesFrom`, `$SyncAlarmEmail`) siguen la misma regla: parámetro, variable de entorno o solicitud.

**Marcadores permitidos (`ALLOWED_PLACEHOLDERS`).** En los archivos versionados un secreto solo puede quedar vacío. Un dato personal puede quedar vacío o llevar un marcador: correos `@example.invalid` (por ejemplo `policia1@example.invalid`) y teléfonos `+1555555xxxx` (por ejemplo `+15555550001`).

**Variable de entorno solo de la sesión.** Para fijar una variable escriba `$env:KAPSO_SANDBOX_API_KEY = '<valor>'` solo en la ventana de PowerShell que ejecuta el despliegue. No la ponga en un archivo de perfil ni en archivos del repositorio. El validador rechaza asignaciones `$env:` y `Set-Variable` de estos nombres en los archivos de configuración versionados.

**Clave interna HMAC (`Resolve-VerificationHmacSecret`).** Con `-VerificationHmacSecret` o `VERIFICATION_HMAC_SECRET` ya presentes, `deploy.ps1` no muestra menú. Si falta, `deploy.ps1` ofrece un menú:

1. Escribir el valor oculto (opción por defecto: basta Enter).
2. Generar uno nuevo. Hay que elegir esta opción de forma explícita y confirmarla, y el aviso indica que los códigos de verificación y los `caseToken` pendientes quedan invalidados. El valor generado no se imprime salvo petición explícita.

Cuando el valor se resuelve por solicitud o por generación, queda en `$env:VERIFICATION_HMAC_SECRET` solo durante esa sesión de PowerShell, para que `validate.ps1` lo reutilice. Si llegó por parámetro no se escribe en el entorno. `validate.ps1` nunca genera el secreto.

**`$FbPageToken` y `$VerificationHmacSecret` se consideran expuestos.** Estuvieron en un `config.ps1` local y no se pueden dar por privados. Rótelos aunque no haya evidencia de fuga.

**Rotación (manual, la hace el usuario; ningún script la ejecuta):**

1. `$FbPageToken`: genere un token de Página nuevo en Meta, revoque el anterior y redespliegue `deploy.ps1` con el valor nuevo.
2. `$VerificationHmacSecret`: genere un secreto nuevo (comando de la sección 3), ejecute `deploy.ps1` con él y luego `validate.ps1` **con el mismo valor**. Los códigos de verificación y los `caseToken` pendientes quedan invalidados y los usuarios deben pedirlos otra vez.
3. Kapso: cree una API key nueva en Kapso, revoque la anterior y redespliegue (`KAPSO_SANDBOX_API_KEY` o `KAPSO_PRODUCTION_API_KEY` según `$KapsoMode`).
4. `$TileApiKey`: emita una clave nueva en el proveedor de mapas, revoque la anterior y ejecute `deploy-web.ps1`.
5. Oracle: siga `install/README-oracle-sync.md`, sección 2.

**Antes del primer push: buscar secretos en el historial.** Revise todo el historial de git, no solo el árbol actual. Los comandos listan commits y rutas, sin imprimir los valores (no agregue `-p`):

```powershell
git log --all --oneline -G "(FbPageToken|VerificationHmacSecret|ApiKey|Password)\s*=\s*'[^']+'" -- install/config.ps1
git log --all --oneline -G "(FbPageToken|VerificationHmacSecret|ApiKey|Password)\s*=\s*'[^']+'" -- install/config.example.ps1
git log --all --name-only --pretty=format: | Sort-Object -Unique | Select-String 'config\.ps1|\.outputs\.json|\.env|Wallet_|\.pem$|\.key$'
```

Si aparece un secreto en el historial, rótelo primero. Limpiar el historial con `git filter-repo` es **destructivo**: reescribe todos los commits, cambia sus hashes y obliga a un `push --force` y a que cada colaborador clone de nuevo. Requiere confirmación explícita del equipo y una copia de seguridad del repositorio. Esta guía no lo ejecuta, y rotar el secreto sigue siendo obligatorio aunque se reescriba el historial.

**Hook de pre-commit (opcional).** Para detectar secretos antes de cada commit, cree `.git/hooks/pre-commit` (no se versiona):

```sh
#!/bin/sh
pwsh -NoProfile -File install/lib/check-config-secrets.ps1 || exit 1
```

El script sale con código 1 si encuentra una violación y solo imprime nombres de variable y archivo, nunca valores. También puede ejecutarlo a mano antes de cada push: `.\install\lib\check-config-secrets.ps1`.

`deploy.ps1` se detiene antes de llamar a AWS si falta algún valor obligatorio y nombra los que faltan. Las fuentes del cartel (`$FontRegularUrl`, `$FontBoldUrl`) se descargan una vez a `lambdas\poster\fonts`, así que el equipo necesita acceso a Internet en el primer empaquetado.

## 6. Desplegar el backend

```powershell
.\install\deploy.ps1
```

El script ejecuta estos pasos en orden:

| Paso | Recurso |
|---|---|
| 0 | Validación local de `config.ps1`, herramientas y JDK. No llama a AWS. |
| 1 | Verifica la cuenta de AWS. |
| 2 | Bucket S3 de medios `<prefijo>-media-<cuenta>` (privado, cifrado, con CORS). |
| 3 | Ocho tablas DynamoDB, TTL en `verifications` y carga inicial de `site-content` si la tabla está vacía. |
| 4 | Colección de Rekognition `<prefijo>-faces`. |
| 5 | Cognito: user pool, app client, atributos personalizados y los cuatro grupos. |
| 6 | Un rol IAM por Lambda. |
| 7 | Empaquetado de Lambdas (Node.js con `npm install`, Java con `mvn package`). |
| 8 | Creación o actualización de las Lambdas. |
| 9 | Triggers de Cognito (`auth_trigger`). |
| 10 | API Gateway desde `api_gateway\routes.json`, stage `prod`, con límite de 50 req/s y ráfaga de 100. |

Al terminar imprime la URL de la API, el User Pool, el App Client y el bucket. También escribe `install\.outputs.json`, que usan `deploy-web.ps1`, `assign-group.ps1` y `validate.ps1`. Ese archivo no se versiona.

Si un paso falla, el script termina con el mensaje `ERROR en el paso '...'`. Corrija la causa y vuelva a ejecutarlo.

## 7. Desplegar el frontend

```powershell
.\install\deploy-web.ps1
```

El script lee `Region`, `Profile` y `Prefix` de `config.ps1`, y `apiUrl`, `userPoolId` y `appClientId` de `.outputs.json`. Lo que no encuentre lo pide por consola. Para pasar valores a mano:

```powershell
.\install\deploy-web.ps1 -Region us-east-1 -Prefix belen-star -UrlStrategy path
```

Con una clave de mosaicos (use la variable de entorno para que no quede en el historial):

```powershell
$env:TILE_API_KEY = '<su clave>'
.\install\deploy-web.ps1 `
  -TileUrlLight 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey=<su clave>' `
  -TileUrlDark  'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey=<su clave>' `
  -TileAttribution '© Thunderforest, © OpenStreetMap contributors'
```

Pasos que ejecuta:

1. Verifica `aws`, `flutter` y la identidad de la cuenta.
2. Compila `flutter build web --release` con los `--dart-define` (API, Cognito, región, estrategia de URL, mosaicos).
3. Crea el bucket web privado `<prefijo>-web-<cuenta>` (Block Public Access y cifrado).
4. Crea o reutiliza la distribución de CloudFront con OAC, redirección HTTP→HTTPS y respuestas 403/404 → `/index.html` (200).
5. Aplica la política del bucket: solo lee CloudFront.
6. Sincroniza `build\web` con S3. Los archivos con hash llevan `Cache-Control: immutable`. Los archivos de entrada (`index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`, `version.json`, `manifest.json`) y `legal/*` llevan `no-cache`.
7. Invalida `/*` en CloudFront.
8. Imprime `Distribution_URL: https://<dominio>.cloudfront.net`.

La primera vez, CloudFront tarda varios minutos en desplegarse y el script espera.

`flutter_client\deploy.ps1` es un despliegue alterno que requiere un bucket y una distribución ya creados (`-BucketName`, `-DistributionId`, `-Region`). Para una instalación nueva use `install\deploy-web.ps1`.

### Paso obligatorio tras el primer despliegue web: CORS y portal

El backend se desplegó con `$CorsOrigin = '*'`, y la URL de CloudFront solo existe después de este paso. Ajuste la configuración y vuelva a desplegar el backend:

1. Copie el valor de `Distribution_URL`.
2. En `install\config.ps1` establezca:

```powershell
$CorsOrigin = 'https://<dominio>.cloudfront.net'
$PortalUrl  = 'https://<dominio>.cloudfront.net'
```

3. Ejecute otra vez `.\install\deploy.ps1`. Esto actualiza el CORS del bucket de medios y la variable `CORS_ORIGIN` de las Lambdas.

Sin este paso, la subida de fotos con URL prefirmada y las llamadas a la API desde el navegador pueden ser bloqueadas por CORS.

### Cabeceras de seguridad (recomendado)

Agregue en CloudFront una *response headers policy* con la Content-Security-Policy documentada en `flutter_client/README.md` (sección *Content-Security-Policy*). Ajuste en ella los hosts de la API, de Cognito, de S3 y del proveedor de mosaicos a los de su despliegue.

### Dominio propio

El script crea la distribución con el certificado y el dominio por defecto de CloudFront. Para usar un dominio propio hay que agregar el alias y un certificado de ACM (región `us-east-1`) en la distribución, y usar esa URL en `$CorsOrigin` y `$PortalUrl`.

## 8. Crear usuarios y asignar perfiles

Los grupos de Cognito son `Administrador`, `Policia`, `Denunciante` y `Reportador`. Los usuarios se registran desde la aplicación (el trigger `PostConfirmation` crea su perfil en DynamoDB). Después:

1. Abra la `Distribution_URL` y registre una cuenta con correo y contraseña.
2. Asigne el perfil con el script. Para el primer administrador:

```powershell
.\cognito\assign-group.ps1 -Email admin@midominio.org -Group Administrador
.\cognito\assign-group.ps1 -Email policia@midominio.org -Group Policia
```

El script lee `userPoolId` y `region` de `install\.outputs.json`. Termina con código distinto de 0, sin cambios, si el usuario o el grupo no existen.

3. Cada usuario completa el perfil y verifica su WhatsApp en el onboarding. Sin WhatsApp verificado solo funcionan `GET/PUT /users/me` y los endpoints de código.

## 9. Validar el despliegue

`validate.ps1` prepara datos de prueba, ejecuta `api_gateway\validate-api.js` y devuelve su código de salida. Requiere usuarios ya registrados y confirmados:

| Parámetro | Usuario requerido |
|---|---|
| `-OwnerEmail` | Denunciante con WhatsApp verificado (dueño del caso de prueba) |
| `-OtherEmail` | Otro Denunciante con WhatsApp verificado |
| `-PoliceEmail` | Usuario del grupo `Policia` |
| `-AdminEmail` | Usuario del grupo `Administrador` (nunca se deshabilita) |
| `-UnverifiedEmail` | Usuario con `whatsappVerified = false` |
| `-DisableEmail` | Usuario que se deshabilita y se vuelve a habilitar durante la prueba |
| `-Password` | Contraseña común de esos usuarios |

```powershell
.\install\validate.ps1 `
  -OwnerEmail denunciante@midominio.org -OtherEmail otro@midominio.org `
  -PoliceEmail policia@midominio.org -AdminEmail admin@midominio.org `
  -UnverifiedEmail sinverificar@midominio.org -DisableEmail deshabilitar@midominio.org `
  -Password '<contraseña>'
```

Un dato de prueba faltante cuenta como fallo y el script sale con código distinto de 0. Use cuentas de prueba: `validate.ps1` crea datos y usa recursos reales.

También puede ejecutar las pruebas locales, que no tocan AWS:

```powershell
npm test
cd flutter_client; flutter analyze; flutter test
```

## 10. Sincronización opcional a Oracle

Haga primero una pasada completa sin Oracle (secciones 6 a 9). Después siga `install/README-oracle-sync.md`, sección 0. En resumen:

```powershell
.\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\ruta\Wallet_MIBASE.zip
```

Pide por consola las contraseñas que falten. Cuando `.outputs.json` registra el bucket del Wallet, `validate.ps1` también valida Oracle.

## 11. Actualizar una instalación existente

| Cambio | Qué ejecutar |
|---|---|
| Código de una Lambda, rutas de `routes.json`, variables de `config.ps1` | `.\install\deploy.ps1` |
| Código o configuración del cliente Flutter | `.\install\deploy-web.ps1` |
| Nuevos usuarios con otro perfil | `.\cognito\assign-group.ps1` |

## 12. Eliminar la instalación

```powershell
.\install\destroy.ps1
```

Es destructivo: borra tablas (datos), el bucket de medios, Lambdas, Cognito y la API del prefijo configurado. Pide escribir `destruir-<prefijo>` para continuar. No toca Oracle. El bucket web y la distribución de CloudFront creados por `deploy-web.ps1` se deben revisar y eliminar aparte.

## 13. Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| `Falta install\config.ps1` | Copie `config.example.ps1` a `config.ps1`. |
| `Valores obligatorios vacíos en install\config.ps1` | Complete los valores no sensibles que el mensaje lista. Los secretos (`$VerificationHmacSecret`, claves de Kapso) y `$ValidationWhatsappPhone` se pasan por parámetro, variable de entorno o solicitud. |
| `No se encontró Apache Maven (mvn)` o error de JDK | Instale Maven y un JDK 17+, y defina `$JavaHome` o `JAVA_HOME`. |
| `No hay fuentes .ttf` | No se pudo descargar la fuente. Copie un `.ttf` a `lambdas\poster\fonts`. |
| El navegador bloquea las llamadas a la API o la subida de fotos | Falta el paso de CORS de la sección 7. |
| Las rutas profundas devuelven error al recargar | Falta la regla 403/404 → `/index.html`. `deploy-web.ps1` la crea. Si usa otra distribución, agréguela o compile con `-UrlStrategy hash`. |
| No llega el código de WhatsApp | En sandbox de Kapso el número debe unirse al sandbox y escribirle al número. Compruebe la ventana de 24 horas. |
| No llegan correos | Remitente o destinatario sin verificar en SES, o cuenta en sandbox. |
| `aws ... falló` por permisos | Al usuario le falta alguno de los permisos de la sección 1.2. |
| `deploy-web.ps1` pide `API_BASE_URL` | Falta `install\.outputs.json`: ejecute antes `deploy.ps1` o pase `-ApiBaseUrl`, `-CognitoPoolId` y `-CognitoClientId`. |

Los valores por defecto de `flutter_client/lib/core/config/app_config.dart` apuntan a un despliegue concreto. En una instalación propia, `deploy-web.ps1` los sobrescribe con `--dart-define`. Si ejecuta `flutter run` en local, pase sus propios `API_BASE_URL`, `COGNITO_POOL_ID` y `COGNITO_CLIENT_ID`.
