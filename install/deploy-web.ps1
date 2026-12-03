# Compila la app Flutter web (flutter_client) y la publica en un bucket S3 privado servido por CloudFront (OAC).
# Idempotente: se puede ejecutar varias veces. No modifica install\config.ps1 ni flutter_client\deploy.ps1.
# Requisitos: AWS CLI v2 configurado y Flutter SDK.
# Uso: .\install\deploy-web.ps1
#      .\install\deploy-web.ps1 -Region us-east-1 -Prefix belen-star -UrlStrategy path
#        (la Tile_Api_Key se solicita oculta por consola si no se indica; no la escriba en la línea de comandos)
#
# Mapa de seguimiento (mosaicos Thunderforest) - ejemplo completo:
#   $env:TILE_API_KEY = '<TU_CLAVE>'     # PREFERIDO: la clave por variable de entorno, no por la línea de comandos
#   .\install\deploy-web.ps1 -UrlStrategy path `
#     -TileUrlLight 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey=<TU_CLAVE>' `
#     -TileUrlDark 'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey=<TU_CLAVE>' `
#     -TileAttribution '© Thunderforest, © OpenStreetMap contributors'
#   (<TU_CLAVE> es un marcador: nunca escriba una clave real en este archivo ni en el repositorio)
#   Alternativa preferida: use el marcador {apikey} en las URL (?apikey={apikey}); el script lo reemplaza en memoria
#   por la clave resuelta (parámetro, TILE_API_KEY o solicitud oculta) y no imprime la URL compuesta.
# Notas:
#   -UrlStrategy: 'path' o 'hash' (vacío = 'path').
#   -TileApiKey: se acepta como parámetro (texto o SecureString), pero se recomienda la variable de entorno
#     TILE_API_KEY, porque un parámetro queda en el historial de la consola.
#   -TileUrlLight / -TileUrlDark: URL completas entre comillas SIMPLES, con {z}/{x}/{y} literales
#     (las comillas dobles harían que PowerShell interprete llaves y signos) y ?apikey=<clave>.
#   Precedencia de TILE_URL_LIGHT, TILE_URL_DARK y TILE_ATTRIBUTION: parámetro, variable de entorno, install\config.ps1.
#   La clave (TileApiKey) es un secreto: parámetro, variable TILE_API_KEY o solicitud oculta; nunca se lee de config.ps1.
#   Si falta alguno se usan los mosaicos CARTO de respaldo.
param(
  [string]$Region,
  [string]$Profile,
  [string]$Prefix,
  [string]$BucketName,
  [string]$ApiBaseUrl,
  [string]$CognitoPoolId,
  [string]$CognitoClientId,
  [ValidateSet('path', 'hash', '')]
  [string]$UrlStrategy,
  [object]$TileApiKey,   # SecureString o texto; nunca se imprime ni se registra
  [string]$TileUrlLight,
  [string]$TileUrlDark,
  [string]$TileAttribution
)
$ErrorActionPreference = 'Stop'

# ---------- Rutas (calculadas a partir de la ubicación del propio script)
$Root = Split-Path $PSScriptRoot -Parent
$FlutterDir = Join-Path $Root 'flutter_client'
$ConfigPath = Join-Path $PSScriptRoot 'config.ps1'
$OutputsPath = Join-Path $PSScriptRoot '.outputs.json'

# ---------- Constantes de caché (mismas que flutter_client\deploy.ps1; duplicadas para mantener los scripts independientes)
$ImmutableCacheControl = 'public, max-age=31536000, immutable'
$NoCacheControl = 'no-cache, no-store, must-revalidate'
$EntryFiles = @('index.html', 'flutter_service_worker.js', 'flutter_bootstrap.js', 'version.json', 'manifest.json')

# ---------- Utilidades
function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

