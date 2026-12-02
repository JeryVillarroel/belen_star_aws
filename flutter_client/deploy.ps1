# Compila el cliente Flutter web, lo sincroniza a S3 y invalida CloudFront.
# Requisitos: Flutter SDK y AWS CLI v2 configurado.
# Uso: .\flutter_client\deploy.ps1 -BucketName <bucket> -DistributionId <id> -Region <region>
#      o complete flutter_client\deploy.config.ps1 (copia de deploy.config.example.ps1).
# Los parámetros tienen prioridad sobre el archivo de configuración.
#
# Mapa de seguimiento (mosaicos Thunderforest): los valores se leen SOLO de variables de entorno.
# Ejemplo:
#   URL_STRATEGY (define del build): se indica con -UrlStrategy path|hash (o en deploy.config.ps1), no por entorno.
#   $env:TILE_API_KEY     = '<TU_CLAVE>' # marcador: nunca escriba una clave real en este archivo
#   $env:TILE_URL_LIGHT   = 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey=<TU_CLAVE>'
#   $env:TILE_URL_DARK    = 'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey=<TU_CLAVE>'
#   $env:TILE_ATTRIBUTION = '© Thunderforest, © OpenStreetMap contributors'
#   .\flutter_client\deploy.ps1 -BucketName <bucket> -DistributionId <id> -Region <region>
# Notas: use comillas SIMPLES en las URL (llevan {z}/{x}/{y} literales, '?' y '='). Un valor vacío se omite
# y el mapa usa los mosaicos CARTO de respaldo; el script avisa con el nombre del ajuste faltante, nunca con su valor.
param(
  [string]$BucketName,
  [string]$DistributionId,
  [string]$Region,
  [string]$BaseHref,
  [ValidateSet('path', 'hash', '')]
  [string]$UrlStrategy
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ImmutableCacheControl = 'public, max-age=31536000, immutable'
$NoCacheControl = 'no-cache, no-store, must-revalidate'
$EntryFiles = @('index.html', 'flutter_service_worker.js', 'flutter_bootstrap.js', 'version.json', 'manifest.json')

# Única función que decide la clase de Cache-Control de un archivo del Build_Output.
function Get-CacheControl([string]$RelativePath) {
  $name = ($RelativePath -replace '\\', '/').TrimStart('/')
  # S3 distingue mayúsculas y minúsculas: solo coincidencia exacta (-ccontains).
  if ($script:EntryFiles -ccontains $name) { return $script:NoCacheControl }
  return $script:ImmutableCacheControl
}

function Get-ContentType([string]$FileName) {
  switch ([IO.Path]::GetExtension($FileName).ToLowerInvariant()) {
    '.html' { 'text/html; charset=utf-8' }
    '.js'   { 'application/javascript; charset=utf-8' }
    '.json' { 'application/json; charset=utf-8' }
    default { 'application/octet-stream' }
  }
}

# Ejecuta un paso: imprime su nombre, revisa $LASTEXITCODE y termina con código distinto de cero si falla.
function Invoke-Step([string]$Name, [scriptblock]$Action) {
  Write-Host "==> $Name" -ForegroundColor Cyan
  $global:LASTEXITCODE = 0
  try { $script:StepOutput = & $Action }
  catch {
    Write-Host "ERROR en el paso '$Name': $($_.Exception.Message)" -ForegroundColor Red
    exit 1
  }
  if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR en el paso '$Name' (código de salida $LASTEXITCODE)" -ForegroundColor Red
    exit $LASTEXITCODE
  }
}

# Devuelve los --dart-define del build. TILE_API_KEY se lee solo del entorno y se omite si está vacía.
# Nunca imprimir el resultado: puede contener la clave.
function Get-BuildDefines([string]$UrlStrategy) {
  $defines = @("--dart-define=URL_STRATEGY=$UrlStrategy")
  $tileKey = [string]$env:TILE_API_KEY
  if ($tileKey.Trim()) { $defines += "--dart-define=TILE_API_KEY=$tileKey" }
  # TILE_URL_LIGHT, TILE_URL_DARK y TILE_ATTRIBUTION también se leen solo del entorno y se omiten si están vacías.
  foreach ($name in 'TILE_URL_LIGHT', 'TILE_URL_DARK', 'TILE_ATTRIBUTION') {
    $value = [string][Environment]::GetEnvironmentVariable($name)
    if ($value.Trim()) { $defines += "--dart-define=$name=$value" }
  }
  return ,$defines
}

