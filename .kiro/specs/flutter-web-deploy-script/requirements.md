# Requirements Document

## Introduction

Este documento describe un script PowerShell nuevo, llamado `deploy-web.ps1` y ubicado en la carpeta `install` junto a `install\deploy.ps1` y `install\config.ps1`, que compila la app Flutter web (`flutter_client`) y la publica en un bucket de Amazon S3 privado servido por Amazon CloudFront. El script sigue el estilo de `install\deploy.ps1` y `install\config.ps1` (mensajes en español, AWS CLI, ejecución idempotente, función `Fail`, pasos numerados). Usa el dominio `*.cloudfront.net` que genera AWS, sin certificado propio ni Route 53. Los `--dart-define` corresponden a los nombres leídos por `flutter_client\lib\core\config\app_config.dart`: `API_BASE_URL`, `COGNITO_POOL_ID`, `COGNITO_CLIENT_ID`, `TILE_API_KEY` y `URL_STRATEGY`.

El script coexiste con el `flutter_client\deploy.ps1` existente, que no se reemplaza ni se modifica.

Limitación conocida: `CorsOrigin` y `PortalUrl` de `install\config.ps1` deben ser la URL de CloudFront, que solo se conoce tras crear la distribución. El script no modifica `config.ps1`; imprime la URL e indica volver a ejecutar `install\deploy.ps1` con ese valor.

## Glossary

- **Web_Deploy_Script**: Script PowerShell nuevo `install\deploy-web.ps1` que compila y publica la app Flutter web en S3 y CloudFront.
- **Legacy_Client_Deploy_Script**: Script existente `flutter_client\deploy.ps1`, que permanece sin cambios.
- **Backend_Deploy_Script**: Script existente `install\deploy.ps1`.
- **Config_File**: Archivo `install\config.ps1`, que define `$Region`, `$Prefix`, `$Profile`, `$CorsOrigin` y `$PortalUrl`.
- **Outputs_File**: Archivo `install\.outputs.json` que escribe el Backend_Deploy_Script, con las claves `apiUrl`, `userPoolId`, `appClientId`, `region` y `prefix`.
- **Flutter_App**: Proyecto Flutter ubicado en `flutter_client`.
- **Build_Output**: Directorio `flutter_client\build\web` generado por `flutter build web --release`.
- **Web_Bucket**: Bucket de S3 que almacena el Build_Output.
- **Distribution**: Distribución de CloudFront que sirve el Web_Bucket.
- **OAC**: Origin Access Control de CloudFront.
- **Distribution_URL**: URL `https://<dominio>.cloudfront.net` de la Distribution.
- **Hashed_File**: Archivo del Build_Output cuyo nombre no pertenece a la lista de Entry_Files.
- **Entry_File**: Archivo del Build_Output que debe revalidarse en cada carga: `index.html`, `flutter_service_worker.js`, `flutter_bootstrap.js`, `version.json` y `manifest.json`.
- **Url_Strategy**: Estrategia de URL de Flutter web, con valor `path` o `hash`.
- **Tile_Api_Key**: Valor opcional de `TILE_API_KEY`; es un dato sensible.

## Requirements

### Requirement 1: Obtención de parámetros

**User Story:** As a desarrollador, I want que el script me pida por consola los parámetros que no pasé como argumento, so that pueda ejecutarlo sin memorizar su sintaxis.

#### Acceptance Criteria

1. WHEN un parámetro de región, perfil de AWS, prefijo, nombre del Web_Bucket, API_BASE_URL, COGNITO_POOL_ID, COGNITO_CLIENT_ID o Url_Strategy no se recibe como argumento, THE Web_Deploy_Script SHALL solicitarlo por consola.
2. WHEN un parámetro se recibe como argumento, THE Web_Deploy_Script SHALL usar el argumento sin solicitarlo por consola.
3. WHEN el Config_File existe, THE Web_Deploy_Script SHALL ofrecer `$Region`, `$Profile` y `$Prefix` del Config_File como valores por defecto de la región, el perfil y el prefijo.
4. WHEN el usuario deja vacío el prefijo y el Config_File no define `$Prefix`, THE Web_Deploy_Script SHALL terminar con un mensaje de error que indica que el prefijo es obligatorio.
5. WHEN el usuario deja vacío el nombre del Web_Bucket, THE Web_Deploy_Script SHALL usar `<prefijo>-web-<id de cuenta de AWS>` como nombre.
6. THE Web_Deploy_Script SHALL aceptar `path` o `hash` como únicos valores de Url_Strategy, con `path` como valor por defecto.
7. IF la Url_Strategy recibida no es `path` ni `hash`, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error antes de realizar llamadas a AWS.
8. IF el prefijo no cumple el patrón `^[a-z0-9][a-z0-9-]*$`, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error antes de realizar llamadas a AWS.
9. IF la sesión no es interactiva y falta un parámetro obligatorio, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que nombra el parámetro faltante.

### Requirement 2: Lectura de valores desde los outputs del backend

**User Story:** As a desarrollador, I want leer API_BASE_URL, COGNITO_POOL_ID y COGNITO_CLIENT_ID de los outputs del backend, so that no tenga que copiarlos a mano.

