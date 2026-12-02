# Design Document

## Overview

La funcionalidad agrega tres páginas HTML estáticas en español (política de privacidad, eliminación de datos y condiciones del servicio) que se publican bajo el dominio CloudFront existente, junto con la app Flutter web. No hay backend nuevo, ni recursos AWS nuevos, ni scripts nuevos de despliegue.

Hallazgos de la investigación del repositorio que condicionan el diseño:

- `flutter build web` copia todo el contenido de `flutter_client\web\` a `build\web\`. Una carpeta `flutter_client\web\legal\` llega al Build_Output sin configuración adicional.
- `install\deploy-web.ps1` ejecuta `aws s3 sync ... --delete`. Como los archivos legales existen en el Build_Output, `--delete` no los elimina del Web_Bucket.
- `aws s3 sync` asigna `Content-Type` por extensión, así que los `.html` se suben como `text/html` (Requisito 5.7) sin cambios.
- La distribución se crea con `CustomErrorResponses` 403 y 404 hacia `/index.html` (para la SPA). Esto es relevante: si un archivo legal no existe en el bucket, la respuesta sería el `index.html` de Flutter con 200. Por eso la verificación final (Requisito 7.2) debe comprobar el contenido y no solo el estado HTTP.
- El script invalida `/*` en cada ejecución (Requisito 5.5 ya cubierto).
- `sync` aplica `Cache-Control: public, max-age=31536000, immutable` a todo lo que no sea un archivo de entrada. Para páginas legales editables esto deja al navegador con una copia de un año aunque CloudFront se invalide. Es la única modificación al script que propone este diseño (ver Decisiones).

### Decisiones de diseño

| Decisión | Alternativas | Elección y razón |
|---|---|---|
| Ubicación de los fuentes | Carpeta aparte copiada por el script; `web\` raíz | `flutter_client\web\legal\`: Flutter las copia solo y el flujo existente las publica sin pasos manuales. |
| Estilos | Hoja CSS compartida; CDN | CSS inline duplicado en cada archivo (Requisito 4.1: sin recursos externos). Son tres archivos; la duplicación es aceptable y cada página queda autónoma. |
| Correo de contacto | Variable leída de `config.ps1` | Valor literal `jery.villarroel@gmail.com` escrito en las tres páginas (Requisitos 6.1, 6.3: no se incorporan otros valores de `config.ps1`). Se informa como supuesto. |
| Enlaces entre páginas | Absolutos con dominio | Relativos (`privacidad.html`), así funcionan si cambia el dominio. |
| Caché | Dejar `immutable` | Cambio mínimo en `deploy-web.ps1`: las páginas bajo `legal/` se suben con `Cache-Control: no-cache, no-store, must-revalidate`, igual que los archivos de entrada. Evita que una corrección legal quede un año en cachés de navegador. |
| Correctness Properties | Pruebas basadas en propiedades | No aplica: contenido estático (HTML) y configuración de despliegue. Se usan pruebas de ejemplo (ver Testing Strategy). |

## Architecture

```mermaid
flowchart LR
  A[flutter_client/web/legal/*.html] -->|flutter build web| B[build/web/legal/*.html]
  B -->|s3 sync --delete + cp con no-cache| C[(Web_Bucket S3 privado)]
  C -->|OAC| D[CloudFront]
  D -->|HTTPS| E[Visitante / Meta crawler]
  F[deploy-web.ps1] -->|create-invalidation /*| D
```

Flujo de publicación: el usuario ejecuta `.\install\deploy-web.ps1` como siempre. El script compila, sincroniza el Build_Output, sube los archivos de entrada y `legal/` sin caché, e invalida CloudFront. Después se verifican las tres URLs.

URLs finales (dominio actual de `install\config.ps1`):

| Campo de Facebook_App_Settings | URL |
|---|---|
| Política de privacidad | `https://d3mhzzww3ps3sc.cloudfront.net/legal/privacidad.html` |
| Eliminación de datos de usuario | `https://d3mhzzww3ps3sc.cloudfront.net/legal/eliminacion-de-datos.html` |
| URL de Condiciones del servicio | `https://d3mhzzww3ps3sc.cloudfront.net/legal/condiciones-del-servicio.html` |

El dominio real se toma de `$PortalUrl` en `install\config.ps1` y se contrasta con el dominio que imprime el script (`Distribution_URL`). Si difieren, se usa el publicado y se informa (Requisito 7.4).

## Components and Interfaces

### 1. Páginas HTML (`flutter_client\web\legal\`)

Tres archivos con la misma estructura:

```html
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>[título único de la página] - Belen Star</title>
  <style>/* CSS compartido, inline */</style>
