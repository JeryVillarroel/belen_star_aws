# Estrella de Belén (Belen Star)

Cliente web Flutter de la plataforma de búsqueda de personas desaparecidas. El nombre de la aplicación (App_Name) es **"Estrella de Belén"** en español y **"Belen Star"** en inglés. El nombre técnico del proyecto (Project_Name) es `belen_star` (paquete Dart, carpeta y artefactos).

The Flutter web client of the missing-persons platform. The App_Name is "Estrella de Belén" (Spanish) and "Belen Star" (English); the Project_Name is `belen_star`.

## Requisitos

- Flutter SDK (canal estable) con soporte web habilitado.
- AWS CLI v2 configurado (perfil o variables de entorno; no se guardan credenciales en el repositorio).
- PowerShell y el módulo Pester (para las pruebas del script de despliegue).

## Instalar dependencias

```powershell
cd flutter_client
flutter pub get
```

## Ejecutar en el navegador

```powershell
flutter run -d chrome
```

Todos los valores tienen un valor por defecto en `lib/core/config/app_config.dart` y se pueden sobrescribir con `--dart-define=NOMBRE=valor`:

| Define | Descripción | Valor por defecto |
| --- | --- | --- |
| `API_BASE_URL` | URL base de API Gateway | `https://02hzhng6m8.execute-api.us-east-1.amazonaws.com/prod` |
| `COGNITO_POOL_ID` | User Pool de Cognito | `us-east-1_2qFNA7KQh` |
| `COGNITO_CLIENT_ID` | App Client de Cognito (público, sin secreto) | `7tsidvffs8jsj3r5icgqg2ktef` |
| `AWS_REGION` | Región AWS | `us-east-1` |
| `TILE_URL_LIGHT` | Plantilla de teselas, tema claro; puede incluir `{apiKey}`, que se reemplaza por `TILE_API_KEY` | `https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png` |
| `TILE_URL_DARK` | Plantilla de teselas, tema oscuro; puede incluir `{apiKey}`, que se reemplaza por `TILE_API_KEY` | `https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png` |
| `TILE_API_KEY` | Clave del proveedor de teselas; se inserta en lugar de `{apiKey}` en las plantillas `TILE_URL_*` | vacío |
| `TILE_ATTRIBUTION` | Atribución del mapa | `© OpenStreetMap contributors © CARTO` |
| `URL_STRATEGY` | `path` (por defecto) o `hash` | `path` |

Ejemplo:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=https://example.execute-api.us-east-1.amazonaws.com/prod --dart-define=URL_STRATEGY=hash
```

Ejemplo con un proveedor de teselas que requiere clave (el host es ilustrativo; use la clave tal como la emitió el proveedor):

```powershell
flutter run -d chrome --dart-define=TILE_API_KEY=<su clave> --dart-define=TILE_URL_LIGHT=https://api.example.com/tiles/{z}/{x}/{y}.png?key={apiKey}
```

## Pruebas

```powershell
flutter analyze
flutter test
# Pruebas Pester del script de despliegue (Cache-Control y ejecución en seco)
Invoke-Pester .\tool\tests
# Escaneo de secretos en lib/ y build/web (sale con código 1 si encuentra alguno)
.\tool\scan_secrets.ps1
```

## Compilar

```powershell
flutter build web --release --no-web-resources-cdn --base-href / --dart-define=URL_STRATEGY=path
```

`--no-web-resources-cdn` sirve CanvasKit desde el mismo origen, lo que permite una CSP estrecha. El resultado queda en `build/web`.

## Desplegar

`deploy.ps1` compila, sincroniza con S3 e invalida CloudFront en cinco pasos: build, `aws s3 sync` con `Cache-Control: public, max-age=31536000, immutable`, subida de los Entry_Files (`index.html`, `flutter_service_worker.js`, `flutter_bootstrap.js`, `version.json`, `manifest.json`) con `Cache-Control: no-cache, no-store, must-revalidate`, `aws cloudfront create-invalidation` de esos cinco archivos y consulta del dominio. Si un paso falla, el script termina con código distinto de cero.

Parámetros:

| Parámetro | Obligatorio | Descripción |
| --- | --- | --- |
| `-BucketName` | sí | Bucket S3 de hosting |
| `-DistributionId` | sí | ID de la distribución de CloudFront |
| `-Region` | sí | Región del bucket |
| `-BaseHref` | no | Por defecto `/`; debe empezar y terminar con `/` |
| `-UrlStrategy` | no | `path` (por defecto) o `hash` |

```powershell
.\flutter_client\deploy.ps1 -BucketName <bucket> -DistributionId <id> -Region us-east-1
```

Alternativa: copie `deploy.config.example.ps1` a `deploy.config.ps1` (no se versiona), complete `$BucketName`, `$DistributionId`, `$Region`, `$BaseHref` y `$UrlStrategy`, y ejecute `.\flutter_client\deploy.ps1`. Los parámetros explícitos tienen prioridad sobre el archivo. Al terminar, el script imprime `CloudFront_Origin: https://<dominio>`; ese valor es el que debe permitir el CORS descrito abajo.

## Configuración de CloudFront y S3

