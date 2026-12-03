# Documento de requisitos de corrección de errores

## Introduction

`install/config.ps1` guarda en texto plano valores sensibles (por ejemplo `$FbPageToken` y `$VerificationHmacSecret`) y el equipo va a versionar ese archivo en Git. Hoy `.gitignore` lo excluye, por lo que no está en el repositorio, pero al versionarlo cualquier secreto escrito en él quedaría en el historial y sería recuperable aunque se borre después. `install/config.example.ps1` ya define campos vacíos para otros secretos (Kapso, Oracle, `$TileApiKey`, `$TiktokAccessToken`), de modo que quien rellene el archivo también los dejaría en disco y en Git.

Decisión del equipo: tanto `install/config.ps1` como el archivo de sobrescritura `install/config.local.ps1` se versionan en Git. `.gitignore` no debe excluir ninguno de los dos. Por tanto, ninguno de los dos puede contener secretos ni datos personales reales: los secretos y los datos personales se resuelven por parámetro, variable de entorno o solicitud en ejecución, o quedan vacíos por defecto.

Decisión sobre `deploy.config.ps1`: este archivo local (raíz y `flutter_client/`) SE MANTIENE en `.gitignore`, y el archivo versionado es `deploy.config.example.ps1` (hoy existe en `flutter_client/`). Como el ejemplo se versiona, está sujeto a las mismas reglas de no secretos ni datos personales.

`$VerificationHmacSecret` lo consumen dos scripts: `deploy.ps1` (variable `VERIFICATION_HMAC_SECRET` de las Lambdas `users` y `cases`) y `validate.ps1` (función `Get-CodeHash`, que calcula el hash de los códigos de verificación). Ambos deben resolverlo con el mismo valor, o las pruebas de extremo a extremo no coinciden con lo desplegado. Cambiarlo invalida los códigos de verificación y los `caseToken` pendientes.

Variables sensibles identificadas por nombre (los valores no se documentan):

| Variable | Tipo | Estado en `config.ps1` |
|---|---|---|
| `$FbPageToken` | Token de acceso de la página de Facebook | Con valor |
| `$VerificationHmacSecret` | Secreto HMAC para códigos y `caseToken` | Con valor |
| `$KapsoSandboxApiKey`, `$KapsoProductionApiKey` | API keys de Kapso (WhatsApp) | Vacías |
| `$TiktokAccessToken` | Token de TikTok (retirado de esta etapa) | Vacía |
| `$TileApiKey` | API key de mapas (en el ejemplo; no figura en `config.ps1`) | No definida |
| `$OracleWalletPassword`, `$OracleAdminPassword`, `$OracleAppPassword`, `$OracleReaderPassword` | Contraseñas de Oracle ADB | Vacías |

Variables de datos personales (segundo nivel): `$PoliceEmails`, `$PolicePhones`, `$WhatsappBroadcastTo`, `$ValidationWhatsappPhone`, `$SesFrom`, `$SyncAlarmEmail`. No son credenciales, pero son correos y teléfonos reales que no deben quedar en un repositorio versionado, y menos en `config.local.ps1`, que antes se pensaba ignorar. Variables de infraestructura de segundo nivel: `$OracleAdminUser`, `$OracleAppUser`, `$OracleWalletZipPath`, `$KapsoSandboxPhoneNumberId`, `$KapsoProductionPhoneNumberId`, `$FbPageId`. Se tratan como valores a no dejar con datos reales en Git cuando permitan identificar la cuenta o el entorno.

Impacto: filtración de credenciales de Facebook, del esquema HMAC que protege la verificación de WhatsApp y de la base Oracle, y exposición de teléfonos y correos del personal de Policía. `$FbPageToken` y `$VerificationHmacSecret` ya estuvieron en disco y deben considerarse expuestos. Su rotación es una acción manual del usuario después de aplicar esta corrección y queda fuera de las tareas automatizadas de esta spec.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN `install/config.ps1` contiene valores reales de `$FbPageToken` o `$VerificationHmacSecret` y el archivo se versiona en Git THEN the system expone esos secretos en el repositorio y en su historial.

1.2 WHEN `install/config.example.ps1` se copia a `config.ps1` THEN the system pide al operador escribir las claves de Kapso, `$TiktokAccessToken`, `$TileApiKey`, `$VerificationHmacSecret`, `$FbPageToken` y las contraseñas de Oracle en un archivo de texto plano en disco.

