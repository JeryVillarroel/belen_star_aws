# Requirements Document

## Introduction

Este documento define el rediseño visual y de experiencia de usuario (UI/UX) del cliente web Flutter "Estrella de Belén" (`flutter_client`, paquete `belen_star`), la aplicación para registrar y dar seguimiento a información de personas desaparecidas.

El rediseño modernizará todas las pantallas existentes: Portal público, detalle público de caso, inicio de sesión, registro, recuperación de contraseña, onboarding, perfil, inicio (Home), lista de casos, detalle de caso, historial, edición, registro de caso con verificación de WhatsApp, medios, avistamientos, mapa de seguimiento (Case_Map), administración (usuarios y estadísticas) y las diez páginas informativas.

Dirección visual:
- Estilo inspirado en Linear, Stripe y Vercel: interfaz limpia y minimalista, tipografía precisa con jerarquía clara, bordes sutiles de 1 px, sombras mínimas y espaciado generoso.
- Facilidad de uso inspirada en Airbnb para explorar mapas e información relacionada, aplicada únicamente a las pantallas interiores con privilegios (por ejemplo el mapa de seguimiento Case_Map): filtros en la parte superior, detalle en hoja inferior (bottom sheet) o panel lateral y navegación más sencilla.
- El Portal y cualquier página pública o sin autenticación no muestran mapas: el Portal conserva el carrusel y las tarjetas de casos, solo con nuevo estilo.
- Paleta Pantone existente, sin cambios en sus valores (definida en `lib/core/theme/brand_colors.dart`).

Restricción principal: el rediseño es solo de presentación. Toda la funcionalidad actual (rutas, guardas de acceso por perfil, blocs, validaciones, llamadas a la API, flujos de autenticación, verificación de WhatsApp, carga de medios, publicación, administración, idiomas, tema claro/oscuro) permanece intacta y sin regresiones. Los tests existentes en `flutter_client/test` sirven como red de seguridad.

## Glossary

- **App**: Cliente web Flutter "Estrella de Belén" (`flutter_client`).
- **Design_System**: Conjunto centralizado de tokens (color, tipografía, espaciado, radios, bordes, elevación, movimiento) y componentes base reutilizables de la App, implementado sobre `ThemeData` y `ThemeExtension`.
- **Brand_Palette**: Colores Pantone existentes en `BrandColors`: Forest Green `#1E3F20` (Pantone 553 C), Warm Orange `#F05A28` (Pantone 1655 C), Deep Night Blue `#0B1621` (Pantone 532 C), Illuminated Green `#2E7D32` (Pantone 341 C), Bright Orange `#F15A24` (Pantone 1665 C), Bright Golden Yellow `#FFD100` (Pantone 108 C), Soft Light Beam `#FFF5D1` (Pantone 7401 C), Golden Amber `#FFB81C` (Pantone 1235 C), Cream `#FDF0CD` (Pantone 7401 C), más los neutros actuales (`lightBackground`, `lightSurface`, `lightText`, `darkSurface`, `darkText`).
- **Neutral_Scale**: Escala de grises derivada por interpolación de los neutros de la Brand_Palette, usada para bordes, divisores y textos secundarios.
- **Shell**: Estructura de navegación de la App (`ResponsiveShell`, `AppShell`): barra inferior en compacto, riel en medio y menú lateral en expandido.
- **Info_Footer**: Pie de información (`InfoFooter`, `lib/app_wiring/info_footer.dart`) que el Shell muestra bajo el contenido, con un encabezado y once enlaces (claves `info-footer-<RouteKind.name>`) a las Public_Page informativas.
- **Breakpoint**: Rango de ancho de ventana: compacto (menos de 600 px), medio (600 a 1023 px) y expandido (1024 px o más).
- **Portal**: Pantalla pública de inicio (`/`) que lista los casos públicos filtrados por país.
- **Public_Case**: Caso visible públicamente, con nombre, edad, género, foto, última dirección, estado, fecha, coordenadas (`lat`, `lon`), distancia y país.
- **Case_Map**: Mapa interactivo de seguimiento de un caso con marcadores, trayectoria, filtros de tiempo y lista de avistamientos.
- **Case_Card**: Tarjeta que resume un caso (foto, nombre, edad, estado, última ubicación, fecha).
- **Detail_Sheet**: Hoja inferior (bottom sheet) o panel lateral que muestra el resumen de un avistamiento seleccionado en el Case_Map.
- **Filter_Bar**: Barra superior de filtros. En el Portal contiene solo el filtro por país; en el Case_Map contiene los filtros de tiempo.
- **Privileged_Screen**: Pantalla interior que exige sesión y perfil según las guardas de `decideRedirect`, por ejemplo el Case_Map.
- **Public_Page**: Pantalla accesible sin autenticación, como el Portal, el detalle público de caso, inicio de sesión, registro y páginas informativas.
- **Screen**: Cualquier ruta de `RouteKind` renderizada dentro del Shell.
- **Form_Screen**: Pantalla con formularios: inicio de sesión, registro, recuperación de contraseña, onboarding, perfil, registro de caso, edición de caso, avistamiento y cambio de estado.
- **Behavior_Contract**: Conjunto de comportamientos observables que el rediseño preserva: rutas y paths de `routeTemplates`, guardas (`decideRedirect`), entradas de navegación por Profile_Group (`navEntriesFor`), estados de blocs, validaciones, llamadas a la API, claves `Key` usadas por los tests, textos localizados (`es`, `en`) y semántica de accesibilidad existente.
- **Profile_Group**: Grupo de perfil del usuario: administrador, policía, denunciante o reportador.
- **Touch_Target**: Área interactiva de un control.
- **Reduced_Motion**: Preferencia del sistema o navegador que desactiva animaciones (`MediaQuery.disableAnimations`).
- **Test_Suite**: Tests automatizados existentes en `flutter_client/test` (unitarios, de propiedades, de widgets, e2e e integración).
- **Theme_Mode**: Selección de tema de la App (`ThemeMode.light`, `ThemeMode.dark` o `ThemeMode.system`), persistida según el Requirement 1.
- **Redesigned_Surface**: Cualquier pantalla o componente rediseñado: Shell, menú lateral, riel, barra inferior, AppBar, Info_Footer, carrusel del Portal, Case_Card, detalle público, autenticación, onboarding, Form_Screen, perfil, medios, administración, Public_Page informativas, estados de carga, vacío y error, Case_Map con Filter_Bar y Detail_Sheet, diálogos, snackbars, bottom sheets y esqueletos.
- **Brightness_Literal**: Color literal (`Color(...)`, `Colors.*` o hexadecimal) escrito en un widget fuera de los archivos del Design_System, que conserva el mismo valor en tema claro y en tema oscuro.

## Requirements

### Requirement 1: Preservación de la funcionalidad existente

**User Story:** Como persona que usa la App para registrar y buscar personas desaparecidas, quiero que todo lo que funciona hoy siga funcionando igual tras el rediseño, para no perder capacidades ni confiabilidad.

#### Acceptance Criteria

