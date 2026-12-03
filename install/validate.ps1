# Valida las respuestas REST del API desplegado.
# Uso:
#   .\install\validate.ps1 -OwnerEmail denunciante@x.org -OtherEmail otro@x.org -PoliceEmail policia@x.org `
#       -AdminEmail admin@x.org -UnverifiedEmail sinverificar@x.org -DisableEmail deshabilitar@x.org -Password 'Clave#12345'
# Todos los usuarios deben existir y estar confirmados (perfil en la tabla users, creado por el trigger
# PostConfirmation). Policia y Administrador deben estar en su grupo (cognito\assign-group.ps1).
# Prepara fixtures con AWS CLI, ejecuta api_gateway\validate-api.js y devuelve su código de salida.
# Un fixture faltante cuenta como check fallido (el script sale distinto de 0), no se omite.
param(
  [Parameter(Mandatory)][string]$OwnerEmail,        # Denunciante verificado (dueño del caso fixture)
  [Parameter(Mandatory)][string]$Password,
  [string]$OtherEmail,                              # otro Denunciante verificado
  [string]$PoliceEmail,
  [string]$AdminEmail,                              # el Administrador que ejecuta el validador; nunca se deshabilita
  [string]$UnverifiedEmail,                         # usuario con whatsappVerified = false
  [string]$DisableEmail,                            # usuario que se deshabilita y se rehabilita al terminar
  # Oracle (opcionales): tienen prioridad sobre install\config.ps1. Con -OracleSyncEnabled true, lo que falte
  # se pide por consola; las contraseñas se piden ocultas (no las escriba en la línea de comandos: quedan en el historial).
  [string]$OracleSyncEnabled,                # 'true' | 'false'
  [string]$OracleWalletZipPath,
  [object]$OracleWalletPassword,      # SecureString o texto
  [string]$OracleServiceName,
  [string]$OracleAdminUser,
  [object]$OracleAdminPassword,
  [object]$OracleAppPassword,
  [object]$OracleReaderPassword,
  # Secreto y dato de validación (opcionales): parámetro > variable de entorno > solicitud (VERIFICATION_HMAC_SECRET oculta).
  # El secreto debe ser el mismo desplegado en las Lambdas users y cases. Nunca se genera ni se lee de config.ps1.
  [object]$VerificationHmacSecret,    # VERIFICATION_HMAC_SECRET (SecureString o texto)
  [string]$ValidationWhatsappPhone    # VALIDATION_WHATSAPP_PHONE
)
# Argumentos recibidos (config.ps1 los sobrescribiría al cargarse; se reaplican después)
$OracleCli = @{}
$RuntimeCli = @{}
foreach ($k in @($PSBoundParameters.Keys)) {
  if ($k -like 'Oracle*') { $OracleCli[$k] = $PSBoundParameters[$k] }
  elseif ($k -in 'VerificationHmacSecret', 'ValidationWhatsappPhone') { $RuntimeCli[$k] = $PSBoundParameters[$k] }
}

$ErrorActionPreference = 'Stop'
$Utf8 = New-Object Text.UTF8Encoding($false)
$Root = Split-Path $PSScriptRoot -Parent

if (-not (Test-Path "$PSScriptRoot\config.ps1")) { Write-Host 'ERROR: falta install\config.ps1' -ForegroundColor Red; exit 1 }
if (-not (Test-Path "$PSScriptRoot\.outputs.json")) { Write-Host 'ERROR: falta install\.outputs.json (ejecute deploy.ps1)' -ForegroundColor Red; exit 1 }

# Guarda de secretos: falla antes de usar AWS si hay secretos o datos personales en archivos versionados (no imprime valores).
$secretsCheck = & "$PSScriptRoot\lib\check-config-secrets.ps1" -RepoRoot $Root
$secretsCheck | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { Write-Host 'ERROR: check-config-secrets.ps1 encontró violaciones' -ForegroundColor Red; exit 1 }

