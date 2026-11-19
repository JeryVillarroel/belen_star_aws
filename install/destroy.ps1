# Elimina todos los recursos creados por deploy.ps1. DESTRUCTIVO: borra tablas (datos) y el bucket (multimedia).
# Uso: .\install\destroy.ps1
# Pide escribir un valor de confirmación; cualquier otra entrada cancela sin borrar nada (código de salida 1).
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent

function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

if (-not (Test-Path "$PSScriptRoot\config.ps1")) { Fail 'Falta install\config.ps1.' }
. "$PSScriptRoot\config.ps1"
if (-not ([string]$Region).Trim() -or -not ([string]$Prefix).Trim()) { Fail 'Region y Prefix son obligatorios en install\config.ps1.' }
if ($Prefix -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail 'Prefix inválido: use minúsculas, números y guiones.' }
if (-not (Get-Command aws -ErrorAction SilentlyContinue)) { Fail 'No se encontró AWS CLI (aws).' }

# ---------- Confirmación (antes de cualquier llamada a AWS)
$Expected = "destruir-$Prefix"
Write-Host "Esto eliminará TODOS los recursos del prefijo '$Prefix' en la región $Region (tablas, multimedia, Lambdas, Cognito, API)." -ForegroundColor Yellow
$answer = Read-Host "Para continuar escriba exactamente: $Expected"
if ($null -eq $answer -or $answer.Trim() -cne $Expected) {
  Write-Host 'Eliminación cancelada: no se borró ningún recurso.'
  exit 1
}

# ---------- Utilidades
# Falla (y detiene el script) ante cualquier error del CLI, salvo "no existe" (recurso ya eliminado).
$NotFound = 'ResourceNotFoundException|NoSuchEntity|NotFoundException|NoSuchBucket|NoSuchKey|InvalidParameterException.*not found|does not exist|Not Found|404'
function Aws {
  $ErrorActionPreference = 'Continue'
  $o = & aws @args 2>&1
  if ($LASTEXITCODE -ne 0) {
    $msg = ($o | Out-String).Trim()
    throw "aws $($args -join ' ') falló: $msg"
  }
  ($o | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
}
function AwsDelete {
  # Igual que Aws, pero un recurso inexistente cuenta como ya eliminado.
  try { Aws @args | Out-Null; $true }
  catch { if ($_.Exception.Message -match $NotFound) { Write-Host '  (ya no existe)'; $false } else { throw } }
}
function Step($label, [scriptblock]$body) {
  Write-Host $label
  try { . $body } catch { Write-Host "ERROR en el paso '$label': $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}

$env:AWS_DEFAULT_REGION = $Region; if ($Profile) { $env:AWS_PROFILE = $Profile }

$OutFile = "$PSScriptRoot\.outputs.json"
$o = $null
if (Test-Path $OutFile) { $o = Get-Content $OutFile -Raw | ConvertFrom-Json }

$functions = 'users', 'admin', 'auth_trigger', 'cases', 'sightings', 'poster', 'publisher', 'notifier', 'report', 'jasper_renderer'
$fnName = @{}; foreach ($f in $functions) { $fnName[$f] = "$Prefix-$($f -replace '_','-')" }
$Collection = "$Prefix-faces"
$TableFiles = 'cases', 'history', 'sightings', 'users', 'verifications', 'activity', 'phone-claims'

$Account = $null; $Bucket = $null
Step '[1/8] Cuenta de AWS' {
  $script:Account = (Aws sts get-caller-identity --query Account --output text).Trim()
  $script:Bucket = if ($o -and $o.bucket) { [string]$o.bucket } else { "$Prefix-media-$($script:Account)" }
  Write-Host "  Cuenta $($script:Account), región $Region, prefijo $Prefix"
}
$Account = $script:Account; $Bucket = $script:Bucket

# ---------- 2. API Gateway
Step '[2/8] API Gateway' {
  if ($o -and $o.apiId) { AwsDelete apigateway delete-rest-api --rest-api-id $o.apiId | Out-Null }
  else { Write-Host '  sin apiId en .outputs.json' }
}

# ---------- 3. Cognito (al borrar el pool desaparecen grupos, cliente y la vinculación de triggers)
Step '[3/8] Cognito' {
  $poolId = if ($o -and $o.userPoolId) { [string]$o.userPoolId } else { $null }
  if (-not $poolId) {
    $found = (Aws cognito-idp list-user-pools --max-results 60 --query "UserPools[?Name=='$Prefix-users'].Id | [0]" --output text).Trim()
    if ($found -and $found -ne 'None') { $poolId = $found }
  }
  if ($poolId) { AwsDelete cognito-idp delete-user-pool --user-pool-id $poolId | Out-Null }
  else { Write-Host '  pool no encontrado' }
}

# ---------- 4. Lambdas
Step '[4/8] Lambdas (10)' {
  foreach ($f in $functions) {
    Write-Host "  $($fnName[$f])"
    AwsDelete lambda delete-function --function-name $fnName[$f] | Out-Null
  }
}

# ---------- 5. DynamoDB
Step '[5/8] DynamoDB (7 tablas)' {
  foreach ($t in $TableFiles) {
    Write-Host "  $Prefix-$t"
    AwsDelete dynamodb delete-table --table-name "$Prefix-$t" | Out-Null
  }
}

# ---------- 6. S3
Step '[6/8] S3' {
  $exists = $true
  try { Aws s3api head-bucket --bucket $Bucket | Out-Null } catch { $exists = $false }
  if ($exists) { Aws s3 rb "s3://$Bucket" --force | Out-Null; Write-Host "  bucket eliminado: $Bucket" }
  else { Write-Host "  bucket inexistente: $Bucket" }
}

# ---------- 7. Rekognition
Step '[7/8] Rekognition' {
  AwsDelete rekognition delete-collection --collection-id $Collection | Out-Null
}

# ---------- 8. IAM: un rol por Lambda
Step '[8/8] IAM (8 roles)' {
  foreach ($f in $functions) {
    $role = "$($fnName[$f])-role"
    Write-Host "  $role"
    AwsDelete iam delete-role-policy --role-name $role --policy-name "$Prefix-inline" | Out-Null
    AwsDelete iam detach-role-policy --role-name $role --policy-arn 'arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole' | Out-Null
    AwsDelete iam delete-role --role-name $role | Out-Null
  }
}

Remove-Item $OutFile -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force "$Root\aux_files\build" -ErrorAction SilentlyContinue
Write-Host 'Recursos eliminados.'
