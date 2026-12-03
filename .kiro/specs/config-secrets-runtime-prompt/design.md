# Diseño de corrección: secretos y datos personales fuera de config.ps1

## Overview

`install/config.ps1` y `install/config.local.ps1` se van a versionar en Git (se quita `install/config.ps1` de `.gitignore` y `config.local.ps1` no se excluye). `deploy.config.ps1` (raíz y `flutter_client`) **sigue ignorado** por Git, y `deploy.config.example.ps1` sigue versionado. Hoy `config.ps1` contiene valores reales de `$FbPageToken` y `$VerificationHmacSecret`, y `config.example.ps1` invita a escribir en disco las demás credenciales y datos personales (correos y teléfonos del personal de Policía). Además, `deploy.ps1` y `deploy-web.ps1` tratan `config.ps1` como fuente válida de secretos y solo solicitan por consola las claves de Kapso y las contraseñas de Oracle.

La corrección tiene cuatro partes:

1. **Resolución en ejecución**: un módulo común `install/lib/runtime-values.ps1` resuelve cada secreto y dato personal con la prioridad parámetro, variable de entorno y solicitud oculta. Los archivos de configuración dejan de ser fuente de esos valores.
2. **Consistencia de `$VerificationHmacSecret`**: `deploy.ps1` y `validate.ps1` usan la misma función y el mismo orden de resolución, de modo que el valor que calcula `Get-CodeHash` es el que las Lambdas `users` y `cases` reciben en `VERIFICATION_HMAC_SECRET`.
3. **Limpieza y guardas**: se vacían los valores en `config.ps1`, `config.local.ps1` y `config.example.ps1`, y se agrega un validador (`install/lib/check-config-secrets.ps1`) con prueba Pester que falla sin imprimir valores. El validador también comprueba las reglas de `.gitignore` (raíz y `flutter_client/`): `install/config.ps1` e `install/config.local.ps1` no ignorados; `deploy.config.ps1` e `install/.outputs.json` ignorados.
4. **Documentación**: `INSTALL.md`, `install/README-oracle-sync.md` y los comentarios de `config.example.ps1` describen la resolución en ejecución y el procedimiento de rotación manual (incluido el nuevo `$VerificationHmacSecret`: redespliegue con `deploy.ps1` y `validate.ps1` con el mismo valor).

Nota de ubicación: `deploy.config.example.ps1` existe solo en `flutter_client/`. No hay uno en la raíz ni en `install/`. `deploy.config.ps1` (local, ignorado) puede existir en la raíz y en `flutter_client/`.

Fuera de alcance: rotar `$FbPageToken` y `$VerificationHmacSecret` (acción manual del usuario), reescribir el historial de Git (destructivo, requiere confirmación del equipo), y cambios en las Lambdas, que siguen recibiendo los mismos nombres de variable de entorno.

## Glossary

- **Bug_Condition (C)**: un archivo versionado de `install/` asigna una variable de `SECRET_NAMES` con valor, o una de `PERSONAL_NAMES` con un valor que no es un marcador permitido.
- **Property (P)**: ningún archivo versionado contiene secretos ni datos personales reales, los valores se resuelven por parámetro, variable de entorno, solicitud oculta o valor vacío, y el validador falla sin imprimir el valor.
- **Preservation**: comportamiento de despliegue y validación que no depende de la condición de error y debe permanecer igual (variables no sensibles, nombres de variables de entorno de Lambda, política de contraseñas de Oracle, `destroy.ps1`, etc.).
- **SECRET_NAMES**: `FbPageToken`, `VerificationHmacSecret`, `KapsoSandboxApiKey`, `KapsoProductionApiKey`, `TiktokAccessToken`, `TileApiKey`, `OracleWalletPassword`, `OracleAdminPassword`, `OracleAppPassword`, `OracleReaderPassword`.
- **PERSONAL_NAMES**: `PoliceEmails`, `PolicePhones`, `WhatsappBroadcastTo`, `ValidationWhatsappPhone`, `SesFrom`, `SyncAlarmEmail`.
- **ALLOWED_PLACEHOLDERS**: cadena vacía, correos con dominio `example.invalid` y teléfonos ficticios del rango `+1555555xxxx`. La lista vive en una constante única del validador y se documenta en `INSTALL.md`.
- **Resolve-RuntimeValue**: función nueva de `install/lib/runtime-values.ps1` que aplica parámetro, variable de entorno y solicitud.
- **Get-CodeHash**: función de `install/validate.ps1` que calcula el HMAC-SHA256 de los códigos de verificación con `$VerificationHmacSecret`.
- **VERIFICATION_HMAC_SECRET**: variable de entorno de las Lambdas `users` y `cases` que `deploy.ps1` rellena con `$VerificationHmacSecret`. También es el nombre de la variable de entorno del operador.
- **config.local.ps1**: archivo opcional versionado, cargado después de `config.ps1`, solo con valores no sensibles o marcadores.
- **GITIGNORE_RULES**: constante única del validador con las reglas de `.gitignore`. Deben estar ignorados `deploy.config.ps1` (raíz y `flutter_client/`) e `install/.outputs.json`. No deben estar ignorados `install/config.ps1` ni `install/config.local.ps1`.
- **deploy.config.example.ps1**: plantilla versionada que existe solo en `flutter_client/`.

## Bug Details

### Bug Condition

