# Implementation Plan

- [x] 1. Write bug condition exploration test
  - **Property 1: Bug Condition** - Entorno de `publisher` pierde o no recibe los valores de Facebook
  - **CRITICAL**: Esta prueba DEBE FALLAR en el código sin corregir. El fallo confirma que el bug existe
  - **NO intentar corregir la prueba ni el código cuando falle**
  - **NOTE**: La prueba codifica el comportamiento esperado y validará el arreglo cuando pase tras la implementación
  - **GOAL**: Obtener contraejemplos que demuestren el bug
  - **Scoped PBT Approach**: Acotar la propiedad a los casos concretos de `isBugCondition`: `FbPageId` vacío sin valor previo, token vacío con y sin valor previo, y ambos vacíos
  - Crear pruebas Pester en `install/lib/` (junto a `runtime-values.Tests.ps1`) que cargan `install/deploy.ps1` como texto y simulan la construcción de `$vars` del paso 8 con entradas generadas (vacío, solo espacios, texto) para `PageId`, `PageToken` y entorno existente
  - Afirmar el comportamiento esperado del diseño: `FB_PAGE_ID` y `FB_PAGE_TOKEN` son el valor proporcionado o, si no hay, el existente; se emite una advertencia que nombra cada variable vacía; ningún valor secreto aparece en la salida
  - Usar un centinela como token para comprobar que no se imprime
  - No ejecutar `aws` ni `install/validate.ps1`; todo se simula en memoria
  - Ejecutar con `Invoke-Pester install/lib` sobre el código SIN corregir
  - **EXPECTED OUTCOME**: La prueba FALLA (correcto: demuestra el bug)
  - Documentar los contraejemplos (por ejemplo, "`FbPageId=''` con token presente: el entorno no contiene `FB_PAGE_ID`", "token vacío con existente: el entorno lo pierde", "ambos vacíos: sin advertencia")
  - Marcar la tarea completa cuando la prueba esté escrita, ejecutada y el fallo documentado
  - _Requirements: 1.1, 1.2, 1.3, 1.4_

- [x] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Despliegues con ambos valores y publicaciones sin el defecto no cambian
  - **IMPORTANT**: Seguir la metodología de observación primero
  - Observar en el código SIN corregir, con ambos valores de Facebook proporcionados (no `isBugCondition`): el entorno de `publisher` incluye `FB_PAGE_ID`, `FB_PAGE_TOKEN` y las claves de Kapso y TikTok; el mapa `$extra` de las demás Lambdas (`users`, `cases`, `notifier`, etc.) no incluye variables de Facebook
  - Escribir pruebas Pester con casos generados que fijen esa salida observada para `publisher` y para las demás Lambdas (ampliar `install/lib/runtime-values.Tests.ps1`)
  - Escribir `tests/publisher-facebook.test.js` (`node --test`, `fast-check`, fakes de `tests/helpers/`) que fije el comportamiento actual de `lambdas/publisher/index.js`:
    - Sin `FB_PAGE_ID` o sin `FB_PAGE_TOKEN`, `facebook` devuelve `not_configured` con "Facebook no configurado" sin lanzar error (3.1)
    - Para cualquier combinación de canales, el resultado de Facebook no altera los de `whatsapp` y `tiktok` (3.2)
    - Con ambas variables y `fetch` falso, se intenta la Graph API con el pie del cartel y el resultado se registra en `publishResults` (3.6)
    - El texto devuelto y los registros de `safeLog` no contienen el token generado (3.7)
  - Confirmar que `install/lib/check-config-secrets.ps1` sigue rechazando `$FbPageToken` no vacío en `config.ps1` sin imprimir su valor, y que `FbPageId` sigue permitido (3.4)
  - Ejecutar `npm test` e `Invoke-Pester install/lib` sobre el código SIN corregir
  - **EXPECTED OUTCOME**: Las pruebas PASAN (confirma el comportamiento base a preservar)
  - Marcar la tarea completa cuando las pruebas estén escritas, ejecutadas y pasando en el código sin corregir
  - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7_

