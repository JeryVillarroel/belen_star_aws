# Implementation Plan

Alcance: solo código y documentación. Fuera de las tareas: rotar credenciales (acción manual del usuario), reescribir el historial de Git y ejecutar `deploy.ps1` o `validate.ps1` contra AWS (requieren confirmación). Ninguna tarea ni prueba incluye valores reales de secretos: las pruebas usan cadenas ficticias generadas en la propia prueba.

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Secretos y datos personales en archivos versionados y resolución solo desde config.ps1
  - **CRITICAL**: Esta prueba DEBE FALLAR en el código sin corregir. El fallo confirma que el error existe.
  - **DO NOT attempt to fix the test or the code when it fails**
  - **NOTE**: Esta prueba codifica el comportamiento esperado y validará la corrección cuando pase después de la implementación.
  - **GOAL**: Obtener contraejemplos que demuestren el error.
  - **Scoped PBT Approach**: Acotar la propiedad a los casos concretos de `isBugCondition(X)` de design.md: archivo versionado (`config.ps1`, `config.local.ps1`, `config.example.ps1`, `deploy.config.example.ps1`) con una variable de `SECRET_NAMES` con valor, o de `PERSONAL_NAMES` fuera de `ALLOWED_PLACEHOLDERS`.
  - Crear `install/lib/check-config-secrets.Tests.ps1` (Pester) con archivos temporales de configuración y centinelas ficticios generados en la prueba (nunca valores reales). Verificar que:
    - El validador rechaza un `config.ps1` temporal con `$FbPageToken` no vacío y que la salida contiene solo `<Variable> en <archivo>`, sin el centinela.
    - El validador rechaza un `config.local.ps1` temporal con `$PoliceEmails` real y `$PolicePhones` en formato E.164 no permitido.
    - `Read-ConfigDefaults` de `deploy-web.ps1` no devuelve `TileApiKey` desde un `config.ps1` temporal.
    - `validate.ps1` resuelve `VERIFICATION_HMAC_SECRET` desde el entorno sin `config.ps1`, y sin ninguna fuente lo pide oculto y nunca lo genera (se prueba con `Mock` de `Read-Host`, sin llamar a AWS).
    - El validador falla con un `.gitignore` temporal que ignora `install/config.ps1` o que no lista `deploy.config.ps1` o `install/.outputs.json`.
    - `deploy.ps1` interactivo sin `VerificationHmacSecret` ofrece generar o pedir el valor en lugar de abortar (con `Mock`, sin AWS).
  - No ejecutar `install/validate.ps1` ni `deploy.ps1` contra AWS.
  - Ejecutar la prueba en el código SIN corregir.
  - **EXPECTED OUTCOME**: La prueba FALLA (correcto: demuestra que el error existe; el validador y la resolución común no existen y `deploy-web.ps1` lee la clave de teselas del archivo).
  - Documentar los contraejemplos encontrados para confirmar la causa raíz.
  - Marcar la tarea completa cuando la prueba esté escrita, ejecutada y el fallo documentado.
  - _Requirements: 1.1, 1.3, 1.4, 1.5, 1.9, 1.10, 1.11, 1.12_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Comportamiento fuera de la condición de error
  - **IMPORTANT**: Seguir la metodología de observación primero.
  - Observar en el código SIN corregir, con entradas donde `isBugCondition` es falso:
    - `Read-ConfigDefaults` de `deploy-web.ps1` lee `Region`, `Profile`, `Prefix`, `CorsOrigin` y `PortalUrl` sin alterar variables del script.
    - Los parámetros de Oracle (texto o `SecureString`) ganan sobre cualquier otra fuente.
    - Los mapas de variables de entorno por Lambda conservan `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_*` y `TIKTOK_ACCESS_TOKEN`.
    - Un despliegue no interactivo con todo en variables de entorno no invoca `Read-Host` (con `Mock`).
    - `Get-CodeHash` devuelve HMAC-SHA256 sobre `purpose:sub:phone:code`.
    - `--dart-define=TILE_API_KEY` no aparece en la salida de `deploy-web.ps1`.
    - Datos personales sin definir se despliegan vacíos.
    - `flutter_client/tool/ConfigFiles.Tests.ps1` sigue pasando: `.gitignore` lista `deploy.config.ps1`.
  - Escribir pruebas Pester (casos generados con `-ForEach`) y, para `Get-CodeHash`, una propiedad con secreto y entradas `purpose`, `sub`, `phone`, `code` generados contra una referencia HMAC-SHA256 independiente. Colocarlas en `install/lib/runtime-values.Tests.ps1` y ampliar `install/deploy-web.Tests.ps1`, sin valores reales.
  - Ejecutar `npm test` y `install/deploy-web.Tests.ps1` en el código SIN corregir. No ejecutar `install/validate.ps1`.
  - **EXPECTED OUTCOME**: Las pruebas PASAN (confirma el comportamiento base a preservar).
  - Marcar la tarea completa cuando las pruebas estén escritas, ejecutadas y pasen en el código sin corregir.
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10, 3.11, 3.12, 3.13_

