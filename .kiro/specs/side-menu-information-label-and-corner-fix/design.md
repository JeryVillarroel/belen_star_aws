# Diseño de corrección: subtítulo "INFORMACIÓN" y esquina del menú lateral

## Overview

En el menú lateral expandido del cliente Flutter Web hay dos defectos visuales, ambos en `flutter_client/lib/core/layout/responsive_shell.dart`:

1. El subtítulo de grupo ("INFORMATION" / "INFORMACIÓN") usa `theme.colorScheme.onSurfaceVariant`, un color pensado para superficies claras. Con el tema Light el menú tiene fondo verde oscuro (`navSurface = forestGreen`), así que el texto casi no se distingue. Además usa `labelSmall`, demasiado pequeño.
2. El `NavigationDrawer` no define `shape`. Material 3 aplica por defecto esquinas redondeadas en el lado final, y la esquina inferior derecha deja un hueco frente a la zona fija de idioma y tema.

La corrección es mínima: cambiar el color y el tamaño del estilo del subtítulo en `_groupHeader`, y fijar una forma rectangular en el `NavigationDrawer` del breakpoint expandido. No cambia el backend, la API, los `.arb` ni los demás breakpoints.

## Glossary

- **Bug_Condition (C)**: Condición que dispara el defecto. Hay dos: `isBugCondition_label` (menú expandido con subtítulo de grupo) e `isBugCondition_corner` (menú expandido).
- **Property (P)**: Comportamiento deseado: subtítulo con tamaño +1 pt y blanco en Light; esquina inferior derecha sin redondeo.
- **Preservation**: Comportamiento que no debe cambiar: tema Dark, opciones, iconos, indicador, separador, textos y semántica, layouts compacto y medio, zona fija de idioma y tema.
- **`_groupHeader`**: Método de `responsive_shell.dart` que dibuja el `Divider` y el subtítulo de grupo en mayúsculas dentro de `Semantics(header: true)`.
- **`NavigationDrawer`**: Widget Material 3 que contiene destinos y encabezado en el breakpoint `Breakpoint.expanded`.
- **`AppTokens`**: `ThemeExtension` en `core/theme/app_tokens.dart`. Expone `navSurface`, `onNavSurface`, `onNavSurfaceMuted`, `navDivider`.
- **`navSurface`**: Fondo del menú. Verde oscuro en Light, `surface` oscuro en Dark.

## Bug Details

### Bug Condition

El defecto aparece cuando el menú se dibuja en modo expandido. `_groupHeader` toma el color de `colorScheme.onSurfaceVariant` en vez de un color calculado sobre `navSurface`, y usa `textTheme.labelSmall`. El `NavigationDrawer` se construye sin `shape`, de modo que hereda el redondeo por defecto de Material 3 en su borde final.

**Formal Specification:**
```
FUNCTION isBugCondition_label(X)
  INPUT: X of type SideMenuRender (theme, breakpoint, groupLabel)
  OUTPUT: boolean

  RETURN X.breakpoint = expanded
         AND X.groupLabel != null
         AND (header.fontSize = labelSmall.fontSize
              OR (X.theme = light AND header.color != white))
END FUNCTION

FUNCTION isBugCondition_corner(X)
  INPUT: X of type SideMenuRender
  OUTPUT: boolean

  RETURN X.breakpoint = expanded
         AND drawer.bottomEndRadius > 0
END FUNCTION
```

### Examples

- Tema Light, español: "INFORMACIÓN" se dibuja en `onSurfaceVariant` (gris oscuro) sobre verde oscuro. Esperado: blanco, ilegible hoy.
- Tema Light, inglés: "INFORMATION" con `labelSmall` (11 pt). Esperado: 12 pt.
- Tema Dark: el subtítulo usa `onSurfaceVariant` y se lee bien. Esperado: mismo color, con tamaño +1 pt.
- Menú expandido en cualquier tema: la esquina inferior derecha del panel es redondeada y deja un hueco sobre la zona "Español / English". Esperado: esquina recta.
- Caso límite: layout compacto (`NavigationBar`) o medio (`NavigationRail`) no tiene subtítulo ni drawer, y debe seguir igual.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- En tema Dark el subtítulo conserva su color actual (`onSurfaceVariant`).
- Opciones, iconos, indicador de selección (barra de 3 px) y separador de 1 px mantienen colores, tamaños y estilos.
- El texto sale en mayúsculas desde `infoNavLabel` (`app_es.arb`, `app_en.arb`) y el encabezado conserva `Semantics(header: true, label: label)` con `ExcludeSemantics`.
- Compacto (barra inferior) y medio (`NavigationRail`) no cambian.
- La zona fija de idioma y tema mantiene su fondo (`navSurface`) y posición bajo las opciones.