- **Rutas profundas (SPA):** configure respuestas de error personalizadas en la distribución: códigos **403 y 404 → `/index.html` con código de respuesta 200**. Es necesario con `URL_STRATEGY=path`.
- **Estrategia hash:** si no puede configurar la reescritura, compile con `--dart-define=URL_STRATEGY=hash` (o `-UrlStrategy hash` en `deploy.ps1`); las rutas usan `/#/...` y no requieren reescritura.
- **OAC:** el bucket de hosting solo se lee a través de CloudFront con Origin Access Control; la política del bucket permite `s3:GetObject` al principal `cloudfront.amazonaws.com` condicionado al ARN de la distribución.
- **HTTP → HTTPS:** en el comportamiento por defecto use *Viewer protocol policy* = *Redirect HTTP to HTTPS*.
- **Acceso público bloqueado:** active las cuatro opciones de *Block Public Access* en el bucket de hosting.

### CORS

La política de origen debe permitir el CloudFront_Origin (`https://<dominio-cloudfront>`, el valor que imprime `deploy.ps1`).

- **API Gateway:** permita ese origen en las respuestas CORS de la API (`Access-Control-Allow-Origin`), los métodos usados y las cabeceras `Authorization`, `Content-Type` y `X-Case-Token` (o las que use la API) en los preflight `OPTIONS`.
- **Buckets de medios (casos y avistamientos):** en ambos buckets configure CORS que permita el origen de CloudFront con método **`PUT`** (y `GET`/`HEAD`) y la cabecera **`Content-Type`** en `AllowedHeaders`, porque el cliente sube las fotos con URL prefirmadas:

```json
[
  {
    "AllowedOrigins": ["https://<dominio-cloudfront>"],
    "AllowedMethods": ["PUT", "GET", "HEAD"],
    "AllowedHeaders": ["Content-Type"],
    "MaxAgeSeconds": 3000
  }
]
```

### Content-Security-Policy

Añada esta cabecera en CloudFront (response headers policy) o equivalente:

```
default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline';
img-src 'self' data: blob: https://*.basemaps.cartocdn.com https://*.s3.us-east-1.amazonaws.com;
connect-src 'self' https://02hzhng6m8.execute-api.us-east-1.amazonaws.com https://cognito-idp.us-east-1.amazonaws.com
  https://*.s3.us-east-1.amazonaws.com https://*.basemaps.cartocdn.com;
font-src 'self' data:; worker-src 'self' blob:; frame-ancestors 'none'
```

Si cambia el proveedor de teselas, la API o la región, actualice `img-src` y `connect-src` con los nuevos hosts.

## Páginas informativas públicas (Info_Page)

No existe `sitemap.xml` en `web/`, por lo que las rutas se documentan aquí. Las once rutas públicas (definidas en `routeTemplates`, `lib/core/routing/route_codec.dart`) son accesibles sin iniciar sesión:

| Ruta | Página |
| --- | --- |
| `/info` | Centro de información (hub) |
| `/about` | Acerca de |
| `/help/missing-person` | Guía: qué hacer ante una persona desaparecida |
| `/how-it-works` | Cómo funciona |
| `/prevention` | Prevención |
| `/safe-sharing` | Compartir de forma segura |
| `/resources` | Recursos |
| `/faq` | Preguntas frecuentes |
| `/contact` | Contacto |
| `/privacy` | Privacidad |
| `/terms` | Términos |

Estrategia de URL: `lib/main.dart` ya usa URLs con ruta (`usePathUrlStrategy`) por defecto y solo cambia a hash con `URL_STRATEGY=hash`; no se requiere ningún cambio. Con `path`, las rutas anteriores dependen de las respuestas de error 403/404 → `/index.html` descritas arriba.

Backend: la Lambda `info-content` y la tabla DynamoDB `<prefijo>-site-content` se despliegan con `install/deploy.ps1`. El contenido inicial (`database/seed/site-content.json`) se carga con `install/seed-site-content.ps1` solo cuando la tabla está vacía, de modo que no se pisan las ediciones del administrador en despliegues posteriores.

## Proveedor de teselas (Tile_Provider)

El mapa usa teselas configurables mediante `TILE_URL_LIGHT`, `TILE_URL_DARK` y `TILE_ATTRIBUTION` (ver tabla de defines). Los valores por defecto usan Carto (`basemaps.cartocdn.com`), que no necesita clave.

- La clave de teselas (`TILE_API_KEY`) es visible para cualquier usuario del navegador. Restrínjala en el proveedor al referrer del CloudFront_Origin y solo al producto de teselas. No la escriba en el código ni en el repositorio; páselo solo con `--dart-define` o con la variable de entorno `TILE_API_KEY` al desplegar. Esta funcionalidad reemplaza la indicación «sin clave de API» de la especificación flutter-web-client.
- Rotación de la clave: (1) cree una clave nueva en el proveedor; (2) recompile y despliegue con la clave nueva; (3) revoque la clave anterior.
- La política de uso de teselas de OpenStreetMap ([operations.osmfoundation.org/policies/tiles](https://operations.osmfoundation.org/policies/tiles/)) prohíbe el uso intensivo del servidor estándar y exige atribución. Para producción use otro proveedor o su propio servidor y mantenga la atribución correcta en `TILE_ATTRIBUTION`.
- Al cambiar de proveedor, añada su host a la CSP (`img-src`).

## Kapso (WhatsApp): modo sandbox

- En modo sandbox, el número de WhatsApp del usuario debe unirse primero al sandbox de Kapso y enviarle un mensaje antes de poder recibir el código de verificación. Si la API responde `WHATSAPP_NUMBER_INVALID`, el cliente muestra estas instrucciones.
- Los mensajes de texto libre de WhatsApp solo se entregan dentro de las **24 horas** posteriores al último mensaje recibido del destinatario; el cliente muestra esta nota en la pantalla de verificación.
- El cliente no contiene credenciales de Kapso.
