# Facebook publish not_configured Bugfix Design

## Overview

`POST /cases/{caseId}/publish` con `channels: ["facebook"]` responde `not_configured` ("Facebook no configurado") porque la Lambda `publisher` no tiene `FB_PAGE_ID` o `FB_PAGE_TOKEN` en su entorno. El código de `lambdas/publisher/index.js` (función `facebook`) es correcto: el defecto está en `install/deploy.ps1`, paso 8.

En ese paso, `$extra.publisher` incluye `FB_PAGE_ID = $FbPageId` y `FB_PAGE_TOKEN = $FbPageToken`. El bucle de construcción de `$vars` descarta las claves con valor vacío y luego `update-function-configuration --environment` reemplaza todo el entorno de la función. Dos efectos:

- Si `$FbPageId` está vacío en `install/config.ps1` y no hay otro origen, nunca se escribe `FB_PAGE_ID`.
- Si el token se omite (Enter en la solicitud, sesión no interactiva o sin `FB_PAGE_TOKEN`), un redespliegue borra el token que la Lambda ya tenía.

Además el despliegue no avisa de que Facebook queda sin configurar.

Estrategia de corrección, acotada a `install/`:

1. Resolver `FbPageId` con la misma cadena que los demás valores (parámetro > variable de entorno `FB_PAGE_ID` > `config.ps1` > solicitud opcional).
2. Antes de armar el entorno de `publisher`, leer las claves existentes de la Lambda y conservar `FB_PAGE_ID` y `FB_PAGE_TOKEN` cuando el valor nuevo esté vacío.
3. Al terminar el paso 8, mostrar una advertencia con el nombre de la variable que falta y cómo proporcionarla, sin imprimir valores.
4. Documentar el comportamiento en `INSTALL.md` y `install/config.example.ps1`.

No se modifica el backend ni el contrato de la API.

## Glossary

- **Bug_Condition (C)**: Despliegue que deja `FB_PAGE_ID` o `FB_PAGE_TOKEN` fuera del entorno de `publisher`, o que borra un valor existente al redesplegar sin proporcionarlo.
- **Property (P)**: El entorno final de `publisher` contiene los valores proporcionados o, si no se proporcionaron, los ya existentes, y el despliegue advierte si alguno sigue faltando.
- **Preservation**: Comportamiento que no cambia: `not_configured` real cuando faltan las variables, resultados por canal independientes, orden de comprobaciones 401/`USER_DISABLED`/`WHATSAPP_NOT_VERIFIED`/permiso/propiedad, validación de secretos en `config.ps1`, entorno de las demás Lambdas.
- **deploy.ps1 (paso 8)**: Script `install/deploy.ps1`, sección `[8/10] Lambdas`, que arma `$extra`, construye `$vars` y ejecuta `update-function-configuration`.
- **Resolve-RuntimeValue**: Función de `install/lib/runtime-values.ps1` que resuelve un valor por parámetro, variable de entorno o solicitud.
- **Entorno existente**: Variables de entorno actuales de la Lambda `publisher`, obtenidas con `aws lambda get-function-configuration`. Solo se usan sus claves y los dos valores de Facebook, y nunca se imprimen.
- **publisher.facebook**: Función de `lambdas/publisher/index.js` que devuelve `not_configured` si faltan `FB_PAGE_ID` o `FB_PAGE_TOKEN`.

## Bug Details

### Bug Condition

El defecto aparece al ejecutar `deploy.ps1` cuando alguno de los dos valores de Facebook queda vacío tras resolverlos. La construcción de `$vars` omite los vacíos y `update-function-configuration` reemplaza el entorno completo, así que el valor ausente no se escribe y el valor previo se pierde.

**Formal Specification:**
```
FUNCTION isBugCondition(X)
  INPUT: X of type DeployInput   // parámetros, entorno de sesión y config.ps1 de deploy.ps1 + entorno previo de la Lambda publisher
  OUTPUT: boolean

  RETURN (X.fbPageId = ""    AND X.existingPublisherEnv.FB_PAGE_ID = "")
      OR (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN = "")
      OR (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN <> "")
      OR (X.fbPageId = ""    AND X.existingPublisherEnv.FB_PAGE_ID <> "")
END FUNCTION
```

Nota: la cuarta cláusula (ID existente que se borra) se agrega por simetría con el token. `bugfix.md` la cubre en 2.3 y en la propiedad de Fix Checking.

### Examples