El error aparece cuando un archivo versionado de `install/` (`config.ps1`, `config.local.ps1`, `config.example.ps1`) asigna una variable sensible con un valor real, o cuando los scripts toman ese valor del archivo en lugar de resolverlo en ejecución. Los puntos concretos en el código actual son:

- `deploy.ps1` línea 31 hace dot-source de `config.ps1` y la línea 56 falla con "Valores obligatorios vacíos" si `$VerificationHmacSecret` está vacío, sin ofrecer solicitud.
- `deploy.ps1` línea 42 a 47 solicita solo la API key de Kapso. `$FbPageToken` y `$TiktokAccessToken` pasan al `publisher` (línea 469) tal como vienen del archivo.
- `lib/oracle-settings.ps1` usa `config.ps1` como segunda fuente de las contraseñas de Oracle.
- `deploy-web.ps1` (`Read-ConfigDefaults`, línea 180 a 190, y línea 222) lee `$TileApiKey` desde `config.ps1`.
- `validate.ps1` (líneas 36 a 38 y 244) toma `$VerificationHmacSecret` y `$ValidationWhatsappPhone` de `config.ps1` y solo falla si están vacíos.
- `.gitignore` (raíz) excluye `install/config.ps1`, lo contrario de la decisión de versionarlo. Con el archivo ignorado, el validador tampoco podría garantizar en Git que no contiene secretos. `deploy.config.ps1` está ignorado en la raíz y en `flutter_client/.gitignore`, y así debe seguir.
- No existe ninguna comprobación de las reglas de `.gitignore`: una edición futura podría volver a ignorar `config.ps1` o quitar la exclusión de `deploy.config.ps1` o `.outputs.json` sin aviso.
- `validate.ps1` no resuelve `$VerificationHmacSecret` por la misma vía que `deploy.ps1`, y solo `deploy.ps1` entrega el valor a las Lambdas.

