# Carga database\seed\site-content.json en la tabla <prefijo>-site-content (PutItem; idempotente).
# Uso: .\install\seed-site-content.ps1            (usa Region/Prefix/Profile de install\config.ps1)
#      .\install\seed-site-content.ps1 -SeedFile otra.json
# Valida todos los elementos antes de escribir; si alguno es inválido, indica cuál y sale con código 1 sin escribir nada.
param([string]$SeedFile)
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
if (-not $SeedFile) { $SeedFile = "$Root\database\seed\site-content.json" }
function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

if (-not (Test-Path "$PSScriptRoot\config.ps1")) { Fail 'Falta install\config.ps1.' }
. "$PSScriptRoot\config.ps1"
if ($Prefix -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail 'Prefix inválido: use minúsculas, números y guiones.' }
if (-not (Test-Path $SeedFile)) { Fail "No existe el archivo semilla: $SeedFile" }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail 'Node.js no está instalado.' }

$Tmp = Join-Path ([IO.Path]::GetTempPath()) "seed-site-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $Tmp | Out-Null
try {
  # 1. Validación local (sin llamadas a AWS)
  $itemsFile = Join-Path $Tmp 'items.json'
  & node "$PSScriptRoot\lib\seed-site-content.js" $SeedFile $itemsFile
  if ($LASTEXITCODE -ne 0) { Fail 'La semilla no es válida; no se escribió nada.' }
  # El ForEach-Object aplana el arreglo: PowerShell 5.1 lo devuelve como un solo objeto.
  $items = @((Get-Content $itemsFile -Raw -Encoding UTF8 | ConvertFrom-Json) | ForEach-Object { $_ })

  # 2. Escritura
  $env:AWS_DEFAULT_REGION = $Region; if ($Profile) { $env:AWS_PROFILE = $Profile }
  # Ruta del ejecutable: deploy.ps1 define una funcion Aws que sombrea al comando aws en los scripts hijos.
  $AwsExe = (Get-Command aws -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
  $table = "$Prefix-site-content"
  Write-Host "Cargando $($items.Count) elementos en $table ($Region)..."
  $n = 0
  foreach ($e in $items) {
    $f = Join-Path $Tmp "item-$n.json"
    [IO.File]::WriteAllText($f, ($e.item | ConvertTo-Json -Depth 20 -Compress), (New-Object Text.UTF8Encoding($false)))
    $ErrorActionPreference = 'Continue'
    $out = & $AwsExe dynamodb put-item --table-name $table --item "file://$($f -replace '\\', '/')" 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) { Fail "no se pudo escribir '$($e.label)': $(($out | Out-String).Trim())" }
    $n++
  }
  Write-Host "Listo: $n elementos escritos."
} finally {
  Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
}