1. THE App SHALL conservar sin cambios los 31 valores de `RouteKind` y sus paths definidos en `routeTemplates`.
2. THE App SHALL conservar sin cambios la lógica de `decideRedirect` y las entradas de navegación que `navEntriesFor` devuelve para cada Profile_Group.
3. THE App SHALL conservar sin cambios los blocs, cubits, repositorios, modelos, validadores y clientes de red de `lib/core` y `lib/features/*/bloc` y `lib/features/*/data`.
4. THE App SHALL conservar las claves `Key` que los tests de la Test_Suite usan para localizar widgets.
5. WHEN el rediseño modifica un widget, THE App SHALL conservar los textos localizados existentes de `app_es.arb` y `app_en.arb` que ese widget muestra.
6. WHEN el rediseño agrega un texto visible nuevo, THE App SHALL agregar la clave correspondiente en `app_es.arb` y `app_en.arb` con el mismo conjunto de claves en ambos archivos.
7. THE App SHALL pasar la Test_Suite existente sin modificar el comportamiento que cada test verifica.
8. IF un test de la Test_Suite verifica únicamente un detalle visual que el rediseño reemplaza, THEN THE App SHALL actualizar ese test para verificar el mismo comportamiento con la nueva presentación y documentar el cambio.
9. THE App SHALL conservar los flujos de inicio de sesión, registro, recuperación de contraseña, cierre de sesión, cierre por inactividad, onboarding, verificación de WhatsApp, edición de perfil, registro de caso, edición de caso, cambio de estado, carga de medios, registro de avistamiento, publicación, generación de cartel y PDF, y administración de usuarios y estadísticas.
10. THE App SHALL conservar el cambio de idioma entre español e inglés y el cambio de tema entre claro, oscuro y sistema, con persistencia de la selección.

### Requirement 2: Design_System y tokens centralizados

**User Story:** Como desarrollador, quiero un sistema de diseño centralizado con tokens y componentes base, para que todas las pantallas sean consistentes y el estilo se cambie en un solo lugar.

#### Acceptance Criteria

1. THE Design_System SHALL definir tokens de espaciado sobre una escala de 4 px (4, 8, 12, 16, 24, 32, 48, 64).
2. THE Design_System SHALL definir tokens de radio de borde con valores de 6, 8, 12 y 16 px.
3. THE Design_System SHALL definir una escala tipográfica con al menos los estilos display, título, subtítulo, cuerpo, etiqueta y leyenda, con peso, tamaño, interlineado y espaciado de letras explícitos.
4. THE Design_System SHALL definir bordes de 1 px derivados de la Neutral_Scale para tema claro y para tema oscuro.
5. THE Design_System SHALL definir niveles de elevación que usan bordes y sombras de opacidad máxima de 12 por ciento.
6. THE Design_System SHALL exponer los tokens mediante `ThemeData` y `ThemeExtension`, de modo que los widgets obtengan los tokens desde el `BuildContext`.
7. THE Design_System SHALL configurar los temas de `AppBar`, `NavigationBar`, `NavigationRail`, `NavigationDrawer`, botones (filled, tonal, outlined, text), campos de texto, chips, tarjetas, diálogos, hojas inferiores, `SnackBar`, `Tooltip`, listas y divisores.
8. THE Design_System SHALL ofrecer componentes base reutilizables: tarjeta con borde, sección con título, encabezado de página, campo de formulario con etiqueta y mensaje de error, insignia de estado, estado vacío, estado de error con reintento y esqueleto de carga.
9. THE App SHALL usar los tokens y componentes del Design_System en todas las Screen, sin colores, tamaños de fuente ni espaciados literales fuera de los archivos del Design_System.

### Requirement 3: Preservación de la paleta Pantone

**User Story:** Como responsable de la marca, quiero que el rediseño conserve la paleta Pantone existente, para que la identidad de Estrella de Belén no cambie.

#### Acceptance Criteria

1. THE App SHALL conservar sin cambios los valores hexadecimales de todas las constantes de `BrandColors`.
2. THE Design_System SHALL derivar todos los colores de superficie, borde, texto y acento de la Brand_Palette y de la Neutral_Scale.
3. WHILE el tema claro está activo, THE App SHALL usar Forest Green como color primario y Warm Orange como color de acento y de acción principal.
4. WHILE el tema oscuro está activo, THE App SHALL usar Deep Night Blue como fondo, Illuminated Green como color primario, Bright Orange como color de acento y Bright Golden Yellow, Golden Amber, Soft Light Beam y Cream como colores de realce.
5. THE App SHALL usar el logotipo claro (`LogoBelenStar_ligth.jpeg`) en tema claro y el logotipo oscuro (`LogoBelenStar_dark.jpeg`) en tema oscuro, y, en el encabezado del menú lateral en tema claro, mostrar el logotipo legible sobre el fondo verde oscuro conforme al Requirement 20.5.
6. THE App SHALL usar los colores de acento solo para acciones principales, estado seleccionado, enlaces y marcadores, y los neutros para el resto de las superficies.
7. IF un par de colores de texto y fondo de un tema tiene una relación de contraste menor que 4.5:1, THEN THE Design_System SHALL ajustar el tono del texto dentro de la Neutral_Scale hasta alcanzar al menos 4.5:1 sin modificar los valores de `BrandColors`.
8. THE App SHALL mantener los valores de contraste que verifica `contrast_test.dart` (mínimo 4.5:1) para los pares onSurface/surface, onSurface/surfaceContainerHighest, onPrimary/primary, onSecondary/secondary y onError/error en ambos temas.

### Requirement 4: Estilo visual Linear, Stripe y Vercel

**User Story:** Como usuario, quiero una interfaz limpia, precisa y espaciosa, para leer y completar tareas sin ruido visual, incluso en situaciones de estrés.

#### Acceptance Criteria

1. THE App SHALL separar secciones mediante espacio en blanco de al menos 24 px entre secciones y de al menos 16 px de relleno interno en tarjetas.
2. THE App SHALL delimitar tarjetas, campos y paneles con bordes de 1 px de la Neutral_Scale y sombras de opacidad máxima de 12 por ciento.
3. THE App SHALL usar una sola familia tipográfica sans-serif para todo el texto, con pesos de 400, 500 y 600.
4. THE App SHALL mostrar como máximo un botón de acción principal relleno por zona visible de una Screen.
5. THE App SHALL limitar el ancho de las columnas de texto continuo a 720 px.
6. THE App SHALL conservar el ancho máximo del contenido de `Breakpoint.maxContentWidth` (1280 px).
7. THE App SHALL usar íconos de contorno de un mismo conjunto y de trazo uniforme en toda la App.
8. WHEN un control interactivo recibe foco por teclado, THE App SHALL mostrar un anillo de foco visible de al menos 2 px con relación de contraste mínima de 3:1 contra el fondo adyacente.
9. WHEN el puntero pasa sobre un control interactivo en un dispositivo con puntero, THE App SHALL mostrar un cambio de fondo o de borde con una transición de 150 ms o menos.

### Requirement 5: Shell y navegación

**User Story:** Como usuario, quiero una navegación clara y consistente en cualquier tamaño de pantalla, para llegar rápido a lo que necesito.

#### Acceptance Criteria