**Formal Specification:**
```
FUNCTION isBugCondition(X)
  INPUT: X of type ConfigFile   // config.ps1, config.local.ps1, config.example.ps1, deploy.config.example.ps1 o archivo versionado de install/
                                // (deploy.config.ps1 sigue ignorado por Git: no entra en la condición, solo en una verificación local opcional)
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

### Examples

- `config.ps1` define `$FbPageToken` con un token real. Actual: queda en el repositorio al versionarlo. Esperado: la línea no existe y `deploy.ps1` obtiene el token por parámetro, `FB_PAGE_TOKEN` o solicitud oculta.
- `config.ps1` define `$VerificationHmacSecret`. Actual: `deploy.ps1` y `validate.ps1` lo leen del archivo. Esperado: ambos lo resuelven con `Resolve-RuntimeValue` y el mismo nombre de entorno `VERIFICATION_HMAC_SECRET`.
- Un operador copia `config.example.ps1`, escribe `$PoliceEmails = 'persona@dominio-real'` en `config.local.ps1` y hace commit. Actual: sin aviso. Esperado: el validador falla e imprime solo `PoliceEmails` y `config.local.ps1`.
- `deploy.ps1` sin `VERIFICATION_HMAC_SECRET` en una terminal interactiva. Actual: se detiene con error. Esperado: ofrece generar uno aleatorio de al menos 32 caracteres o pedirlo oculto, y avisa que cambiarlo invalida códigos y `caseToken` pendientes.
- `deploy.ps1` sin el secreto en una sesión no interactiva (CI). Esperado: falla con un mensaje que nombra solo la variable faltante, sin generar un valor que `validate.ps1` no podría reproducir.
- `validate.ps1` tras un despliegue con secreto generado. Actual: lee el archivo. Esperado: usa el mismo valor desplegado, obtenido por parámetro, `VERIFICATION_HMAC_SECRET` o solicitud oculta.
- Caso límite: `$PolicePhones = '+15555550100'` (marcador permitido). Esperado: el validador lo acepta.
- `.gitignore` de la raíz vuelve a listar `install/config.ps1`. Actual: sin aviso. Esperado: el validador falla e imprime `install/config.ps1` y la regla violada, sin valores.
- Se quita `deploy.config.ps1` de `flutter_client/.gitignore`. Esperado: el validador falla indicando el archivo `.gitignore` y la entrada ausente.
- `validate.ps1` sin parámetro ni `VERIFICATION_HMAC_SECRET` en terminal interactiva. Esperado: pide el valor oculto, nunca genera uno ni lo lee de `config.ps1`. En sesión no interactiva falla nombrando solo la variable.

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Las variables no sensibles (`$Region`, `$Prefix`, `$Profile`, `$KapsoMode`, `$KapsoBaseUrl`, `$AutoPublish`, `$MatchThreshold`, `$SyncBatchSize`, `$OracleSyncEnabled`, etc.) conservan nombre y significado.
- Los parámetros de Oracle de `deploy.ps1` y `validate.ps1` (texto o `SecureString`) siguen teniendo la máxima prioridad, y se reaplican después de cargar la configuración.
- La API key de Kapso sigue pidiéndose con `Read-Host -AsSecureString`, y las Lambdas siguen recibiendo `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_*` y `TIKTOK_ACCESS_TOKEN`.
- Las contraseñas de Oracle siguen pidiéndose con confirmación doble donde ya ocurre y se validan con `password-policy.js`.
- `deploy-web.ps1` sigue leyendo `Region`, `Profile`, `Prefix`, `CorsOrigin` y `PortalUrl` en un ámbito aislado, y sigue pasando `TILE_API_KEY` como `--dart-define` sin imprimirla.
- `destroy.ps1` mantiene la confirmación escrita y no toca Oracle.
- Un despliegue no interactivo con todo en variables de entorno termina sin solicitar entrada.
- `install/.outputs.json` guarda solo identificadores y sigue excluido de Git.
- `deploy.config.ps1` sigue ignorado en `.gitignore` (raíz) y en `flutter_client/.gitignore`, y `flutter_client/tool/ConfigFiles.Tests.ps1` sigue afirmando que `.gitignore` lo lista (requisito 7.5 de `flutter-map-activation`). Quien copia `flutter_client/deploy.config.example.ps1` a `deploy.config.ps1` lo sigue tratando como archivo local fuera de Git (3.12).
- `Get-CodeHash` conserva `HMACSHA256` sobre `purpose:sub:phone:code` y las Lambdas `users` y `cases` no cambian; solo cambia la vía por la que `validate.ps1` obtiene el secreto (3.13).
- `npm test`, `install/deploy-web.Tests.ps1` y `install/validate.ps1` siguen pasando sin cambios de comportamiento en las Lambdas.
- Los datos personales opcionales no definidos en ninguna fuente se despliegan vacíos como hasta ahora.

**Scope:**
Todo lo que no sea la lectura de variables de `SECRET_NAMES` o `PERSONAL_NAMES` desde archivos versionados queda sin cambios. Esto incluye:
- Lógica de las Lambdas, API Gateway, DynamoDB y el cliente Flutter.
- Variables de infraestructura sin datos de cuenta (`$Region`, `$Prefix`, `$JavaHome`, etc.).
- Entradas de `.gitignore` de `deploy.config.ps1` (raíz y `flutter_client`), `install/.outputs.json`, `*.env`, `Wallet_*.zip` y `wallet/`.
- El comportamiento de `flutter_client/deploy.ps1`, que sigue leyendo `deploy.config.ps1` si existe y la clave de teselas solo de `TILE_API_KEY`.

## Hypothesized Root Cause

1. **Modelo "todo en config.ps1"**: el diseño original asume que `config.ps1` es local e ignorado, por lo que mezcla configuración, secretos y datos personales y los carga por dot-source sin distinguir su sensibilidad.
   - `deploy.ps1` y `validate.ps1` leen las variables directamente tras `. config.ps1`.
   - `deploy-web.ps1` incluye `TileApiKey` en `Read-ConfigDefaults`.

2. **Resolución interactiva parcial**: solo Kapso y Oracle tienen solicitud. Falta una función genérica reutilizable, así que `$FbPageToken`, `$VerificationHmacSecret` y `$TiktokAccessToken` no tienen ruta alternativa al archivo.

3. **Duplicación entre `deploy.ps1` y `validate.ps1`**: cada script resuelve `$VerificationHmacSecret` por su cuenta. Si el valor deja de venir del archivo y solo uno de los dos adopta la nueva resolución, `Get-CodeHash` produciría hashes que las Lambdas rechazan.

4. **Ausencia de guardas**: no hay validador ni prueba que detecte secretos o datos personales en archivos versionados, ni cobertura de `config.local.ps1`.

5. **Contrato de `.gitignore` y documentación desalineados**: `.gitignore` excluye `config.ps1` y la documentación indica escribir claves en él.

## Correctness Properties

Property 1: Bug Condition - Secretos y datos personales no residen en archivos versionados

_For any_ archivo de configuración X donde la condición de error se cumple (isBugCondition devuelve true), la versión corregida SHALL dejar X sin variables de `SECRET_NAMES` con valor y sin variables de `PERSONAL_NAMES` fuera de `ALLOWED_PLACEHOLDERS`, resolver cada valor por parámetro, variable de entorno, solicitud oculta o valor vacío por defecto, no escribir ningún secreto en disco, `.outputs.json` ni logs, y hacer que el validador falle indicando solo el nombre de la variable y el archivo, sin imprimir el valor. Para `$VerificationHmacSecret`, `deploy.ps1` y `validate.ps1` SHALL obtener el mismo valor con el mismo orden de resolución.

Además, el validador SHALL fallar si `GITIGNORE_RULES` no se cumple en el `.gitignore` de la raíz y en el de `flutter_client/`. `validate.ps1` SHALL NOT generar `$VerificationHmacSecret` ni leerlo de `config.ps1`. La documentación SHALL describir la rotación manual de `$FbPageToken` y `$VerificationHmacSecret`.

Se amplía con los hallazgos de revisión: los scripts SHALL imprimir solo nombres o valores enmascarados y el wrapper `Aws` SHALL redactar argumentos sensibles; las URL de teselas SHALL usar un marcador de clave; la opción por defecto del menú SHALL ser escribir oculto; la documentación de Kapso SHALL usar los nombres que lee el código; el validador SHALL detectar `$env:` y `Set-Variable` sensibles.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 2.9, 2.10, 2.11, 2.12, 2.13, 2.14, 2.15, 2.16, 2.17, 2.18, 2.19, 2.20**

Property 2: Preservation - Comportamiento fuera de la condición de error

_For any_ entrada donde la condición de error NO se cumple (archivos sin secretos ni datos personales reales, o variables no sensibles), la versión corregida SHALL producir el mismo resultado que la original, conservando las variables no sensibles, la prioridad de los parámetros de Oracle, los nombres de variable de entorno de las Lambdas, las reglas de contraseña, el aislamiento de lectura de `deploy-web.ps1`, la confirmación de `destroy.ps1` y el despliegue no interactivo con variables de entorno.

Esto incluye el tratamiento local de `deploy.config.ps1` (3.12) y el algoritmo y formato de `Get-CodeHash` (3.13).

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10, 3.11, 3.12, 3.13, 3.14, 3.15**

## Fix Implementation

### Changes Required

**File**: `install/lib/runtime-values.ps1` (nuevo)

**Funciones**:
1. **`Resolve-RuntimeValue -Name -EnvName -CliValue [-Secret] [-Prompt] [-Default]`**: devuelve el primer valor no vacío entre `$CliValue`, `$env:<EnvName>` y la solicitud (`Read-Host -AsSecureString` si `-Secret`, `Read-Host` si no). La solicitud solo se hace en sesión interactiva (`[Environment]::UserInteractive -and -not [Console]::IsInputRedirected`). Si no hay sesión interactiva y no hay valor, devuelve vacío y deja que el llamador decida si el valor es obligatorio.
2. **`ConvertFrom-RuntimeSecret`**: convierte `SecureString` a texto en memoria con `ZeroFreeBSTR` (reutiliza la lógica de `ConvertFrom-OracleSecret`).
3. **`New-RandomSecret [-Bytes 48]`**: genera con `System.Security.Cryptography.RandomNumberGenerator` y devuelve Base64 (64 caracteres, mayor que 32).
4. **`Resolve-VerificationHmacSecret -CliValue [-AllowGenerate]`**: función única usada por `deploy.ps1` y `validate.ps1`. Orden: parámetro, `VERIFICATION_HMAC_SECRET`, y luego, solo si `-AllowGenerate` (únicamente `deploy.ps1`) y la sesión es interactiva, un menú "generar aleatorio" o "escribir oculto". Al generar, avisa que cambiarlo invalida códigos y `caseToken` en curso y **no imprime el valor**. Para que `validate.ps1` pueda usar el mismo valor, el generado se deja en `$env:VERIFICATION_HMAC_SECRET` solo del proceso (se pierde al cerrar la terminal).

**File**: `install/deploy.ps1`

**Specific Changes**:
1. **Parámetros nuevos** (`[object]`, texto o `SecureString`): `FbPageToken`, `VerificationHmacSecret`, `KapsoApiKey`, `TiktokAccessToken`, más los datos personales (`PoliceEmails`, `PolicePhones`, `WhatsappBroadcastTo`, `ValidationWhatsappPhone`, `SesFrom`, `SyncAlarmEmail`).
2. **Carga de configuración**: dot-source de `config.ps1` y luego de `config.local.ps1` si existe. Se reaplican los parámetros recibidos (patrón `$OracleCli`, generalizado a `$RuntimeCli`) para que ni los archivos ni sus valores por defecto los sobrescriban.
3. **Resolución**: reemplazar la lectura directa por `Resolve-RuntimeValue` / `Resolve-VerificationHmacSecret -AllowGenerate`. Los valores resueltos se asignan a las variables que ya usa el resto del script (`$FbPageToken`, `$VerificationHmacSecret`, `$KapsoApiKey`, etc.), de modo que los mapas `$extra` por Lambda (líneas 462 a 471) no cambian.
4. **Validación de obligatorios**: mantener la lista `$required`, pero el mensaje pasa a "Valores obligatorios sin resolver (parámetro, variable de entorno o solicitud): <nombres>", con solo nombres. En sesión no interactiva falla sin generar.
5. **`$TiktokAccessToken`**: se resuelve de la misma forma y sigue siendo opcional (TikTok está retirado de esta etapa).
6. **Oracle**: `lib/oracle-settings.ps1` deja de usar `config.ps1` como fuente de las cuatro contraseñas (parámetro, `ORACLE_WALLET_PASSWORD`, `ORACLE_ADMIN_PASSWORD`, `ORACLE_APP_PASSWORD`, `ORACLE_READER_PASSWORD`, solicitud). Conserva la prioridad de los parámetros, la confirmación doble y `password-policy.js`.
7. **Higiene**: ningún secreto se escribe en `.outputs.json`, archivos temporales ni mensajes de error. Los scripts que construyen JSON de variables de entorno de Lambda lo hacen en memoria, como hoy.

**File**: `install/validate.ps1`

**Specific Changes**:
1. Carga `config.ps1` y `config.local.ps1`, y acepta el parámetro `-VerificationHmacSecret` (texto o `SecureString`).
2. Reemplaza el uso directo de `$VerificationHmacSecret` por `Resolve-VerificationHmacSecret` sin `-AllowGenerate`: parámetro, `VERIFICATION_HMAC_SECRET` o solicitud oculta. Nunca genera un valor nuevo, porque no coincidiría con el desplegado.
3. La comprobación de la línea 244 pasa a un mensaje sin referencias a `config.ps1`: "VerificationHmacSecret no resuelto (parámetro, VERIFICATION_HMAC_SECRET o solicitud)".
4. `$ValidationWhatsappPhone` se resuelve igual (parámetro, `VALIDATION_WHATSAPP_PHONE`, solicitud). `Get-CodeHash` no cambia: sigue usando `$VerificationHmacSecret` en texto, que ahora llega por la ruta común.
5. En sesión no interactiva sin parámetro ni variable de entorno, `validate.ps1` falla nombrando solo `VERIFICATION_HMAC_SECRET`. No imprime el secreto en consola ni en mensajes de error, y no lo lee de `config.ps1`.
6. Tras la solicitud, `validate.ps1` recuerda que el valor debe ser el mismo desplegado en `VERIFICATION_HMAC_SECRET` de las Lambdas `users` y `cases`.

**File**: `install/deploy-web.ps1`

**Specific Changes**:
1. Quitar `TileApiKey` de `Read-ConfigDefaults` y de la cadena de resolución de la línea 222. La clave pasa a parámetro, `TILE_API_KEY` o solicitud oculta. `TileUrlLight`, `TileUrlDark` y `TileAttribution` no son secretos y conservan su resolución actual.
2. Mantener `Resolve-Param -Secure` y el uso como `--dart-define` sin imprimir.

**File**: `install/config.ps1`

**Specific Changes**: eliminar `$FbPageToken`, `$VerificationHmacSecret` y cualquier otra variable de `SECRET_NAMES`. Vaciar o sustituir por marcadores permitidos las variables de `PERSONAL_NAMES` y los valores de infraestructura que identifiquen la cuenta (`$FbPageId`, `$KapsoSandboxPhoneNumberId`, `$KapsoProductionPhoneNumberId`, `$OracleWalletZipPath`). Dejar un comentario con la lista de nombres que se resuelven en ejecución. No se documentan valores previos.

**File**: `install/config.local.ps1` (opcional) y `install/config.example.ps1`

**Specific Changes**: `config.example.ps1` elimina las asignaciones de `SECRET_NAMES` (deja un bloque comentado con nombre de variable de entorno y parámetro equivalentes) y usa marcadores en `PERSONAL_NAMES`. `config.local.ps1`, si se crea, sigue las mismas reglas.

**File**: `.gitignore` (raíz) y `flutter_client/.gitignore`

**Specific Changes** (decisión confirmada por el usuario):
1. En el `.gitignore` de la raíz, quitar únicamente `install/config.ps1`. No se agrega ninguna entrada para `install/config.local.ps1`: queda sin excluir y, si se crea, se versiona (y el validador lo revisa).
2. **No** tocar la línea `deploy.config.ps1` (con su comentario) del `.gitignore` de la raíz ni la de `flutter_client/.gitignore`. Ambas se conservan tal cual.
3. Mantener `install/.outputs.json`, `.env`, `.env.*`, `Wallet_*.zip`, `*.wallet.zip` y `wallet/`.
4. `flutter_client/tool/ConfigFiles.Tests.ps1` no cambia. La decisión es coherente con la especificación `flutter-map-activation` (requisito 7.5 y tarea 6), que sigue vigente sin conflicto.

**File**: `flutter_client/deploy.config.example.ps1` (versionado) y `flutter_client/deploy.config.ps1` (ignorado, local)

**Specific Changes**: `deploy.config.example.ps1` está versionado, por lo que no puede contener variables de `SECRET_NAMES` con valor ni variables de `PERSONAL_NAMES` fuera de `ALLOWED_PLACEHOLDERS`. `deploy.config.ps1` sigue ignorado por Git y no es requisito de Git; aun así, si existe localmente, se recomienda no guardar secretos en él (la clave de teselas ya se lee solo de `TILE_API_KEY`) y el validador lo revisa como verificación opcional. `deploy.ps1` de `flutter_client` no cambia de comportamiento. No se documentan valores previos.

**File**: `install/lib/check-config-secrets.ps1` (nuevo) y `install/lib/check-config-secrets.Tests.ps1` (nuevo, Pester)

**Specific Changes**:
1. El validador analiza con el AST de PowerShell (`[System.Management.Automation.Language.Parser]::ParseFile`) las asignaciones de `install/config.ps1`, `install/config.local.ps1`, `install/config.example.ps1` y `flutter_client/deploy.config.example.ps1`, sin ejecutarlos. Esos son los archivos versionados (`TRACKED_CONFIG_FILES`, constante única junto a `ALLOWED_PLACEHOLDERS`). Además, como verificación opcional local (`OPTIONAL_LOCAL_CONFIG_FILES`), revisa `flutter_client/deploy.config.ps1` si existe; su ausencia no es error y no es requisito de Git, porque el archivo está ignorado.
2. Falla si una variable de `SECRET_NAMES` tiene cualquier valor no vacío, o si aparece asignada a una expresión no constante.
3. Falla si una variable de `PERSONAL_NAMES` contiene un correo o teléfono (E.164, `^\+?\d{8,15}$` tras quitar separadores) que no esté en `ALLOWED_PLACEHOLDERS`.
4. Revisa también que `.outputs.json` no tenga claves cuyo nombre esté en `SECRET_NAMES` ni valores que coincidan con los patrones de correo o teléfono. La salida es solo `<Variable> en <archivo>`.
5. **Reglas de `.gitignore` (2.12)**: lee `.gitignore` de la raíz y `flutter_client/.gitignore`, y comprueba `GITIGNORE_RULES`. Prefiere `git check-ignore -q <ruta>` (código 0 = ignorado). Si `git` no está disponible, evalúa las líneas del `.gitignore` con coincidencia exacta de ruta o patrón. Falla si `install/config.ps1` o `install/config.local.ps1` están ignorados, o si `deploy.config.ps1` (raíz y `flutter_client/`) o `install/.outputs.json` no lo están. La salida indica solo la ruta y la regla violada.
6. Se invoca desde `install/validate.ps1` (al inicio, antes de usar AWS) y desde un hook de pre-commit opcional documentado en `INSTALL.md`.

**Documentación**: `INSTALL.md` agrega una sección "Secretos y datos personales en ejecución" con la tabla variable, parámetro, variable de entorno y rotación, la lista de `ALLOWED_PLACEHOLDERS`, la nota de que `$FbPageToken` y `$VerificationHmacSecret` se consideran expuestos, el procedimiento de rotación (token de página de Meta, nuevo `$VerificationHmacSecret` y redespliegue, Kapso, `$TileApiKey`, Oracle), la declaración de que `$FbPageToken` y `$VerificationHmacSecret` se rotan de forma manual por el usuario (fuera de las tareas automatizadas), el paso de rotar `$VerificationHmacSecret` (generar uno nuevo, volver a desplegar con `deploy.ps1`, ejecutar `validate.ps1` con el mismo valor nuevo y asumir que los códigos y `caseToken` pendientes quedan invalidados), la búsqueda de secretos en el historial antes del primer push y la advertencia de que `git filter-repo` es destructivo y requiere confirmación del equipo. `install/README-oracle-sync.md` y `config.example.ps1` dejan de indicar escribir contraseñas en `config.ps1`.

### Estado de la limpieza manual y de `.gitignore`

El usuario ya limpió `install/config.ps1` a mano y quitó `install/config.ps1` del `.gitignore` de la raíz. La corrección no repite ese trabajo: la verificación se hace con `check-config-secrets.ps1` (que no imprime valores) sobre `config.ps1`, `config.example.ps1` y `deploy.config.example.ps1`, y la revisión de `.gitignore` solo corrige lo que falte respecto de `GITIGNORE_RULES`, sin volver a ignorar `config.ps1`.

### Hallazgos de revisión (ampliación)

**1. Datos personales impresos (1.13, 2.15)**
- `deploy.ps1` (cerca de la línea 643) deja de imprimir `$SyncAlarmEmail`; muestra solo el nombre de la variable o un valor enmascarado.
- `validate.ps1` (cerca de las líneas 307, 309 y 377) deja de imprimir `$ValidationWhatsappPhone`, el `userSub` y el correo del usuario; usa una función auxiliar `Format-MaskedValue` (por ejemplo en `install/lib/runtime-values.ps1`) que conserva solo los extremos.
- El wrapper `Aws` de `deploy.ps1` (cerca de la línea 157) pasa `$args` por una función `Redact-AwsArgs` que sustituye por `***` el valor que sigue a `--notification-endpoint` y otras opciones sensibles, antes de armar el mensaje de error. El comando y el código de salida se siguen informando (3.14).

**2. URL de teselas con clave (1.14, 2.16)**
- El validador trata `TileUrlLight` y `TileUrlDark` como sospechosas si contienen `apikey=` seguido de un valor distinto de un marcador (`{apikey}`, `<apikey>` o vacío). Falla sin imprimir el valor.
- `config.example.ps1` usa `?apikey={apikey}`.
- `deploy-web.ps1` reemplaza `{apikey}` por `$TileApiKey` resuelta en ejecución (parámetro, `TILE_API_KEY` o solicitud oculta) solo en memoria, y sin imprimir la URL compuesta. Si la URL no tiene marcador, no cambia (3.14).

**3. `Resolve-VerificationHmacSecret -AllowGenerate` (1.15, 2.17)**
- El menú tiene como opción por defecto (Enter) "escribir oculto". "Generar" exige elegirlo explícitamente y confirmarlo, con el aviso de invalidación de códigos y `caseToken`.
- `$env:VERIFICATION_HMAC_SECRET` solo se escribe cuando el valor se resolvió por solicitud o generación, para que `validate.ps1` lo reutilice en la misma sesión. Cuando llega por parámetro, no se escribe. El comportamiento se documenta en `INSTALL.md`. La excepción afecta únicamente a esa sesión del proceso.
- Con parámetro o variable de entorno ya presente no hay menú (3.15).

**4. Documentación de Kapso (1.16, 2.18)**
- `config.example.ps1` e `INSTALL.md` usan `KAPSO_SANDBOX_API_KEY` y `KAPSO_PRODUCTION_API_KEY`, alineados con el código.

**5. Ampliación del validador (1.17, 2.19)**
- `check-config-secrets.ps1` recorre además en el AST las asignaciones `$env:<NOMBRE>` (nodo `VariableExpressionAst` con ámbito `env`) y las llamadas `Set-Variable` / `New-Variable` con `-Name`. Falla si el nombre pertenece a `SECRET_NAMES` o a su variable de entorno equivalente (constante única `ENV_SECRET_NAMES`: `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_SANDBOX_API_KEY`, `KAPSO_PRODUCTION_API_KEY`, `TIKTOK_ACCESS_TOKEN`, `TILE_API_KEY`, `ORACLE_WALLET_PASSWORD`, `ORACLE_ADMIN_PASSWORD`, `ORACLE_APP_PASSWORD`, `ORACLE_READER_PASSWORD`). Salida solo `<Nombre> en <archivo>`.

**Nota sobre la regla de workspace (steering) (1.18, 2.20)**
La regla de `.kiro/steering/Belen_Star_Definitions_and_Architecture.md` (sección "Seguridad") dice que `config.ps1` está en `.gitignore`. Esa frase queda obsoleta y debe actualizarse: `install/config.ps1` se versiona vacío de secretos y datos personales, y los secretos se resuelven en ejecución (parámetro, variable de entorno o solicitud). El archivo de reglas inyectado al agente se genera desde ese archivo de steering, así que basta con editarlo. La subtarea 3.8.1 lo hace.

## Testing Strategy

### Validation Approach

Primero se demuestra el error en el código sin corregir con pruebas que fallan, y luego se verifica que la corrección cumple las propiedades y no cambia el resto. Las pruebas de PowerShell usan Pester (como `deploy-web.Tests.ps1`). Las pruebas no contienen secretos reales: usan cadenas ficticias generadas en la prueba. Ninguna prueba llama a AWS ni ejecuta `install/validate.ps1`.

### Exploratory Bug Condition Checking

**Goal**: Mostrar contraejemplos antes de la corrección y confirmar o refutar las causas.

**Test Plan**: Crear archivos de configuración temporales con variables sensibles y ejecutar el validador y las funciones de resolución sobre el código actual.

**Test Cases**:
1. **Secreto en config.ps1**: un `config.ps1` temporal con `$FbPageToken` no vacío debe ser rechazado (fallará en el código actual: no hay validador).
2. **Dato personal real**: `config.local.ps1` con `$PoliceEmails` real y `$PolicePhones` en formato E.164 no permitido debe ser rechazado (fallará: `config.local.ps1` no se revisa).
3. **Tile desde archivo**: `Read-ConfigDefaults` con `$TileApiKey` en el archivo no debe devolver la clave (fallará: la devuelve).
4. **Hash inconsistente**: con `VERIFICATION_HMAC_SECRET` en el entorno y sin `config.ps1`, `validate.ps1` debe resolver el mismo valor que `deploy.ps1` (fallará: lo lee del archivo). Sin ninguna fuente, `validate.ps1` debe pedirlo oculto y nunca generarlo.
6. **Reglas de `.gitignore`**: un `.gitignore` temporal que ignore `install/config.ps1` o que no liste `deploy.config.ps1` o `install/.outputs.json` debe ser rechazado (fallará: no hay comprobación).
5. **Solicitud ausente**: `deploy.ps1` interactivo sin `VerificationHmacSecret` debe ofrecer generar o pedir (fallará: aborta).

**Expected Counterexamples**:
- El código actual acepta secretos y datos personales en archivos versionados y los usa como fuente.
- Causas probables: modelo "todo en config.ps1", falta de función de resolución común, sin validador, `.gitignore` y documentación desalineados.

### Fix Checking

**Goal**: Verificar que para toda entrada con la condición de error la versión corregida cumple el comportamiento esperado.

**Pseudocode:**
```
FOR ALL X WHERE isBugCondition(X) DO
  result := checkAndResolve'(X)
  ASSERT no_secret_in_tracked_files(result)
         AND no_personal_data_in_tracked_files(result)
         AND values_resolved_by(param OR env OR secure_prompt OR empty_default)
         AND secrets_not_written_to(disk, logs, outputs)
         AND validator_fails_without_printing_value(X)
         AND deploy_secret(VerificationHmacSecret) = validate_secret(VerificationHmacSecret)