**Scope:**
Todo lo que no sea el subtítulo de grupo en tema Light, su tamaño de letra o la forma del `NavigationDrawer` expandido queda sin cambios. Esto incluye:
- Temas, tokens y `NavigationDrawerThemeData` globales.
- Cadenas de localización.
- Rutas, permisos y lógica de navegación.

## Hypothesized Root Cause

1. **Color sin relación con la superficie del menú**: `_groupHeader` usa `theme.colorScheme.onSurfaceVariant`. El comentario del método dice que resuelve `onNavSurfaceMuted`, pero el código no lee `AppTokens`. En Light, `onSurfaceVariant` es oscuro y `navSurface` es verde oscuro, por eso no hay contraste.
2. **Estilo base demasiado pequeño**: `labelSmall` se eligió sin considerar legibilidad, y no hay un tamaño explícito.
3. **`shape` no definido**: ni `NavigationDrawer(...)` en `responsive_shell.dart` ni `NavigationDrawerThemeData` en `app_theme.dart` fijan `shape`. Material 3 aplica su forma por defecto con radio en las esquinas finales.
4. **Posible causa secundaria**: el `ColoredBox` de la zona fija es rectangular. El hueco se ve porque el panel del drawer termina redondeado justo encima de él. Si fijar `shape` no basta, hay que revisar el recorte (`clipBehavior`) del drawer.

## Correctness Properties

Property 1: Bug Condition - Subtítulo de grupo legible y esquina recta

_For any_ render del menú lateral donde la condición de defecto se cumple (`isBugCondition_label` o `isBugCondition_corner` es verdadera), el menú corregido SHALL dibujar el subtítulo con un tamaño de letra igual al anterior más 1 pt, con color blanco cuando el tema es Light, y SHALL dibujar el `NavigationDrawer` con radio 0 en la esquina inferior derecha.

**Validates: Requirements 2.1, 2.2, 2.3**

Property 2: Preservation - Resto del menú sin cambios

_For any_ render donde la condición de defecto NO se cumple (breakpoint compacto o medio, o aspectos distintos del subtítulo y la forma del drawer), el menú corregido SHALL producir el mismo resultado que el original, conservando el color del subtítulo en Dark, el texto en mayúsculas y su semántica, opciones, iconos, indicador, separador y la zona fija de idioma y tema.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5**

## Fix Implementation

### Changes Required

**File**: `flutter_client/lib/core/layout/responsive_shell.dart`

**Function**: `_groupHeader` y la rama `Breakpoint.expanded` de `build`

**Specific Changes**:
1. **Tamaño**: en `_groupHeader`, partir de `theme.textTheme.labelSmall` y aplicar `fontSize: (labelSmall.fontSize ?? 11) + 1`. Se conserva `letterSpacing: 0.8`.
2. **Color por token**: añadir `navGroupLabel` a `AppTokens` (`lib/core/theme/app_tokens.dart`: constructor, `_build`, `copyWith` y `lerp`). En Light vale `Colors.white`; en Dark vale `text` (`darkText`), que coincide con el `onSurfaceVariant` ambiente del tema Dark. `_groupHeader` lee `appTokensOf(context).navGroupLabel` y no consulta `brightness` ni `Colors.white`, por la regla de `test/core/theme/no_brightness_literal_test.dart`.
3. **Forma**: en `NavigationDrawer(...)` de la rama expandida, pasar `shape: const RoundedRectangleBorder()` (radio 0 en todas las esquinas). No se modifica `NavigationDrawerThemeData` para no afectar a otros usos del drawer.
4. **Comentario**: corregir el docstring de `_groupHeader`, que hoy dice que usa `onNavSurfaceMuted`.
5. **Si la forma no basta**: añadir `clipBehavior: Clip.none` al `NavigationDrawer` solo si las pruebas muestran recorte residual.