. "$PSScriptRoot\lib\runtime-values.ps1"
. "$PSScriptRoot\config.ps1"
if (Test-Path "$PSScriptRoot\config.local.ps1") { . "$PSScriptRoot\config.local.ps1" }
# Los secretos y datos personales no se toman de archivos de configuración: se descartan los valores cargados
# y se reaplican los parámetros recibidos.
foreach ($n in 'FbPageToken', 'VerificationHmacSecret', 'KapsoApiKey', 'KapsoSandboxApiKey', 'KapsoProductionApiKey', 'TiktokAccessToken',
  'OracleWalletPassword', 'OracleAdminPassword', 'OracleAppPassword', 'OracleReaderPassword',
  'PoliceEmails', 'PolicePhones', 'WhatsappBroadcastTo', 'ValidationWhatsappPhone', 'SesFrom', 'SyncAlarmEmail') {
  Set-Variable -Name $n -Value $null
}
foreach ($k in @($RuntimeCli.Keys)) { Set-Variable -Name $k -Value $RuntimeCli[$k] }
$o = Get-Content "$PSScriptRoot\.outputs.json" -Raw | ConvertFrom-Json
# Si deploy.ps1 desplegó la sincronización (hay Wallet bucket) y no se indicó lo contrario, se valida Oracle también.
if (-not $OracleCli.ContainsKey('OracleSyncEnabled') -and $o.walletBucket -and ([string]$OracleSyncEnabled).Trim().ToLowerInvariant() -ne 'true') {
  $OracleCli['OracleSyncEnabled'] = 'true'; Write-Host 'Sincronización Oracle desplegada: se incluye su validación.'
}
. "$PSScriptRoot\lib\oracle-settings.ps1"
# VerificationHmacSecret: mismo orden que deploy.ps1 (parámetro, VERIFICATION_HMAC_SECRET, solicitud oculta), sin generar.
$hmacFromPrompt = -not ((ConvertFrom-RuntimeSecret $VerificationHmacSecret).Trim()) -and -not ([string]$env:VERIFICATION_HMAC_SECRET).Trim() -and (Test-InteractiveSession)
$VerificationHmacSecret = Resolve-VerificationHmacSecret -CliValue $VerificationHmacSecret
if ($hmacFromPrompt -and $VerificationHmacSecret) { Write-Host 'Recuerde: el valor debe ser el mismo desplegado en VERIFICATION_HMAC_SECRET de las Lambdas users y cases.' -ForegroundColor Yellow }
$ValidationWhatsappPhone = Resolve-RuntimeValue -Name 'ValidationWhatsappPhone' -EnvName 'VALIDATION_WHATSAPP_PHONE' -CliValue $ValidationWhatsappPhone -Prompt 'WhatsApp de validación'
$Region = $o.region
if ($Profile) { $env:AWS_PROFILE = $Profile }
$env:AWS_DEFAULT_REGION = $Region
$Tmp = Join-Path ([IO.Path]::GetTempPath()) "validate-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $Tmp | Out-Null

$FixtureFailures = New-Object Collections.Generic.List[string]
function FixtureFail($msg) { $script:FixtureFailures.Add($msg); Write-Host "  FALLA fixture: $msg" -ForegroundColor Red }

# AWS CLI: devuelve la salida o $null si falla (con el error en $script:LastAwsError).
function AwsCli {
  $ErrorActionPreference = 'Continue'
  $out = & aws @args 2>&1
  if ($LASTEXITCODE -ne 0) { $script:LastAwsError = (($out | Out-String).Trim()); return $null }
  $text = (($out | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) | Out-String).Trim()
  if ($text) { $text } else { ' ' }
}

$TUsers = "$($o.prefix)-users"; $TCases = "$($o.prefix)-cases"; $TVer = "$($o.prefix)-verifications"
$TClaims = "$($o.prefix)-phone-claims"; $THistory = "$($o.prefix)-history"