END FOR
```

### Preservation Checking

**Goal**: Verificar que para toda entrada sin la condición de error el resultado es igual al original.

**Pseudocode:**
```
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT deploy(X) = deploy'(X)
END FOR
```

**Testing Approach**: Se recomienda pruebas basadas en propiedades porque generan muchos casos y detectan bordes que las pruebas manuales omiten. En Pester se emulan con casos generados (`-ForEach`) sobre combinaciones de fuentes. En el backend, `npm test` con `fast-check` confirma que las Lambdas no cambian.

**Test Plan**: Observar primero el comportamiento actual con las variables no sensibles, los parámetros de Oracle y el despliegue no interactivo, y luego escribir pruebas que lo capturen.

**Test Cases**:
1. **Variables no sensibles**: `Region`, `Prefix`, `Profile`, `KapsoMode`, etc. se leen con el mismo valor tras la corrección.
2. **Prioridad de Oracle**: parámetros de texto y `SecureString` siguen ganando sobre entorno y solicitud.
3. **Nombres de entorno de Lambda**: los mapas `$extra` conservan `FB_PAGE_TOKEN`, `VERIFICATION_HMAC_SECRET`, `KAPSO_*`, `TIKTOK_ACCESS_TOKEN`.
4. **Despliegue no interactivo**: con todo en variables de entorno no se invoca `Read-Host`.
5. **`deploy-web.ps1`**: `Read-ConfigDefaults` sigue sin alterar variables del script, y `--dart-define=TILE_API_KEY` no aparece en la salida.
6. **Opcionales vacíos**: datos personales sin definir se despliegan vacíos.
7. **Plantilla local de Flutter (3.12)**: copiar `flutter_client/deploy.config.example.ps1` a `deploy.config.ps1` sigue funcionando y el archivo copiado sigue ignorado por Git.
8. **Algoritmo de hash (3.13)**: `Get-CodeHash` con un secreto y entradas fijas devuelve el mismo HMAC-SHA256 sobre `purpose:sub:phone:code` que antes de la corrección.

### Unit Tests

- `Resolve-RuntimeValue`: prioridad parámetro, entorno, solicitud, y vacío sin sesión interactiva; entrada `SecureString` y texto.
- `New-RandomSecret`: longitud mayor o igual a 32, valores distintos entre llamadas, uso de generador criptográfico.
- `Resolve-VerificationHmacSecret`: con y sin `-AllowGenerate`, y que `validate.ps1` nunca genere.
- `check-config-secrets` (reglas de `.gitignore`): falla si `install/config.ps1` o `install/config.local.ps1` están ignorados, o si falta `deploy.config.ps1` (raíz o `flutter_client/`) o `install/.outputs.json`; pasa con la configuración correcta. La salida contiene solo ruta y regla.
- `check-config-secrets`: detecta cada nombre de `SECRET_NAMES` y `PERSONAL_NAMES`, acepta marcadores, y la salida no contiene el valor (se comprueba con un valor centinela ficticio).
- Mensajes de error de `deploy.ps1`: solo nombres de variable.
- `Format-MaskedValue` y `Redact-AwsArgs`: con centinelas ficticios (correo, teléfono, `userSub`), la salida enmascarada no contiene el centinela completo; un comando sin argumentos sensibles se informa igual que antes.
- URL de teselas: el validador rechaza `apikey=<centinela>` y acepta `apikey={apikey}`; `deploy-web.ps1` compone la clave en memoria y no la imprime.
- `Resolve-VerificationHmacSecret -AllowGenerate`: Enter elige escribir oculto (con `Mock` de `Read-Host`), generar exige elección explícita y confirmación, y `$env:VERIFICATION_HMAC_SECRET` no se escribe si el valor llegó por parámetro.
- `check-config-secrets`: detecta `$env:FB_PAGE_TOKEN = '<centinela>'` y `Set-Variable -Name FbPageToken -Value '<centinela>'` sin imprimir el valor.
- Las pruebas de estos hallazgos no ejecutan `deploy.ps1` ni `validate.ps1` contra AWS.

### Property-Based Tests

- Para cualquier subconjunto de `SECRET_NAMES` asignado con una cadena no vacía generada, el validador falla y la salida no contiene la cadena.
- Para cualquier correo o teléfono generado fuera de `ALLOWED_PLACEHOLDERS` en `PERSONAL_NAMES`, el validador falla y no lo imprime. Para valores dentro de la lista, pasa.
- Para cualquier combinación de fuentes (parámetro, entorno, solicitud simulada) de `VerificationHmacSecret`, `deploy.ps1` y `validate.ps1` resuelven el mismo valor y el mismo `Get-CodeHash`.
- Para variables no sensibles generadas, la lectura es idéntica antes y después.
- Para cualquier combinación de reglas de `.gitignore` generadas (cada una de las cuatro rutas ignorada o no), el validador falla si y solo si alguna viola `GITIGNORE_RULES`.
- Para cualquier secreto y entradas `purpose`, `sub`, `phone`, `code` generados, `Get-CodeHash` coincide con una referencia HMAC-SHA256 independiente (3.13).

### Integration Tests

- Despliegue simulado (con `Mock` de AWS CLI) con secretos solo en variables de entorno: finaliza sin solicitud y los mapas de entorno de las Lambdas `users` y `cases` contienen el mismo `VERIFICATION_HMAC_SECRET` que usa `Get-CodeHash`.
- Flujo de generación: `deploy.ps1` genera un secreto, no lo imprime, lo deja en `$env:VERIFICATION_HMAC_SECRET` del proceso y `validate.ps1` (simulado) lo toma de ahí. En una terminal nueva solicita el valor oculto.
- `git check-ignore install/config.ps1 install/config.local.ps1` no devuelve coincidencias (ya no se ignoran), mientras que `git check-ignore deploy.config.ps1 flutter_client/deploy.config.ps1 install/.outputs.json` sigue devolviendo los tres (siguen ignorados).
- `check-config-secrets.ps1` sobre un `deploy.config.example.ps1` temporal con un valor centinela ficticio en una variable de `SECRET_NAMES` falla e imprime solo `<Variable> en deploy.config.example.ps1`. Con un `deploy.config.ps1` local temporal que contenga el centinela, la verificación opcional también falla sin imprimir el valor. Con `deploy.config.ps1` ausente, termina sin error.
- `check-config-secrets.ps1` sobre el repositorio real termina sin error cuando `.gitignore` cumple `GITIGNORE_RULES`, y falla al simular (en copia temporal) que `install/config.ps1` vuelve a estar ignorado.
- `validate.ps1` simulado sin parámetro ni variable de entorno en sesión no interactiva falla nombrando solo `VERIFICATION_HMAC_SECRET`, sin generar un valor.
- `flutter_client/tool/ConfigFiles.Tests.ps1` se ejecuta sin cambios y sigue pasando: `.gitignore` lista `deploy.config.ps1`, y `deploy.config.example.ps1` sigue sin valores de clave.
- `npm test` y `install/deploy-web.Tests.ps1` pasan sin cambios.