Sin cambios en `app_es.arb`, `app_en.arb`, `app_theme.dart` ni `api_routes.dart`. `app_tokens.dart` cambia solo por el token `navGroupLabel`.

## Testing Strategy

### Validation Approach

Primero se escriben pruebas que fallen con el código sin corregir para confirmar la causa. Después se verifica que la corrección cumple las propiedades y que nada más cambia. Las pruebas van en `flutter_client/test/core/layout/responsive_shell_test.dart` (refleja `lib/`) y usan `flutter test`, con `glados` para propiedades.

### Exploratory Bug Condition Checking

**Goal**: Mostrar contraejemplos del defecto antes de corregir y confirmar o refutar la causa.

**Test Plan**: Renderizar `ResponsiveShell` con ancho expandido y `groupLabel` en ambos temas. Leer el `Text` del subtítulo y la forma del `Material` del drawer. Ejecutar sobre el código sin corregir.

**Test Cases**:
1. **Color Light**: el `Text` del subtítulo debe tener color blanco (falla en código sin corregir).
2. **Tamaño**: `fontSize` debe ser `labelSmall.fontSize + 1` (falla en código sin corregir).
3. **Esquina**: la forma del drawer debe tener `bottomEnd` con radio 0 (falla en código sin corregir).
4. **Caso límite**: `groupLabel = null` no dibuja subtítulo (debe pasar).

**Expected Counterexamples**:
- Light: color igual a `onSurfaceVariant`, no blanco.
- `fontSize` igual a `labelSmall`, sin el +1.
- Forma del drawer con radio mayor que 0 en la esquina final.
- Causas posibles: color tomado del `colorScheme`, estilo base fijo, `shape` no definido.

### Fix Checking

**Goal**: Verificar que, cuando la condición de defecto se cumple, el menú corregido se comporta como se espera.

**Pseudocode:**
```
FOR ALL X WHERE isBugCondition_label(X) OR isBugCondition_corner(X) DO
  result := renderSideMenu_fixed(X)
  ASSERT result.header.fontSize = original.header.fontSize + 1
  ASSERT (X.theme = light) IMPLIES result.header.color = white
  ASSERT result.drawer.bottomEndRadius = 0
END FOR
```

### Preservation Checking

**Goal**: Verificar que, cuando la condición de defecto no se cumple, el resultado es igual al original.

**Pseudocode:**
```
FOR ALL X WHERE NOT (isBugCondition_label(X) OR isBugCondition_corner(X)) DO
  ASSERT renderSideMenu_original(X) = renderSideMenu_fixed(X)
END FOR
```

**Testing Approach**: Se recomienda pruebas basadas en propiedades porque generan muchas combinaciones de tema, ancho e idioma, y detectan regresiones que una prueba puntual no vería.

**Test Plan**: Observar primero el comportamiento en el código sin corregir (Dark, compacto, medio) y luego fijarlo en pruebas.

**Test Cases**:
1. **Dark**: el color del subtítulo sigue siendo `onSurfaceVariant`.
2. **Texto y semántica**: el texto está en mayúsculas para `es` y `en`, y existe un nodo semántico `header` con la etiqueta.
3. **Compacto y medio**: se renderizan `NavigationBar` y `NavigationRail` sin subtítulo y sin cambios de forma.
4. **Zona fija**: el `ColoredBox` de idioma y tema mantiene el color `navSurface` y el separador de 1 px sigue presente.

### Unit Tests

- Color y tamaño del subtítulo en Light y Dark.
- Forma rectangular del `NavigationDrawer` expandido.
- Ausencia de subtítulo con `groupLabel = null`.

### Property-Based Tests

- Para combinaciones generadas de tema (Light/Dark), idioma (`es`/`en`) y ancho expandido, el subtítulo mide `labelSmall + 1` y es blanco solo en Light.
- Para anchos compacto y medio generados, el árbol no contiene el subtítulo ni un `NavigationDrawer`.
- Para cualquier ancho expandido, el radio inferior derecho es 0.

### Integration Tests

- Flujo completo con `app_shell.dart`: navegar entre opciones y comprobar que el subtítulo y la forma se mantienen.
- Cambio de tema y de idioma desde la zona fija: el subtítulo cambia de color y texto sin perder el tamaño.
- Cambio de breakpoint al redimensionar: expandido a medio y a compacto sin errores de render.