function Get-IdToken($email) {
  $r = AwsCli cognito-idp initiate-auth --client-id $o.appClientId --auth-flow USER_PASSWORD_AUTH `
    --auth-parameters "USERNAME=$email,PASSWORD=$Password" --query 'AuthenticationResult.IdToken' --output text
  if (-not $r) { return $null }
  $r.Trim()
}

# Valor de PowerShell a JSON de DynamoDB.
function ConvertTo-Ddb($v) {
  if ($null -eq $v) { return @{ NULL = $true } }
  if ($v -is [bool]) { return @{ BOOL = $v } }
  if ($v -is [int] -or $v -is [long] -or $v -is [double]) { return @{ N = [string]$v } }
  if ($v -is [string]) { return @{ S = $v } }
  if ($v -is [System.Collections.IDictionary]) {
    $m = @{}; foreach ($k in $v.Keys) { $m[$k] = ConvertTo-Ddb $v[$k] }; return @{ M = $m }
  }
  if ($v -is [System.Collections.IEnumerable]) { return @{ L = @($v | ForEach-Object { ConvertTo-Ddb $_ }) } }
  return @{ S = [string]$v }
}
function WriteJsonFile($name, $obj) {
  $p = Join-Path $Tmp $name
  [IO.File]::WriteAllText($p, ($obj | ConvertTo-Json -Depth 30 -Compress), $Utf8)
  "file://$($p -replace '\\', '/')"
}

# Lee el perfil del usuario en la tabla users; $null (y fixture fallido) si no existe.
function Get-Profile($label, $email) {
  if (-not $email) { return $null }
  $sub = AwsCli cognito-idp admin-get-user --user-pool-id $o.userPoolId --username $email --query "UserAttributes[?Name=='sub'].Value | [0]" --output text
  if (-not $sub -or $sub.Trim() -eq 'None') { FixtureFail "$label ($email): usuario inexistente en Cognito"; return $null }
  $sub = $sub.Trim()
  $item = AwsCli dynamodb get-item --table-name $TUsers --key (WriteJsonFile "key-$label.json" @{ userSub = @{ S = $sub } }) --output json
  if (-not $item) { FixtureFail "$label ($email): no se pudo leer la tabla users: $script:LastAwsError"; return $null }
  $j = $item | ConvertFrom-Json
  if (-not $j.Item) { FixtureFail "$label ($email): sin perfil en la tabla users"; return $null }
  [pscustomobject]@{ Sub = $sub; Phone = $j.Item.phone.S; Email = $email; Status = $j.Item.status.S }
}

function Set-UserFlags($label, $p, [string]$verified, [string]$status, [string]$phone) {
  # verified: 'true' | 'false' | ''; status: 'ENABLED' | 'DISABLED' | ''; phone: nuevo teléfono o ''
  $sets = @(); $names = @{}; $vals = @{}
  if ($verified) { $sets += '#w = :w'; $names['#w'] = 'whatsappVerified'; $vals[':w'] = @{ BOOL = ($verified -eq 'true') } }
  if ($status) { $sets += '#s = :s'; $names['#s'] = 'status'; $vals[':s'] = @{ S = $status } }
  if ($phone) { $sets += '#p = :p'; $names['#p'] = 'phone'; $vals[':p'] = @{ S = $phone } }
  $expr = 'SET ' + ($sets -join ', ')
  if ($verified -eq 'true') { $expr += ', whatsappVerifiedAt = :t'; $vals[':t'] = @{ S = (Get-Date).ToUniversalTime().ToString('o') } }
  $r = AwsCli dynamodb update-item --table-name $TUsers --key (WriteJsonFile "k-$label.json" @{ userSub = @{ S = $p.Sub } }) `
    --update-expression $expr --expression-attribute-names (WriteJsonFile "n-$label.json" $names) `
    --expression-attribute-values (WriteJsonFile "v-$label.json" $vals) `
    --condition-expression 'attribute_exists(userSub)'
  if (-not $r) { FixtureFail "${label}: no se pudo actualizar el perfil: $script:LastAwsError"; return $false }
  $true
}

function Get-CodeHash($purpose, $sub, $phone, $code) {
  $h = New-Object Security.Cryptography.HMACSHA256 (, $Utf8.GetBytes($VerificationHmacSecret))
  try { -join ($h.ComputeHash($Utf8.GetBytes("${purpose}:${sub}:${phone}:${code}")) | ForEach-Object { $_.ToString('x2') }) } finally { $h.Dispose() }
}