- [x] 3. Fix: `deploy.ps1` pierde o no configura `FB_PAGE_ID` y `FB_PAGE_TOKEN` en `publisher`

  - [x] 3.1 Implement the fix
    - Confirmar primero la causa leyendo solo las claves (no los valores) del entorno de `publisher`: `aws lambda get-function-configuration --query "keys(Environment.Variables)"`. Pedir confirmación al usuario antes de ejecutar cualquier comando contra AWS
    - En `install/lib/runtime-values.ps1` agregar la función pura `Merge-FacebookEnv -PageId -PageToken -Existing` que devuelve `@{ FB_PAGE_ID; FB_PAGE_TOKEN; Missing }`. El valor nuevo no vacío (tras `Trim`) gana; si no, gana el existente; si no, queda vacío y su nombre entra en `Missing`
    - En `install/deploy.ps1` agregar el parámetro `[string]$FbPageId` y resolverlo con `Resolve-RuntimeValue -Name 'FbPageId' -EnvName 'FB_PAGE_ID'` (no secreto, solicitud opcional). No agregarlo a `SECRET_NAMES`
    - En el paso 8, antes de armar `$extra.publisher`, leer `FB_PAGE_ID` y `FB_PAGE_TOKEN` existentes con `aws lambda get-function-configuration --query Environment.Variables` si la función existe. Mantenerlos en memoria, sin escribirlos en disco ni mostrarlos. Si la consulta falla o la función no existe, tratarlos como vacíos
    - Usar los valores fusionados en `$extra.publisher`. No cambiar el resto de `$extra` ni el bucle de `$vars`
    - Tras actualizar `publisher`, si `Missing` no está vacío, emitir `Write-Warning` con el nombre de cada variable y cómo proporcionarla (`-FbPageId`/`FB_PAGE_ID`/`config.ps1`; `-FbPageToken`/`FB_PAGE_TOKEN`/solicitud oculta), sin imprimir valores. Debe funcionar también en sesión no interactiva
    - Cambiar el mensaje de la solicitud del token a "Facebook: token de página (Enter para conservar el actual u omitir)"
    - Actualizar la aserción existente de `runtime-values.Tests.ps1` (`publisher\s*=\s*\$kapso \+ @\{[^}]*FB_PAGE_TOKEN = \$FbPageToken`) para el nuevo origen de los valores
    - Verificar en `install/iam-policy.json` que el rol permita `lambda:GetFunctionConfiguration` sobre las funciones del proyecto y agregarlo si falta (mínimo privilegio, mismos recursos que `UpdateFunctionConfiguration`)
    - Agregar pruebas unitarias de `Merge-FacebookEnv` (tabla de decisión completa con `-ForEach`) y de que la advertencia nombra la variable y no contiene el centinela
    - Documentar en `install/config.example.ps1` que `$FbPageId` es necesario para publicar, que se puede dar por `-FbPageId` o `FB_PAGE_ID`, y que el token nunca va en el archivo. No poner secretos ni datos personales en `install/config.ps1`
    - Actualizar `INSTALL.md`: fila de Facebook de los prerrequisitos, sección de secretos (`$FbPageToken`), parámetro `-FbPageId` de `deploy.ps1`, conservación de valores en redespliegues y advertencia al desplegar sin ellos
    - Ejecutar `install/lib/check-config-secrets.ps1` para confirmar que `config.ps1` sigue sin secretos
    - No modificar `lambdas/`, `api_gateway/routes.json`, `destroy.ps1` ni `validate.ps1`
    - _Bug_Condition: isBugCondition(X) donde (X.fbPageId = "" AND existente.FB_PAGE_ID = "") OR (X.fbPageToken = "" AND existente.FB_PAGE_TOKEN = "") OR (X.fbPageToken = "" AND existente.FB_PAGE_TOKEN <> "") OR (X.fbPageId = "" AND existente.FB_PAGE_ID <> "")_
    - _Expected_Behavior: env.FB_PAGE_ID y env.FB_PAGE_TOKEN = valor proporcionado o, si no hay, el existente; advertencia que nombra cada variable vacía; sin valores secretos en la salida_
    - _Preservation: Con ambos valores proporcionados el entorno de `publisher` y el de las demás Lambdas no cambian; `not_configured` real, canales independientes, orden de rechazo, `check-config-secrets.ps1` y exclusión del token de logs y réplica se mantienen_
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7_

  - [x] 3.2 Verify bug condition exploration test now passes
    - **Property 1: Expected Behavior** - El entorno de `publisher` conserva o recibe los valores de Facebook y avisa si faltan
    - **IMPORTANT**: Volver a ejecutar la MISMA prueba de la tarea 1, sin escribir una nueva
    - La prueba de la tarea 1 codifica el comportamiento esperado
    - Ejecutar `Invoke-Pester install/lib`
    - **EXPECTED OUTCOME**: La prueba PASA (confirma que el bug está corregido)
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5_

  - [x] 3.3 Verify preservation tests still pass
    - **Property 2: Preservation** - Despliegues con ambos valores y publicaciones sin el defecto no cambian
    - **IMPORTANT**: Volver a ejecutar las MISMAS pruebas de la tarea 2, sin escribir nuevas
    - Ejecutar `npm test` e `Invoke-Pester install/lib`
    - **EXPECTED OUTCOME**: Las pruebas PASAN (sin regresiones)
    - Confirmar que todas las pruebas siguen pasando

- [x] 4. Checkpoint - Ensure all tests pass
  - Ejecutar `npm test` e `Invoke-Pester install/lib` y confirmar que todo pasa
  - No ejecutar `install/validate.ps1` ni un despliegue real sin confirmación del usuario. Si se aprueba, comprobar solo las claves del entorno de `publisher` (nunca los valores), redesplegar con Enter en el token y verificar que ambas claves siguen presentes
  - Consultar al usuario si surgen dudas