#### Acceptance Criteria

1. WHEN el Outputs_File existe y API_BASE_URL, COGNITO_POOL_ID o COGNITO_CLIENT_ID no se recibe como argumento, THE Web_Deploy_Script SHALL proponer los valores `apiUrl`, `userPoolId` y `appClientId` del Outputs_File como valores por defecto.
2. WHEN el usuario acepta el valor propuesto, THE Web_Deploy_Script SHALL usar el valor del Outputs_File.
3. WHEN el usuario escribe otro valor, THE Web_Deploy_Script SHALL usar el valor escrito.
4. IF el Outputs_File no existe o no contiene una clave, THEN THE Web_Deploy_Script SHALL solicitar el valor correspondiente por consola sin valor por defecto.
5. IF el Outputs_File existe y no es un JSON válido, THEN THE Web_Deploy_Script SHALL mostrar una advertencia y solicitar los valores por consola.
6. IF API_BASE_URL, COGNITO_POOL_ID o COGNITO_CLIENT_ID queda vacío tras la solicitud, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error antes de realizar llamadas a AWS.

### Requirement 3: Tile_Api_Key opcional y protegida

**User Story:** As a desarrollador, I want proporcionar la clave de mapas de forma oculta y opcional, so that no quede expuesta en pantalla ni en el historial.

#### Acceptance Criteria

1. WHEN la Tile_Api_Key no se recibe como argumento, THE Web_Deploy_Script SHALL solicitarla por consola sin mostrar los caracteres escritos.
2. WHEN el usuario deja vacía la Tile_Api_Key, THE Web_Deploy_Script SHALL continuar y omitir `--dart-define=TILE_API_KEY`.
3. WHEN la Tile_Api_Key no está vacía, THE Web_Deploy_Script SHALL incluir `--dart-define=TILE_API_KEY=<valor>` en la compilación.
4. THE Web_Deploy_Script SHALL excluir el valor de la Tile_Api_Key de toda salida de consola y de todo mensaje de error.

### Requirement 4: Validación previa

**User Story:** As a desarrollador, I want que el script valide el entorno antes de crear recursos, so that los errores se detecten pronto.

#### Acceptance Criteria

1. IF el comando `aws` no se encuentra, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que indica que falta AWS CLI.
2. IF el comando `flutter` no se encuentra, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que indica que falta Flutter SDK.
3. IF el directorio `flutter_client` no contiene `pubspec.yaml`, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que indica la ruta esperada.
4. WHEN se indica un perfil de AWS, THE Web_Deploy_Script SHALL ejecutar todas las llamadas a AWS CLI con ese perfil y la región indicada.
5. IF la consulta de la identidad de la cuenta de AWS falla, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que incluye el motivo devuelto por AWS CLI.

### Requirement 5: Compilación de la Flutter_App

**User Story:** As a desarrollador, I want que el script compile la app en modo release con la configuración correcta, so that el build publicado apunte al backend desplegado.

#### Acceptance Criteria

1. WHEN los parámetros son válidos, THE Web_Deploy_Script SHALL ejecutar `flutter build web --release` en el directorio `flutter_client`.
2. THE Web_Deploy_Script SHALL pasar a la compilación `--dart-define` para `API_BASE_URL`, `COGNITO_POOL_ID`, `COGNITO_CLIENT_ID`, `AWS_REGION` y `URL_STRATEGY` con los valores resueltos.
3. IF `flutter build web` termina con un código de salida distinto de cero, THEN THE Web_Deploy_Script SHALL terminar con ese código sin subir archivos ni crear una invalidación.
4. IF el Build_Output no contiene `index.html` tras la compilación, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error.

### Requirement 6: Bucket S3 privado

**User Story:** As a responsable de seguridad, I want que el bucket web sea privado y cifrado, so that el contenido solo se obtenga a través de CloudFront.

#### Acceptance Criteria

1. WHEN el Web_Bucket no existe, THE Web_Deploy_Script SHALL crearlo en la región indicada.
2. THE Web_Deploy_Script SHALL activar en el Web_Bucket las cuatro opciones de Block Public Access.
3. THE Web_Deploy_Script SHALL configurar en el Web_Bucket el cifrado del lado del servidor con AES256.
4. THE Web_Deploy_Script SHALL aplicar al Web_Bucket una política que permite `s3:GetObject` únicamente al principal `cloudfront.amazonaws.com` cuando `AWS:SourceArn` es el ARN de la Distribution.
5. IF la creación o configuración del Web_Bucket falla, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que incluye el motivo devuelto por AWS CLI.

### Requirement 7: Distribución de CloudFront

**User Story:** As a desarrollador, I want una distribución de CloudFront con acceso seguro al bucket, so that la app se sirva por HTTPS con rutas de la SPA funcionando.

#### Acceptance Criteria

