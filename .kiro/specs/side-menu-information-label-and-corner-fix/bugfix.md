# Bugfix Requirements Document

## Introduction

En el menú principal lateral del cliente Flutter Web (modo expandido), dos detalles visuales fallan. Primero, el subtítulo de grupo "INFORMATION" (en español "INFORMACIÓN"), que aparece bajo el separador de grupos, es ilegible con el tema Light porque su color no contrasta con el fondo del menú. Segundo, la esquina inferior derecha del panel del menú, justo debajo de la última opción ("What to do"), es redondeada y deja un hueco visual frente a la zona de cambio de idioma (Español / English) que está debajo.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN el tema Light está activo y el menú lateral muestra el subtítulo de grupo "INFORMATION" THEN the system lo dibuja con un color de letra que casi no se distingue del fondo del menú, y el texto resulta ilegible.

1.2 WHEN el menú lateral muestra el subtítulo de grupo THEN the system lo dibuja con el tamaño de letra actual (estilo `labelSmall`), que es demasiado pequeño para leerlo con comodidad.

1.3 WHEN el menú lateral expandido se renderiza con la última opción ("What to do") y debajo la zona de idioma (Español / English) THEN the system termina el panel con una esquina inferior derecha redondeada, lo que deja un espacio visible entre esa esquina y la zona de idioma.

### Expected Behavior (Correct)

2.1 WHEN el tema Light está activo y el menú lateral muestra el subtítulo de grupo "INFORMATION" THEN the system SHALL dibujarlo con letra blanca, legible sobre el fondo del menú.

2.2 WHEN el menú lateral muestra el subtítulo de grupo THEN the system SHALL dibujarlo con un tamaño de letra un punto mayor que el actual.

2.3 WHEN el menú lateral expandido se renderiza con la última opción y debajo la zona de idioma THEN the system SHALL mostrar la esquina inferior derecha del panel rectangular (sin redondeo), sin dejar hueco visual frente a la zona de idioma.

#### Condición de defecto y propiedades

```pascal
FUNCTION isBugCondition_label(X)
  INPUT: X of type SideMenuRender (theme, breakpoint, groupLabel)
  OUTPUT: boolean

  RETURN X.breakpoint = expanded AND X.groupLabel != null
END FUNCTION

// Property: Fix Checking - subtítulo de grupo
FOR ALL X WHERE isBugCondition_label(X) DO
  result ← renderGroupHeader'(X)
  ASSERT result.fontSize = F(X).fontSize + 1
  ASSERT (X.theme = light) IMPLIES result.color = white
END FOR

FUNCTION isBugCondition_corner(X)
  INPUT: X of type SideMenuRender
  OUTPUT: boolean

  RETURN X.breakpoint = expanded
END FUNCTION

// Property: Fix Checking - esquina inferior derecha
FOR ALL X WHERE isBugCondition_corner(X) DO
  result ← renderDrawer'(X)
  ASSERT result.bottomEndRadius = 0
END FOR
```

### Unchanged Behavior (Regression Prevention)

3.1 WHEN el tema Dark está activo y el menú lateral muestra el subtítulo de grupo THEN the system SHALL CONTINUE TO usar su color actual para ese subtítulo.

3.2 WHEN el menú lateral muestra las opciones, iconos, indicador de selección y separador THEN the system SHALL CONTINUE TO usar sus colores, tamaños y estilos actuales.

3.3 WHEN el subtítulo de grupo se muestra en español o en inglés THEN the system SHALL CONTINUE TO mostrar el texto en mayúsculas desde `infoNavLabel` de `app_es.arb` y `app_en.arb`, y a exponer el encabezado con su etiqueta semántica.

3.4 WHEN el diseño es compacto (barra inferior) o medio (`NavigationRail`) THEN the system SHALL CONTINUE TO renderizarse sin cambios.

3.5 WHEN el menú lateral se muestra con cualquier tema THEN the system SHALL CONTINUE TO mostrar la zona fija de idioma y tema debajo de las opciones, con el mismo color de fondo, y el separador de 1 px junto al contenido.