1.3 WHEN `deploy.ps1` carga `config.ps1` con dot-sourcing y alguna variable sensible está vacía THEN the system falla con "Valores obligatorios vacíos en install\config.ps1" para las variables obligatorias, en lugar de pedirlas al operador. Solo Kapso y las contraseñas de Oracle tienen solicitud interactiva. `$FbPageToken` y `$VerificationHmacSecret` no se solicitan nunca.

1.4 WHEN `deploy-web.ps1` resuelve `$TileApiKey` THEN the system lee la clave desde `config.ps1` como fuente válida, lo que mantiene una API key en disco.

1.5 WHEN `config.ps1` se versiona THEN the system no cuenta con ninguna comprobación que detecte secretos con valor en `config.ps1`, `config.example.ps1`, `config.local.ps1` o `.outputs.json` antes de un commit o de un despliegue.

1.6 WHEN el operador necesita valores propios de su entorno y `config.ps1` y `config.local.ps1` se versionan THEN the system no define qué puede contener cada archivo versionado ni cómo cargar los valores del entorno sin escribirlos en ellos, y el operador acaba escribiendo valores reales en archivos que van a Git.

1.7 WHEN un secreto ya estuvo escrito en `config.ps1` THEN the system no documenta cómo rotarlo ni cómo comprobar que no entró al historial de Git.

1.8 WHEN `INSTALL.md`, `install/README-oracle-sync.md` o los comentarios de `config.example.ps1` describen la configuración THEN the system indica que las claves se escriben en `config.ps1` (por ejemplo, "actualice `$OracleAdminPassword`" o "póngala en `$OracleAppPassword`").

1.9 WHEN `config.ps1` o `config.local.ps1` contienen `$PoliceEmails`, `$PolicePhones`, `$WhatsappBroadcastTo`, `$ValidationWhatsappPhone`, `$SesFrom` o `$SyncAlarmEmail` con correos o teléfonos reales y el archivo se versiona THEN the system expone datos personales en el repositorio y en su historial.

1.10 WHEN se ejecuta una validación sobre los archivos de configuración THEN the system no revisa `config.local.ps1` ni `deploy.config.example.ps1`, ni detecta patrones de teléfonos y correos reales, de modo que un dato personal puede llegar a Git sin aviso.

1.11 WHEN `validate.ps1` calcula `Get-CodeHash` THEN the system lee `$VerificationHmacSecret` solo de `config.ps1` (y falla con "VerificationHmacSecret vacío en config.ps1" si falta), sin parámetro, variable de entorno ni solicitud. Al quitar el secreto de `config.ps1`, `validate.ps1` no tendría cómo obtenerlo, y si se resolviera por otra vía distinta de la de `deploy.ps1`, los hashes no coincidirían con los de las Lambdas.

1.12 WHEN se versionan los archivos de configuración THEN the system no deja claro que `deploy.config.ps1` debe seguir fuera de Git ni que `deploy.config.example.ps1` es el archivo versionado, y una corrección de `.gitignore` podría quitar por error la exclusión de `deploy.config.ps1`.

1.13 WHEN `deploy.ps1` (cerca de la línea 643) imprime `$SyncAlarmEmail`, `validate.ps1` (cerca de las líneas 307 y 309) imprime `$ValidationWhatsappPhone` (y en la 309 un `userSub`), `validate.ps1` (cerca de la línea 377) imprime el correo de un usuario, o el wrapper `Aws` de `deploy.ps1` (cerca de la línea 157) vuelca `$args` en el mensaje de error (incluido `--notification-endpoint` con el correo) THEN the system expone datos personales en consola, logs de CI y mensajes de error.

1.14 WHEN `$TileUrlLight` o `$TileUrlDark` en `config.ps1` contienen `?apikey=<clave>` THEN the system deja una API key de mapas en un archivo versionado, porque el validador solo revisa `$TileApiKey` y `deploy-web.ps1` usa esas URL tal como vienen del archivo.

1.15 WHEN `Resolve-VerificationHmacSecret -AllowGenerate` muestra el menú en `deploy.ps1` THEN the system elige "generar" al pulsar Enter, de modo que una pulsación accidental reemplaza el secreto vigente e invalida códigos y `caseToken` pendientes. Además, escribe `$env:VERIFICATION_HMAC_SECRET` aunque el valor haya llegado por parámetro.