1. WHILE el Breakpoint es compacto, THE Shell SHALL mostrar una barra superior con el logotipo y una barra de navegación inferior con las entradas de `showInCompact`.
2. WHILE el Breakpoint es medio, THE Shell SHALL mostrar un riel de navegación con el logotipo, los controles de idioma y de tema, y las entradas de navegación.
3. WHILE el Breakpoint es expandido, THE Shell SHALL mostrar un menú lateral persistente con el logotipo, las entradas de navegación, el grupo de páginas informativas y los controles de idioma y de tema.
4. THE Shell SHALL resaltar la entrada de la ruta actual con el color de acento y un indicador visible que no dependa solo del color.
5. THE Shell SHALL mostrar las mismas entradas de navegación que muestra hoy para cada Profile_Group y para el visitante anónimo, en el mismo orden.
6. WHEN el usuario autenticado activa el control de cierre de sesión, THE Shell SHALL ejecutar el mismo cierre de sesión que ejecuta hoy `SignOutButton`.
7. THE Shell SHALL mostrar el Info_Footer con los mismos enlaces que muestra hoy.
8. WHEN el usuario cambia de ruta, THE Shell SHALL aplicar una transición de entre 150 y 300 ms.
9. THE Shell SHALL conservar la agrupación y la sangría de las páginas informativas en el menú lateral y en el riel.
10. WHERE el ancho de la ventana varía entre Breakpoints, THE Shell SHALL cambiar de forma de navegación sin perder la ruta actual ni el estado de la pantalla.
11. THE Design_System SHALL definir `NavigationDrawerThemeData`, `NavigationRailThemeData` y `NavigationBarThemeData` en `lib/core/theme/app_theme.dart`, con los mismos valores de fondo, indicador, íconos y texto para los tres componentes.
12. THE Shell SHALL usar `darkSurface` (`#13222F`) como fondo del menú lateral, del riel y de la barra inferior en tema oscuro, y, en tema claro, el verde oscuro de la Brand_Palette definido en el Requirement 20.2 (en lugar de `lightSurface`), de modo que el fondo sea distinguible del fondo del contenido.
13. THE Shell SHALL separar el menú lateral, el riel y la barra inferior del contenido con un borde o divisor de 1 px de la Neutral_Scale.
14. WHEN una entrada de navegación corresponde a la ruta actual, THE Shell SHALL mostrar esa entrada con fondo tintado (en tema oscuro, 20 por ciento de `illuminatedGreen`, con ícono y texto en color primario; en tema claro, el tinte claro y los colores de primer plano definidos en el Requirement 20.3) y una barra indicadora inicial de 3 px.
15. WHILE una entrada de navegación no corresponde a la ruta actual, THE Shell SHALL mostrar su ícono y su texto en color neutro y SHALL mostrar un cambio de fondo visible cuando la entrada recibe el puntero o el foco de teclado.
16. THE Shell SHALL mostrar el encabezado con el logotipo en el menú lateral con un espaciado vertical de al menos 24 px sobre y bajo el logotipo.
17. WHERE el perfil incluye el grupo de administración, THE Shell SHALL mostrar antes de ese grupo un divisor sutil y una etiqueta de grupo en mayúsculas de tamaño pequeño, conservando el orden de `navEntriesFor`.
18. THE Shell SHALL mostrar la barra superior (`AppBar`) con fondo de superficie claro (`lightSurface` en tema claro y `darkSurface` en tema oscuro), un borde inferior de 1 px de la Neutral_Scale y primer plano neutro, sin fondo verde sólido.
19. THE Shell SHALL mostrar el logotipo y las acciones de la barra superior en color neutro.
20. THE Design_System SHALL usar únicamente valores de `BrandColors` y de la Neutral_Scale en los temas de navegación y de la barra superior, sin introducir matices nuevos.
21. THE Test_Suite SHALL verificar en `contrast_test.dart` que los pares de texto e ícono de las entradas activas e inactivas de navegación (en tema claro, sobre el verde oscuro del Requirement 20.2) y de la barra superior mantienen una relación de contraste de al menos 4.5:1 contra su fondo en ambos temas.
22. WHEN el rediseño de navegación y de barra superior se aplica, THE Shell SHALL conservar las claves `Key`, las entradas de navegación, las rutas y los textos localizados existentes.
23. THE Info_Footer SHALL centrar horizontalmente su encabezado y sus once enlaces en todos los Breakpoints, usando `Wrap` con `alignment` y `runAlignment` en `WrapAlignment.center` y un contenido centrado con un ancho máximo igual a `Breakpoint.maxContentWidth` (1280 px), coherente con el resto del diseño.
24. WHEN los enlaces del Info_Footer no caben en una sola fila, THE Info_Footer SHALL distribuirlos en filas centradas y equilibradas, con el mismo espaciado horizontal y vertical entre enlaces definido por los tokens del Design_System.
25. THE Info_Footer SHALL separarse del contenido con un borde superior de 1 px de la Neutral_Scale y usar como fondo un color de superficie de marca (`lightSurface` en tema claro y `darkSurface` en tema oscuro), en lugar de `surfaceContainerLow`.
26. THE Info_Footer SHALL mostrar su encabezado como una etiqueta pequeña, en mayúsculas y en color neutro atenuado, con relación de contraste de al menos 4.5:1 contra el fondo del Info_Footer en ambos temas.
27. THE Info_Footer SHALL mostrar los once enlaces con un estilo neutro, de tamaño pequeño y uniforme, con un cambio de fondo o de color visible cuando el enlace recibe el puntero o el foco de teclado.
28. WHILE el Breakpoint es compacto, THE Info_Footer SHALL ofrecer a cada enlace un Touch_Target de al menos 48 px de alto.
29. WHEN el texto del sistema se amplía hasta 200 por ciento, THE Info_Footer SHALL mostrar los once enlaces sin recortes ni desbordamientos (RenderFlex overflow), y IF el alto disponible no alcanza para mostrarlos todos, THEN THE Info_Footer SHALL permitir el desplazamiento vertical para que los once enlaces permanezcan accesibles.
30. WHERE el idioma es `es` o `en`, o la dirección del texto es de derecha a izquierda, THE Info_Footer SHALL conservar el mismo contenido centrado, usando propiedades direccionales en lugar de `Alignment.centerLeft`.
31. WHEN el rediseño del Info_Footer se aplica, THE Info_Footer SHALL conservar su etiqueta semántica, las claves `info-footer-<RouteKind.name>` de los once enlaces, sus rutas de destino, su orden y sus textos localizados.
32. THE Test_Suite SHALL incluir un test de widgets del Info_Footer que verifica, en anchos de 360, 768 y 1280 px, que el centro horizontal del conjunto de enlaces coincide con el centro horizontal del Info_Footer con una tolerancia de 1 px, y que los once enlaces con clave `info-footer-<RouteKind.name>` existen, son activables y navegan a las mismas rutas que hoy.

### Requirement 6: Portal público con carrusel y tarjetas

**User Story:** Como persona que busca a alguien desaparecido, quiero ver los casos públicos en un carrusel y tarjetas claras filtrados por país, para reconocer rápido a la persona y actuar.

#### Acceptance Criteria