- `$FbPageId = ''` en `config.ps1`, token por `FB_PAGE_TOKEN`. Esperado: `FB_PAGE_ID` en la Lambda o advertencia que lo nombre. Actual: falta `FB_PAGE_ID`, la publicación responde `not_configured` y no hay aviso.
- Primer despliegue con ambos valores, luego redespliegue con Enter en la solicitud del token. Esperado: el token anterior se conserva. Actual: el entorno nuevo no lo incluye y se pierde.
- Despliegue no interactivo sin `-FbPageToken` ni `FB_PAGE_TOKEN`. Esperado: advertencia que nombra `FB_PAGE_TOKEN` (y conserva el existente si lo hay). Actual: queda vacío sin mensaje.
- Caso borde: Lambda `publisher` nueva (primer `create-function`) sin valores. Esperado: se crea sin las claves y se advierte. No hay entorno previo que conservar.
- Caso borde: el valor se proporciona en blanco con espacios. Se trata como vacío (`Trim`).

## Expected Behavior

### Preservation Requirements

**Unchanged Behaviors:**
- Con `FB_PAGE_ID` o `FB_PAGE_TOKEN` realmente ausentes en la Lambda, `publisher` responde `not_configured` sin lanzar error ni afectar a los demás canales (3.1).
- Los canales `whatsapp` y `tiktok`, o varios a la vez, devuelven un resultado independiente por canal (3.2).
- Orden de rechazo 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permiso de grupo, propiedad (3.3).
- `install/lib/check-config-secrets.ps1` sigue rechazando secretos en `config.ps1`. El token no se guarda ahí ni se lee de archivos (3.4).
- Las demás Lambdas reciben el mismo entorno que hoy (3.5).
- Con todos los valores de Facebook proporcionados, se publica la foto con el pie del cartel y se registra en `publishResults` (3.6).
- El token no aparece en logs, resultados de API, specs ni réplica a Oracle (3.7).

**Scope:**
Todo despliegue donde ambos valores de Facebook se proporcionan explícitamente queda con el mismo entorno que antes. También quedan fuera de alcance:
- El código de `lambdas/publisher/`, `lambdas/shared/` y `api_gateway/routes.json`.
- Las variables de Kapso, TikTok, Oracle, SES, tablas, bucket y CORS.
- `destroy.ps1` y `validate.ps1`.

## Hypothesized Root Cause

1. **Entorno reemplazado por completo**: `update-function-configuration --environment` sustituye todas las variables. `$vars` solo incluye valores no vacíos, así que un valor omitido se borra. Es la causa de 1.2. Se confirma leyendo las claves (sin valores) del entorno de `publisher` antes y después de un redespliegue.
2. **`FbPageId` sin resolución más allá de `config.ps1`**: `deploy.ps1` resuelve `FbPageToken` con `Resolve-RuntimeValue`, pero `FbPageId` solo viene de `config.ps1` (`$FbPageId = ''` en `install/config.ps1` y `config.example.ps1`). No hay parámetro, variable de entorno ni solicitud. Es la causa de 1.1.
3. **Solicitud opcional silenciosa**: el prompt del token dice "Enter para omitir" y no hay mensaje posterior. En sesión no interactiva tampoco. Es la causa de 1.3 y 1.4.
4. **Hipótesis alternativa a descartar**: el token está presente pero la Lambda `publisher` se desplegó en otro nombre de función o prefijo. Se refuta comparando `$fnName['publisher']` con la función invocada por `FN_PUBLISHER`.

## Correctness Properties

Property 1: Bug Condition - El entorno de `publisher` conserva o recibe los valores de Facebook y avisa si faltan

_For any_ despliegue donde la condición de bug se cumple (`isBugCondition` devuelve true), el `deploy.ps1` corregido SHALL producir un entorno de `publisher` en el que `FB_PAGE_ID` es el valor proporcionado o, si no hay, el existente, y `FB_PAGE_TOKEN` igual; SHALL mostrar una advertencia que nombra cada variable que siga vacía y cómo proporcionarla; y SHALL NOT imprimir ni persistir ningún valor secreto.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5**

Property 2: Preservation - Despliegues y publicaciones sin el defecto no cambian

_For any_ despliegue donde la condición de bug NO se cumple (ambos valores proporcionados), el `deploy.ps1` corregido SHALL producir el mismo entorno de `publisher` que el original, el mismo entorno en las demás Lambdas, y `publisher` SHALL conservar su comportamiento: `not_configured` solo cuando faltan las variables, resultados independientes por canal, orden de rechazo de la API y exclusión del token de logs, resultados y réplica.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7**

Property 3: Documentación - La configuración de Facebook queda descrita

_For any_ lectura de `INSTALL.md` y `install/config.example.ps1`, la documentación SHALL indicar que `FbPageId` y `FbPageToken` son necesarios para publicar, cómo se proporcionan y que un redespliegue conserva los valores existentes.

**Validates: Requirements 2.6**

## Fix Implementation

### Changes Required

Supuesto: las causas 1 a 3 son correctas. Confirmarlas primero con las claves del entorno de `publisher`, sin leer valores.

**File**: `install/deploy.ps1`