1.16 WHEN `config.example.ps1` documenta `KAPSO_API_KEY` THEN the system describe una variable que el código no lee: `deploy.ps1` usa `KAPSO_SANDBOX_API_KEY` y `KAPSO_PRODUCTION_API_KEY`, y el operador que sigue la documentación no logra que se tome la clave.

1.17 WHEN un archivo de configuración contiene `$env:<NOMBRE> = '...'` o `Set-Variable` con el nombre de una variable de `SECRET_NAMES` THEN the system no lo detecta, porque `check-config-secrets.ps1` solo analiza asignaciones a variables normales, y un secreto puede llegar a Git por esa vía.

1.18 WHEN la regla de workspace de `.kiro/steering` afirma que `config.ps1` está en `.gitignore` THEN the system contradice la decisión del equipo (`config.ps1` se versiona sin secretos) y puede llevar a reintroducir la exclusión o a asumir que el archivo es local.

### Expected Behavior (Correct)

2.1 WHEN `install/config.ps1` se versiona en Git THEN the system SHALL contener únicamente valores no secretos. `$FbPageToken`, `$VerificationHmacSecret`, `$KapsoSandboxApiKey`, `$KapsoProductionApiKey`, `$TiktokAccessToken`, `$TileApiKey`, `$OracleWalletPassword`, `$OracleAdminPassword`, `$OracleAppPassword`, `$OracleReaderPassword` y cualquier credencial futura SHALL NOT aparecer en el archivo, ni siquiera vacías con un valor por defecto real.

2.2 WHEN el operador ejecuta `deploy.ps1` y falta un secreto THEN the system SHALL resolverlo con esta prioridad: parámetro del script, variable de entorno (por ejemplo `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_API_KEY`, `TILE_API_KEY`, `ORACLE_*`), y por último una solicitud interactiva con `Read-Host -AsSecureString`. La solicitud SHALL NOT mostrar lo escrito en pantalla.

2.3 WHEN `$VerificationHmacSecret` no se proporciona por parámetro ni por variable de entorno THEN the system SHALL ofrecer generarlo de forma aleatoria (al menos 32 caracteres, con un generador criptográfico) o pedirlo oculto, y SHALL avisar de que cambiarlo invalida los códigos de verificación y los `caseToken` pendientes. El valor generado SHALL mostrarse solo cuando el operador lo pida explícitamente, y SHALL NOT escribirse en disco ni en logs.

2.4 WHEN `deploy-web.ps1` necesita `$TileApiKey` THEN the system SHALL tomarla de parámetro, de `TILE_API_KEY` o de una solicitud oculta, y SHALL NOT leerla de `config.ps1` ni de `config.local.ps1`.

2.5 WHEN el script pide o recibe un secreto THEN the system SHALL mantenerlo solo en memoria (preferentemente `SecureString`), SHALL NOT escribirlo en `config.ps1`, `config.local.ps1`, `install/.outputs.json`, archivos temporales ni logs, y SHALL NOT imprimirlo en consola ni en mensajes de error. Los secretos que la arquitectura ya guarda en AWS (Secrets Manager y variables de entorno de Lambda) mantienen ese destino.

2.6 WHEN `config.ps1`, `config.local.ps1`, `config.example.ps1` o `deploy.config.example.ps1` contienen una variable de la lista de secretos con cualquier valor THEN the system SHALL detectarlo con una comprobación automática (un script de validación y una prueba Pester) y SHALL fallar sin imprimir el valor, indicando solo el nombre de la variable y el archivo.

2.7 WHEN `config.ps1` y `config.local.ps1` se versionan THEN the system SHALL conservar `config.local.ps1` como archivo opcional de sobrescritura, cargado después de `config.ps1`, que contiene solo valores no sensibles o marcadores de posición. `.gitignore` SHALL NOT excluir `install/config.ps1` ni `install/config.local.ps1`. `.gitignore` SHALL seguir excluyendo `install/.outputs.json`, `*.env`, `Wallet_*.zip`, `wallet/` y `deploy.config.ps1` (en el `.gitignore` de la raíz y en el de `flutter_client/`). El archivo versionado de ese par SHALL ser `deploy.config.example.ps1`. Los valores propios de cada entorno que sean datos personales o secretos SHALL llegar por parámetro, variable de entorno o solicitud en ejecución, nunca por esos dos archivos.