1. THE Portal SHALL mostrar el carrusel de casos públicos como vista principal, junto con las Case_Card de los Public_Case del país seleccionado.
2. THE Portal SHALL conservar la funcionalidad del carrusel de casos públicos (orden, navegación, avance automático, semántica y manejo de desbordamiento) verificada por los tests `portal_carousel_*`, sin modificar el comportamiento que cada test verifica.
3. THE Portal SHALL NOT renderizar ningún mapa, marcador ni hoja inferior de mapa, ni en el Portal ni en ninguna página pública o sin autenticación.
4. THE Portal SHALL conservar el filtro por país (`CountryFilter`) y el envío del evento `PortalCountrySelected` al `PortalBloc`, sin agregar capacidades de búsqueda nuevas (ni por ciudad ni por nombre).
5. THE Filter_Bar SHALL presentar el filtro por país del Portal como chips o selector con el estilo del Design_System, con los mismos resultados que produce hoy `filterByCountry`.
6. WHEN el usuario cambia el país en la Filter_Bar, THE Portal SHALL actualizar el carrusel y las Case_Card al conjunto devuelto por `filterByCountry`.
7. WHEN el usuario activa la acción de abrir detalle en una Case_Card, THE Portal SHALL navegar a la ruta `publicCase` del caso, igual que hoy.
8. WHILE el `PortalBloc` está en `PortalInitial` o `PortalLoading`, THE Portal SHALL mostrar esqueletos de carga con la forma de la Case_Card en lugar de un indicador de progreso centrado.
9. IF el `PortalBloc` emite `PortalError`, THEN THE Portal SHALL mostrar el mensaje de error con un botón de reintento que envía `PortalRefreshed`.
10. IF el `PortalBloc` emite `PortalEmpty` o la lista filtrada está vacía, THEN THE Portal SHALL mostrar un estado vacío con una ilustración, el mensaje `portalEmptyForCountry` del país seleccionado y una guía de siguiente paso, conservando la clave `portal-empty`.
11. WHERE el visitante no tiene sesión, THE Portal SHALL mostrar las acciones de iniciar sesión y registrarse, y conservar el enlace a la guía; su disposición en la misma fila que el enlace a la guía se define en el Requirement 20.27 a 20.32.
12. THE Portal SHALL conservar las claves `portal-login`, `portal-register`, `portal-guide-link`, `portal-empty` y `portal-error`.
13. THE Case_Card del Portal SHALL mostrar una foto grande con esquinas redondeadas, el nombre, la edad, el lugar, la fecha y una insignia de estado, con un borde de 1 px en lugar de una sombra pronunciada.
14. THE Portal SHALL usar `warmOrange` solo en la acción principal (reportar o ayudar), y el color verde de marca para la navegación y el estado activo.
15. THE Portal SHALL usar espaciado generoso (al menos 24 px entre secciones) y una sola familia tipográfica con pesos de 500 y 600 para títulos y etiquetas.
16. THE Portal SHALL conservar todas las rutas, claves `Key`, filtros y textos localizados existentes.
### Requirement 7: Tarjetas y detalle público de caso

**User Story:** Como persona que revisa un caso, quiero tarjetas y un detalle claros con foto y datos clave, para reconocer rápido a la persona y actuar.

#### Acceptance Criteria

1. THE Case_Card SHALL mostrar la foto con relación de aspecto fija, el nombre completo, la edad, la insignia de estado, la última dirección y la fecha de la última vez visto.
2. IF un Public_Case no tiene foto, THEN THE Case_Card SHALL mostrar un marcador de posición con la inicial del nombre.
3. WHERE el Public_Case tiene `distanceKm`, THE Case_Card SHALL mostrar la distancia con las mismas unidades y formato que muestra hoy.
4. THE Case_Card SHALL mostrar solo los campos públicos de Public_Case y omitir contacto del denunciante, datos médicos y número oficial de caso.
5. THE Case_Card SHALL ser accesible como un único elemento con etiqueta semántica que incluya nombre, edad y estado.
6. WHEN el usuario abre el detalle público (`publicCase`), THE Portal SHALL mostrar la foto ampliada (sin deformación ni recorte, conforme al Requirement 20.1), los datos del caso, la última dirección conocida como texto sin mapa, y las acciones de reportar avistamiento y volver al Portal.
7. WHEN el usuario activa reportar avistamiento, THE Portal SHALL navegar a `reportSightingLocation` según `hasSession`, igual que hoy.
8. IF el caso solicitado no está en la lista del `PortalBloc`, THEN THE Portal SHALL mostrar el mensaje `portalCaseNotAvailable` y una acción para volver al Portal.
9. THE Portal SHALL conservar las claves `portal-report-sighting` y `portal-detail-missing`.

### Requirement 8: Case_Map de seguimiento y lista de avistamientos

**User Story:** Como denunciante, policía o administrador, quiero un mapa de seguimiento claro con filtros y detalle en hoja inferior, para revisar avistamientos y su trayectoria sin esfuerzo.

#### Acceptance Criteria

1. THE Case_Map SHALL conservar los filtros de tiempo (todos, 24 horas, 7 días, rango personalizado), el interruptor de trayectoria, los controles de zoom, el cambio de estilo de teselas por tema y el aviso de error de teselas.
2. THE Case_Map SHALL conservar las claves `map-filter-all`, `map-filter-24h`, `map-filter-7d`, `map-filter-custom` y `map-path-toggle`.
3. THE Case_Map SHALL mostrar el marcador de última ubicación conocida y los marcadores de avistamientos con estilos distintos según la lógica existente de `case_map_markers.dart`.
4. THE Case_Map SHALL conservar la etiqueta semántica de cada marcador.
5. WHEN el usuario selecciona un marcador de avistamiento, THE Case_Map SHALL abrir el Detail_Sheet con el resumen truncado, la hora local y la acción de ver en la lista.
6. WHEN el usuario activa ver en la lista en el Detail_Sheet, THE Case_Map SHALL desplazar la lista de avistamientos hasta el elemento correspondiente y resaltarlo, igual que hoy.
7. WHEN el usuario selecciona un elemento de la lista de avistamientos, THE Case_Map SHALL resaltar su marcador y centrar el mapa en él.
8. WHILE el Breakpoint es expandido, THE Case_Map SHALL mostrar el mapa junto a la lista de avistamientos.
9. WHILE el Breakpoint es compacto o medio, THE Case_Map SHALL mostrar el mapa sobre la lista de avistamientos con una altura mínima de 280 px (`kMapMinHeight`).
10. WHEN el usuario cambia el filtro de tiempo, THE Case_Map SHALL mostrar solo los avistamientos que cumplen el filtro y mantener el cálculo de límites y de trayectoria cronológica existente.
11. WHILE `Reduced_Motion` está activo, THE Case_Map SHALL omitir las animaciones de cámara y de transición del Detail_Sheet.
12. THE App SHALL reservar los mapas exclusivamente para las Privileged_Screen, como el Case_Map (`case_map_view.dart`), y aplicar la experiencia de mapa estilo Airbnb (Filter_Bar superior, Detail_Sheet inferior o lateral y navegación más sencilla) solo a esas pantallas.
13. THE App SHALL conservar sin cambios las guardas de acceso de las Privileged_Screen que contienen mapas, definidas en `decideRedirect`.
14. THE App SHALL NOT renderizar ningún mapa en una Public_Page.
15. WHILE el Breakpoint es expandido, THE Case_Map SHALL mostrar el Detail_Sheet como panel lateral, y WHILE el Breakpoint es compacto o medio, THE Case_Map SHALL mostrar el Detail_Sheet como hoja inferior.
16. THE Case_Map SHALL usar la configuración de teselas existente (`TileConfig`) y el mismo proveedor de teselas que usa hoy.