**Specific Changes**:
1. **Resolver `FbPageId`**: agregar el parámetro `[string]$FbPageId` y resolverlo con `Resolve-RuntimeValue -Name 'FbPageId' -EnvName 'FB_PAGE_ID'` (no secreto, solicitud opcional "Enter para omitir"). El valor de `config.ps1` sigue siendo la base cuando no hay parámetro ni variable. `FbPageId` no es secreto y no se agrega a `SECRET_NAMES`.
2. **Leer el entorno existente**: en el paso 8, para `publisher`, si la función existe, ejecutar `aws lambda get-function-configuration --query Environment.Variables` y tomar solo `FB_PAGE_ID` y `FB_PAGE_TOKEN`. Mantener el resultado en memoria, sin escribirlo en disco ni mostrarlo. Si la consulta falla o la función no existe, tratar los valores existentes como vacíos.
3. **Fusionar valores**: nueva función pura `Merge-FacebookEnv` en `install/lib/runtime-values.ps1` (o archivo `install/lib/facebook-env.ps1` si el proyecto separa funciones de ese modo). Recibe `-PageId`, `-PageToken`, `-Existing` y devuelve `@{ FB_PAGE_ID; FB_PAGE_TOKEN; Missing = @(...) }`. Regla: valor nuevo no vacío (tras `Trim`) gana, si no gana el existente, si no queda vacío y su nombre entra en `Missing`.
4. **Aplicar en `$extra.publisher`**: usar los valores fusionados en lugar de `$FbPageId` y `$FbPageToken`. El resto de `$extra` y el bucle de `$vars` no cambian, de modo que las otras Lambdas conservan su entorno (3.5).
5. **Advertencia**: tras actualizar `publisher`, si `Missing` no está vacío, `Write-Warning` con el nombre de cada variable y la forma de proporcionarla (`-FbPageId`/`FB_PAGE_ID` en `config.ps1`, parámetro o variable de entorno; `-FbPageToken`/`FB_PAGE_TOKEN` o solicitud oculta). Sin valores. Cubre también la sesión no interactiva (1.4).
6. **Mensaje de la solicitud**: ajustar el prompt del token a "Facebook: token de página (Enter para conservar el actual u omitir)".

**File**: `install/config.example.ps1`

7. Comentar que `$FbPageId` es necesario para publicar, que puede darse por parámetro `-FbPageId` o `FB_PAGE_ID`, y que el token nunca va en este archivo. `install/config.ps1` mantiene `$FbPageId = ''` sin datos personales (puede quedar con el ID si el equipo decide que no es sensible, ya que no es un secreto, pero no se cambia en este fix).

**File**: `INSTALL.md`

8. Actualizar la fila de Facebook de la tabla de prerrequisitos y la tabla de secretos (sección de `$FbPageToken`): `FbPageId` y `FbPageToken` son necesarios para publicar, orígenes admitidos, conservación de valores existentes en redespliegues y advertencia al desplegar sin ellos. Agregar el parámetro `-FbPageId` a la descripción de `deploy.ps1`.

**File**: `install/iam-policy.json`

9. Verificar que el rol de despliegue permita `lambda:GetFunctionConfiguration` sobre las funciones del proyecto. Agregarlo si falta (mínimo privilegio, mismos recursos que `UpdateFunctionConfiguration`).

## Testing Strategy

### Validation Approach

Primero se muestran contraejemplos en el código sin corregir, luego se verifica el arreglo y la preservación. La lógica nueva es una función pura de PowerShell, por lo que la comprobación principal se hace con Pester y no contra AWS. `install/validate.ps1` y los despliegues reales no se ejecutan sin confirmación del usuario.

### Exploratory Bug Condition Checking

**Goal**: Confirmar la causa antes de cambiar código.

**Test Plan**: Pruebas Pester en `install/lib/` (junto a `runtime-values.Tests.ps1`) que cargan `deploy.ps1` como texto y simulan la construcción de `$vars`. Ejecutarlas sobre el código original. Además, revisión manual de las claves del entorno de `publisher` con `aws lambda get-function-configuration --query "keys(Environment.Variables)"` (solo claves).

**Test Cases**:
1. **ID vacío**: `FbPageId = ''`, token presente. El entorno resultante no contiene `FB_PAGE_ID` (falla en el código original).
2. **Token omitido en redespliegue**: entorno existente con `FB_PAGE_TOKEN`, token nuevo vacío. El entorno resultante lo pierde (falla en el código original).
3. **Sin advertencia**: ambos vacíos. No se emite ninguna advertencia (falla en el código original).
4. **Primer despliegue**: sin entorno previo y sin valores. Debe advertir y no fallar (puede pasar en el original salvo por la advertencia).

**Expected Counterexamples**:
- El entorno de `publisher` no contiene `FB_PAGE_ID` o `FB_PAGE_TOKEN` tras un despliegue donde el valor existía antes o se esperaba.
- Causas posibles: reemplazo total del entorno, ausencia de resolución para `FbPageId`, ausencia de aviso.

