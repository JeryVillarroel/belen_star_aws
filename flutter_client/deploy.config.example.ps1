# Copie este archivo a flutter_client\deploy.config.ps1 y complete los valores.
# deploy.config.ps1 no se versiona. Los parámetros de deploy.ps1 tienen prioridad sobre este archivo.
# No escriba credenciales aquí: AWS CLI usa su propia configuración/perfil.
# La clave de teselas se lee de la variable de entorno TILE_API_KEY y nunca de este archivo.

$BucketName     = '<nombre-del-bucket-s3>'        # bucket de hosting (acceso solo vía CloudFront OAC)
$DistributionId = '<ID-distribucion-cloudfront>'  # por ejemplo: E1234567890ABC
$Region         = '<region-aws>'                  # región del bucket, por ejemplo: us-east-1
$BaseHref       = '/'                             # '/' si se sirve en la raíz del dominio
$UrlStrategy    = 'path'                          # 'path' (requiere reescritura 403/404 -> /index.html) o 'hash'