### Requirement 9: Pantallas de autenticación y onboarding

**User Story:** Como persona que entra a la App, quiero formularios de acceso claros y confiables, para iniciar sesión, registrarme y completar mi perfil sin confusión.

#### Acceptance Criteria

1. THE App SHALL presentar inicio de sesión, registro, recuperación de contraseña y onboarding en una tarjeta centrada de ancho máximo de 440 px, con logotipo, título, campos y una acción principal.
2. THE App SHALL conservar en estas pantallas los campos, validaciones, mensajes de error, indicadores de progreso y el comportamiento de `returnTo` existentes.
3. WHEN un campo pierde el foco con un valor inválido, THE Form_Screen SHALL mostrar el mensaje de error bajo el campo y vincularlo semánticamente al campo.
4. WHILE una solicitud de autenticación está en curso, THE Form_Screen SHALL deshabilitar la acción principal y mostrar un indicador de progreso dentro de ella.
5. IF una solicitud de autenticación falla, THEN THE Form_Screen SHALL mostrar el mensaje de error de `Failure` en un aviso en línea junto a la acción principal.
6. THE App SHALL conservar la verificación de WhatsApp del onboarding, incluyendo la entrada de código, el reenvío y los mensajes de `onboarding_messages.dart`.
7. THE App SHALL conservar el aviso de acceso denegado (`accessDeniedMessage`) que se muestra una vez al llegar a `/home` con el indicador de acceso denegado.
8. THE App SHALL conservar la máscara de teléfono y el selector de país existentes.

### Requirement 10: Inicio, lista y detalle de casos

**User Story:** Como usuario autenticado, quiero ver mis casos y su detalle de forma ordenada, para entender el estado y actuar rápido.

#### Acceptance Criteria

1. THE Home SHALL conservar el alcance (`HomeScope`), los chips de estado, el carrusel, los estados de carga, vacío y error, y los datos que hoy muestra para cada Profile_Group, además de los datos del caso que agrega el Requirement 20.3.
2. THE Case_List SHALL mostrar los casos como Case_Card en una cuadrícula adaptable de 1 columna en compacto, 2 en medio y 3 en expandido, según `Breakpoint.columns`.
3. THE Case_List SHALL conservar la paginación, el orden, los filtros y la acción de abrir un caso con `onOpenCase`.
4. THE Case_Detail SHALL organizar la información en secciones con título: datos de la persona, última ubicación, estado, mapa y avistamientos, medios, publicación e historial.
5. THE Case_Detail SHALL conservar las acciones disponibles según `CaseCapabilities`: editar, cambiar estado, ver historial, abrir seguimiento, abrir medios, reportar avistamiento, generar cartel y PDF, y publicar, con la ubicación y el estilo de los controles definidos en el Requirement 20.4.
6. THE Case_Detail SHALL conservar las claves `open-follow-up` y `open-media`.
7. WHEN el usuario cambia el estado de un caso, THE Case_Detail SHALL mostrar el diálogo de cambio de estado con los mismos campos y validaciones que hoy, con el estilo del Design_System.
8. THE App SHALL mostrar la insignia de estado de un caso con un color de la Brand_Palette y un texto o ícono que distinga cada estado sin depender solo del color.
9. IF el caso no está disponible, THEN THE Case_Detail SHALL mostrar el mensaje `casesNotAvailable` con una acción para volver a la lista.

### Requirement 11: Formularios de caso, edición, avistamientos y medios

**User Story:** Como denunciante, quiero formularios largos que se sientan simples y guiados, para registrar un caso y sus avistamientos sin errores.

#### Acceptance Criteria

1. THE Case_Form SHALL presentar el registro de caso por secciones con título y progreso visible, conservando el paso de código y verificación de WhatsApp.
2. THE Case_Form SHALL conservar todos los campos, validaciones de `case_form_validator`, el selector de ubicación (`location_picker`) y la selección de fecha existentes.
3. THE Sighting_Form SHALL conservar los campos, las validaciones de `sighting_validator`, el selector de ubicación y la carga de medios existentes.
4. THE Case_Edit SHALL conservar los campos editables, el cálculo de la carga útil de edición y la navegación al detalle tras guardar.
5. THE Media_Upload SHALL conservar la validación de imágenes, la barra de progreso por archivo, el reintento y el estado por archivo, y mostrar cada archivo como una fila con miniatura, nombre, tamaño y estado.
6. WHEN un formulario tiene errores de validación al enviar, THE Form_Screen SHALL mover el foco al primer campo inválido y mostrar su mensaje.
7. WHILE un formulario se está enviando, THE Form_Screen SHALL deshabilitar la acción de envío y mostrar un indicador de progreso.
8. WHERE el Breakpoint es expandido, THE Form_Screen SHALL presentar los campos en dos columnas cuando los campos son cortos y conservar una columna para campos largos.
9. THE Form_Screen SHALL mostrar la acción principal de envío visible sin desplazamiento en compacto mediante una barra de acciones fija en la parte inferior.

### Requirement 12: Perfil, administración y páginas informativas

**User Story:** Como usuario, quiero que el perfil, la administración y la información de ayuda tengan un diseño coherente y legible, para consultarlos fácilmente.

#### Acceptance Criteria

1. THE Profile SHALL conservar los campos editables, la detección de cambios (`profile diff`), la verificación de WhatsApp y los controles de idioma y tema, con secciones del Design_System.
2. THE Admin_Users SHALL conservar la lista de usuarios, la búsqueda, los cambios de grupo, la activación y desactivación, y la navegación a estadísticas por usuario.
3. THE Admin_Stats SHALL conservar los datos y gráficos de `fl_chart` de las estadísticas globales y por usuario, usando colores de la Brand_Palette y etiquetas accesibles.
4. THE Info_Pages SHALL conservar el contenido, las fuentes (`sources_section`), la búsqueda de preguntas frecuentes, el enlace de contacto por correo y los datos de contacto de emergencia por país.
5. THE Info_Hub SHALL presentar las páginas informativas como una cuadrícula de tarjetas con ícono, título y descripción.
6. THE Info_Pages SHALL presentar el texto continuo con ancho máximo de 720 px, jerarquía de títulos y un índice o encabezado fijo en las páginas legales.
7. THE Admin_Users SHALL mostrar los usuarios como tabla en Breakpoint expandido y como lista de tarjetas en compacto y medio.

### Requirement 13: Estados de carga, vacío, error y retroalimentación

**User Story:** Como usuario, quiero saber siempre qué está pasando en la App, para confiar en que mi acción se registró.

#### Acceptance Criteria

1. WHILE una Screen carga datos, THE App SHALL mostrar esqueletos con la forma del contenido final en lugar de un indicador centrado, excepto en acciones de envío.
2. IF una Screen no tiene datos que mostrar, THEN THE App SHALL mostrar un estado vacío con ícono, título, descripción y, cuando existe una acción útil, un botón.
3. IF una carga de datos falla, THEN THE App SHALL mostrar el mensaje del `Failure` con un botón de reintento que repite la misma solicitud.
4. WHEN una acción del usuario se completa con éxito, THE App SHALL mostrar un aviso temporal no bloqueante de entre 3 y 5 segundos.
5. WHEN el usuario inicia una acción destructiva o irreversible, THE App SHALL mostrar un diálogo de confirmación con el nombre de la acción en el botón de confirmar.
6. THE App SHALL mostrar la página de ruta no encontrada (`notFoundMessage`) con ilustración o ícono y una acción para volver al Portal, conservando la clave `not-found`.