2.8 WHEN el repositorio ya contuvo secretos en algún momento THEN the system SHALL documentar en `INSTALL.md` un procedimiento de rotación y limpieza: rotar `$FbPageToken` (regenerar el token de la página en Meta), `$VerificationHmacSecret` (generar uno nuevo y volver a desplegar), claves de Kapso, `$TileApiKey` y contraseñas de Oracle, y revisar el historial con una herramienta de búsqueda de secretos antes del primer push. `$FbPageToken` y `$VerificationHmacSecret` SHALL figurar como expuestos. Su rotación SHALL ser una acción manual del usuario, fuera de las tareas automatizadas de esta spec. Si el historial ya contiene secretos, el procedimiento SHALL indicar reescribirlo (por ejemplo con `git filter-repo`) solo con confirmación del equipo, porque es destructivo.

2.9 WHEN se actualiza la documentación THEN the system SHALL mostrar en `INSTALL.md`, `install/README-oracle-sync.md` y `config.example.ps1` la lista de secretos y de datos personales que se piden en ejecución, el nombre de la variable de entorno de cada uno y cómo se rotan, sin instruir a escribirlos en `config.ps1` ni en `config.local.ps1`.

2.10 WHEN `config.ps1` o `config.local.ps1` están versionados THEN the system SHALL mantener `$PoliceEmails`, `$PolicePhones`, `$WhatsappBroadcastTo`, `$ValidationWhatsappPhone`, `$SesFrom` y `$SyncAlarmEmail` vacíos o con marcadores de posición genéricos (por ejemplo `example.invalid` o números ficticios no reales), y SHALL resolver sus valores reales con parámetro del script, variable de entorno o solicitud en ejecución. Los valores de infraestructura que identifiquen la cuenta o el entorno SHALL seguir la misma regla.

2.11 WHEN la comprobación automática revisa `config.ps1`, `config.local.ps1`, `config.example.ps1` y `deploy.config.example.ps1` THEN the system SHALL detectar además patrones de teléfonos (por ejemplo formato internacional E.164) y de correos que no sean marcadores de posición permitidos, y SHALL fallar sin imprimir el valor encontrado, indicando solo el nombre de la variable y el archivo. La lista de marcadores permitidos SHALL ser explícita y estar documentada.

2.12 WHEN la comprobación automática se ejecuta THEN the system SHALL verificar además que `.gitignore` (raíz y `flutter_client/`) siga excluyendo `deploy.config.ps1` y no excluya `install/config.ps1` ni `install/config.local.ps1`, y SHALL fallar si alguna de esas condiciones no se cumple.

2.13 WHEN `deploy.ps1` y `validate.ps1` necesitan `$VerificationHmacSecret` THEN the system SHALL resolverlo en ambos con la misma prioridad y el mismo origen (parámetro, variable de entorno `VERIFICATION_HMAC_SECRET`, solicitud oculta), de modo que el valor usado por `Get-CodeHash` sea el mismo que `deploy.ps1` entregó a las Lambdas `users` y `cases`. WHEN `validate.ps1` se ejecuta sin parámetro ni variable de entorno THEN the system SHALL pedirlo de forma oculta, SHALL NOT generar uno nuevo (un valor generado no coincidiría con lo desplegado) y SHALL NOT leerlo de `config.ps1`. `validate.ps1` SHALL NOT imprimir el secreto en consola ni en mensajes de error.

2.14 WHEN se documenta la rotación THEN the system SHALL indicar que `$FbPageToken` y `$VerificationHmacSecret` los rota manualmente el usuario, que tras rotar `$VerificationHmacSecret` hay que volver a desplegar con `deploy.ps1` y ejecutar `validate.ps1` con el mismo valor nuevo, y que los códigos y `caseToken` pendientes quedan invalidados.

2.15 WHEN `deploy.ps1` o `validate.ps1` informan de `$SyncAlarmEmail`, `$ValidationWhatsappPhone`, un `userSub` o el correo de un usuario THEN the system SHALL imprimir solo nombres de variable o valores enmascarados (por ejemplo `a***@dominio` o `+1***0100`), y el wrapper `Aws` SHALL redactar los argumentos sensibles (`--notification-endpoint` y similares) antes de incluir `$args` en un mensaje de error.

