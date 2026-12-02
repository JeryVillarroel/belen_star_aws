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
| Facebook (Página) | No | `$FbPageId` y `$FbPageToken` para publicar carteles. |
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
3. **Clave interna HMAC:** genere un secreto de al menos 32 caracteres. No viene de AWS ni de Kapso:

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

Copie la plantilla. El archivo `config.ps1` no se versiona (está en `.gitignore`).

```powershell
Copy-Item install\config.example.ps1 install\config.ps1
```

Edite `install\config.ps1`. Estos son los valores que debe revisar:

| Variable | Obligatoria | Descripción |
|---|---|---|
| `$Region` | Sí | Región de AWS. |
| `$Prefix` | Sí | Prefijo de todos los recursos. Solo minúsculas, números y guiones (`^[a-z0-9][a-z0-9-]*$`). |
| `$Profile` | No | Perfil del AWS CLI. |
| `$CorsOrigin` | Sí | Origen permitido del frontend. En el primer despliegue deje `'*'`; en el paso 7 se cambia a la URL de CloudFront. |
| `$PortalUrl` | No | URL pública del portal. Se actualiza igual que `$CorsOrigin`. |
| `$PublicContact` | No | Teléfono público que aparece en el cartel. |
| `$SesFrom`, `$PoliceEmails`, `$PolicePhones` | Según uso | Remitente SES y destinatarios de alertas (teléfonos en formato E.164). |
| `$KapsoMode` | Sí | `'sandbox'` o `'production'`. |
| `$KapsoSandboxApiKey`, `$KapsoSandboxPhoneNumberId` | Con `sandbox` | Si quedan vacíos, `deploy.ps1` los pide por consola. |
| `$KapsoProductionApiKey`, `$KapsoProductionPhoneNumberId` | Con `production` | Igual que arriba. |
| `$VerificationHmacSecret` | Sí | Secreto de la sección 3 (32 caracteres o más). |
| `$ValidationWhatsappPhone` | Sí | Teléfono E.164 de pruebas que usa `validate.ps1`. |
| `$JavaHome` | Según entorno | Ruta del JDK 17+ (vacío = `JAVA_HOME`). |
| `$ReportTimeZone` | No | Zona horaria de las fechas del PDF. Por defecto `America/Guatemala`. |
| `$AutoPublish` | No | `'true'` publica cada caso nuevo de forma automática. |
| `$MatchThreshold` | No | Umbral (%) para marcar una coincidencia facial como probable. Por defecto `80`. |
| `$TileApiKey`, `$TileUrlLight`, `$TileUrlDark`, `$TileAttribution` | No | Mapa. Preferible pasar la clave con la variable de entorno `TILE_API_KEY`. |
| `$OracleSyncEnabled` | No | `'false'` por defecto. Ver `install/README-oracle-sync.md`. |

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
| `Valores obligatorios vacíos en install\config.ps1` | Complete los valores que el mensaje lista (Kapso, `$VerificationHmacSecret`, `$ValidationWhatsappPhone`). |
| `No se encontró Apache Maven (mvn)` o error de JDK | Instale Maven y un JDK 17+, y defina `$JavaHome` o `JAVA_HOME`. |
| `No hay fuentes .ttf` | No se pudo descargar la fuente. Copie un `.ttf` a `lambdas\poster\fonts`. |
| El navegador bloquea las llamadas a la API o la subida de fotos | Falta el paso de CORS de la sección 7. |
| Las rutas profundas devuelven error al recargar | Falta la regla 403/404 → `/index.html`. `deploy-web.ps1` la crea. Si usa otra distribución, agréguela o compile con `-UrlStrategy hash`. |
| No llega el código de WhatsApp | En sandbox de Kapso el número debe unirse al sandbox y escribirle al número. Compruebe la ventana de 24 horas. |
| No llegan correos | Remitente o destinatario sin verificar en SES, o cuenta en sandbox. |
| `aws ... falló` por permisos | Al usuario le falta alguno de los permisos de la sección 1.2. |
| `deploy-web.ps1` pide `API_BASE_URL` | Falta `install\.outputs.json`: ejecute antes `deploy.ps1` o pase `-ApiBaseUrl`, `-CognitoPoolId` y `-CognitoClientId`. |

Los valores por defecto de `flutter_client/lib/core/config/app_config.dart` apuntan a un despliegue concreto. En una instalación propia, `deploy-web.ps1` los sobrescribe con `--dart-define`. Si ejecuta `flutter run` en local, pase sus propios `API_BASE_URL`, `COGNITO_POOL_ID` y `COGNITO_CLIENT_ID`.