### Requirement 14: Accesibilidad

**User Story:** Como persona con discapacidad visual, motriz o cognitiva, quiero usar la App con teclado, lector de pantalla y ajustes de texto, para participar en la búsqueda en igualdad de condiciones.

#### Acceptance Criteria

1. THE App SHALL mantener una relación de contraste de al menos 4.5:1 para texto normal y 3:1 para texto grande y componentes de interfaz en ambos temas, con excepción del brillo del esqueleto de carga (shimmer), decorativo, que mantiene al menos 1.5:1 conforme al Requirement 19.15.
2. THE App SHALL ofrecer Touch_Target de al menos 44 por 44 px en todos los controles interactivos en Breakpoint compacto y de al menos 40 por 40 px en los demás.
3. THE App SHALL permitir operar todas las Screen solo con teclado, con un orden de foco que sigue el orden visual.
4. THE App SHALL proveer etiquetas semánticas para íconos, marcadores, imágenes informativas, gráficos y controles sin texto.
5. WHEN el texto del sistema se amplía hasta 200 por ciento, THE App SHALL mostrar todo el contenido sin recortes ni desbordamientos de widgets (RenderFlex overflow).
6. WHILE `Reduced_Motion` está activo, THE App SHALL omitir transiciones de página, animaciones escalonadas, avance automático de carruseles y animaciones del mapa.
7. THE App SHALL comunicar el estado, el error y la selección con texto o ícono además del color.
8. THE App SHALL conservar la semántica y las etiquetas que verifican los tests de accesibilidad existentes del Portal y del Case_Map.
9. WHEN aparece un mensaje de error de formulario o un aviso, THE App SHALL anunciarlo a tecnologías de asistencia mediante una región semántica en vivo.
10. WHERE el texto se muestra en idiomas de derecha a izquierda, THE App SHALL usar propiedades direccionales (`EdgeInsetsDirectional`, `AlignmentDirectional`) en los componentes del Design_System.

### Requirement 15: Diseño responsivo

**User Story:** Como usuario en teléfono, tableta o escritorio, quiero que la App se adapte a mi pantalla, para usarla cómodamente en cualquier dispositivo.

#### Acceptance Criteria

1. THE App SHALL conservar los umbrales de Breakpoint en 600 y 1024 px.
2. THE App SHALL renderizar todas las Screen sin desbordamientos entre 320 y 2560 px de ancho.
3. WHILE el Breakpoint es compacto, THE App SHALL usar márgenes laterales de 16 px y una sola columna.
4. WHILE el Breakpoint es medio, THE App SHALL usar márgenes laterales de 24 px y hasta dos columnas.
5. WHILE el Breakpoint es expandido, THE App SHALL usar márgenes laterales de 32 px y hasta tres columnas, con el contenido centrado hasta 1280 px.
6. WHEN el usuario gira el dispositivo o cambia el tamaño de la ventana, THE App SHALL conservar el estado de la pantalla, incluidos los valores de formularios, el filtro de país, la selección del mapa en las Privileged_Screen y la posición de desplazamiento.

### Requirement 16: Movimiento

**User Story:** Como usuario, quiero animaciones sutiles que guíen mi atención sin distraerme ni ralentizar la App, para percibirla fluida y precisa.

#### Acceptance Criteria

1. THE App SHALL usar duraciones de movimiento de entre 150 y 300 ms con la curva `easeOutCubic` para transiciones, apertura de hojas y cambios de estado.
2. THE App SHALL conservar los tiempos de las animaciones escalonadas de `motion.dart`, de modo que el retraso más la duración de cada elemento no exceda 600 ms.
3. WHEN la hoja inferior (Detail_Sheet) se abre o se cierra, THE App SHALL animarla con una transición de 300 ms o menos.
4. WHEN el tema cambia entre claro y oscuro, THE App SHALL animar el cambio con una transición de 250 ms o menos.
5. IF `Reduced_Motion` está activo, THEN THE App SHALL aplicar duración cero a todas las animaciones decorativas.

### Requirement 17: Rendimiento y compatibilidad

**User Story:** Como usuario con una conexión limitada, quiero que la App cargue y responda rápido, para usarla en cualquier situación.

#### Acceptance Criteria

1. THE App SHALL compilar para web (`flutter build web`) sin errores y sin advertencias nuevas de `flutter analyze` respecto al estado previo al rediseño.
2. THE App SHALL usar solo fuentes e íconos incluidos en los assets de la App o en el SDK de Flutter, sin solicitar recursos de terceros en tiempo de ejecución, excepto las teselas del mapa.
3. WHEN una lista tiene más de 20 elementos, THE App SHALL construirla de forma diferida (lazy) para renderizar solo los elementos visibles.
4. WHEN una Case_Card carga una foto, THE App SHALL mostrar un marcador de posición hasta que la imagen esté disponible y reservar su espacio para evitar saltos de diseño.
5. THE App SHALL conservar los pasos de compilación y despliegue existentes (`deploy.ps1`, `tool/`), sin requerir cambios en la infraestructura AWS ni en las Lambdas.

### Requirement 18: Verificación del rediseño

**User Story:** Como equipo de desarrollo, quiero verificar automáticamente que el rediseño no rompe la funcionalidad, para publicar con confianza.

#### Acceptance Criteria

1. THE App SHALL pasar `flutter test` completo tras el rediseño, incluidos los tests de propiedades, de widgets y e2e.
2. THE App SHALL incluir tests de widgets nuevos para el Detail_Sheet del Case_Map, la Case_Card y los componentes base del Design_System, y un test que verifica que el Portal y el detalle público de caso no renderizan ningún widget de mapa.
3. THE App SHALL incluir un test que verifica que los valores de `BrandColors` no cambian respecto a los valores de la Brand_Palette.
4. THE App SHALL incluir un test de contraste que cubre los nuevos pares de color de texto, borde y estado del Design_System en ambos temas, con un mínimo de 4.5:1 para texto, 3:1 para bordes de componentes interactivos y 1.5:1 para el brillo del esqueleto de carga.
5. THE App SHALL incluir tests de renderizado sin desbordamiento de las Screen principales en anchos de 360, 768 y 1280 px, con escala de texto de 1.0 y 2.0.
6. FOR ALL valores de `AppRoute` válidos, analizar la ruta, formatearla y volver a analizarla SHALL producir una ruta equivalente (propiedad de ida y vuelta de `RouteCodec`, verificada por `route_codec_property_test.dart`).
7. FOR ALL listas de `PublicCase` y países seleccionados, THE Portal SHALL mostrar un conjunto de Case_Card igual al devuelto por `filterByCountry` (propiedad invariante, sin cambio respecto a hoy).
8. FOR ALL selecciones de un avistamiento en el Case_Map, seleccionar por marcador y seleccionar por elemento de la lista SHALL producir el mismo estado de selección (propiedad de confluencia).

### Requirement 19: Soporte transversal de tema claro y oscuro