2.16 WHEN `$TileUrlLight` o `$TileUrlDark` contienen `apikey=` con valor THEN the system SHALL hacer que el validador las rechace (o las trate como secretos) sin imprimir el valor, `config.example.ps1` SHALL usar un marcador como `{apikey}` sin valor real, y `deploy-web.ps1` SHALL componer la clave desde `$TileApiKey` resuelta en ejecución (parámetro, `TILE_API_KEY` o solicitud oculta) cuando la URL tenga el marcador.

2.17 WHEN `Resolve-VerificationHmacSecret -AllowGenerate` pide el valor THEN the system SHALL ofrecer como opción por defecto escribirlo de forma oculta, SHALL exigir elegir "generar" de forma explícita y confirmarlo, y SHALL escribir `$env:VERIFICATION_HMAC_SECRET` solo cuando el valor se resolvió por solicitud o generación (para que `validate.ps1` lo reutilice en la misma sesión), no cuando llegó por parámetro. Este comportamiento SHALL documentarse.

2.18 WHEN `config.example.ps1` y la documentación describen las claves de Kapso THEN the system SHALL nombrar `KAPSO_SANDBOX_API_KEY` y `KAPSO_PRODUCTION_API_KEY`, que son las variables que el código lee, y SHALL NOT mencionar `KAPSO_API_KEY` como variable de entorno del operador.

2.19 WHEN el validador revisa los archivos de configuración THEN the system SHALL detectar además `$env:<NOMBRE> = ...` y `Set-Variable` cuyo nombre coincida con una variable de `SECRET_NAMES` o con su variable de entorno equivalente (`FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_SANDBOX_API_KEY`, `KAPSO_PRODUCTION_API_KEY`, `TIKTOK_ACCESS_TOKEN`, `TILE_API_KEY`, `ORACLE_WALLET_PASSWORD`, `ORACLE_ADMIN_PASSWORD`, `ORACLE_APP_PASSWORD`, `ORACLE_READER_PASSWORD`), y SHALL fallar sin imprimir el valor.

2.20 WHEN se actualiza la regla de workspace en `.kiro/steering` THEN the system SHALL indicar que `install/config.ps1` se versiona sin secretos ni datos personales, que los secretos se resuelven en ejecución, y que siguen en `.gitignore` los secretos locales (`.env`, wallets, `*.pem`, `*.key`, `deploy.config.ps1`, `install/.outputs.json`).

### Unchanged Behavior (Regression Prevention)

3.1 WHEN las variables no sensibles (`$Region`, `$Prefix`, `$Profile`, `$KapsoMode`, `$KapsoBaseUrl`, `$AutoPublish`, `$MatchThreshold`, `$SyncBatchSize`, `$OracleSyncEnabled`, etc.) están definidas en `config.ps1` THEN the system SHALL CONTINUE TO leerlas con el mismo nombre y significado.

3.2 WHEN se pasan contraseñas de Oracle como parámetros de `deploy.ps1` o `validate.ps1`, como texto o `SecureString` THEN the system SHALL CONTINUE TO darles prioridad sobre cualquier otra fuente.

3.3 WHEN `$KapsoApiKey` ya se solicita con `Read-Host -AsSecureString` THEN the system SHALL CONTINUE TO pedirla de forma oculta y SHALL CONTINUE TO entregar al despliegue los mismos nombres de variable de entorno de Lambda (`FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_*`, `TIKTOK_ACCESS_TOKEN`).

3.4 WHEN las contraseñas de Oracle se solicitan con confirmación doble y se validan con `password-policy.js` THEN the system SHALL CONTINUE TO aplicar las mismas reglas de contraseña.

3.5 WHEN `deploy-web.ps1` lee `Region`, `Profile`, `Prefix`, `CorsOrigin` y `PortalUrl` en un ámbito aislado THEN the system SHALL CONTINUE TO hacerlo sin alterar las variables del script.

3.6 WHEN `deploy-web.ps1` recibe `-TileApiKey` o `TILE_API_KEY` THEN the system SHALL CONTINUE TO usarla como `--dart-define` sin imprimirla ni registrarla.

3.7 WHEN se ejecuta `destroy.ps1` THEN the system SHALL CONTINUE TO pedir la confirmación escrita y SHALL CONTINUE TO no tocar Oracle.

