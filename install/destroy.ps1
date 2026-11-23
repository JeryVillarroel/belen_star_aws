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
$NotFound = 'ResourceNotFoundException|NonExistentQueue|QueueDoesNotExist|NoSuchEntity|NotFoundException|NoSuchBucket|NoSuchKey|InvalidParameterException.*not found|does not exist|Not Found|404'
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

# ---------- Sincronización Oracle (Req. 9.10): se elimina siempre, exista o no; lo inexistente se tolera.
# NO toca Oracle_DB (esquema BELENSTAR, usuarios ni datos); eso se administra fuera de AWS.
$SyncFunctions = 'replicator', 'backfiller', 'reconciler'
$SyncFnName = @{}; foreach ($f in $SyncFunctions) { $SyncFnName[$f] = "$Prefix-$f" }
$WalletBucket = "$Prefix-oracle-wallet-$Account"
$SyncDlqName = "$Prefix-sync-dlq"
$SyncTopicArn = "arn:aws:sns:${Region}:${Account}:$Prefix-sync-alarms"
# Alarmas y programaciones de sincronización usan el prefijo "<prefijo>-sync-".
$SyncNamePrefix = "$Prefix-sync-"

Step '[Oracle 1/6] EventBridge Scheduler y alarmas de CloudWatch' {
  $schedules = @()
  try {
    $json = Aws scheduler list-schedules --name-prefix $SyncNamePrefix --query 'Schedules[].{N:Name,G:GroupName}' --output json
    if ($json) { $schedules = @($json | ConvertFrom-Json) }
  } catch { if ($_.Exception.Message -notmatch $NotFound) { throw } }
  foreach ($s in $schedules) {
    Write-Host "  schedule $($s.N)"
    AwsDelete scheduler delete-schedule --name $s.N --group-name $s.G | Out-Null
  }
  $alarms = @()
  $json = Aws cloudwatch describe-alarms --alarm-name-prefix $SyncNamePrefix --query 'MetricAlarms[].AlarmName' --output json
  if ($json) { $alarms = @($json | ConvertFrom-Json) }
  for ($i = 0; $i -lt $alarms.Count; $i += 100) {
    $chunk = @($alarms[$i..([Math]::Min($i + 99, $alarms.Count - 1))])
    Write-Host "  alarmas: $($chunk -join ', ')"
    AwsDelete cloudwatch delete-alarms --alarm-names @chunk | Out-Null
  }
  if (-not $schedules.Count -and -not $alarms.Count) { Write-Host '  (ninguna)' }
}

Step '[Oracle 2/6] Event Source Mappings, Lambdas, grupos de logs y roles' {
  foreach ($f in $SyncFunctions) {
    $fn = $SyncFnName[$f]
    Write-Host "  $fn"
    $uuids = @()
    try {
      $json = Aws lambda list-event-source-mappings --function-name $fn --query 'EventSourceMappings[].UUID' --output json
      if ($json) { $uuids = @($json | ConvertFrom-Json) }
    } catch { if ($_.Exception.Message -notmatch $NotFound) { throw } }
    foreach ($u in $uuids) { AwsDelete lambda delete-event-source-mapping --uuid $u | Out-Null }
    AwsDelete lambda delete-function --function-name $fn | Out-Null
    AwsDelete logs delete-log-group --log-group-name "/aws/lambda/$fn" | Out-Null
  }
  # Roles: replicator, backfiller, reconciler y el rol del Scheduler (si existe).
  $roles = @($SyncFunctions | ForEach-Object { "$($SyncFnName[$_])-role" }) + "$Prefix-sync-scheduler-role"
  foreach ($role in $roles) {
    Write-Host "  $role"
    $inline = @(); $attached = @()
    try {
      $j = Aws iam list-role-policies --role-name $role --query 'PolicyNames' --output json
      if ($j) { $inline = @($j | ConvertFrom-Json) }
      $j = Aws iam list-attached-role-policies --role-name $role --query 'AttachedPolicies[].PolicyArn' --output json
      if ($j) { $attached = @($j | ConvertFrom-Json) }
    } catch { if ($_.Exception.Message -notmatch $NotFound) { throw } }
    foreach ($p in $inline) { AwsDelete iam delete-role-policy --role-name $role --policy-name $p | Out-Null }
    foreach ($a in $attached) { AwsDelete iam detach-role-policy --role-name $role --policy-arn $a | Out-Null }
    AwsDelete iam delete-role --role-name $role | Out-Null
  }
}

Step '[Oracle 3/6] Cola DLQ' {
  $url = $null
  try { $url = (Aws sqs get-queue-url --queue-name $SyncDlqName --query QueueUrl --output text).Trim() }
  catch { if ($_.Exception.Message -notmatch $NotFound) { throw } }
  if ($url -and $url -ne 'None') { AwsDelete sqs delete-queue --queue-url $url | Out-Null; Write-Host "  $SyncDlqName" }
  else { Write-Host "  (no existe) $SyncDlqName" }
}

Step '[Oracle 4/6] Secretos (sin período de recuperación)' {
  foreach ($sid in "$Prefix/oracle/wallet-password", "$Prefix/oracle/app-credentials") {
    Write-Host "  $sid"
    AwsDelete secretsmanager delete-secret --secret-id $sid --force-delete-without-recovery | Out-Null
  }
}

Step '[Oracle 5/6] Tema SNS' {
  AwsDelete sns delete-topic --topic-arn $SyncTopicArn | Out-Null
}

Step '[Oracle 6/6] Wallet_Bucket (todas las versiones y marcadores de borrado)' {
  $exists = $true
  try { Aws s3api head-bucket --bucket $WalletBucket | Out-Null } catch { $exists = $false }
  if (-not $exists) { Write-Host "  bucket inexistente: $WalletBucket"; return }
  $tmp = Join-Path ([IO.Path]::GetTempPath()) ("destroy-wallet-" + [guid]::NewGuid().ToString('N') + '.json')
  try {
    while ($true) {
      $json = Aws s3api list-object-versions --bucket $WalletBucket --max-items 1000 --query '[Versions,DeleteMarkers][][].{Key:Key,VersionId:VersionId}' --output json
      $items = @(); if ($json -and $json.Trim() -ne 'null') { $items = @($json | ConvertFrom-Json) }
      if (-not $items.Count) { break }
      $payload = @{ Objects = [object[]]@($items | ForEach-Object { @{ Key = $_.Key; VersionId = $_.VersionId } }); Quiet = $true } | ConvertTo-Json -Depth 5 -Compress
      [IO.File]::WriteAllText($tmp, $payload, (New-Object Text.UTF8Encoding($false)))
      $err = (Aws s3api delete-objects --bucket $WalletBucket --delete "file://$tmp" --query 'Errors[0].Message' --output text).Trim()
      if ($err -and $err -ne 'None') { throw "No se pudo borrar una versión del Wallet_Bucket: $err" }
      Write-Host "  eliminadas $($items.Count) versiones/marcadores"
    }
  } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
  AwsDelete s3api delete-bucket --bucket $WalletBucket | Out-Null
  Write-Host "  bucket eliminado: $WalletBucket"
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