**User Story:** Como persona que usa la App con tema claro, oscuro o el del sistema, quiero que cada pantalla y componente rediseñado se vea y se lea correctamente en ambos temas, para usar la App con comodidad en cualquier condición de luz.

#### Acceptance Criteria

1. THE App SHALL implementar cada Redesigned_Surface de modo que se renderice correctamente en tema claro y en tema oscuro.
2. WHERE el Theme_Mode es `ThemeMode.system`, THE App SHALL aplicar el tema claro o el oscuro según el brillo que reporta la plataforma y SHALL actualizarlo cuando ese brillo cambia.
3. THE Redesigned_Surface SHALL obtener todos sus colores de `ThemeData`, `ColorScheme` o `AppTokens`, sin Brightness_Literal.
4. WHEN el usuario cambia el Theme_Mode en tiempo de ejecución, THE App SHALL aplicar el nuevo tema sin reiniciar la App y SHALL conservar la ruta actual, los valores de formularios, el filtro de país, la selección del Case_Map y la posición de desplazamiento.
5. THE Redesigned_Surface SHALL mostrar texto, íconos informativos e insignias de estado con una relación de contraste de al menos 4.5:1 contra su fondo adyacente en ambos temas.
6. THE Redesigned_Surface SHALL mostrar bordes de controles interactivos, anillos de foco y superposiciones de puntero con una relación de contraste de al menos 3:1 contra su fondo adyacente en ambos temas. El brillo del esqueleto de carga (shimmer) es decorativo y queda exento de este mínimo; su contraste se rige por el criterio 19.15.
7. WHILE el tema oscuro está activo, THE Case_Card y el detalle público SHALL mostrar los marcadores de posición de foto y las fotos con un tratamiento que mantenga el borde de la imagen visible y el contenido legible sobre el fondo oscuro.
8. WHILE el tema oscuro está activo, THE Case_Map SHALL mostrar las teselas con el estilo de teselas del tema oscuro de `TileConfig`, la atribución de teselas legible, y la Filter_Bar y el Detail_Sheet legibles sobre el mapa.
9. WHILE el tema claro está activo, THE Case_Map SHALL mostrar la atribución de teselas, la Filter_Bar y el Detail_Sheet legibles sobre el mapa.
10. THE App SHALL mostrar el logotipo que corresponde al brillo activo en cada Redesigned_Surface que muestra el logotipo, conforme al Requirement 3.5.
11. THE Test_Suite SHALL incluir tests de widgets que renderizan cada pantalla y cada componente de la lista de Redesigned_Surface en tema claro y en tema oscuro, sin comparación de imágenes de referencia (golden), y verifican que los colores renderizados provienen de `Theme.of(context)` o `AppTokens` del tema activo, que no se lanza ninguna excepción y que no ocurre ningún desbordamiento (RenderFlex overflow).
12. THE Test_Suite SHALL incluir un test que alterna el Theme_Mode entre claro, oscuro y sistema con una Screen montada y verifica que la ruta y el estado de la Screen no cambian.
13. THE Test_Suite SHALL incluir en `contrast_test.dart` todos los pares de color nuevos de las Redesigned_Surface (texto, íconos, bordes de controles interactivos, anillos de foco, superposiciones de puntero, insignias de estado y brillo del esqueleto) en ambos temas, con un mínimo de 4.5:1 para texto e íconos informativos, de 3:1 para bordes interactivos, anillos de foco y superposiciones de puntero, y de 1.5:1 para el brillo del esqueleto (entre sus dos tonos y contra su fondo).
14. IF un archivo de una Redesigned_Surface fuera del Design_System contiene un Brightness_Literal, THEN THE Test_Suite SHALL fallar mediante un test estático que analiza el código fuente de esos archivos.
15. THE Redesigned_Surface SHALL mostrar el brillo del esqueleto de carga (shimmer) con una relación de contraste de al menos 1.5:1 entre los dos tonos del esqueleto (`skeletonBase` y `skeletonHighlight`) y de al menos 1.5:1 entre el esqueleto y su fondo adyacente en ambos temas, por tratarse de una separación decorativa que no transmite información.

### Requirement 20: Ajustes tras revisión visual

**User Story:** Como persona que usa la App, quiero que las fotos se vean sin deformar, que el menú lateral claro tenga mayor presencia de marca, que el Home muestre los datos del caso y que el detalle de caso agrupe sus acciones de forma ordenada, para reconocer a la persona y actuar con menos esfuerzo.

#### Acceptance Criteria