3.8 WHEN el operador ejecuta un despliegue no interactivo (por ejemplo CI) con los secretos y los datos personales en variables de entorno THEN the system SHALL CONTINUE TO completar el despliegue sin solicitar entrada por consola.

3.9 WHEN `install/.outputs.json` registra identificadores de recursos (`apiUrl`, `userPoolId`, `appClientId`, ARNs de secretos) THEN the system SHALL CONTINUE TO guardar únicamente identificadores y SHALL CONTINUE TO excluirlo de Git.

3.10 WHEN se ejecutan `npm test`, `install/deploy-web.Tests.ps1` y `install/validate.ps1` THEN the system SHALL CONTINUE TO pasar sin cambios de comportamiento en las Lambdas.

3.11 WHEN el operador no define datos personales (correos o teléfonos) en ninguna fuente y la funcionalidad correspondiente es opcional THEN the system SHALL CONTINUE TO desplegar con esos valores vacíos como hasta ahora.

3.12 WHEN el operador usa `flutter_client/deploy.config.ps1` copiado de `deploy.config.example.ps1` THEN the system SHALL CONTINUE TO tratarlo como archivo local fuera de Git.

3.13 WHEN `deploy.ps1` entrega `VERIFICATION_HMAC_SECRET` a las Lambdas `users` y `cases` y `validate.ps1` calcula `Get-CodeHash` con `HMACSHA256` sobre `purpose:sub:phone:code` THEN the system SHALL CONTINUE TO usar el mismo algoritmo y formato, sin cambios en las Lambdas.

3.14 WHEN el wrapper `Aws` de `deploy.ps1` falla por un comando que no lleva argumentos sensibles THEN the system SHALL CONTINUE TO informar el comando y el código de salida como hasta ahora, y WHEN `$TileUrlLight` y `$TileUrlDark` no contienen `apikey=` con valor THEN the system SHALL CONTINUE TO usarlas sin cambios.

3.15 WHEN `Resolve-VerificationHmacSecret` recibe el valor por parámetro o por `VERIFICATION_HMAC_SECRET` THEN the system SHALL CONTINUE TO usarlo sin mostrar menú ni solicitud.

## Condición del error (pseudocódigo)

```pascal
FUNCTION isBugCondition(X)
  INPUT: X of type ConfigFile  // config.ps1, config.local.ps1, config.example.ps1, deploy.config.example.ps1 o cualquier archivo versionado de install/ (deploy.config.ps1 queda fuera: está en .gitignore)
  OUTPUT: boolean

  RETURN X.isTrackedByGit = true
         AND EXISTS v IN X.assignedVariables :
               ( v.name IN SECRET_NAMES
                 AND (v.value is not empty OR v.sourceIsConfigFile = true) )
               OR
               ( v.name IN PERSONAL_NAMES
                 AND v.value is not empty
                 AND v.value NOT IN ALLOWED_PLACEHOLDERS )
END FUNCTION
```

```pascal
// Property: Fix Checking
FOR ALL X WHERE isBugCondition(X) DO
  result ← deploy'(X)
  ASSERT no_secret_in_tracked_files(result)
         AND no_personal_data_in_tracked_files(result)
         AND values_resolved_by(param OR env OR secure_prompt OR empty_default)
         AND secrets_not_written_to(disk, logs, outputs)
         AND validator_fails_without_printing_value(X)
END FOR

// Property: Preservation Checking
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT deploy(X) = deploy'(X)
END FOR
```

`SECRET_NAMES` = `FbPageToken`, `VerificationHmacSecret`, `KapsoSandboxApiKey`, `KapsoProductionApiKey`, `TiktokAccessToken`, `TileApiKey`, `OracleWalletPassword`, `OracleAdminPassword`, `OracleAppPassword`, `OracleReaderPassword`.

Se considera también asignación sensible `$env:<NOMBRE>` o `Set-Variable` con un nombre de `SECRET_NAMES` o con su variable de entorno equivalente, y `TileUrlLight`/`TileUrlDark` con `apikey=` con valor.

`PERSONAL_NAMES` = `PoliceEmails`, `PolicePhones`, `WhatsappBroadcastTo`, `ValidationWhatsappPhone`, `SesFrom`, `SyncAlarmEmail`.

`ALLOWED_PLACEHOLDERS` = cadena vacía y los marcadores genéricos documentados (por ejemplo dominios `example.invalid` y números ficticios).