1. WHEN no existe una Distribution para el Web_Bucket, THE Web_Deploy_Script SHALL crear una Distribution cuyo origen es el Web_Bucket y que usa un OAC con firma `sigv4` para S3.
2. THE Web_Deploy_Script SHALL configurar la Distribution con `index.html` como objeto raíz por defecto.
3. THE Web_Deploy_Script SHALL configurar la Distribution con `redirect-to-https` como política de protocolo del visitante.
4. THE Web_Deploy_Script SHALL configurar la Distribution para responder a un error 403 del origen con `/index.html` y código de respuesta 200.
5. THE Web_Deploy_Script SHALL configurar la Distribution para responder a un error 404 del origen con `/index.html` y código de respuesta 200.
6. THE Web_Deploy_Script SHALL usar el certificado y el dominio `*.cloudfront.net` predeterminados de CloudFront.
7. WHEN la Distribution se crea, THE Web_Deploy_Script SHALL esperar a que su estado sea `Deployed` antes de mostrar la Distribution_URL.
8. THE Web_Deploy_Script SHALL identificar la Distribution del Web_Bucket mediante un comentario o una etiqueta que contiene el nombre del Web_Bucket.
9. IF la creación de la Distribution falla, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error que incluye el motivo devuelto por AWS CLI.

### Requirement 8: Subida y caché

**User Story:** As a desarrollador, I want que los archivos se suban con las cabeceras de caché correctas, so that los usuarios reciban siempre la versión vigente sin perder el beneficio de la caché.

#### Acceptance Criteria

1. WHEN la Distribution y el Web_Bucket están configurados, THE Web_Deploy_Script SHALL sincronizar el Build_Output con el Web_Bucket usando `aws s3 sync` con `--delete`.
2. THE Web_Deploy_Script SHALL asignar `Cache-Control: public, max-age=31536000, immutable` a los Hashed_File.
3. THE Web_Deploy_Script SHALL asignar `Cache-Control: no-cache, no-store, must-revalidate` a `index.html`.
4. THE Web_Deploy_Script SHALL asignar `Cache-Control: no-cache, no-store, must-revalidate` a los demás Entry_File.
5. WHEN la subida termina, THE Web_Deploy_Script SHALL crear una invalidación de CloudFront para la ruta `/*` en cada ejecución.
6. IF la subida o la invalidación falla, THEN THE Web_Deploy_Script SHALL terminar con un mensaje de error y un código de salida distinto de cero.

### Requirement 9: Ejecución repetible

**User Story:** As a desarrollador, I want poder ejecutar el script varias veces, so that publique nuevas versiones sin duplicar recursos.

#### Acceptance Criteria

1. WHEN el Web_Bucket ya existe, THE Web_Deploy_Script SHALL reutilizarlo sin recrearlo.
2. WHEN ya existe una Distribution para el Web_Bucket, THE Web_Deploy_Script SHALL reutilizarla sin crear otra.
3. WHEN el Web_Bucket ya existe, THE Web_Deploy_Script SHALL reaplicar el bloqueo de acceso público, el cifrado y la política de acceso de la Distribution.
4. WHEN el Web_Bucket ya existe, THE Web_Deploy_Script SHALL conservar los datos del Web_Bucket hasta la sincronización de la ejecución actual.
5. FOR ALL ejecuciones consecutivas con los mismos parámetros, THE Web_Deploy_Script SHALL dejar el mismo conjunto de recursos de AWS y el mismo Distribution_URL (propiedad de idempotencia).

### Requirement 10: Ubicación y coexistencia

**User Story:** As a desarrollador, I want que el nuevo script conviva con el existente, so that ningún flujo de despliegue actual se rompa.

#### Acceptance Criteria

1. THE Web_Deploy_Script SHALL residir en `install\deploy-web.ps1`, en la misma carpeta que el Backend_Deploy_Script y el Config_File.
2. THE Web_Deploy_Script SHALL dejar el Legacy_Client_Deploy_Script sin modificar.
3. THE Web_Deploy_Script SHALL ejecutarse sin invocar el Legacy_Client_Deploy_Script.
4. WHEN el Web_Deploy_Script resuelve rutas, THE Web_Deploy_Script SHALL calcular la ruta de `flutter_client`, del Config_File y del Outputs_File a partir de la ubicación del propio script.

### Requirement 11: Resultado y limitación del backend

**User Story:** As a desarrollador, I want ver la URL final y saber qué hacer con CorsOrigin y PortalUrl, so that el backend acepte el origen de la app.

#### Acceptance Criteria

1. WHEN el despliegue termina, THE Web_Deploy_Script SHALL mostrar la Distribution_URL.
2. WHEN el despliegue termina, THE Web_Deploy_Script SHALL mostrar un mensaje que indica asignar la Distribution_URL a `$CorsOrigin` y `$PortalUrl` en el Config_File y volver a ejecutar el Backend_Deploy_Script.
3. THE Web_Deploy_Script SHALL dejar el Config_File sin modificar.
4. WHEN `$CorsOrigin` o `$PortalUrl` del Config_File difiere de la Distribution_URL, THE Web_Deploy_Script SHALL incluir en el mensaje del criterio 2 una advertencia de que el backend aún no acepta ese origen.
5. IF un paso falla, THEN THE Web_Deploy_Script SHALL mostrar el nombre del paso y terminar con un código de salida distinto de cero.