</head>
<body>
  <main>
    <h1>…</h1>
    <p class="updated">Última actualización: <fecha></p>
    <!-- secciones -->
  </main>
  <footer>
    <a href="privacidad.html">Política de privacidad</a>
    <a href="eliminacion-de-datos.html">Eliminación de datos</a>
    <a href="condiciones-del-servicio.html">Condiciones del servicio</a>
  </footer>
</body>
</html>
```

Contenido por página:

- `privacidad.html` (Requisito 1): categorías de datos (fotos, nombres, datos de contacto, datos recibidos de Facebook); finalidades; terceros receptores (Amazon Web Services, Facebook, WhatsApp, TikTok); criterios de conservación; derechos del usuario y correo de contacto; fecha de última actualización; enlaces a eliminación de datos y condiciones.
- `eliminacion-de-datos.html` (Requisito 2): enlace `mailto:jery.villarroel@gmail.com` (con asunto prellenado opcional); pasos para solicitar; datos que se incluyen para identificar al titular (nombre, correo o teléfono usado en la app, enlace o nombre del perfil de Facebook); plazo máximo de 30 días; datos eliminados y datos retenidos por obligación legal; enlace a la política de privacidad.
- `condiciones-del-servicio.html` (Requisito 3): propósito del servicio; reglas de uso aceptable; responsabilidades del usuario; limitación de responsabilidad; política de modificación; correo de contacto; fecha de última actualización; enlace a privacidad.

Requisitos transversales (Requisito 4): sin `<script>`, `<link>` ni `@import`/fuentes externas; viewport; `<title>` distinto en cada archivo; mismo bloque `<style>` y mismo pie en las tres.

El contenido legal se redacta en términos generales para una app de búsqueda de personas/mascotas con reportes y avistamientos. El administrador debe revisarlo antes de enviarlo a Meta; este diseño no sustituye asesoría legal.

### 2. Cambio en `install\deploy-web.ps1`

Dos cambios acotados, sin alterar parámetros ni la interfaz del script:

1. `Get-CacheControl` (función pura): devuelve `$NoCacheControl` también para rutas que empiecen por `legal/` y terminen en `.html`; el resto de la lógica no cambia.

```powershell
if ($name -clike 'legal/*.html') { return $script:NoCacheControl }
```

2. Paso `Sincronizando el Build_Output con S3`: el `sync` principal agrega `--exclude 'legal/*'`, y luego se ejecuta una segunda sincronización de la carpeta `legal` con `--delete` y el `Cache-Control` sin caché:

```powershell
$legalDir = Join-Path $script:BuildDir 'legal'
if (Test-Path -LiteralPath $legalDir) {
  Aws s3 sync $legalDir "$dest/legal" --delete --cache-control (Get-CacheControl 'legal/x.html') | Out-Null
}
```

La exclusión es necesaria porque `aws s3 sync` aplica el mismo filtro a origen y destino. Sin la segunda sincronización con `--delete`, un archivo legal retirado quedaría huérfano. `Content-Type` sigue siendo `text/html` por extensión.

### 3. Verificación posterior a la publicación

Una comprobación manual o con un fragmento de PowerShell (no se agrega script al repositorio) por cada URL:

```powershell
$r = Invoke-WebRequest -Uri $url -UseBasicParsing
# Esperado: StatusCode 200, Content-Type text/html, y el cuerpo contiene el <title> propio de la página
```

Se exige que el cuerpo contenga el `<title>` esperado y no el marcador del `index.html` de Flutter, porque la regla de error 403/404 hacia `/index.html` devolvería 200 aunque el archivo no existiera. Cada falla se informa con URL y estado observado (Requisito 7.3).

## Data Models

No hay modelos de datos ni almacenamiento. Los únicos "datos" son los valores de contenido fijo:

| Valor | Origen | Uso |
|---|---|---|
| `ContactEmail` | `jery.villarroel@gmail.com` (indicado por el dueño del proyecto) | Tres páginas |
| `LastUpdated` | Fecha de redacción, en formato "D de mes de AAAA" | Privacidad y condiciones |
| `SiteDomain` | `$PortalUrl` de `install\config.ps1` / `Distribution_URL` del script | Solo para armar las URLs que se entregan al usuario |

## Error Handling

| Situación | Tratamiento |
|---|---|
| Falta un archivo legal en el Build_Output | El paso de sync de `legal` se omite (`Test-Path`) y la verificación posterior detecta que la URL devuelve el `index.html` de Flutter; se informa como falla. |
| URL con estado distinto de 200 o `Content-Type` no HTML | Se informa URL y estado observado (Requisito 7.3). |
| Dominio publicado distinto del de `config.ps1` | Se usa el dominio publicado y se informa (Requisito 7.4). |
| Correo de contacto sin confirmar | Se usa `jery.villarroel@gmail.com` y se informa el supuesto (Requisito 6.2). |
| Caché antigua en CloudFront | El script ya invalida `/*`; además `legal/` se sube sin caché de navegador. |
| Falla de AWS CLI en el sync | El mecanismo existente de `Step` termina con el mensaje del paso. |

## Testing Strategy

Las propiedades de corrección (property-based testing) no aplican: el entregable es contenido HTML estático y configuración de despliegue, sin lógica de entrada/salida con espacio de entradas amplio. Por eso este diseño no incluye sección Correctness Properties. Se usan pruebas de ejemplo y de humo.

**Pruebas de ejemplo sobre los archivos fuente** (fragmento de PowerShell o Pester si ya se usa para `deploy-web.ps1`), para cada uno de los tres archivos:

- Existe en `flutter_client\web\legal\` con el nombre exacto (5.1).
- Contiene `<html lang="es">`, `<meta charset="utf-8">` y el meta viewport (1.1, 2.1, 3.1, 4.2).
- Contiene un `<title>` y los tres son distintos entre sí (4.4).
- No contiene `<script`, `<link` ni `http(s)://` en `src`/`href` de recursos externos; solo los enlaces permitidos (4.1).
- El pie enlaza a los tres archivos (4.3).
- Contiene exactamente el correo de contacto esperado y ninguna otra dirección; no contiene valores de `config.ps1` como claves o IDs (6.1, 6.3).
- Verificaciones de contenido específicas: privacidad menciona AWS, Facebook, WhatsApp y TikTok y enlaza a eliminación y condiciones (1.3, 1.6); eliminación contiene `mailto:` y "30 días" y enlaza a privacidad (2.2, 2.4, 2.6); condiciones enlaza a privacidad (3.4).

**Pruebas unitarias de la función pura** `Get-CacheControl` (si existe un archivo Pester para `deploy-web.ps1`): `legal/privacidad.html` devuelve no-cache; `main.dart.js` sigue devolviendo immutable; `index.html` sigue sin caché.

**Prueba de integración tras `.\install\deploy-web.ps1`** (1 ejecución real): `flutter build web` genera `build\web\legal\*.html` (5.2); las tres URLs devuelven 200, `text/html` y el `<title>` propio por HTTPS (5.4, 5.6, 5.7, 7.2); los objetos en S3 siguen presentes tras el `--delete` (5.3); se creó la invalidación (5.5).

**Revisión manual**: el administrador revisa el texto legal y confirma el correo de contacto antes de registrar las URLs en Meta.