# Registro de verificación con hash conocido. lastSentAt antiguo para no activar RESEND_TOO_SOON.
function Put-VerificationRecord($label, $p, $purpose, $code) {
  $now = [DateTimeOffset]::UtcNow
  $item = @{
    userSub = $p.Sub; purpose = $purpose; codeHash = (Get-CodeHash $purpose $p.Sub $p.Phone $code); phone = $p.Phone
    expiresAt = $now.AddMinutes(10).ToString('o'); attempts = 0; lastSentAt = $now.AddHours(-1).ToString('o')
    sentLog = @(); ttl = [long]$now.AddHours(24).ToUnixTimeSeconds()
  }
  $ddb = @{}; foreach ($k in $item.Keys) { $ddb[$k] = ConvertTo-Ddb $item[$k] }
  if (-not (AwsCli dynamodb put-item --table-name $TVer --item (WriteJsonFile "ver-$label-$purpose.json" $ddb))) {
    FixtureFail "${label}: no se pudo escribir el registro $purpose`: $script:LastAwsError"; return $false
  }
  $true
}

$SyncEnabled = ([string]$OracleSyncEnabled).Trim().ToLowerInvariant() -eq 'true'

# Invoca la Replicator con QUERY_PROBE (solo lectura); devuelve el objeto de respuesta o $null.
function Invoke-Probe($payload) {
  $out = Join-Path $Tmp "probe-$([guid]::NewGuid().ToString('N')).json"
  $pl = Join-Path $Tmp "probe-in-$([guid]::NewGuid().ToString('N')).json"
  [IO.File]::WriteAllText($pl, ($payload | ConvertTo-Json -Depth 10 -Compress), $Utf8)
  $r = AwsCli lambda invoke --function-name "$($o.prefix)-replicator" --cli-binary-format raw-in-base64-out `
    --payload "file://$($pl -replace '\\', '/')" $out
  if (-not $r) { FixtureFail "Oracle: no se pudo invocar la Replicator: $script:LastAwsError"; return $null }
  try { $j = Get-Content $out -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $null }
  if (-not $j -or $j.ok -ne $true) { FixtureFail "Oracle: QUERY_PROBE falló: $($j.error) $($j.ora) $($j.errorMessage)"; return $null }
  $j
}

# Espera hasta $timeoutSec a que $test (scriptblock sobre la respuesta del probe) sea verdadero.
function Wait-Probe($keys, [scriptblock]$test, [int]$timeoutSec = 60) {
  $deadline = (Get-Date).AddSeconds($timeoutSec); $last = $null
  do {
    $last = Invoke-Probe @{ action = 'QUERY_PROBE'; keys = $keys }
    if ($last -and (& $test $last)) { return $last }
    Start-Sleep -Seconds 3
  } while ((Get-Date) -lt $deadline)
  $null
}

# Instalador idempotente + propiedad por BELENSTAR + extremo a extremo (solo con $OracleSyncEnabled = 'true').
function Test-OracleSync($owner) {
  Write-Host "`n[Oracle] Idempotencia del instalador (2 ejecuciones)..."
  for ($i = 1; $i -le 2; $i++) {
    $oracleArgs = @{
      SchemaPassword = (ConvertTo-SecureString -String ([string]$OracleAppPassword) -AsPlainText -Force)
      ReaderPassword = (ConvertTo-SecureString -String ([string]$OracleReaderPassword) -AsPlainText -Force)
      WalletZipPath  = $OracleWalletZipPath
      WalletPassword = (ConvertTo-SecureString -String ([string]$OracleWalletPassword) -AsPlainText -Force)
      ServiceName    = $OracleServiceName
      AdminUser      = $OracleAdminUser
      AdminPassword  = (ConvertTo-SecureString -String ([string]$OracleAdminPassword) -AsPlainText -Force)
    }
    & "$PSScriptRoot\oracle-install.ps1" @oracleArgs
    if ($LASTEXITCODE -ne 0) { FixtureFail "Oracle: oracle-install.ps1 ejecución $i terminó con código $LASTEXITCODE"; return }
    Write-Host "  ejecución ${i}: OK"
  }

  Write-Host '[Oracle] Propiedad de las tablas...'
  $p = Invoke-Probe @{ action = 'QUERY_PROBE'; ownership = $true }
  if (-not $p) { return }
  foreach ($t in 'CASES', 'SIGHTINGS', 'CASE_HISTORY', 'SYNC_CONTROL', 'SYNC_ERROR_LOG') {
    $row = @($p.ownership | Where-Object { $_.name -eq $t })
    if ($row.Count -ne 1) { FixtureFail "Oracle: tabla $t no encontrada (o duplicada) en ALL_TABLES" }
    elseif ($row[0].owner -cne 'BELENSTAR') { FixtureFail "Oracle: $t pertenece a $($row[0].owner), no a BELENSTAR" }
    else { Write-Host "  $t -> BELENSTAR" }
  }

  if (-not $owner) { FixtureFail 'Oracle: sin perfil del dueño; no se puede ejecutar la prueba extremo a extremo'; return }
  Write-Host '[Oracle] Prueba extremo a extremo (máx. 60 s por paso)...'
  $caseId = [guid]::NewGuid().ToString(); $sightId = [guid]::NewGuid().ToString()
  $ts = (Get-Date).ToUniversalTime().ToString('o')
  try {
    $case = @{
      caseId = $caseId; status = 'ACTIVO'; ownerSub = $owner.Sub; createdAt = $ts; updatedAt = $ts
      person = @{ fullName = 'Fixture Oracle Sync'; nicknames = @(); age = 12; gender = 'F'; nationality = 'GT'; languages = @('es') }
      physical = @{ heightCm = 140; build = 'delgada'; hair = 'castaño'; skinTone = 'trigueña'; distinguishingMarks = @() }
      disappearance = @{ lastSeenAt = (Get-Date).ToUniversalTime().AddHours(-2).ToString('o'); location = @{ lat = 14.6349; lon = -90.5069; address = 'Fixture' }; clothing = 'Suéter azul'; circumstances = 'Fixture oracle sync' }
      medical = @{ needsUrgentMedication = $false; cognitiveConditions = '' }
      legal = @{ policeReportStatus = 'EN_TRAMITE'; complainantWhatsappVerified = $true }
      complainant = @{ fullName = 'Fixture'; phone = $owner.Phone; email = $owner.Email }
      media = @{ mainPhotoKey = $null; secondaryKeys = @() }
    }
    $sight = @{
      sightingId = $sightId; caseId = $caseId; reporterSub = $owner.Sub; createdAt = $ts
      description = 'Hallazgo fixture oracle sync'; location = @{ lat = 14.64; lon = -90.51 }
      reporter = @{ email = 'fixture@example.org'; phone = '+50255512345' }; mediaKeys = @()
      matchScore = 0; likelyMatch = $false
    }
    foreach ($e in @(@('cases', $TCases, $case, 'oc.json'), @('sightings', "$($o.prefix)-sightings", $sight, 'os.json'))) {
      $ddb = @{}; foreach ($k in $e[2].Keys) { $ddb[$k] = ConvertTo-Ddb $e[2][$k] }
      if (-not (AwsCli dynamodb put-item --table-name $e[1] --item (WriteJsonFile $e[3] $ddb))) { FixtureFail "Oracle: no se pudo crear $($e[0]) de prueba: $script:LastAwsError"; return }
    }
    $keys = @{ cases = @($caseId); sightings = @($sightId) }
    $r = Wait-Probe $keys { param($x) @($x.rows.cases).Count -eq 1 -and @($x.rows.sightings).Count -eq 1 }
    if (-not $r) { FixtureFail 'Oracle: el caso o el hallazgo no aparecieron en Oracle en 60 s'; return }
    $c = $r.rows.cases[0]; $s = $r.rows.sightings[0]
    if ($c.status -cne 'ACTIVO') { FixtureFail "Oracle: CASES.STATUS = '$($c.status)', se esperaba 'ACTIVO'" }
    if ($c.is_deleted -cne 'N') { FixtureFail "Oracle: CASES.IS_DELETED = '$($c.is_deleted)', se esperaba 'N'" }
    if ($s.case_id -cne $caseId) { FixtureFail "Oracle: SIGHTINGS.CASE_ID = '$($s.case_id)', se esperaba '$caseId'" }
    if ($s.is_deleted -cne 'N') { FixtureFail "Oracle: SIGHTINGS.IS_DELETED = '$($s.is_deleted)', se esperaba 'N'" }
    Write-Host '  caso y hallazgo replicados con los valores esperados'
  } finally {
    # Borrado en DynamoDB (también limpia si la prueba falló a medias) y comprobación del tombstone
    [void](AwsCli dynamodb delete-item --table-name "$($o.prefix)-sightings" --key (WriteJsonFile 'odel-s.json' @{ sightingId = @{ S = $sightId } }))
    [void](AwsCli dynamodb delete-item --table-name $TCases --key (WriteJsonFile 'odel-c.json' @{ caseId = @{ S = $caseId } }))
  }
  $keys = @{ cases = @($caseId); sightings = @($sightId) }
  $t = Wait-Probe $keys { param($x) @($x.rows.cases).Count -eq 1 -and @($x.rows.sightings).Count -eq 1 -and $x.rows.cases[0].is_deleted -ceq 'Y' -and $x.rows.sightings[0].is_deleted -ceq 'Y' }
  if ($t) { Write-Host '  tombstone (IS_DELETED = Y) confirmado para caso y hallazgo' }
  else { FixtureFail 'Oracle: no se confirmó el tombstone (IS_DELETED = Y) en 60 s tras borrar en DynamoDB' }
}

