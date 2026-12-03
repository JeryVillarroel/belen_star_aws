# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Subtítulo de grupo ilegible y esquina inferior derecha redondeada
  - **CRITICAL**: Esta prueba DEBE FALLAR en el código sin corregir; el fallo confirma que el defecto existe
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: Esta prueba codifica el comportamiento esperado; validará la corrección cuando pase tras la implementación
  - **GOAL**: Obtener contraejemplos que demuestren el defecto
  - **Scoped PBT Approach**: Acotar la propiedad a los casos concretos: breakpoint expandido, `groupLabel != null`, tema Light (y Dark para el tamaño), idiomas `es` y `en`
  - Archivo: `flutter_client/test/core/layout/responsive_shell_test.dart` (usar `flutter_test` y `glados`)
  - Renderizar `ResponsiveShell` con ancho expandido y leer el `Text` del subtítulo y la forma del `NavigationDrawer`
  - Bug Condition (design): `isBugCondition_label(X)` = expandido AND `groupLabel != null` AND (`fontSize = labelSmall.fontSize` OR (Light AND color != blanco)); `isBugCondition_corner(X)` = expandido AND `drawer.bottomEndRadius > 0`
  - Afirmar el comportamiento esperado: `fontSize == labelSmall.fontSize + 1`, color blanco en Light, y radio 0 en la esquina inferior derecha del drawer
  - Ejecutar con `flutter test test/core/layout/responsive_shell_test.dart` en `flutter_client` sobre código SIN corregir
  - **EXPECTED OUTCOME**: La prueba FALLA (correcto, prueba que el defecto existe)
  - Documentar contraejemplos (p. ej. "Light: color = onSurfaceVariant, no blanco", "fontSize = 11 en vez de 12", "shape del drawer con radio > 0 en la esquina final")
  - Marcar la tarea completa cuando la prueba esté escrita, ejecutada y el fallo documentado
  - _Requirements: 1.1, 1.2, 1.3_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Resto del menú lateral sin cambios
  - **IMPORTANT**: Seguir la metodología de observación primero
  - Observar en código SIN corregir: color del subtítulo en Dark (`onSurfaceVariant`), texto en mayúsculas para `es` y `en`, nodo semántico `header` con etiqueta, layouts compacto (`NavigationBar`) y medio (`NavigationRail`) sin subtítulo ni `NavigationDrawer`, zona fija de idioma y tema con fondo `navSurface`, separador de 1 px
  - Escribir pruebas basadas en propiedades (`glados`) en `flutter_client/test/core/layout/responsive_shell_test.dart`: para toda combinación con `NOT isBugCondition` (Dark, anchos compacto y medio, idiomas `es`/`en`), el resultado coincide con lo observado
  - Caso límite: `groupLabel = null` no dibuja subtítulo
  - Ejecutar las pruebas sobre código SIN corregir
  - **EXPECTED OUTCOME**: Las pruebas PASAN (confirma el comportamiento base a preservar)
  - Marcar la tarea completa cuando las pruebas estén escritas, ejecutadas y pasen en código sin corregir
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5_

- [x] 3. Fix del subtítulo "INFORMACIÓN" y de la esquina inferior derecha del menú lateral

  - [x] 3.1 Implement the fix
    - En `flutter_client/lib/core/layout/responsive_shell.dart`, `_groupHeader`: partir de `theme.textTheme.labelSmall` y aplicar `fontSize: (labelSmall.fontSize ?? 11) + 1`, conservando `letterSpacing: 0.8`
    - Añadir el token `navGroupLabel` a `AppTokens` (`lib/core/theme/app_tokens.dart`; blanco en Light, `onSurfaceVariant` ambiente de Dark) y usarlo en `_groupHeader` vía `appTokensOf(context).navGroupLabel`, sin leer `brightness` ni `Colors.white`
    - En la rama `Breakpoint.expanded`, pasar `shape: const RoundedRectangleBorder()` al `NavigationDrawer` (sin tocar `NavigationDrawerThemeData`)
    - Corregir el docstring de `_groupHeader` (hoy menciona `onNavSurfaceMuted`)
    - Añadir `clipBehavior: Clip.none` solo si las pruebas muestran recorte residual
    - Sin cambios en `app_es.arb`, `app_en.arb`, `app_theme.dart` ni `api_routes.dart` (`app_tokens.dart` solo cambia por `navGroupLabel`)
    - _Bug_Condition: isBugCondition_label(X) AND isBugCondition_corner(X) donde X.breakpoint = expanded_
    - _Expected_Behavior: fontSize = original + 1; color blanco en Light; drawer.bottomEndRadius = 0 (design, Property 1)_
    - _Preservation: Dark conserva color, texto/semántica, compacto y medio, zona fija, opciones e indicador (design, Property 2)_
    - _Requirements: 2.1, 2.2, 2.3, 3.1, 3.2, 3.3, 3.4, 3.5_

  - [x] 3.2 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - Subtítulo legible y esquina recta
    - **IMPORTANT**: Volver a ejecutar la MISMA prueba de la tarea 1; no escribir una nueva
    - Ejecutar `flutter test test/core/layout/responsive_shell_test.dart` en `flutter_client`
    - **EXPECTED OUTCOME**: La prueba PASA (confirma que el defecto está corregido)
    - _Requirements: 2.1, 2.2, 2.3_

  - [x] 3.3 Verify preservation tests still pass
    - **Property 2: Preservation** - Resto del menú lateral sin cambios
    - **IMPORTANT**: Volver a ejecutar las MISMAS pruebas de la tarea 2; no escribir nuevas
    - **EXPECTED OUTCOME**: Las pruebas PASAN (sin regresiones)
    - Confirmar que el resto de `flutter test` del cliente sigue en verde

- [x] 4. Checkpoint - Ensure all tests pass
  - Ejecutar `flutter test` en `flutter_client` y `flutter analyze`
  - Asegurar que todas las pruebas pasan; consultar al usuario si surgen dudas