- [x] 3. Fix: secretos y datos personales resueltos en ejecución y fuera de archivos versionados

  - [x] 3.1 Crear `install/lib/runtime-values.ps1`
    - Implementar `Resolve-RuntimeValue` con prioridad parámetro, variable de entorno y solicitud (`Read-Host -AsSecureString` si es secreto). Solo solicitar en sesión interactiva; si no lo es, devolver vacío y dejar la decisión al llamador.
    - Implementar `ConvertFrom-RuntimeSecret` (reutiliza la lógica de `ConvertFrom-OracleSecret` y libera con `ZeroFreeBSTR`).
    - Implementar `New-RandomSecret` con `RandomNumberGenerator` (Base64, más de 32 caracteres).
    - Implementar `Resolve-VerificationHmacSecret -CliValue [-AllowGenerate]`: parámetro, `VERIFICATION_HMAC_SECRET`, y solo con `-AllowGenerate` en sesión interactiva, menú generar o escribir oculto. Avisar de que cambiarlo invalida códigos y `caseToken` pendientes. No imprimir el valor generado salvo petición explícita, no escribirlo en disco ni en logs, y dejarlo en `$env:VERIFICATION_HMAC_SECRET` solo del proceso.
    - _Bug_Condition: isBugCondition(X) donde un secreto o dato personal se toma de un archivo versionado_
    - _Expected_Behavior: valores resueltos por parámetro, variable de entorno, solicitud oculta o valor vacío; sin escritura en disco, `.outputs.json` ni logs_
    - _Preservation: nombres de variable de entorno de las Lambdas, `Get-CodeHash` y despliegue no interactivo sin cambios_
    - _Requirements: 2.2, 2.3, 2.5, 2.13, 3.3, 3.8_

  - [x] 3.2 Crear `install/lib/check-config-secrets.ps1` y completar su prueba Pester
    - Definir constantes únicas `SECRET_NAMES`, `PERSONAL_NAMES`, `ALLOWED_PLACEHOLDERS` (vacío, `example.invalid`, `+1555555xxxx`), `TRACKED_CONFIG_FILES`, `OPTIONAL_LOCAL_CONFIG_FILES` y `GITIGNORE_RULES`.
    - Analizar con el AST de PowerShell (`Parser::ParseFile`), sin ejecutar, `install/config.ps1`, `install/config.local.ps1`, `install/config.example.ps1` y `flutter_client/deploy.config.example.ps1`. Revisar `flutter_client/deploy.config.ps1` solo si existe (ausencia no es error).
    - Fallar si una variable de `SECRET_NAMES` tiene valor no vacío o expresión no constante, o si una de `PERSONAL_NAMES` contiene correo o teléfono (E.164) fuera de `ALLOWED_PLACEHOLDERS`.
    - Revisar que `install/.outputs.json` no tenga claves de `SECRET_NAMES` ni valores con patrón de correo o teléfono.
    - Comprobar `GITIGNORE_RULES` en `.gitignore` de la raíz y de `flutter_client/` (preferir `git check-ignore -q`, con respaldo por coincidencia de líneas): `install/config.ps1` e `install/config.local.ps1` no ignorados; `deploy.config.ps1` (raíz y `flutter_client/`) e `install/.outputs.json` ignorados.
    - La salida solo indica `<Variable> en <archivo>` o la ruta y la regla violada, nunca el valor.
    - Completar `install/lib/check-config-secrets.Tests.ps1` con casos por cada nombre de `SECRET_NAMES` y `PERSONAL_NAMES`, marcadores permitidos, centinela ficticio ausente de la salida, reglas de `.gitignore` y propiedades generadas (subconjuntos de secretos, correos y teléfonos, combinaciones de reglas de `.gitignore`).
    - _Bug_Condition: isBugCondition(X) para archivos versionados y reglas de `.gitignore`_
    - _Expected_Behavior: el validador falla sin imprimir el valor, indicando solo variable y archivo_
    - _Preservation: `deploy.config.ps1` sigue ignorado y tratado como archivo local_
    - _Requirements: 2.6, 2.7, 2.10, 2.11, 2.12, 3.9, 3.12_

  - [x] 3.3 Actualizar `install/deploy.ps1` y `install/lib/oracle-settings.ps1`
    - Cargar `lib/runtime-values.ps1`; cargar `config.ps1` y luego `config.local.ps1` si existe.
    - Agregar parámetros `[object]` (texto o `SecureString`): `FbPageToken`, `VerificationHmacSecret`, `KapsoApiKey`, `TiktokAccessToken`, `PoliceEmails`, `PolicePhones`, `WhatsappBroadcastTo`, `ValidationWhatsappPhone`, `SesFrom`, `SyncAlarmEmail`. Reaplicarlos tras cargar la configuración (patrón `$OracleCli` generalizado a `$RuntimeCli`).
    - Resolver con `Resolve-RuntimeValue` y `Resolve-VerificationHmacSecret -AllowGenerate`, asignando a las variables que ya usan los mapas `$extra` por Lambda, de modo que esos mapas no cambien.
    - Mantener la lista `$required`; el mensaje pasa a "Valores obligatorios sin resolver (parámetro, variable de entorno o solicitud): <nombres>", solo con nombres. En sesión no interactiva fallar sin generar.
    - `$TiktokAccessToken` se resuelve igual y sigue siendo opcional (TikTok está retirado de esta etapa).
    - En `oracle-settings.ps1`, dejar de usar `config.ps1` como fuente de las cuatro contraseñas de Oracle (parámetro, `ORACLE_WALLET_PASSWORD`, `ORACLE_ADMIN_PASSWORD`, `ORACLE_APP_PASSWORD`, `ORACLE_READER_PASSWORD`, solicitud), conservando la prioridad de parámetros, la confirmación doble y `password-policy.js`.
    - Ningún secreto se escribe en `.outputs.json`, archivos temporales ni mensajes de error.
    - Solo editar código; no ejecutar `deploy.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) donde `deploy.ps1` toma secretos de `config.ps1`_
    - _Expected_Behavior: resolución parámetro, entorno, solicitud oculta; mensajes con solo nombres de variable_
    - _Preservation: prioridad de parámetros de Oracle, `KAPSO_*`, `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `TIKTOK_ACCESS_TOKEN`, política de contraseñas y despliegue no interactivo_
    - _Requirements: 2.2, 2.3, 2.5, 2.10, 3.2, 3.3, 3.4, 3.8, 3.11_

  - [x] 3.4 Actualizar `install/validate.ps1`
    - Cargar `config.ps1` y `config.local.ps1` y agregar el parámetro `-VerificationHmacSecret` (texto o `SecureString`).
    - Resolver `$VerificationHmacSecret` con `Resolve-VerificationHmacSecret` sin `-AllowGenerate` (parámetro, `VERIFICATION_HMAC_SECRET` o solicitud oculta). Nunca generar un valor nuevo ni leerlo de `config.ps1`.
    - Resolver `$ValidationWhatsappPhone` por parámetro, `VALIDATION_WHATSAPP_PHONE` o solicitud.
    - Cambiar el mensaje de la línea 244 a "VerificationHmacSecret no resuelto (parámetro, VERIFICATION_HMAC_SECRET o solicitud)". En sesión no interactiva fallar nombrando solo `VERIFICATION_HMAC_SECRET`. No imprimir el secreto.
    - Tras la solicitud, recordar que el valor debe ser el desplegado en las Lambdas `users` y `cases`.
    - Invocar `check-config-secrets.ps1` al inicio, antes de usar AWS.
    - `Get-CodeHash` no cambia (HMAC-SHA256 sobre `purpose:sub:phone:code`).
    - Solo editar código; no ejecutar `validate.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) donde `validate.ps1` lee el secreto solo de `config.ps1`_
    - _Expected_Behavior: mismo valor y mismo orden de resolución que `deploy.ps1`; sin generación ni impresión_
    - _Preservation: algoritmo y formato de `Get-CodeHash`, Lambdas sin cambios_
    - _Requirements: 2.5, 2.13, 3.10, 3.13_

  - [x] 3.5 Actualizar `install/deploy-web.ps1`
    - Quitar `TileApiKey` de `Read-ConfigDefaults` y de la cadena de resolución de la línea 222. La clave pasa a parámetro, `TILE_API_KEY` o solicitud oculta.
    - Mantener `Resolve-Param -Secure`, el uso como `--dart-define` sin imprimir y el aislamiento de lectura de `Region`, `Profile`, `Prefix`, `CorsOrigin` y `PortalUrl`. `TileUrlLight`, `TileUrlDark` y `TileAttribution` no cambian.
    - Ajustar `install/deploy-web.Tests.ps1` si alguna prueba asumía la clave en `config.ps1`.
    - _Bug_Condition: isBugCondition(X) donde `deploy-web.ps1` lee `$TileApiKey` de `config.ps1`_
    - _Expected_Behavior: clave de teselas solo por parámetro, `TILE_API_KEY` o solicitud oculta_
    - _Preservation: ámbito aislado de `Read-ConfigDefaults` y `--dart-define` sin impresión_
    - _Requirements: 2.4, 2.5, 3.5, 3.6_

  - [x] 3.6 Verificar la limpieza de los archivos de configuración con `check-config-secrets.ps1`
    - El usuario ya limpió `install/config.ps1` manualmente (secretos y datos personales). No leer ni mostrar sus valores ni modificarlo salvo que el validador reporte una variable.
    - `install/config.example.ps1` ya quedó limpio (sin asignaciones de `SECRET_NAMES`, con marcadores en `PERSONAL_NAMES`). Confirmar que conserva el bloque comentado con parámetro y variable de entorno equivalentes.
    - `install/config.local.ps1`, si existe, sigue las mismas reglas. No crearlo con datos reales.
    - `flutter_client/deploy.config.example.ps1`: confirmar que no tiene variables de `SECRET_NAMES` con valor ni datos personales fuera de `ALLOWED_PLACEHOLDERS`.
    - Ejecutar `check-config-secrets.ps1` (que no imprime valores) sobre los archivos versionados. Si reporta una variable, quitar o vaciar esa asignación por nombre, sin copiar valores a specs, logs ni mensajes.
    - Los hallazgos de la subtarea 3.12 (marcador en URL de teselas y nombres de Kapso) se aplican en `config.example.ps1` en esa subtarea.
    - _Bug_Condition: isBugCondition(X) para `config.ps1`, `config.local.ps1`, `config.example.ps1` y `deploy.config.example.ps1`_
    - _Expected_Behavior: archivos versionados sin secretos ni datos personales reales, confirmado por el validador_
    - _Preservation: variables no sensibles (`$Region`, `$Prefix`, `$Profile`, `$KapsoMode`, `$KapsoBaseUrl`, `$AutoPublish`, `$MatchThreshold`, `$SyncBatchSize`, `$OracleSyncEnabled`) con el mismo nombre y significado_
    - _Requirements: 2.1, 2.7, 2.9, 2.10, 3.1, 3.11, 3.12_

  - [x] 3.7 Verificar que `.gitignore` cumple `GITIGNORE_RULES`
    - El usuario ya quitó `install/config.ps1` del `.gitignore` de la raíz. Verificar con `check-config-secrets.ps1` (o `git check-ignore`) el `.gitignore` de la raíz y el de `flutter_client/`: `install/config.ps1` e `install/config.local.ps1` no ignorados; `deploy.config.ps1` (raíz y `flutter_client/`) e `install/.outputs.json` ignorados; siguen `.env`, `.env.*`, `Wallet_*.zip`, `*.wallet.zip` y `wallet/`.
    - Corregir solo lo que falte. No volver a ignorar `install/config.ps1` ni agregar una entrada para `install/config.local.ps1`.
    - `flutter_client/tool/ConfigFiles.Tests.ps1` no cambia.
    - _Bug_Condition: isBugCondition(X) con `.gitignore` que excluye `install/config.ps1`_
    - _Expected_Behavior: `config.ps1` y `config.local.ps1` versionables; `deploy.config.ps1` e `install/.outputs.json` siguen ignorados_
    - _Preservation: exclusión de `deploy.config.ps1`, `.outputs.json`, `*.env`, wallets_
    - _Requirements: 2.7, 2.12, 3.9, 3.12_

  - [x] 3.8 Actualizar la documentación
    - `INSTALL.md`: agregar la sección "Secretos y datos personales en ejecución" con la tabla variable, parámetro, variable de entorno y rotación; la lista de `ALLOWED_PLACEHOLDERS`; la nota de que `$FbPageToken` y `$VerificationHmacSecret` se consideran expuestos; el procedimiento de rotación documentado (Meta, nuevo `$VerificationHmacSecret` con redespliegue de `deploy.ps1` y `validate.ps1` con el mismo valor, Kapso, `$TileApiKey`, Oracle), indicando que la rotación de `$FbPageToken` y `$VerificationHmacSecret` es manual del usuario y que códigos y `caseToken` pendientes quedan invalidados; la búsqueda de secretos en el historial antes del primer push; la advertencia de que `git filter-repo` es destructivo y requiere confirmación del equipo; y el hook de pre-commit opcional. Es solo documentación: no se ejecuta ninguna rotación ni reescritura del historial.
    - Documentar el menú de `Resolve-VerificationHmacSecret` (opción por defecto escribir oculto, generar con confirmación) y que el valor resuelto por solicitud o generación queda en `$env:VERIFICATION_HMAC_SECRET` solo de esa sesión.
    - `install/README-oracle-sync.md` y los comentarios de `config.example.ps1`: dejar de indicar escribir `$OracleAdminPassword`, `$OracleAppPassword` y similares en `config.ps1`; indicar parámetro, variable de entorno o solicitud.
    - Mantener `INSTALL.md` alineado con los scripts de `install/`.
    - _Bug_Condition: isBugCondition(X) con documentación que instruye escribir claves en `config.ps1`_
    - _Expected_Behavior: documentación de resolución en ejecución, lista de marcadores y procedimiento de rotación manual_
    - _Preservation: pasos de instalación y despliegue no relacionados_
    - _Requirements: 1.7, 1.8, 2.8, 2.9, 2.14, 2.17_

    - [x] 3.8.1 Actualizar la regla de workspace en `.kiro/steering`
      - Editar `.kiro/steering/Belen_Star_Definitions_and_Architecture.md`, sección "Seguridad": la frase "Secretos, wallets, `.env`, `*.pem`, `*.key` y `config.ps1` están en `.gitignore`" debe dejar de incluir `config.ps1`.
      - Indicar que `install/config.ps1` ahora se versiona vacío de secretos y datos personales, que los secretos se resuelven en ejecución (parámetro, variable de entorno o solicitud) y que siguen ignorados `.env`, wallets, `*.pem`, `*.key`, `deploy.config.ps1` e `install/.outputs.json`.
      - Corregir también la mención de `config.ps1` como archivo local no versionado en la sección "Despliegue y operación" del mismo archivo (`install/config.ps1` ya no es local; `install/.outputs.json` sí).
      - Solo documentación. No leer `install/config.ps1`.
      - _Bug_Condition: isBugCondition(X) con una regla de workspace que contradice la decisión de versionar `config.ps1`_
      - _Expected_Behavior: regla de steering coherente con la decisión del equipo_
      - _Preservation: resto de reglas de seguridad y despliegue sin cambios_
      - _Requirements: 1.18, 2.20_

  - [x] 3.9 Dejar de imprimir datos personales y redactar argumentos en el wrapper `Aws`
    - Agregar `Format-MaskedValue` (correo, teléfono, `userSub`) en `install/lib/runtime-values.ps1` y `Redact-AwsArgs` para el wrapper `Aws`.
    - `install/deploy.ps1` (cerca de la línea 643): no imprimir `$SyncAlarmEmail`; mostrar solo el nombre de la variable o un valor enmascarado.
    - `install/validate.ps1` (cerca de las líneas 307, 309 y 377): no imprimir `$ValidationWhatsappPhone`, el `userSub` ni el correo del usuario; usar valores enmascarados o solo nombres.
    - Wrapper `Aws` de `deploy.ps1` (cerca de la línea 157): el mensaje de error incluye `$args` con el valor que sigue a `--notification-endpoint` (y otras opciones sensibles) sustituido por `***`. El comando y el código de salida se siguen informando.
    - Pruebas Pester en `install/lib/runtime-values.Tests.ps1` con centinelas ficticios (correo `@example.invalid`, teléfono `+1555555xxxx`, `userSub` generado): la salida enmascarada no contiene el centinela completo, y `Redact-AwsArgs` oculta `--notification-endpoint`. Incluir una propiedad con valores generados.
    - Solo editar código y pruebas. No ejecutar `deploy.ps1` ni `validate.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) donde un script imprime datos personales o los vuelca en un mensaje de error_
    - _Expected_Behavior: solo nombres o valores enmascarados; argumentos sensibles redactados_
    - _Preservation: comando y código de salida siguen informándose en el wrapper `Aws`_
    - _Requirements: 1.13, 2.15, 3.14_

  - [x] 3.10 Tratar la clave de teselas dentro de `TileUrlLight` y `TileUrlDark`
    - `install/lib/check-config-secrets.ps1`: rechazar `apikey=` con valor en `TileUrlLight` y `TileUrlDark` (se aceptan el marcador `{apikey}` y el valor vacío). Fallar sin imprimir el valor, indicando solo variable y archivo.
    - `install/config.example.ps1`: usar `?apikey={apikey}` o similar, sin valor real.
    - `install/deploy-web.ps1`: si la URL contiene el marcador, componer la clave con `$TileApiKey` resuelta en ejecución (parámetro, `TILE_API_KEY` o solicitud oculta), solo en memoria y sin imprimir la URL compuesta. Sin marcador, la URL no cambia.
    - Pruebas Pester con centinelas ficticios en `install/lib/check-config-secrets.Tests.ps1` y `install/deploy-web.Tests.ps1`: rechazo de `apikey=<centinela>`, aceptación del marcador, composición en memoria y ausencia del valor en la salida.
    - No ejecutar `deploy-web.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) con `TileUrlLight` o `TileUrlDark` con `apikey=` con valor_
    - _Expected_Behavior: clave por marcador, validador que rechaza el valor, composición en ejecución_
    - _Preservation: URL sin `apikey=` con valor y `--dart-define` sin impresión_
    - _Requirements: 1.14, 2.16, 3.6, 3.14_

  - [x] 3.11 Ajustar el menú y el entorno de `Resolve-VerificationHmacSecret -AllowGenerate`
    - `install/lib/runtime-values.ps1`: la opción por defecto (Enter) es escribir el valor oculto. Generar exige elegir esa opción de forma explícita y confirmarla, con el aviso de invalidación de códigos y `caseToken` pendientes. No imprimir el valor generado salvo petición explícita.
    - Escribir `$env:VERIFICATION_HMAC_SECRET` solo cuando el valor se resolvió por solicitud o generación (para que `validate.ps1` lo reutilice en la misma sesión). No escribirlo cuando el valor llegó por parámetro.
    - Con parámetro o `VERIFICATION_HMAC_SECRET` ya presente no hay menú. `validate.ps1` sigue sin `-AllowGenerate`.
    - Pruebas Pester en `install/lib/runtime-values.Tests.ps1` con `Mock` de `Read-Host` y centinelas ficticios: Enter elige escribir oculto, generar exige confirmación, y el entorno no se modifica cuando el valor llega por parámetro. Restaurar el entorno al terminar cada prueba.
    - No ejecutar `deploy.ps1` ni `validate.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) donde la opción por defecto genera un secreto o el entorno se escribe con un valor recibido por parámetro_
    - _Expected_Behavior: opción por defecto escribir oculto, generar con elección y confirmación explícitas, entorno escrito solo tras solicitud o generación_
    - _Preservation: parámetro o variable de entorno sin menú; `validate.ps1` nunca genera_
    - _Requirements: 1.15, 2.3, 2.13, 2.17, 3.15_

  - [x] 3.12 Alinear la documentación de Kapso en `config.example.ps1`
    - Reemplazar `KAPSO_API_KEY` por `KAPSO_SANDBOX_API_KEY` y `KAPSO_PRODUCTION_API_KEY`, que son las variables que lee el código de `deploy.ps1`. Comprobar `INSTALL.md` y `install/README-oracle-sync.md` por si repiten el nombre antiguo.
    - Aplicar en este mismo archivo el marcador de la subtarea 3.10 para las URL de teselas si aún no está.
    - Prueba Pester sencilla (en `install/lib/check-config-secrets.Tests.ps1` o un archivo nuevo de documentación) que verifique que `config.example.ps1` no menciona `KAPSO_API_KEY` como variable y sí las dos variables correctas. No ejecutar `deploy.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) con documentación de una variable de entorno que el código no lee_
    - _Expected_Behavior: documentación con `KAPSO_SANDBOX_API_KEY` y `KAPSO_PRODUCTION_API_KEY`_
    - _Preservation: nombres de variable de entorno que reciben las Lambdas (`KAPSO_*`) sin cambios_
    - _Requirements: 1.16, 2.9, 2.18, 3.3_

  - [x] 3.13 Ampliar `check-config-secrets.ps1` a `$env:` y `Set-Variable`
    - Con el AST, detectar asignaciones `$env:<NOMBRE>` y llamadas `Set-Variable` / `New-Variable` cuyo nombre sea de `SECRET_NAMES` o su variable de entorno equivalente (constante `ENV_SECRET_NAMES`: `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_SANDBOX_API_KEY`, `KAPSO_PRODUCTION_API_KEY`, `TIKTOK_ACCESS_TOKEN`, `TILE_API_KEY`, `ORACLE_WALLET_PASSWORD`, `ORACLE_ADMIN_PASSWORD`, `ORACLE_APP_PASSWORD`, `ORACLE_READER_PASSWORD`).
    - Falla sin imprimir el valor; la salida es solo `<Nombre> en <archivo>`.
    - Pruebas Pester en `install/lib/check-config-secrets.Tests.ps1` con centinelas ficticios (por ejemplo `$env:FB_PAGE_TOKEN = '<centinela>'` y `Set-Variable -Name FbPageToken -Value '<centinela>'`), una por cada nombre de `ENV_SECRET_NAMES`, y una propiedad con valores generados. Comprobar que la salida no contiene el centinela.
    - Volver a ejecutar el validador sobre los archivos versionados reales para confirmar que siguen limpios.
    - No ejecutar `deploy.ps1` ni `validate.ps1` contra AWS.
    - _Bug_Condition: isBugCondition(X) con `$env:<NOMBRE>` o `Set-Variable` sensibles en archivos de configuración_
    - _Expected_Behavior: validador que los detecta y falla sin imprimir el valor_
    - _Preservation: detección existente de `SECRET_NAMES` y `PERSONAL_NAMES`, y marcadores permitidos_
    - _Requirements: 1.17, 2.6, 2.19, 3.9_

  - [x] 3.14 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - Secretos y datos personales fuera de archivos versionados
    - **IMPORTANT**: Volver a ejecutar la MISMA prueba de la tarea 1; NO escribir una nueva.
    - La prueba de la tarea 1 codifica el comportamiento esperado.
    - Ejecutar `Invoke-Pester` sobre `install/lib/check-config-secrets.Tests.ps1` y las pruebas de resolución. No ejecutar `deploy.ps1` ni `validate.ps1` contra AWS.
    - **EXPECTED OUTCOME**: La prueba PASA (confirma que el error está corregido).
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.10, 2.11, 2.12, 2.13, 2.15, 2.16, 2.17, 2.18, 2.19, 2.20_

  - [x] 3.15 Verify preservation tests still pass
    - **Property 2: Preservation** - Comportamiento fuera de la condición de error
    - **IMPORTANT**: Volver a ejecutar las MISMAS pruebas de la tarea 2; NO escribir nuevas.
    - Ejecutar las pruebas de preservación, `install/deploy-web.Tests.ps1`, `flutter_client/tool/ConfigFiles.Tests.ps1` y `npm test`.
    - **EXPECTED OUTCOME**: Las pruebas PASAN (confirma que no hay regresiones).
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10, 3.11, 3.12, 3.13, 3.14, 3.15_

- [x] 4. Checkpoint - Ensure all tests pass
  - Confirmar que pasan las pruebas Pester y `npm test`, y que `check-config-secrets.ps1` termina sin error sobre el repositorio. Dejar sin ejecutar `deploy.ps1` y `validate.ps1` contra AWS y la rotación de credenciales (acciones manuales del usuario). Consultar al usuario si surgen dudas.