$FixtureCaseId = $null
$DisabledProfile = $null
$exitCode = 1
try {
  Write-Host 'Preparando fixtures...'
  if (-not $VerificationHmacSecret) { FixtureFail 'VerificationHmacSecret no resuelto (parámetro, VERIFICATION_HMAC_SECRET o solicitud)' }
  if (-not $ValidationWhatsappPhone) { FixtureFail 'ValidationWhatsappPhone no resuelto (parámetro, VALIDATION_WHATSAPP_PHONE o solicitud)' }

  # El usuario a deshabilitar nunca es el administrador del validador ni otro usuario de la corrida.
  if ($DisableEmail) {
    foreach ($e in @($AdminEmail, $OwnerEmail, $OtherEmail, $PoliceEmail, $UnverifiedEmail)) {
      if ($e -and $e.Trim().ToLower() -eq $DisableEmail.Trim().ToLower()) { FixtureFail "DisableEmail ($DisableEmail) coincide con otro usuario del validador"; $DisableEmail = $null; break }
    }
  }
  foreach ($pair in @(@('AdminEmail', $AdminEmail), @('PoliceEmail', $PoliceEmail), @('OtherEmail', $OtherEmail), @('UnverifiedEmail', $UnverifiedEmail), @('DisableEmail', $DisableEmail))) {
    if (-not $pair[1]) { FixtureFail "falta $($pair[0]): fixture no disponible" }
  }

  $owner = Get-Profile 'owner' $OwnerEmail
  $other = Get-Profile 'other' $OtherEmail
  $police = Get-Profile 'police' $PoliceEmail
  $admin = Get-Profile 'admin' $AdminEmail
  $unver = Get-Profile 'unverified' $UnverifiedEmail
  $dis = Get-Profile 'disable' $DisableEmail

  # Denunciantes y personal verificados
  foreach ($pair in @(@('owner', $owner), @('other', $other), @('police', $police), @('admin', $admin), @('disable', $dis))) {
    if ($pair[1]) { [void](Set-UserFlags $pair[0] $pair[1] 'true' 'ENABLED' '') }
  }
  # Libera el teléfono de pruebas si quedó reclamado por el usuario sin verificar en una corrida anterior.
  # Si lo reclamó otro usuario no se toca: se informa como fixture fallido.
  if ($unver -and $ValidationWhatsappPhone) {
    $claimKey = WriteJsonFile 'claim-key.json' @{ phone = @{ S = $ValidationWhatsappPhone } }
    $claim = AwsCli dynamodb get-item --table-name $TClaims --key $claimKey --output json
    $cj = if ($claim -and $claim.Trim()) { $claim | ConvertFrom-Json } else { $null }
    if ($cj -and $cj.Item) {
      if ($cj.Item.userSub.S -eq $unver.Sub) {
        $del = AwsCli dynamodb delete-item --table-name $TClaims --key $claimKey --condition-expression 'userSub = :s' `
          --expression-attribute-values (WriteJsonFile 'claim-cond.json' @{ ':s' = @{ S = $unver.Sub } })
        if ($del) { Write-Host "  teléfono de pruebas liberado: $(Format-MaskedValue $ValidationWhatsappPhone)" }
        else { FixtureFail "no se pudo liberar el teléfono de pruebas: $script:LastAwsError" }
      } else { FixtureFail "el teléfono de pruebas (ValidationWhatsappPhone) está verificado por otro usuario (userSub $(Format-MaskedValue $cj.Item.userSub.S)); use otro ValidationWhatsappPhone" }
    }
  }
  # Usuario sin verificar, con el teléfono de pruebas y un código conocido (WHATSAPP_VERIFY)
  $whatsappCode = '123456'; $caseCode = '654321'
  if ($unver) {
    if (Set-UserFlags 'unverified' $unver 'false' 'ENABLED' $ValidationWhatsappPhone) {
      $unver.Phone = $ValidationWhatsappPhone
      [void](Put-VerificationRecord 'unverified' $unver 'WHATSAPP_VERIFY' $whatsappCode)
    }
  }
  # Dueño verificado con un código conocido para CASE_CREATION
  if ($owner) { [void](Put-VerificationRecord 'owner' $owner 'CASE_CREATION' $caseCode) }

  # Caso abierto del dueño con un Publish_Result failed
  if ($owner) {
    $FixtureCaseId = [guid]::NewGuid().ToString()
    $ts = (Get-Date).ToUniversalTime().ToString('o')
    $case = @{
      caseId = $FixtureCaseId; status = 'ACTIVO'; ownerSub = $owner.Sub; createdAt = $ts; updatedAt = $ts
      person = @{ fullName = 'Fixture de Validación'; nicknames = @(); age = 12; gender = 'F'; nationality = 'GT'; languages = @('es') }
      physical = @{ heightCm = 140; build = 'delgada'; hair = 'castaño'; skinTone = 'trigueña'; distinguishingMarks = @() }
      disappearance = @{ lastSeenAt = (Get-Date).ToUniversalTime().AddHours(-2).ToString('o'); location = @{ lat = 14.6349; lon = -90.5069; address = 'Fixture' }; clothing = 'Suéter azul'; circumstances = 'Fixture del validador' }
      medical = @{ needsUrgentMedication = $false; cognitiveConditions = '' }
      legal = @{ policeReportStatus = 'EN_TRAMITE'; complainantWhatsappVerified = $true }
      complainant = @{ fullName = 'Fixture'; phone = $owner.Phone; email = $owner.Email }
      media = @{ mainPhotoKey = $null; secondaryKeys = @() }
      publishResults = @{ facebook = @{ channel = 'facebook'; status = 'failed'; reason = 'fixture'; step = 'facebook_publish_failed'; message = 'fixture'; attemptedAt = $ts } }
    }
    $ddb = @{}; foreach ($k in $case.Keys) { $ddb[$k] = ConvertTo-Ddb $case[$k] }
    if (-not (AwsCli dynamodb put-item --table-name $TCases --item (WriteJsonFile 'case.json' $ddb) --condition-expression 'attribute_not_exists(caseId)')) {
      FixtureFail "caso fixture: no se pudo crear: $script:LastAwsError"; $FixtureCaseId = $null
    } else { Write-Host "  caso fixture: $FixtureCaseId (publishResults.facebook = failed)" }
  }

  # Tokens (el del usuario a deshabilitar se obtiene antes de deshabilitarlo)
  $env:API_URL = $o.apiUrl
  foreach ($t in @(@('TOKEN_OWNER', $OwnerEmail, $owner), @('TOKEN_OTHER', $OtherEmail, $other), @('TOKEN_POLICE', $PoliceEmail, $police),
      @('TOKEN_ADMIN', $AdminEmail, $admin), @('TOKEN_UNVERIFIED', $UnverifiedEmail, $unver), @('TOKEN_DISABLED', $DisableEmail, $dis))) {
    if (-not $t[2]) { Remove-Item "Env:\$($t[0])" -ErrorAction SilentlyContinue; continue }
    $tok = Get-IdToken $t[1]
    if ($tok) { Set-Item "Env:\$($t[0])" $tok } else { Remove-Item "Env:\$($t[0])" -ErrorAction SilentlyContinue; FixtureFail "$($t[0]): login falló para $($t[1])" }
  }
  if ($FixtureCaseId) { $env:CASE_ID = $FixtureCaseId } else { Remove-Item Env:\CASE_ID -ErrorAction SilentlyContinue }
  Remove-Item Env:\CASE_TOKEN -ErrorAction SilentlyContinue
  if ($unver) { $env:WHATSAPP_CODE = $whatsappCode } else { Remove-Item Env:\WHATSAPP_CODE -ErrorAction SilentlyContinue }
  if ($owner) { $env:CASE_VERIFY_CODE = $caseCode } else { Remove-Item Env:\CASE_VERIFY_CODE -ErrorAction SilentlyContinue }

  # Deshabilitar el usuario fixture (la guarda lee la tabla users en cada petición)
  if ($dis -and $env:TOKEN_DISABLED) {
    if (Set-UserFlags 'disable' $dis '' 'DISABLED' '') { $DisabledProfile = $dis }
  }

  if (-not $env:TOKEN_OWNER) { FixtureFail 'TOKEN_OWNER no disponible; validate-api.js no puede ejecutarse'; $apiExit = 2 }
  else {
    Write-Host "`nEjecutando validate-api.js..."
    node "$Root\api_gateway\validate-api.js"
    $apiExit = $LASTEXITCODE
  }
  if ($SyncEnabled) { Test-OracleSync $owner }
  if ($FixtureFailures.Count -gt 0) {
    Write-Host "`nFixtures fallidos ($($FixtureFailures.Count)):" -ForegroundColor Red
    $FixtureFailures | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
  }
  $exitCode = if ($apiExit -ne 0) { $apiExit } elseif ($FixtureFailures.Count -gt 0) { 1 } else { 0 }
} finally {
  # Limpieza: rehabilitar al usuario fixture y borrar el caso fixture
  if ($DisabledProfile) {
    if (-not (Set-UserFlags 'reenable' $DisabledProfile '' 'ENABLED' '')) { Write-Host "ADVERTENCIA: rehabilite manualmente al usuario fixture $(Format-MaskedValue $DisabledProfile.Email)" -ForegroundColor Yellow }
  }
  # Casos de prueba: el caso fixture y los "Persona de Prueba" del dueño (validate-api.js los crea con POST /cases),
  # incluidos los que hayan quedado de corridas anteriores. Se borran con su historial, cartel y PDF.
  $testCaseIds = @(); if ($FixtureCaseId) { $testCaseIds += $FixtureCaseId }
  if ($owner) {
    $scan = AwsCli dynamodb scan --table-name $TCases --projection-expression caseId `
      --filter-expression 'ownerSub = :o AND #p.#f = :n' --expression-attribute-names (WriteJsonFile 'scan-n.json' @{ '#p' = 'person'; '#f' = 'fullName' }) `
      --expression-attribute-values (WriteJsonFile 'scan-v.json' @{ ':o' = @{ S = $owner.Sub }; ':n' = @{ S = 'Persona de Prueba' } }) --output json
    if ($scan -and $scan.Trim()) { $testCaseIds += @(($scan | ConvertFrom-Json).Items | ForEach-Object { $_.caseId.S }) }
  }
  foreach ($cid in @($testCaseIds | Where-Object { $_ } | Select-Object -Unique)) {
    $hist = AwsCli dynamodb query --table-name $THistory --key-condition-expression '#c = :c' --projection-expression '#c, #t' `
      --expression-attribute-names (WriteJsonFile 'hq-n.json' @{ '#c' = 'caseId'; '#t' = 'ts' }) `
      --expression-attribute-values (WriteJsonFile 'hq-v.json' @{ ':c' = @{ S = $cid } }) --output json
    if ($hist -and $hist.Trim()) {
      foreach ($h in @(($hist | ConvertFrom-Json).Items)) {
        [void](AwsCli dynamodb delete-item --table-name $THistory --key (WriteJsonFile 'hdel.json' @{ caseId = @{ S = $cid }; ts = $h.ts }))
      }
    }
    [void](AwsCli dynamodb delete-item --table-name $TCases --key (WriteJsonFile 'del.json' @{ caseId = @{ S = $cid } }))
    foreach ($k in "posters/$cid.png", "posters/$cid.en.png", "reports/$cid.pdf") { [void](AwsCli s3api delete-object --bucket $o.bucket --key $k) }
  }
  if ($testCaseIds.Count) { Write-Host "Casos de prueba eliminados: $(@($testCaseIds | Select-Object -Unique).Count)" }
  Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
}
exit $exitCode