1. WHEN el usuario abre el detalle público (`/cases/public/:id`, `PortalCaseDetailPage` en `lib/features/portal/presentation/portal_page.dart`), THE Portal SHALL mostrar la foto igual que el elemento del carrusel del Portal: dentro del `PhotoFrame`, con `BoxFit.contain`, con la misma proporción de caja 4:3 y el mismo borde, con una altura derivada del ancho disponible mediante la relación de aspecto 0.75 del carrusel y limitada a un máximo definido en el Design_System para la página de detalle, sin estirar ni recortar la imagen. Este criterio reemplaza el uso de `CasePhoto(height: 280)` con `BoxFit.cover`.
2. IF el Public_Case no tiene foto, THEN THE Portal SHALL mostrar el mismo marcador de posición que hoy, conservando la clave `portal-photo-placeholder`.
3. WHILE el tema claro está activo, THE Shell SHALL usar como fondo del menú lateral, del riel y de la barra inferior un verde oscuro de la Brand_Palette derivado de `BrandColors.forestGreen` (el propio `forestGreen` o un tono derivado ligeramente más oscuro, sin matiz nuevo), en lugar de `lightSurface`. Este criterio reemplaza el Requirement 5.12 y el tinte claro del Requirement 5.14 únicamente para el tema claro.
4. WHILE el tema claro está activo, THE Shell SHALL mostrar el contenido del menú (área del logotipo, etiquetas, íconos, indicador de entrada activa, etiqueta de grupo, divisor, controles de idioma y de tema fijados bajo el menú y cierre de sesión) con colores de primer plano claros de la Brand_Palette (`onPrimary` o equivalente claro), con una relación de contraste de al menos 4.5:1 para texto e íconos informativos y de al menos 3:1 para bordes, divisores e indicadores contra el verde oscuro.
5. WHILE el tema claro está activo, THE Shell SHALL mostrar la entrada activa con un fondo de tinte claro translúcido y la barra indicadora inicial de 3 px en un color claro o de acento visible sobre el verde oscuro.
6. WHILE el tema claro está activo, THE Shell SHALL mantener el logotipo del encabezado del menú legible sobre el fondo verde oscuro, mediante un contenedor claro de esquinas redondeadas o mediante el activo de logotipo existente cuyo contraste resulte legible; la elección se define en el diseño.
7. WHILE el tema oscuro está activo, THE Shell SHALL conservar el aspecto actual del menú lateral, del riel y de la barra inferior.
8. WHEN el Home (`/home`) muestra una tarjeta del carrusel (`home_card.dart`), THE Home SHALL mostrar bajo la foto los mismos datos de caso que el carrusel del Portal mediante `CaseFacts`: nombre, edad, fecha de última vez visto, última dirección e insignia de estado.
9. THE Home SHALL obtener esos datos de `PublicCase` para los elementos públicos de solo lectura y de `CaseRecord` para los elementos del denunciante o del personal, y THE `HomeCardItem` (`lib/features/home/bloc/home_logic.dart`) SHALL incluir los campos opcionales edad, fecha de última vez visto y última dirección, sin cambiar de otro modo el comportamiento de los blocs.
10. IF un campo opcional de `HomeCardItem` no tiene valor, THEN THE Home SHALL omitir ese dato sin dejar espacio vacío ni mostrar texto de relleno.
11. THE Home SHALL mostrar la foto de cada tarjeta con `BoxFit.contain` y la misma relación de aspecto que el elemento del carrusel del Portal.
12. THE Home SHALL conservar el chip de posible coincidencia (personal), el botón de reportar avistamiento (denunciante), las claves, las rutas y el comportamiento al tocar la tarjeta. Este criterio reemplaza cualquier criterio o test anterior que indique que los elementos públicos de solo lectura del Home muestran solo foto, nombre y estado.
13. WHEN el usuario abre el detalle de caso (`/cases/:id`, `case_detail_screen.dart` y `_detailSlot` en `lib/app_wiring/route_builders.dart`), THE Case_Detail SHALL mostrar el botón de seguimiento (`open-follow-up`) en la parte superior de la página, junto al botón de cambiar estado, en la misma fila de acciones.
14. WHERE `caps.canUpload` es verdadero, THE Case_Detail SHALL mostrar el botón de fotos del caso (`open-media`) dentro de la sección de medios (`casesSectionMedia`), y SHALL ocultarlo mientras `caps.canUpload` sea falso.
15. THE Case_Detail SHALL mostrar como `FilledButton` con el color secundario del tema (acento `warmOrange`) los botones de navegación y de acción `open-follow-up`, `open-media`, `poster-action`, `report-action` y `publish-submit`, en coherencia con el resto de las acciones principales. Este criterio sustituye los `OutlinedButton` de `open-follow-up` y `open-media`, y es una excepción justificada al Requirement 4.4.
16. WHERE `canPosterReport` o `canPublish` es verdadero según las capacidades existentes, THE Case_Detail SHALL agrupar el cartel, el reporte, la selección de canales, el envío de publicación y sus resultados, reintentos y errores en una sección nueva titulada "Publicar" (clave de texto nueva en `app_es.arb` y `app_en.arb`), con el mismo estilo y borde de 1 px que las demás secciones (`BorderedCard` y `SectionHeader`).
17. IN la sección Publicar, THE Case_Detail SHALL mostrar los canales Facebook y WhatsApp como interruptores (`SwitchListTile`, no chips ni botones) cuyo estado activo o inactivo modifica el mismo conjunto de selección que modificaban los chips, conservando las claves `channel-facebook` y `channel-whatsapp`.
18. THE Case_Detail SHALL ocultar el selector del canal TikTok, mientras `Channel.tiktok` permanece sin cambios en el modelo de datos, en los resultados y en la validación de 1 a 3 canales (`isValidChannelSelection`).
19. THE Case_Detail SHALL habilitar `publish-submit` únicamente cuando al menos un canal visible está activado.
20. THE Case_Detail SHALL conservar las claves `publish-submit`, `poster-action`, `report-action`, `result-<channel>` y `retry-<channel>`.
21. THE App SHALL conservar sin cambios el comportamiento de `PublishBloc`, los repositorios, las capacidades y las rutas en estos ajustes; solo cambian la disposición, el tipo de widget y los canales ofrecidos.
22. THE Test_Suite SHALL incluir tests de widgets, en tema claro y en tema oscuro, que verifican para el criterio 1 que la imagen del detalle público usa `BoxFit.contain` y que su caja mantiene la relación de aspecto 4:3 (0.75) dentro del `PhotoFrame`.
23. THE Test_Suite SHALL incluir tests de widgets que verifican para los criterios 3 a 7 que, en tema claro, el fondo del menú lateral es el verde oscuro definido, que los pares de color de primer plano cumplen 4.5:1 (texto e íconos) y 3:1 (bordes e indicadores) en `contrast_test.dart`, y que el tema oscuro no cambia.
24. THE Test_Suite SHALL incluir tests de widgets, en ambos temas, que verifican para los criterios 8 a 12 que la tarjeta del Home muestra los datos del caso bajo la foto con `BoxFit.contain`, para elementos públicos y de `CaseRecord`.
25. THE Test_Suite SHALL incluir tests de widgets, en ambos temas, que verifican para los criterios 13 a 21 la ubicación de `open-follow-up` junto a cambiar estado, la ubicación de `open-media` en la sección de medios según `caps.canUpload`, la sección Publicar con sus interruptores Facebook y WhatsApp, la ausencia del selector TikTok y la habilitación de `publish-submit`.
26. WHEN un test existente verifica únicamente un detalle visual que este Requirement reemplaza, THE Test_Suite SHALL actualizarlo solo conforme al Requirement 1.8, conservando el comportamiento verificado y agregando un comentario que documente el cambio.
27. WHEN el Portal (`lib/features/portal/presentation/portal_page.dart`) se muestra, THE Portal SHALL colocar los botones "Iniciar sesión" (`portal-login`, `FilledButton`) y "Registrarse" (`portal-register`, `OutlinedButton`) en la misma fila que el botón de la guía "Qué hacer si alguien desaparece" (`portal-guide-link`), en lugar de la fila del encabezado situada bajo el título. Este criterio reemplaza la ubicación de esos dos botones indicada implícitamente en el Requirement 6.11.
28. THE Portal SHALL alinear el botón `portal-guide-link` al inicio de la fila y los botones `portal-login` y `portal-register` al final de la fila, mediante alineación direccional (`AlignmentDirectional`, `WrapAlignment.end` o equivalente) de modo que en un entorno de derecha a izquierda (RTL) la disposición se refleje.
29. THE Portal SHALL mantener en la fila del título únicamente el título del Portal.
30. WHILE `hasSession` es falso, THE Portal SHALL mostrar los botones `portal-login` y `portal-register`, y WHILE `hasSession` es verdadero, THE Portal SHALL omitirlos sin dejar espacio vacío.
31. WHEN el usuario activa `portal-login` o `portal-register`, THE Portal SHALL navegar a las mismas rutas que hoy, y THE Portal SHALL conservar las claves, los textos localizados y la condición de sesión sin cambios.
32. IF los tres botones no caben en una sola línea (por ejemplo, con un ancho de 320 px o con un factor de escala de texto de 2.0), THEN THE Portal SHALL pasar los botones `portal-login` y `portal-register` a una segunda línea alineada al final, sin desbordamiento (`RenderFlex overflowed`).
33. THE Test_Suite SHALL incluir tests de widgets de `PortalPage`, en anchos de 320, 768 y 1280 px, con factor de escala de texto de 1.0 y de 2.0, en tema claro y en tema oscuro, que verifican para los criterios 27 a 32 que: en anchos donde los botones caben, `portal-guide-link`, `portal-login` y `portal-register` comparten fila (centros verticales dentro de una tolerancia de 2 px) y los botones de sesión terminan en el borde final del contenido (tolerancia de 1 px); en anchos estrechos los botones de sesión pasan a una segunda línea alineada al final sin desbordamiento; con sesión no existen `portal-login` ni `portal-register`; y la activación de ambos botones navega a las mismas rutas que hoy.