### Fix Checking

**Goal**: Verificar que para toda entrada con el defecto, el despliegue corregido produce el comportamiento esperado.

**Pseudocode:**
```
FOR ALL X WHERE isBugCondition(X) DO
  env := deploy'(X).publisherEnv
  ASSERT (X.fbPageId <> "" IMPLIES env.FB_PAGE_ID = X.fbPageId)
     AND (X.fbPageId = "" AND X.existingPublisherEnv.FB_PAGE_ID <> "" IMPLIES env.FB_PAGE_ID = X.existingPublisherEnv.FB_PAGE_ID)
     AND (X.fbPageToken <> "" IMPLIES env.FB_PAGE_TOKEN = X.fbPageToken)
     AND (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN <> "" IMPLIES env.FB_PAGE_TOKEN = X.existingPublisherEnv.FB_PAGE_TOKEN)
     AND ((env.FB_PAGE_ID = "" OR env.FB_PAGE_TOKEN = "") IMPLIES warning_shown(deploy'(X)))
     AND no_secret_in_output(deploy'(X))
END FOR
```

### Preservation Checking

**Goal**: Verificar que para toda entrada sin el defecto el resultado es el mismo que en el original.

**Pseudocode:**
```
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT original(X) = fixed(X)
END FOR
```

**Testing Approach**: Se recomienda pruebas basadas en propiedades porque generan muchas combinaciones de valores vacíos, con espacios y existentes, y detectan casos borde que los ejemplos fijos no cubren. En backend se usa `fast-check`. En PowerShell, `Merge-FacebookEnv` se prueba con casos parametrizados `-ForEach` en Pester que cubren la tabla de decisión completa.

**Test Plan**: Observar el comportamiento del código original con ambos valores proporcionados y con `publisher` sin variables, y escribir pruebas que lo fijen.

**Test Cases**:
1. **Ambos valores proporcionados**: el entorno de `publisher` es idéntico al original, incluidas las claves de Kapso y TikTok.
2. **Otras Lambdas**: el mapa `$extra` de `users`, `cases`, `notifier` y demás no cambia (se amplía la prueba existente de `runtime-values.Tests.ps1`).
3. **`not_configured` real**: `publisher` sin variables responde `not_configured` y no afecta a los otros canales.
4. **Secretos**: `check-config-secrets.ps1` sigue rechazando `$FbPageToken` no vacío en `config.ps1` y no imprime el valor; `FbPageId` sigue permitido.

### Unit Tests

- `Merge-FacebookEnv`: tabla de decisión (nuevo gana, existente se conserva, ambos vacíos, solo espacios, `Missing` correcto) en `install/lib/runtime-values.Tests.ps1`.
- Texto de `deploy.ps1`: `$extra.publisher` usa los valores fusionados y el prompt cambió. Se actualiza la aserción existente `publisher\s*=\s*\$kapso \+ @\{[^}]*FB_PAGE_TOKEN = \$FbPageToken`.
- La advertencia nombra la variable y no contiene el valor del token (centinela, como en `check-config-secrets.Tests.ps1`).
- `tests/publisher-facebook.test.js` (`node --test`): con `FB_PAGE_ID` y `FB_PAGE_TOKEN` definidos, `facebook` intenta la Graph API (fetch falso) y no devuelve `not_configured`. Sin ellos, devuelve `not_configured` con "Facebook no configurado". Usar los fakes de `tests/helpers/`.

### Property-Based Tests

- `fast-check` en `tests/`: para cualquier combinación de canales en `channels`, el resultado de Facebook no altera los de `whatsapp` y `tiktok` (3.2), con y sin variables de Facebook.
- `fast-check` en `tests/`: el texto devuelto por `facebook` y los registros de `safeLog` no contienen el token generado (3.7).
- Pester con casos generados: para cualquier `(PageId, PageToken, Existing)` con cadenas vacías, con espacios o con texto, el resultado de `Merge-FacebookEnv` cumple la propiedad de Fix Checking y nunca imprime valores.

### Integration Tests

- Revisión manual guiada por el usuario (requiere confirmación, usa recursos reales): desplegar con ambos valores, comprobar las claves del entorno, redesplegar con Enter en el token y comprobar que ambas claves siguen presentes y que no hay advertencia. No se imprimen valores.
- Despliegue no interactivo sin `-FbPageToken` ni `FB_PAGE_TOKEN` en una Lambda sin token previo: aparece la advertencia con el nombre `FB_PAGE_TOKEN`.
- `POST /cases/{caseId}/publish` con `channels: ["facebook"]` y variables configuradas: responde un resultado distinto de `not_configured` y se registra en `publishResults`.
- `npm test` completo y `Invoke-Pester install/lib` sin regresiones.
