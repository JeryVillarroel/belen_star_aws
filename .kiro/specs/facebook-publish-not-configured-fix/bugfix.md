# Bugfix Requirements Document

## Introduction

`POST /cases/{caseId}/publish` con `channels: ["facebook"]` responde `status: "not_configured"` y `reason: "Facebook no configurado"`, y el cartel no se publica en la Página de Facebook.

La Lambda `publisher` devuelve ese resultado cuando `FB_PAGE_ID` o `FB_PAGE_TOKEN` faltan o están vacías en su entorno (`lambdas/publisher/index.js`, función `facebook`). El despliegue (`install/deploy.ps1`, paso 8) arma el entorno de cada Lambda y omite las variables con valor vacío. Después ejecuta `update-function-configuration --environment`, que reemplaza todo el entorno de la función. Con esto se explican dos causas probables:

- `$FbPageId` queda vacío en `install/config.ps1` y no hay un valor que lo sustituya.
- `$FbPageToken` es un secreto que solo se resuelve por parámetro, `FB_PAGE_TOKEN` o solicitud oculta, y la solicitud permite omitirlo con Enter. Cualquier redespliegue sin ese valor borra el token que ya estaba configurado en la Lambda.

Además el despliegue no avisa de que Facebook queda sin configurar, así que el fallo solo aparece al publicar. Las dos causas son hipótesis a confirmar al implementar. La confirmación consiste en revisar las claves (sin valores) del entorno de la Lambda `publisher`, sin leer ni mostrar el token.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN `$FbPageId` está vacío en `install/config.ps1` y no se proporciona otro valor al desplegar THEN el sistema despliega la Lambda `publisher` sin `FB_PAGE_ID` y la publicación en Facebook responde `not_configured` con "Facebook no configurado"

1.2 WHEN se ejecuta `install/deploy.ps1` sin `-FbPageToken`, sin `FB_PAGE_TOKEN` y se omite la solicitud oculta THEN el sistema despliega la Lambda `publisher` sin `FB_PAGE_TOKEN`, y reemplaza el token que tuviera la Lambda por un entorno sin él

1.3 WHEN `install/deploy.ps1` termina con `FbPageId` o `FbPageToken` vacíos THEN el sistema no informa que la publicación en Facebook quedó sin configurar, y el problema solo se descubre al publicar

1.4 WHEN `install/deploy.ps1` se ejecuta en una sesión no interactiva sin `-FbPageToken` ni `FB_PAGE_TOKEN` THEN el sistema deja el token vacío sin ninguna advertencia

### Expected Behavior (Correct)

2.1 WHEN se despliega con un ID de página de Facebook, indicado en `$FbPageId` de `install/config.ps1`, por parámetro o por variable de entorno THEN el sistema SHALL escribir `FB_PAGE_ID` en el entorno de la Lambda `publisher`

2.2 WHEN se despliega con un token de página, indicado por `-FbPageToken`, `FB_PAGE_TOKEN` o solicitud oculta THEN el sistema SHALL escribir `FB_PAGE_TOKEN` en el entorno de la Lambda `publisher`, sin guardarlo en `config.ps1`, en logs ni en archivos versionados

2.3 WHEN se redespliega sin proporcionar `FbPageToken` o `FbPageId` y la Lambda `publisher` ya tiene `FB_PAGE_TOKEN` o `FB_PAGE_ID` configurados THEN el sistema SHALL conservar los valores existentes y no reemplazarlos por un entorno vacío

2.4 WHEN `install/deploy.ps1` termina y `FB_PAGE_ID` o `FB_PAGE_TOKEN` no quedaron configurados en `publisher` THEN el sistema SHALL mostrar una advertencia que indique qué variable falta y cómo proporcionarla (sin imprimir ningún valor)

2.5 WHEN `POST /cases/{caseId}/publish` con `channels: ["facebook"]` se invoca con `FB_PAGE_ID` y `FB_PAGE_TOKEN` configurados THEN el sistema SHALL intentar la publicación en la Página y no devolver `not_configured`

2.6 WHEN `INSTALL.md` y `install/config.example.ps1` describen la configuración de Facebook THEN el sistema SHALL documentar que `FbPageId` y `FbPageToken` son necesarios para publicar, cómo se proporcionan y que un redespliegue conserva los valores existentes

### Unchanged Behavior (Regression Prevention)

3.1 WHEN `FB_PAGE_ID` o `FB_PAGE_TOKEN` faltan realmente en el entorno de `publisher` THEN el sistema SHALL CONTINUE TO responder `not_configured` con "Facebook no configurado" sin lanzar error ni afectar a los demás canales

3.2 WHEN se publica en los canales `whatsapp` o `tiktok`, o varios canales en la misma petición THEN el sistema SHALL CONTINUE TO devolver un resultado independiente por canal con el comportamiento actual

3.3 WHEN el usuario no es el dueño del caso, no tiene el WhatsApp verificado o no está autenticado THEN el sistema SHALL CONTINUE TO rechazar la petición en el orden 401, `USER_DISABLED`, `WHATSAPP_NOT_VERIFIED`, permiso de grupo y propiedad

3.4 WHEN `install/config.ps1` se valida con `install/lib/check-config-secrets.ps1` THEN el sistema SHALL CONTINUE TO rechazar secretos en ese archivo y a no leerlos de archivos de configuración

3.5 WHEN las demás Lambdas se despliegan con sus variables actuales (Kapso, Oracle, SES, tablas, bucket, CORS) THEN el sistema SHALL CONTINUE TO recibir el mismo entorno que hoy

3.6 WHEN se despliega con todos los valores de Facebook proporcionados THEN el sistema SHALL CONTINUE TO publicar la foto con el pie del cartel mediante la Graph API y registrar el resultado en `publishResults`

3.7 WHEN el token de Facebook se maneja en logs, resultados de la API, specs o la réplica a Oracle THEN el sistema SHALL CONTINUE TO excluirlo de ellos

## Bug Condition

```pascal
FUNCTION isBugCondition(X)
  INPUT: X of type DeployInput  // parámetros, entorno y config.ps1 de deploy.ps1 + entorno previo de la Lambda publisher
  OUTPUT: boolean

  RETURN (X.fbPageId = "" AND X.existingPublisherEnv.FB_PAGE_ID = "")
      OR (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN = "")
      OR (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN <> "")   // el redespliegue borra el valor existente
END FUNCTION
```

```pascal
// Property: Fix Checking
FOR ALL X WHERE isBugCondition(X) DO
  env ← deploy'(X).publisherEnv
  ASSERT (X.fbPageId <> "" IMPLIES env.FB_PAGE_ID = X.fbPageId)
     AND (X.fbPageId = "" AND X.existingPublisherEnv.FB_PAGE_ID <> "" IMPLIES env.FB_PAGE_ID = X.existingPublisherEnv.FB_PAGE_ID)
     AND (X.fbPageToken = "" AND X.existingPublisherEnv.FB_PAGE_TOKEN <> "" IMPLIES env.FB_PAGE_TOKEN = X.existingPublisherEnv.FB_PAGE_TOKEN)
     AND (env.FB_PAGE_ID = "" OR env.FB_PAGE_TOKEN = "" IMPLIES warning_shown(deploy'(X)))
     AND no_secret_in_output(deploy'(X))
END FOR
```

```pascal
// Property: Preservation Checking
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT F(X) = F'(X)
END FOR
```
