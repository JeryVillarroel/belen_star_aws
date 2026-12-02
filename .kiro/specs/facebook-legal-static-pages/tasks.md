# Implementation Plan: Facebook Legal Static Pages

## Overview

Se crean tres páginas HTML estáticas en `flutter_client\web\legal\`, se ajusta `install\deploy-web.ps1` para subir `legal/` sin caché de navegador y se verifica la publicación. El diseño no tiene sección Correctness Properties, así que solo hay pruebas de ejemplo. El lenguaje es HTML/CSS para las páginas y PowerShell para el script de despliegue.

## Tasks

- [x] 1. Crear la página de política de privacidad
  - Crear `flutter_client\web\legal\privacidad.html` con `<html lang="es">`, `<meta charset="utf-8">`, meta viewport y `<title>` único
  - Incluir el bloque `<style>` inline compartido (sin scripts, `<link>` ni fuentes externas) y el pie con enlaces relativos a las tres páginas
  - Describir categorías de datos (fotos, nombres, datos de contacto, datos de Facebook), finalidades, terceros (Amazon Web Services, Facebook, WhatsApp, TikTok), criterios de conservación y derechos del usuario
  - Mostrar `jery.villarroel@gmail.com` como correo de contacto y la fecha de última actualización
  - Enlazar a `eliminacion-de-datos.html` y `condiciones-del-servicio.html`
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 4.1, 4.2, 4.3, 4.4, 5.1, 6.1, 6.3_

- [x] 2. Crear las páginas de eliminación de datos y condiciones del servicio
  - [x] 2.1 Crear `flutter_client\web\legal\eliminacion-de-datos.html`
    - Reutilizar la misma estructura, el mismo `<style>` y el mismo pie que la página de privacidad, con `<title>` distinto
    - Incluir enlace `mailto:jery.villarroel@gmail.com`
    - Listar los pasos para solicitar la eliminación y los datos a incluir en el correo (nombre, correo o teléfono usado en la app, perfil de Facebook)
    - Indicar el plazo máximo de 30 días y describir los datos eliminados y los retenidos por obligación legal
    - Enlazar a `privacidad.html`
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 4.1, 4.2, 4.3, 4.4, 5.1, 6.1, 6.3_

  - [x] 2.2 Crear `flutter_client\web\legal\condiciones-del-servicio.html`
    - Reutilizar la misma estructura, el mismo `<style>` y el mismo pie, con `<title>` distinto
    - Describir propósito del servicio, uso aceptable, responsabilidades del usuario, limitación de responsabilidad y política de modificación
    - Mostrar el correo de contacto y la fecha de última actualización
    - Enlazar a `privacidad.html`
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 4.1, 4.2, 4.3, 4.4, 5.1, 6.1, 6.3_

- [x] 3. Ajustar el caché en `install\deploy-web.ps1`
  - [x] 3.1 Modificar `Get-CacheControl` y el paso de sincronización
    - En `Get-CacheControl`, devolver `$script:NoCacheControl` para nombres que coincidan con `legal/*.html`
    - Agregar `--exclude 'legal/*'` al `sync` principal
    - Agregar una segunda sincronización de `build\web\legal` hacia `<bucket>/legal` con `--delete` y el `Cache-Control` sin caché, protegida con `Test-Path`
    - No cambiar parámetros ni la interfaz del script; mantener la invalidación `/*` existente
    - _Requirements: 5.2, 5.3, 5.5, 5.7_

  - [ ]* 3.2 Escribir pruebas de ejemplo para `Get-CacheControl`
    - Verificar que `legal/privacidad.html` devuelve no-cache, `main.dart.js` sigue devolviendo immutable e `index.html` sigue sin caché
    - Usar Pester solo si el repositorio ya lo usa para `deploy-web.ps1`
    - _Requirements: 5.5, 5.7_

- [x] 4. Checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [ ] 5. Agregar pruebas de los archivos fuente
  - [ ]* 5.1 Escribir pruebas de ejemplo sobre estructura y presentación de las tres páginas
    - Verificar que existen con el nombre exacto, que declaran `lang="es"`, charset UTF-8 y viewport, y que los tres `<title>` son distintos
    - Verificar que no contienen `<script`, `<link` ni recursos externos, y que el pie enlaza a los tres archivos
    - _Requirements: 1.1, 2.1, 3.1, 4.1, 4.2, 4.3, 4.4, 5.1_

  - [ ]* 5.2 Escribir pruebas de ejemplo sobre el contenido y el correo
    - Verificar que cada página contiene solo `jery.villarroel@gmail.com` como correo y ningún otro valor de `config.ps1`
    - Verificar que privacidad menciona AWS, Facebook, WhatsApp y TikTok y enlaza a eliminación y condiciones
    - Verificar que eliminación contiene `mailto:` y "30 días" y enlaza a privacidad, y que condiciones enlaza a privacidad
    - _Requirements: 1.3, 1.6, 2.2, 2.4, 2.6, 3.4, 6.1, 6.3_

- [x] 6. Final checkpoint - Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- Las pruebas de propiedades no aplican porque el diseño no define Correctness Properties
- La publicación (`.\install\deploy-web.ps1`) y la verificación de las tres URLs (HTTP 200, `text/html` y `<title>` propio, requisitos 5.4, 5.6, 7.1 a 7.4) son pasos de despliegue que el usuario ejecuta manualmente; no son tareas de código
- Si el correo de contacto no se confirma, se usa `jery.villarroel@gmail.com` y se informa como supuesto (requisito 6.2)
- El texto legal debe ser revisado por el administrador antes de registrarlo en Meta

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1", "3.1"] },
    { "id": 1, "tasks": ["2.1", "3.2"] },
    { "id": 2, "tasks": ["2.2"] },
    { "id": 3, "tasks": ["4"] },
    { "id": 4, "tasks": ["5.1", "5.2"] },
    { "id": 5, "tasks": ["6"] }
  ]
}
```