$script:StepIndex = 0
$script:StepTotal = 8
function Step($label, [scriptblock]$body) {
  $script:StepIndex++
  $title = "[$($script:StepIndex)/$($script:StepTotal)] $label"
  Write-Host $title
  try { . $body } catch { Write-Host "ERROR en el paso '$title': $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}

# La función Aws tiene el mismo nombre que el comando aws (PowerShell no distingue mayúsculas): se invoca el ejecutable por ruta para evitar la recursión.
# Windows PowerShell 5.1 (y PS 7 en modo Legacy) elimina las comillas dobles al pasar argumentos a programas nativos;
# se escapan para que el JSON inline llegue intacto a aws.exe.
function NativeArgs([object[]]$a) {
  $legacy = ($PSVersionTable.PSVersion.Major -lt 7) -or ((Get-Variable PSNativeCommandArgumentPassing -ValueOnly -ErrorAction SilentlyContinue) -eq 'Legacy')
  if (-not $legacy) { return $a }
  $a | ForEach-Object { if ($_ -is [string] -and $_.Contains('"')) { $_.Replace('"', '\"') } else { $_ } }
}
$script:AwsExe = (Get-Command aws -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
function Aws {
  $ErrorActionPreference = 'Continue'
  $o = & $script:AwsExe @(NativeArgs $args) 2>&1
  if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') falló: $(($o | Out-String).Trim())" }
  ($o | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
}
function AwsTry { $ErrorActionPreference = 'Continue'; $o = & $script:AwsExe @(NativeArgs $args) 2>$null; if ($LASTEXITCODE -eq 0) { if ($o) { $o } else { ' ' } } else { $null } }

# ---------- Funciones puras (sin llamadas a AWS; se pueden probar con dot-sourcing)

# Única función que decide la clase de Cache-Control de un archivo del Build_Output.
function Get-CacheControl([string]$RelativePath) {
  $name = ($RelativePath -replace '\\', '/').TrimStart('/')
  # S3 distingue mayúsculas y minúsculas: solo coincidencia exacta (-ccontains).
  if ($script:EntryFiles -ccontains $name) { return $script:NoCacheControl }
  # Páginas legales estáticas (editables): sin caché de navegador.
  if ($name -clike 'legal/*.html') { return $script:NoCacheControl }
  return $script:ImmutableCacheControl
}

# $true si el prefijo cumple ^[a-z0-9][a-z0-9-]*$ (sensible a mayúsculas).
function Test-Prefix([string]$Value) { return $Value -cmatch '^[a-z0-9][a-z0-9-]*$' }

# $true si la estrategia es 'path', 'hash' o vacía (vacía = 'path' por defecto).
function Test-UrlStrategy([string]$Value) { return (@('', 'path', 'hash') -ccontains [string]$Value) }

function Resolve-UrlStrategy([string]$Value) { if ([string]$Value -eq '') { return 'path' } return $Value }

# Nombre del bucket: el indicado, o <prefijo>-web-<cuenta> si está vacío.
function Get-BucketName([string]$Prefix, [string]$Account, [string]$Override) {
  if (([string]$Override).Trim()) { return $Override.Trim() }
  return "$Prefix-web-$Account"
}

# Valor por defecto leído de .outputs.json (hashtable o PSCustomObject); $null si falta o está vacío.
function Get-OutputsDefault($Outputs, [string]$Key) {
  if ($null -eq $Outputs) { return $null }
  $val = $null
  if ($Outputs -is [System.Collections.IDictionary]) {
    if ($Outputs.Contains($Key)) { $val = $Outputs[$Key] }
  } elseif ($Outputs.PSObject.Properties[$Key]) {
    $val = $Outputs.PSObject.Properties[$Key].Value
  }
  if (([string]$val).Trim()) { return [string]$val }
  return $null
}

# Arreglo de --dart-define para flutter build web; omite cada valor de mosaico (clave, URLs, atribución) si está vacío.
function Get-DartDefines([string]$ApiBaseUrl, [string]$CognitoPoolId, [string]$CognitoClientId, [string]$AwsRegion, [string]$UrlStrategy, [string]$TileApiKey, [string]$TileUrlLight = '', [string]$TileUrlDark = '', [string]$TileAttribution = '') {
  $defines = @(
    "--dart-define=API_BASE_URL=$ApiBaseUrl"
    "--dart-define=COGNITO_POOL_ID=$CognitoPoolId"
    "--dart-define=COGNITO_CLIENT_ID=$CognitoClientId"
    "--dart-define=AWS_REGION=$AwsRegion"
    "--dart-define=URL_STRATEGY=$UrlStrategy"
  )
  if (([string]$TileApiKey).Length -gt 0) { $defines += "--dart-define=TILE_API_KEY=$TileApiKey" }
  if (([string]$TileUrlLight).Length -gt 0) { $defines += "--dart-define=TILE_URL_LIGHT=$TileUrlLight" }
  if (([string]$TileUrlDark).Length -gt 0) { $defines += "--dart-define=TILE_URL_DARK=$TileUrlDark" }
  if (([string]$TileAttribution).Length -gt 0) { $defines += "--dart-define=TILE_ATTRIBUTION=$TileAttribution" }
  return $defines
}

# Valor de mosaico: parámetro > variable de entorno > config.ps1; un valor en blanco cuenta como vacío.
# Si el parámetro es un SecureString no vacío se devuelve tal cual (nunca se convierte a texto aquí).
function Resolve-TileValue($Param, [string]$EnvName, $ConfigValue) {
  if ($Param -is [System.Security.SecureString]) { if ($Param.Length -gt 0) { return $Param } }
  elseif (([string]$Param).Trim()) { return ([string]$Param).Trim() }
  $envValue = [string][Environment]::GetEnvironmentVariable($EnvName)
  if ($envValue.Trim()) { return $envValue.Trim() }
  if (([string]$ConfigValue).Trim()) { return ([string]$ConfigValue).Trim() }
  return ''
}

# Reemplaza el marcador {apikey} (o <apikey>) de una URL de mosaicos por la clave resuelta en ejecución.
# Solo en memoria: no escribe ni imprime nada. Sin marcador la URL no cambia. Con marcador y sin clave devuelve ''
# (el mapa usa los mosaicos CARTO de respaldo en lugar de una URL con el marcador sin resolver).
function Expand-TileUrlApiKey([string]$Url, [string]$Key) {
  if (([string]$Url) -notmatch '(?i)\{apikey\}|<apikey>') { return $Url }
  if (-not ([string]$Key).Trim()) { return '' }
  $plain = $Key.Trim()
  return [regex]::Replace($Url, '(?i)\{apikey\}|<apikey>', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $plain })
}

# Nombres (nunca valores) de los ajustes de mosaicos que están vacíos.
function Get-MissingTileSettings([string]$TileApiKey, [string]$TileUrlLight, [string]$TileUrlDark, [string]$TileAttribution) {
  $missing = @()
  if (-not ([string]$TileApiKey).Trim()) { $missing += 'TILE_API_KEY' }
  if (-not ([string]$TileUrlLight).Trim()) { $missing += 'TILE_URL_LIGHT' }
  if (-not ([string]$TileUrlDark).Trim()) { $missing += 'TILE_URL_DARK' }
  if (-not ([string]$TileAttribution).Trim()) { $missing += 'TILE_ATTRIBUTION' }
  return ,$missing
}

# $true si la sesión admite preguntas por consola (mismo criterio que install\deploy.ps1).
function Test-InteractiveSession { return ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) }

# Resuelve un valor: argumento > consola (con $Default propuesto) > $Default en sesiones no interactivas.
# -Secure devuelve un SecureString (entrada oculta). -Optional permite un valor vacío.
# Sin valor en sesión no interactiva y sin $Default, termina con un error que nombra el parámetro (1.9).
function Resolve-Param($Value, [string]$Name, [string]$PromptText, [string]$Default, [switch]$Secure, [switch]$Optional) {
  if ($Value -is [System.Security.SecureString]) { return $Value }
  if (([string]$Value).Trim()) { return ([string]$Value).Trim() }   # argumento: sin preguntar (1.2)
  if (Test-InteractiveSession) {
    if ($Secure) { return (Read-Host -Prompt $PromptText -AsSecureString) }
    $suffix = if ($Default) { " [$Default]" } else { '' }
    $answer = ([string](Read-Host -Prompt "$PromptText$suffix")).Trim()
    if ($answer) { return $answer }
    return [string]$Default
  }
  if ($Secure) { return (New-Object System.Security.SecureString) }
  if ($Default) { return $Default }
  if ($Optional) { return '' }
  Fail "Falta el parámetro obligatorio -$Name y la sesión no es interactiva."
}

# Lee Region, Profile y Prefix de config.ps1 (solo lectura) en un ámbito aislado; no altera las variables del script.
function Read-ConfigDefaults([string]$Path) {
  $result = @{ Region = ''; Profile = ''; Prefix = ''; CorsOrigin = ''; PortalUrl = ''; TileUrlLight = ''; TileUrlDark = ''; TileAttribution = '' }
  if (-not (Test-Path -LiteralPath $Path)) { return $result }
  & {
    param($cfgPath)
    # Evita heredar los parámetros del script con el mismo nombre si config.ps1 no los define.
    # La clave de teselas (secreto) no se lee del archivo: parámetro, TILE_API_KEY o solicitud oculta.
    $TileUrlLight = $null; $TileUrlDark = $null; $TileAttribution = $null
    . $cfgPath
    foreach ($n in 'TileUrlLight', 'TileUrlDark', 'TileAttribution') {
      $v = Get-Variable -Name $n -ValueOnly -ErrorAction SilentlyContinue
      if ($null -ne $v) { $result[$n] = [string]$v }
    }
    $result.Region = [string]$Region
    $result.Profile = [string]$Profile
    $result.Prefix = [string]$Prefix
    $result.CorsOrigin = [string]$CorsOrigin
    $result.PortalUrl = [string]$PortalUrl
  } $Path
  return $result
}

# Lee .outputs.json; $null si no existe o es inválido (con advertencia en este último caso).
function Read-OutputsFile([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  try { return (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -ErrorAction Stop) }
  catch { Write-Warning "No se pudo leer $Path (JSON no válido); se solicitarán los valores por consola."; return $null }
}

# Con dot-sourcing (por ejemplo desde Pester) solo se cargan las funciones.
if ($MyInvocation.InvocationName -ne '.') {
  # ---------- Paso previo: resolver parámetros (antes de cualquier llamada a AWS)
  $cfg = Read-ConfigDefaults $ConfigPath
  $outputs = Read-OutputsFile $OutputsPath

  $Region = Resolve-Param $Region 'Region' 'Región de AWS' $cfg.Region
  $Profile = Resolve-Param $Profile 'Profile' 'Perfil de AWS CLI (vacío = predeterminado)' $cfg.Profile -Optional
  $Prefix = Resolve-Param $Prefix 'Prefix' 'Prefijo de recursos' $cfg.Prefix
  $BucketName = Resolve-Param $BucketName 'BucketName' 'Nombre del bucket web (vacío = <prefijo>-web-<cuenta>)' '' -Optional
  $ApiBaseUrl = Resolve-Param $ApiBaseUrl 'ApiBaseUrl' 'API_BASE_URL' (Get-OutputsDefault $outputs 'apiUrl')
  $CognitoPoolId = Resolve-Param $CognitoPoolId 'CognitoPoolId' 'COGNITO_POOL_ID' (Get-OutputsDefault $outputs 'userPoolId')
  $CognitoClientId = Resolve-Param $CognitoClientId 'CognitoClientId' 'COGNITO_CLIENT_ID' (Get-OutputsDefault $outputs 'appClientId')
  $UrlStrategy = Resolve-Param $UrlStrategy 'UrlStrategy' 'Estrategia de URL (path|hash)' 'path'
  # Clave: parámetro > $env:TILE_API_KEY > prompt oculto (solo en sesión interactiva). Nunca desde config.ps1.
  $TileApiKeyResolved = Resolve-TileValue $TileApiKey 'TILE_API_KEY' ''
  $TileApiKeySecure = Resolve-Param $TileApiKeyResolved 'TileApiKey' 'Tile_Api_Key (opcional, entrada oculta)' '' -Secure
  $TileUrlLight = Resolve-TileValue $TileUrlLight 'TILE_URL_LIGHT' $cfg.TileUrlLight
  $TileUrlDark = Resolve-TileValue $TileUrlDark 'TILE_URL_DARK' $cfg.TileUrlDark
  $TileAttribution = Resolve-TileValue $TileAttribution 'TILE_ATTRIBUTION' $cfg.TileAttribution

  # ---------- Validación (sin llamadas a AWS)
  if (-not ([string]$Region).Trim()) { Fail 'La región es obligatoria.' }
  if (-not ([string]$Prefix).Trim()) { Fail 'El prefijo es obligatorio (indíquelo con -Prefix o defínalo en install\config.ps1).' }
  if (-not (Test-Prefix $Prefix)) { Fail "Prefijo no válido '$Prefix': debe cumplir ^[a-z0-9][a-z0-9-]*$." }
  if (-not (Test-UrlStrategy $UrlStrategy)) { Fail "UrlStrategy no válida '$UrlStrategy': use 'path' o 'hash'." }
  $UrlStrategy = Resolve-UrlStrategy $UrlStrategy
  if (-not ([string]$ApiBaseUrl).Trim()) { Fail 'API_BASE_URL no puede estar vacío.' }
  if (-not ([string]$CognitoPoolId).Trim()) { Fail 'COGNITO_POOL_ID no puede estar vacío.' }
  if (-not ([string]$CognitoClientId).Trim()) { Fail 'COGNITO_CLIENT_ID no puede estar vacío.' }

  # Tile_Api_Key como texto solo para --dart-define; nunca se imprime.
  $TileApiKeyPlain = ''
  if ($TileApiKeySecure -is [string]) { $TileApiKeyPlain = $TileApiKeySecure }
  elseif ($TileApiKeySecure -is [System.Security.SecureString] -and $TileApiKeySecure.Length -gt 0) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($TileApiKeySecure)
    try { $TileApiKeyPlain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }

  # Marcador {apikey} en las URL de teselas: se compone en memoria con la clave resuelta; nunca se imprime.
  $TileUrlLight = Expand-TileUrlApiKey $TileUrlLight $TileApiKeyPlain
  $TileUrlDark = Expand-TileUrlApiKey $TileUrlDark $TileApiKeyPlain

  # ---------- Verificaciones previas y cuenta de AWS
  Step 'Verificando requisitos y cuenta de AWS' {
    if (-not $script:AwsExe) { Fail 'No se encontró el comando aws (instale AWS CLI v2 y verifique su PATH).' }
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Fail 'No se encontró el comando flutter (instale el Flutter SDK y verifique su PATH).' }
    $pubspec = Join-Path $FlutterDir 'pubspec.yaml'
    if (-not (Test-Path -LiteralPath $pubspec)) { Fail "No se encontró $pubspec (se esperaba el proyecto Flutter en flutter_client)." }

    $env:AWS_DEFAULT_REGION = $Region
    if ($Profile) { $env:AWS_PROFILE = $Profile }

    try { $script:AccountId = (Aws sts get-caller-identity --query Account --output text).Trim() }
    catch { Fail "No se pudo obtener la identidad de AWS (revise sus credenciales): $($_.Exception.Message)" }
    if (-not $script:AccountId) { Fail 'AWS no devolvió el id de la cuenta.' }

    $script:BucketName = Get-BucketName $Prefix $script:AccountId $BucketName
    Write-Host "  Cuenta: $($script:AccountId)  Región: $Region  Bucket: $($script:BucketName)"
  }

  # ---------- Compilación de Flutter web
  Step 'Compilando Flutter web (release)' {
    $defines = Get-DartDefines $ApiBaseUrl $CognitoPoolId $CognitoClientId $Region $UrlStrategy $TileApiKeyPlain $TileUrlLight $TileUrlDark $TileAttribution
    foreach ($name in (Get-MissingTileSettings $TileApiKeyPlain $TileUrlLight $TileUrlDark $TileAttribution)) {
      Write-Host "  ADVERTENCIA: falta $name; el mapa usará los mosaicos CARTO de respaldo." -ForegroundColor Yellow
    }
    Write-Host "  flutter build web --release (API_BASE_URL=$ApiBaseUrl, URL_STRATEGY=$UrlStrategy)"   # nunca se imprime TILE_API_KEY
    Push-Location $FlutterDir
    try {
      & flutter build web --release @defines
      $buildExit = $LASTEXITCODE
    }
    finally { Pop-Location }
    if ($buildExit -ne 0) {
      Write-Host "ERROR: flutter build web falló (código $buildExit); no se sube nada." -ForegroundColor Red
      exit $buildExit
    }
    $script:BuildDir = Join-Path $FlutterDir 'build\web'
    if (-not (Test-Path -LiteralPath (Join-Path $script:BuildDir 'index.html'))) {
      Fail "La compilación terminó pero no existe $(Join-Path $script:BuildDir 'index.html')."
    }
  }
  # ---------- Web_Bucket privado (idempotente)
  Step 'Preparando el bucket S3 privado' {
    $bucket = $script:BucketName
    if ($null -eq (AwsTry s3api head-bucket --bucket $bucket)) {
      Write-Host "  Creando bucket $bucket"
      if ($Region -eq 'us-east-1') {
        Aws s3api create-bucket --bucket $bucket | Out-Null
      } else {
        Aws s3api create-bucket --bucket $bucket --create-bucket-configuration "LocationConstraint=$Region" | Out-Null
      }
    } else {
      Write-Host "  El bucket $bucket ya existe"
    }
    # Se reaplican en cada ejecución (9.1, 9.3).
    Aws s3api put-public-access-block --bucket $bucket --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true' | Out-Null
    Aws s3api put-bucket-encryption --bucket $bucket --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' | Out-Null
  }
  # ---------- Distribución CloudFront + OAC (idempotente)
  Step 'Preparando la distribución de CloudFront y el OAC' {
    $bucket = $script:BucketName
    $comment = "belen-star-web:$bucket"

    # Búsqueda por Comment (7.8); Items es null si la cuenta no tiene distribuciones.
    $listJson = Aws cloudfront list-distributions --output json
    $found = $null
    if ($listJson -and $listJson.Trim() -and $listJson.Trim() -ne 'null') {
      $list = $listJson | ConvertFrom-Json
      if ($list.DistributionList -and $list.DistributionList.Items) {
        $found = @($list.DistributionList.Items | Where-Object { $_.Comment -ceq $comment }) | Select-Object -First 1
      }
    }

    if ($found) {
      Write-Host "  Reutilizando la distribución $($found.Id)"
      $dist = $found
    } else {
      # OAC: se reutiliza uno con el mismo nombre si quedó de una ejecución fallida (9.5).
      $oacName = "belen-star-web-$bucket"
      if ($oacName.Length -gt 64) { $oacName = $oacName.Substring(0, 64) }
      $oacId = (Aws cloudfront list-origin-access-controls --query "OriginAccessControlList.Items[?Name==``$oacName``].Id | [0]" --output text).Trim()
      if (-not $oacId -or $oacId -eq 'None') {
        Write-Host "  Creando OAC $oacName"
        $oacCfg = "Name=$oacName,Description=OAC para $bucket,SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3"
        $oacId = (Aws cloudfront create-origin-access-control --origin-access-control-config $oacCfg --query 'OriginAccessControl.Id' --output text).Trim()
      } else {
        Write-Host "  Reutilizando el OAC $oacName"
      }

      $originId = "s3-$bucket"
      $config = [ordered]@{
        CallerReference      = "belen-star-web-$bucket-$([guid]::NewGuid().ToString('N'))"
        Comment              = $comment
        Enabled              = $true
        DefaultRootObject    = 'index.html'
        Aliases              = [ordered]@{ Quantity = 0 }
        Origins              = [ordered]@{
          Quantity = 1
          Items    = @([ordered]@{
              Id                    = $originId
              DomainName            = "$bucket.s3.$Region.amazonaws.com"
              OriginAccessControlId = $oacId
              S3OriginConfig        = [ordered]@{ OriginAccessIdentity = '' }
            })
        }
        DefaultCacheBehavior = [ordered]@{
          TargetOriginId       = $originId
          ViewerProtocolPolicy = 'redirect-to-https'
          Compress             = $true
          AllowedMethods       = [ordered]@{
            Quantity      = 2
            Items         = @('GET', 'HEAD')
            CachedMethods = [ordered]@{ Quantity = 2; Items = @('GET', 'HEAD') }
          }
          CachePolicyId        = '658327ea-f89d-4fab-a63d-7e88639e58f6'   # Managed-CachingOptimized
        }
        CustomErrorResponses = [ordered]@{
          Quantity = 2
          Items    = @(
            [ordered]@{ ErrorCode = 403; ResponsePagePath = '/index.html'; ResponseCode = '200'; ErrorCachingMinTTL = 0 }
            [ordered]@{ ErrorCode = 404; ResponsePagePath = '/index.html'; ResponseCode = '200'; ErrorCachingMinTTL = 0 }
          )
        }
        ViewerCertificate    = [ordered]@{ CloudFrontDefaultCertificate = $true }
      }
      $json = $config | ConvertTo-Json -Depth 10
      $tmp = Join-Path ([IO.Path]::GetTempPath()) "belen-star-cf-$([guid]::NewGuid().ToString('N')).json"
      try {
        [IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding($false)))   # sin BOM
        Write-Host "  Creando distribución de CloudFront"
        $created = Aws cloudfront create-distribution --distribution-config "file://$tmp" --output json | ConvertFrom-Json
      }
      finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
      $dist = $created.Distribution
    }

    $script:DistributionId = [string]$dist.Id
    $script:DistributionArn = if ($dist.ARN) { [string]$dist.ARN } else { [string]$dist.Arn }
    $script:DistributionDomain = [string]$dist.DomainName
    if (-not $script:DistributionId -or -not $script:DistributionArn -or -not $script:DistributionDomain) {
      throw 'No se pudieron obtener el id, el ARN o el dominio de la distribución.'
    }

    if (-not $found) {
      Write-Host '  Esperando a que la distribución se despliegue (puede tardar varios minutos)...'
      Aws cloudfront wait distribution-deployed --id $script:DistributionId | Out-Null
    }
    Write-Host "  Distribución: $($script:DistributionId)  Dominio: $($script:DistributionDomain)"
  }
  # ---------- Política del bucket (se aplica en cada ejecución; 6.4, 9.3)
  Step 'Aplicando la política del bucket (acceso solo desde CloudFront)' {
    $bucket = $script:BucketName
    $policy = [ordered]@{
      Version   = '2012-10-17'
      Statement = @([ordered]@{
          Sid       = 'AllowCloudFrontServicePrincipalReadOnly'
          Effect    = 'Allow'
          Principal = [ordered]@{ Service = 'cloudfront.amazonaws.com' }
          Action    = 's3:GetObject'
          Resource  = "arn:aws:s3:::$bucket/*"
          Condition = [ordered]@{ StringEquals = [ordered]@{ 'AWS:SourceArn' = $script:DistributionArn } }
        })
    }
    $json = $policy | ConvertTo-Json -Depth 10
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "belen-star-policy-$([guid]::NewGuid().ToString('N')).json"
    try {
      [IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding($false)))   # sin BOM
      Aws s3api put-bucket-policy --bucket $bucket --policy "file://$tmp" | Out-Null
    }
    finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
  }
  # ---------- Subida de archivos (8.1-8.4)
  Step 'Sincronizando el Build_Output con S3' {
    $dest = "s3://$($script:BucketName)"
    $syncArgs = @('s3', 'sync', $script:BuildDir, $dest, '--delete', '--cache-control', (Get-CacheControl 'main.dart.js'))
    foreach ($f in $EntryFiles) { $syncArgs += @('--exclude', $f) }
    $syncArgs += @('--exclude', 'legal/*')
    Write-Host "  Sincronizando $($script:BuildDir) -> $dest (excepto archivos de entrada y legal/)"
    Aws @syncArgs | Out-Null

    # Páginas legales: sincronización propia con --delete y sin caché.
    $legalDir = Join-Path $script:BuildDir 'legal'
    if (Test-Path -LiteralPath $legalDir) {
      Write-Host "  Sincronizando legal/ (sin caché)"
      Aws s3 sync $legalDir "$dest/legal" --delete --cache-control (Get-CacheControl 'legal/x.html') | Out-Null
    }

    foreach ($f in $EntryFiles) {
      $path = Join-Path $script:BuildDir $f
      if (-not (Test-Path -LiteralPath $path)) {
        if ($f -eq 'index.html') { throw "No existe $path." }
        continue
      }
      Write-Host "  Subiendo $f (sin caché)"
      Aws s3 cp $path "$dest/$f" --cache-control (Get-CacheControl $f) | Out-Null
    }
  }
  # ---------- Invalidación de CloudFront (8.5; en cada ejecución)
  Step 'Invalidando la caché de CloudFront' {
    $inv = Aws cloudfront create-invalidation --distribution-id $script:DistributionId --paths '/*' --query 'Invalidation.Id' --output text
    Write-Host "  Invalidación creada: $($inv.Trim())"
  }
  # ---------- Resultado y recordatorio de configuración (11.1-11.5)
  Step 'Resultado del despliegue' {
    $url = "https://$($script:DistributionDomain)"
    Write-Host "  Distribution_URL: $url"
    # CorsOrigin y PortalUrl se leyeron de config.ps1 (solo lectura) en $cfg.
    foreach ($pair in @(@('CorsOrigin', $cfg.CorsOrigin), @('PortalUrl', $cfg.PortalUrl))) {
      if ($pair[1] -ne $url) {
        Write-Host "  ADVERTENCIA: install\config.ps1 tiene $($pair[0])='$($pair[1])', distinto de la URL publicada ($url)." -ForegroundColor Yellow
      }
    }
    Write-Host "  Establezca `$CorsOrigin y `$PortalUrl en install\config.ps1 a $url y vuelva a ejecutar install\deploy.ps1."
  }
}