# Devuelve los nombres (nunca los valores) de los ajustes de mosaicos del mapa que faltan o están vacíos.
function Get-MissingTileSettings {
  @('TILE_API_KEY', 'TILE_URL_LIGHT', 'TILE_URL_DARK', 'TILE_ATTRIBUTION') |
    Where-Object { -not ([string][Environment]::GetEnvironmentVariable($_)).Trim() }
}

function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

# Con dot-sourcing (por ejemplo desde Pester) solo se cargan las funciones.
if ($MyInvocation.InvocationName -ne '.') {
  $ProjectDir = $PSScriptRoot

  # Configuración: los parámetros explícitos prevalecen sobre deploy.config.ps1
  $explicit = @{}
  foreach ($k in @($PSBoundParameters.Keys)) { $explicit[$k] = $PSBoundParameters[$k] }
  $configPath = Join-Path $PSScriptRoot 'deploy.config.ps1'
  if (Test-Path -LiteralPath $configPath) { . $configPath }
  foreach ($k in $explicit.Keys) { Set-Variable -Name $k -Value $explicit[$k] }

  if (-not ([string]$BaseHref).Trim()) { $BaseHref = '/' }
  if (-not ([string]$UrlStrategy).Trim()) { $UrlStrategy = 'path' }
  $required = [ordered]@{ BucketName = $BucketName; DistributionId = $DistributionId; Region = $Region }
  $empty = @($required.Keys | Where-Object { -not ([string]$required[$_]).Trim() })
  if ($empty.Count) { Fail "Faltan valores obligatorios (parámetros o deploy.config.ps1): $($empty -join ', ')" }
  if ($UrlStrategy -notin 'path', 'hash') { Fail "UrlStrategy inválido ('$UrlStrategy'): use 'path' o 'hash'." }
  if (-not $BaseHref.StartsWith('/') -or -not $BaseHref.EndsWith('/')) { Fail "BaseHref inválido ('$BaseHref'): debe empezar y terminar con '/'." }

  Push-Location $ProjectDir
  try {
    $buildDir = Join-Path $ProjectDir 'build/web'

    $defines = Get-BuildDefines $UrlStrategy
    foreach ($missing in @(Get-MissingTileSettings)) {
      Write-Host "ADVERTENCIA: falta $missing; el mapa del build usará el valor por defecto o no tendrá mosaicos." -ForegroundColor Yellow
    }
    Invoke-Step '1/5 flutter build web --release' {
      flutter build web --release --no-web-resources-cdn --base-href $BaseHref @defines
    }

    Invoke-Step '2/5 aws s3 sync (activos con Cache-Control inmutable)' {
      $excludes = @(); foreach ($f in $EntryFiles) { $excludes += '--exclude'; $excludes += $f }
      aws s3 sync $buildDir "s3://$BucketName" --region $Region --delete @excludes --cache-control (Get-CacheControl 'main.dart.js')
    }

    Invoke-Step '3/5 subida de Entry_Files (Cache-Control no-cache)' {
      foreach ($f in $EntryFiles) {
        $path = Join-Path $buildDir $f
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "No existe $f en build/web" }
        aws s3 cp $path "s3://$BucketName/$f" --region $Region --cache-control (Get-CacheControl $f) --content-type (Get-ContentType $f)
        if ($LASTEXITCODE -ne 0) { return }
      }
    }

    Invoke-Step '4/5 aws cloudfront create-invalidation' {
      $paths = @($EntryFiles | ForEach-Object { "/$_" })
      aws cloudfront create-invalidation --distribution-id $DistributionId --paths @paths | Out-Null
    }

    Invoke-Step '5/5 consulta del dominio de CloudFront' {
      aws cloudfront get-distribution --id $DistributionId --query 'Distribution.DomainName' --output text
    }
    $domain = ([string]($StepOutput -join '')).Trim()
    if (-not $domain -or $domain -eq 'None') { Fail 'No se pudo obtener el dominio de la distribución de CloudFront.' }
    Write-Host ''
    Write-Host "Despliegue completado. CloudFront_Origin: https://$domain" -ForegroundColor Green
  }
  finally { Pop-Location }
}
