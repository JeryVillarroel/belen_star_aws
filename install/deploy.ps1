# Despliegue completo con AWS CLI. Idempotente: se puede ejecutar varias veces.
# Requisitos: AWS CLI v2 configurado, Node.js 20+ y npm, tar (incluido en Windows 10+),
# y para la Lambda Java de reportes (JasperReports): JDK 17 o superior y Apache Maven 3.9+.
# Maven usa $JavaHome de install\config.ps1 (o la variable de entorno JAVA_HOME) para compilar.
# Uso: .\install\deploy.ps1
#      .\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\ruta\Wallet_BelenStarDB.zip
#        (las contraseñas de Oracle y demás secretos se toman de parámetro, variable de entorno o solicitud oculta; nunca de config.ps1)
param(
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
  # Secretos (opcionales, texto o SecureString): parámetro > variable de entorno > solicitud oculta. Nunca se leen de config.ps1.
  [object]$FbPageToken,                # FB_PAGE_TOKEN
  [object]$VerificationHmacSecret,     # VERIFICATION_HMAC_SECRET
  [object]$KapsoApiKey,                # KAPSO_SANDBOX_API_KEY / KAPSO_PRODUCTION_API_KEY según $KapsoMode
  [object]$TiktokAccessToken,          # TIKTOK_ACCESS_TOKEN
  # Datos personales (opcionales): parámetro > variable de entorno > solicitud (Enter para omitir)
  [string]$FbPageId,                   # FB_PAGE_ID (no es secreto)
  [string]$PoliceEmails,               # POLICE_EMAILS
  [string]$PolicePhones,               # POLICE_PHONES
  [string]$WhatsappBroadcastTo,        # WHATSAPP_BROADCAST_TO
  [string]$ValidationWhatsappPhone,    # VALIDATION_WHATSAPP_PHONE
  [string]$SesFrom,                    # SES_FROM_EMAIL
  [string]$SyncAlarmEmail              # SYNC_ALARM_EMAIL
)
# Argumentos recibidos (config.ps1 los sobrescribiría al cargarse; se reaplican después)
$OracleCli = @{}
$RuntimeCli = @{}
foreach ($k in @($PSBoundParameters.Keys)) {
  if ($k -like 'Oracle*') { $OracleCli[$k] = $PSBoundParameters[$k] } else { $RuntimeCli[$k] = $PSBoundParameters[$k] }
}
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Utf8 = New-Object Text.UTF8Encoding($false)

function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

# ---------- 0. Validación local (ninguna llamada a AWS antes de terminar este bloque)
if (-not (Test-Path "$PSScriptRoot\config.ps1")) { Fail 'Falta install\config.ps1. Copie install\config.example.ps1 a install\config.ps1 y complételo.' }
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
. "$PSScriptRoot\lib\oracle-settings.ps1"
# Kapso: $KapsoMode = 'sandbox' (por defecto) o 'production'; elige el juego de credenciales
$KapsoModeValue = if (([string]$KapsoMode).Trim()) { ([string]$KapsoMode).Trim().ToLowerInvariant() } else { 'sandbox' }
if ($KapsoModeValue -notin 'sandbox', 'production') { Fail "KapsoMode inválido ('$KapsoMode'): use 'sandbox' o 'production'." }
if ($KapsoModeValue -eq 'sandbox') { $KapsoPhoneNumberId = $KapsoSandboxPhoneNumberId; $kapsoEnvName = 'KAPSO_SANDBOX_API_KEY' }
else { $KapsoPhoneNumberId = $KapsoProductionPhoneNumberId; $kapsoEnvName = 'KAPSO_PRODUCTION_API_KEY' }
$KapsoApiKey = ConvertFrom-RuntimeSecret $KapsoApiKey
if (-not $KapsoApiKey.Trim()) { $KapsoApiKey = [string][Environment]::GetEnvironmentVariable($kapsoEnvName) }
$kapsoPrefix = if ($KapsoModeValue -eq 'sandbox') { 'KapsoSandbox' } else { 'KapsoProduction' }
# Resto de secretos y datos personales: parámetro > variable de entorno > solicitud (solo en sesión interactiva).
# El token de Facebook, el de TikTok (retirado) y los datos personales son opcionales: Enter los deja vacíos.
$FbPageToken = Resolve-RuntimeValue -Name 'FbPageToken' -EnvName 'FB_PAGE_TOKEN' -CliValue $FbPageToken -Secret -Prompt 'Facebook: token de página (Enter para conservar el actual u omitir)'
# FbPageId no es secreto: el valor de config.ps1 es la base y parámetro o variable de entorno lo reemplazan.
$FbPageId = Resolve-RuntimeValue -Name 'FbPageId' -EnvName 'FB_PAGE_ID' -CliValue $FbPageId -Default ([string]$FbPageId) -Prompt 'Facebook: ID de página (Enter para conservar el actual u omitir)'
$TiktokAccessToken = Resolve-RuntimeValue -Name 'TiktokAccessToken' -EnvName 'TIKTOK_ACCESS_TOKEN' -CliValue $TiktokAccessToken -Secret -Prompt 'TikTok: access token (Enter para omitir)'
$PoliceEmails = Resolve-RuntimeValue -Name 'PoliceEmails' -EnvName 'POLICE_EMAILS' -CliValue $PoliceEmails -Prompt 'Correos de Policía separados por coma (Enter para omitir)'
$PolicePhones = Resolve-RuntimeValue -Name 'PolicePhones' -EnvName 'POLICE_PHONES' -CliValue $PolicePhones -Prompt 'Teléfonos de Policía separados por coma (Enter para omitir)'
$WhatsappBroadcastTo = Resolve-RuntimeValue -Name 'WhatsappBroadcastTo' -EnvName 'WHATSAPP_BROADCAST_TO' -CliValue $WhatsappBroadcastTo -Prompt 'WhatsApp de difusión (Enter para omitir)'
$SesFrom = Resolve-RuntimeValue -Name 'SesFrom' -EnvName 'SES_FROM_EMAIL' -CliValue $SesFrom -Prompt 'SES: remitente verificado (Enter para omitir)'
$SyncAlarmEmail = Resolve-RuntimeValue -Name 'SyncAlarmEmail' -EnvName 'SYNC_ALARM_EMAIL' -CliValue $SyncAlarmEmail -Prompt 'Correo para alarmas de sincronización (Enter para omitir)'
$ValidationWhatsappPhone = Resolve-RuntimeValue -Name 'ValidationWhatsappPhone' -EnvName 'VALIDATION_WHATSAPP_PHONE' -CliValue $ValidationWhatsappPhone -Prompt 'WhatsApp de validación (obligatorio)'
# VerificationHmacSecret: mismo orden que validate.ps1. En sesión no interactiva no se genera: falla en la validación siguiente.
$VerificationHmacSecret = Resolve-VerificationHmacSecret -CliValue $VerificationHmacSecret -AllowGenerate
# Si falta el API key o el phone number id del modo elegido, se solicitan por consola (el API key no se muestra).
# En una sesión no interactiva no se pregunta y la validación siguiente se detiene indicando el valor que falta.
if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
  if (-not ([string]$KapsoApiKey).Trim()) {
    $sec = Read-Host "Kapso ($KapsoModeValue): API key" -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { $KapsoApiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
  if (-not ([string]$KapsoPhoneNumberId).Trim()) { $KapsoPhoneNumberId = Read-Host "Kapso ($KapsoModeValue): phone number id" }
}
$required = [ordered]@{
  Region = $Region; Prefix = $Prefix; CorsOrigin = $CorsOrigin
  "${kapsoPrefix}ApiKey" = $KapsoApiKey; "${kapsoPrefix}PhoneNumberId" = $KapsoPhoneNumberId
  VerificationHmacSecret = $VerificationHmacSecret
  ValidationWhatsappPhone = $ValidationWhatsappPhone
}
$empty = @($required.Keys | Where-Object { -not ([string]$required[$_]).Trim() })
if ($empty.Count) { Fail "Valores obligatorios sin resolver (parámetro, variable de entorno o solicitud): $($empty -join ', ')" }
if ($Prefix -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail 'Prefix inválido: use minúsculas, números y guiones.' }

# ---------- 0.1 Sincronización Oracle: validación local (solo si $OracleSyncEnabled = 'true')
$SyncEnabled = ([string]$OracleSyncEnabled).Trim().ToLowerInvariant() -eq 'true'
$WalletKey = 'wallet/wallet.zip'   # clave del Wallet en el Wallet_Bucket (la usan los roles IAM y la Replicator)
if ($SyncEnabled) {
  $oracleRequired = [ordered]@{
    OracleWalletZipPath = $OracleWalletZipPath; OracleWalletPassword = $OracleWalletPassword
    OracleServiceName = $OracleServiceName; OracleAdminUser = $OracleAdminUser; OracleAdminPassword = $OracleAdminPassword
    OracleAppPassword = $OracleAppPassword; OracleReaderPassword = $OracleReaderPassword
  }
  $oracleEmpty = @($oracleRequired.Keys | Where-Object { -not ([string]$oracleRequired[$_]).Trim() })
  if ($oracleEmpty.Count) { Fail "La sincronización Oracle está habilitada y faltan valores obligatorios (argumentos de deploy.ps1, variables de entorno ORACLE_* o solicitud): $($oracleEmpty -join ', ')" }
  if (([string]$OracleAppUser).Trim() -and ([string]$OracleAppUser).Trim() -cne 'BELENSTAR') { Fail 'OracleAppUser debe ser BELENSTAR; el nombre del esquema no se puede cambiar.' }
  if (-not (Test-Path -LiteralPath $OracleWalletZipPath -PathType Leaf)) { Fail "No existe el archivo del Wallet de Oracle: $OracleWalletZipPath" }
  if (-not (Test-Path -LiteralPath "$PSScriptRoot\oracle-install.ps1" -PathType Leaf)) { Fail 'Falta install\oracle-install.ps1.' }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $walletZip = $null
  try {
    try { $walletZip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $OracleWalletZipPath).Path) }
    catch { Fail "El Wallet de Oracle no es un ZIP válido: $OracleWalletZipPath" }
    $walletNames = @($walletZip.Entries | ForEach-Object { $_.Name.ToLowerInvariant() })
    foreach ($req in 'ewallet.pem', 'tnsnames.ora') {
      if ($walletNames -notcontains $req) { Fail "El ZIP del Wallet de Oracle no contiene $req." }
    }
  } finally { if ($walletZip) { $walletZip.Dispose() } }
}
if (-not (Get-Command aws -ErrorAction SilentlyContinue)) { Fail 'No se encontró AWS CLI (aws).' }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail 'No se encontró Node.js (node).' }
if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) { Fail 'No se encontró Apache Maven (mvn); es necesario para compilar la Lambda Java de reportes.' }
# JDK para Maven: $JavaHome (config.ps1) o JAVA_HOME. Debe ser 17 o superior.
$BuildJavaHome = if ((Get-Variable JavaHome -ErrorAction SilentlyContinue) -and ([string]$JavaHome).Trim()) { ([string]$JavaHome).Trim() } else { $env:JAVA_HOME }
if (-not $BuildJavaHome -or -not (Test-Path "$BuildJavaHome\bin\java.exe")) { Fail 'Defina $JavaHome en install\config.ps1 (o JAVA_HOME) con la ruta de un JDK 17 o superior.' }
$javaVersionLine = (& cmd /c "`"$BuildJavaHome\bin\java.exe`" -version 2>&1" | Select-Object -First 1)
if ($javaVersionLine -notmatch '"(\d+)(\.(\d+))?') { Fail "No se pudo leer la versión de Java de $BuildJavaHome." }
$javaMajor = if ($Matches[1] -eq '1') { [int]$Matches[3] } else { [int]$Matches[1] }
if ($javaMajor -lt 17) { Fail "Se requiere JDK 17 o superior; $BuildJavaHome es Java $javaMajor." }

$Build = "$Root\aux_files\build"; New-Item -ItemType Directory -Force $Build | Out-Null
$TableFiles = 'cases', 'history', 'sightings', 'users', 'verifications', 'activity', 'phone-claims', 'site-content'
$TableNames = @{}
foreach ($f in $TableFiles) {
  $out = "$Build\$f.table.json"
  & node "$Root\install\lib\prefix.js" $Prefix "$Root\database\$f.table.json" $out
  if ($LASTEXITCODE) { Fail "Sustitución de prefijo fallida para la tabla $f (prefijo vacío o marcador restante)." }
  $TableNames[$f] = (Get-Content $out -Raw | ConvertFrom-Json).TableName
}

# ---------- Utilidades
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
  if ($LASTEXITCODE -ne 0) { throw "aws $(@(Redact-AwsArgs $args) -join ' ') falló (código $LASTEXITCODE): $(($o | Out-String).Trim())" }
  ($o | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
}
function AwsTry { $ErrorActionPreference = 'Continue'; $o = & $script:AwsExe @(NativeArgs $args) 2>$null; if ($LASTEXITCODE -eq 0) { if ($o) { $o } else { ' ' } } else { $null } }
function Step($label, [scriptblock]$body) {
  Write-Host $label
  try { . $body } catch { Write-Host "ERROR en el paso '$label': $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}
function Fwd($p) { ($p -replace '\\', '/') }
function WriteText($path, $text) { [IO.File]::WriteAllText($path, $text, $Utf8) }
function WriteJson($path, $obj) { WriteText $path ($obj | ConvertTo-Json -Depth 20 -Compress) }
function Template($file, $map) { $t = Get-Content $file -Raw -Encoding UTF8; foreach ($k in $map.Keys) { $t = $t.Replace($k, $map[$k]) }; $t }

$env:AWS_DEFAULT_REGION = $Region; if ($Profile) { $env:AWS_PROFILE = $Profile }

$functions = 'users', 'admin', 'auth_trigger', 'cases', 'sightings', 'poster', 'publisher', 'notifier', 'report', 'jasper_renderer', 'info-content'
$fnName = @{}; foreach ($f in $functions) { $fnName[$f] = "$Prefix-$($f -replace '_','-')" }
$JavaFunctions = 'jasper_renderer'   # el resto son Node.js 20
$Collection = "$Prefix-faces"
$OutFile = "$PSScriptRoot\.outputs.json"
$Outputs = @{}
if (Test-Path $OutFile) { (Get-Content $OutFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $Outputs[$_.Name] = $_.Value } }

$Account = $null; $Bucket = $null; $PoolId = $null; $PoolArn = $null; $ClientId = $null
Step '[1/10] Cuenta de AWS' {
  $script:Account = (Aws sts get-caller-identity --query Account --output text).Trim()
  $script:Bucket = "$Prefix-media-$($script:Account)"
  Write-Host "  Cuenta $($script:Account), región $Region, prefijo $Prefix"
}
$Account = $script:Account; $Bucket = $script:Bucket

# ---------- 2. S3
Step '[2/10] S3' {
  if (-not (AwsTry s3api head-bucket --bucket $Bucket)) {
    if ($Region -eq 'us-east-1') { Aws s3api create-bucket --bucket $Bucket | Out-Null }
    else { Aws s3api create-bucket --bucket $Bucket --create-bucket-configuration "LocationConstraint=$Region" | Out-Null }
  }
  Aws s3api put-public-access-block --bucket $Bucket --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true' | Out-Null
  Aws s3api put-bucket-encryption --bucket $Bucket --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' | Out-Null
  WriteJson "$Build\s3cors.json" @{ CORSRules = @(@{ AllowedOrigins = @($CorsOrigin); AllowedMethods = @('PUT', 'GET'); AllowedHeaders = @('*'); MaxAgeSeconds = 3000 }) }
  Aws s3api put-bucket-cors --bucket $Bucket --cors-configuration "file://$(Fwd "$Build\s3cors.json")" | Out-Null
}

# ---------- 3. DynamoDB
Step '[3/10] DynamoDB (8 tablas)' {
  foreach ($f in $TableFiles) {
    $name = $TableNames[$f]
    if (-not (AwsTry dynamodb describe-table --table-name $name)) {
      Aws dynamodb create-table --cli-input-json "file://$(Fwd "$Build\$f.table.json")" | Out-Null
      Aws dynamodb wait table-exists --table-name $name
      Write-Host "  tabla creada: $name"
    } else { Write-Host "  tabla existente: $name" }
  }
  # Semilla de contenido del sitio: solo si la tabla esta vacia (no pisa ediciones del administrador)
  $scCount = [int](Aws dynamodb scan --table-name $TableNames['site-content'] --select COUNT --query Count --output text).Trim()
  if ($scCount -eq 0) {
    Write-Host '  site-content vacia: cargando semilla'
    & "$PSScriptRoot\seed-site-content.ps1"
    if ($LASTEXITCODE -ne 0) { throw "seed-site-content.ps1 termino con el codigo $LASTEXITCODE" }
  } else { Write-Host "  site-content ya tiene $scCount elementos: no se carga la semilla" }
  $vt = $TableNames['verifications']
  $ttl = (Aws dynamodb describe-time-to-live --table-name $vt --query 'TimeToLiveDescription.TimeToLiveStatus' --output text).Trim()
  if ($ttl -in 'ENABLED', 'ENABLING') { Write-Host "  TTL ya activo en $vt" }
  else {
    Aws dynamodb update-time-to-live --table-name $vt --time-to-live-specification 'Enabled=true,AttributeName=ttl' | Out-Null
    Write-Host "  TTL activado en $vt (atributo ttl)"
  }
}

# ==========================================================================
# SINCRONIZACIÓN ORACLE (condicional por $OracleSyncEnabled)
# Tareas 9.6 y 9.7 agregan aquí abajo, en este orden: Wallet bucket, secretos, DLQ, SNS y alarmas,
# (roles, empaquetado y Lambdas se integran en los pasos 6 a 8), ESM, backfill y Scheduler.
# Variables disponibles: $SyncEnabled, $WalletKey, $WalletBucket, $SyncDlqName, $SyncDlqArn.
# ==========================================================================
$WalletBucket = ''; $SyncDlqName = ''; $SyncDlqArn = ''
if ($SyncEnabled) {
  $WalletBucket = "$Prefix-oracle-wallet-$Account"
  $SyncDlqName = "$Prefix-sync-dlq"
  $SyncDlqArn = "arn:aws:sqs:${Region}:${Account}:$SyncDlqName"

  Step '[Oracle 1/2] Streams de DynamoDB (cases, sightings, history)' {
    foreach ($f in 'cases', 'sightings', 'history') {
      $name = $TableNames[$f]
      $viewType = (Aws dynamodb describe-table --table-name $name --query 'Table.StreamSpecification.StreamViewType' --output text).Trim()
      $enabled = (Aws dynamodb describe-table --table-name $name --query 'Table.StreamSpecification.StreamEnabled' --output text).Trim()
      if ($enabled -eq 'True' -and $viewType -eq 'NEW_AND_OLD_IMAGES') { Write-Host "  stream conservado: $name"; continue }
      if ($enabled -eq 'True') {
        throw "La tabla $name ya tiene un stream con StreamViewType '$viewType'. Se requiere NEW_AND_OLD_IMAGES; cambiarlo exige deshabilitar el stream y se perderían los registros pendientes. Ajuste el stream manualmente y vuelva a ejecutar."
      }
      Aws dynamodb update-table --table-name $name --stream-specification 'StreamEnabled=true,StreamViewType=NEW_AND_OLD_IMAGES' | Out-Null
      Aws dynamodb wait table-exists --table-name $name
      Write-Host "  stream habilitado: $name"
    }
  }

  Step '[Oracle 2/2] Instalación del esquema BELENSTAR (oracle-install.ps1)' {
    $oracleArgs = @{
      SchemaPassword = (ConvertTo-SecureString -String ([string]$OracleAppPassword) -AsPlainText -Force)
      ReaderPassword = (ConvertTo-SecureString -String ([string]$OracleReaderPassword) -AsPlainText -Force)
      WalletZipPath  = $OracleWalletZipPath
      WalletPassword = (ConvertTo-SecureString -String ([string]$OracleWalletPassword) -AsPlainText -Force)
      ServiceName    = $OracleServiceName
      AdminUser      = $OracleAdminUser
      AdminPassword  = (ConvertTo-SecureString -String ([string]$OracleAdminPassword) -AsPlainText -Force)
    }
    if (([string]$OracleResetSchemaPassword).Trim().ToLowerInvariant() -eq 'true') { $oracleArgs['ResetPassword'] = $true }
    & "$PSScriptRoot\oracle-install.ps1" @oracleArgs
    if ($LASTEXITCODE -ne 0) { throw "oracle-install.ps1 terminó con el código $LASTEXITCODE; no se crean secretos, Lambdas ni mapeos de eventos." }
  }

  # ---- Recursos AWS de sincronización (9.6): Wallet_Bucket, secretos y DLQ
  $SyncDlqUrl = ''; $SecretWalletName = "$Prefix/oracle/wallet-password"; $SecretAppName = "$Prefix/oracle/app-credentials"
  $SecretWalletArn = ''; $SecretAppArn = ''
  Step '[Oracle 3/3] Wallet bucket, secretos y DLQ' {
    # Wallet_Bucket: privado, cifrado, versionado y solo TLS
    if (-not (AwsTry s3api head-bucket --bucket $WalletBucket)) {
      if ($Region -eq 'us-east-1') { Aws s3api create-bucket --bucket $WalletBucket | Out-Null }
      else { Aws s3api create-bucket --bucket $WalletBucket --create-bucket-configuration "LocationConstraint=$Region" | Out-Null }
      Write-Host "  bucket creado: $WalletBucket"
    } else { Write-Host "  bucket existente: $WalletBucket" }
    Aws s3api put-public-access-block --bucket $WalletBucket --public-access-block-configuration 'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true' | Out-Null
    Aws s3api put-bucket-encryption --bucket $WalletBucket --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' | Out-Null
    Aws s3api put-bucket-versioning --bucket $WalletBucket --versioning-configuration 'Status=Enabled' | Out-Null
    WriteJson "$Build\wallet-bucket-policy.json" @{
      Version = '2012-10-17'
      Statement = @(@{
        Sid = 'DenyInsecureTransport'; Effect = 'Deny'; Principal = '*'; Action = 's3:*'
        Resource = @("arn:aws:s3:::$WalletBucket", "arn:aws:s3:::$WalletBucket/*")
        Condition = @{ Bool = @{ 'aws:SecureTransport' = 'false' } }
      })
    }
    Aws s3api put-bucket-policy --bucket $WalletBucket --policy "file://$(Fwd "$Build\wallet-bucket-policy.json")" | Out-Null

    # Subida del Wallet (se omite si el contenido no cambió, para no acumular versiones)
    $walletPath = (Resolve-Path -LiteralPath $OracleWalletZipPath).Path
    $md5 = (Get-FileHash -LiteralPath $walletPath -Algorithm MD5).Hash.ToLowerInvariant()
    $etag = AwsTry s3api head-object --bucket $WalletBucket --key $WalletKey --query ETag --output text
    if ($etag -and $etag.Trim().Trim('"') -eq $md5) { Write-Host "  Wallet sin cambios: $WalletKey" }
    else {
      Aws s3api put-object --bucket $WalletBucket --key $WalletKey --body $walletPath --server-side-encryption AES256 | Out-Null
      Write-Host "  Wallet subido: $WalletKey"
    }

    # Secretos: el valor viaja por un archivo temporal (nunca por argumento ni salida) que se elimina siempre
    $secrets = @(
      @{ Name = $SecretWalletName; Value = [string]$OracleWalletPassword; Var = 'SecretWalletArn' }
      @{ Name = $SecretAppName; Value = (@{ user = 'BELENSTAR'; password = [string]$OracleAppPassword } | ConvertTo-Json -Compress); Var = 'SecretAppArn' }
    )
    foreach ($s in $secrets) {
      $tmp = "$Build\secret-$([guid]::NewGuid().ToString('N')).tmp"
      try {
        WriteText $tmp $s.Value
        if (AwsTry secretsmanager describe-secret --secret-id $s.Name) {
          Aws secretsmanager put-secret-value --secret-id $s.Name --secret-string "file://$(Fwd $tmp)" | Out-Null
          Write-Host "  secreto actualizado: $($s.Name)"
        } else {
          Aws secretsmanager create-secret --name $s.Name --secret-string "file://$(Fwd $tmp)" | Out-Null
          Write-Host "  secreto creado: $($s.Name)"
        }
      } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
      Set-Variable -Name $s.Var -Value (Aws secretsmanager describe-secret --secret-id $s.Name --query ARN --output text).Trim() -Scope Script
    }

    # DLQ: cifrada con SSE de SQS y retención de 14 días
    WriteJson "$Build\sync-dlq-attrs.json" @{ SqsManagedSseEnabled = 'true'; MessageRetentionPeriod = '1209600' }
    Aws sqs create-queue --queue-name $SyncDlqName --attributes "file://$(Fwd "$Build\sync-dlq-attrs.json")" | Out-Null
    $script:SyncDlqUrl = (Aws sqs get-queue-url --queue-name $SyncDlqName --query QueueUrl --output text).Trim()
    Write-Host "  DLQ lista: $SyncDlqName"

    $Outputs['walletBucket'] = $WalletBucket
    $Outputs['syncDlqUrl'] = $script:SyncDlqUrl
    $Outputs['walletPasswordSecretArn'] = $SecretWalletArn
    $Outputs['appCredentialsSecretArn'] = $SecretAppArn
  }
}
# ---------- fin del bloque Oracle (inicio); 9.7 continúa con ESM, alarmas, backfill y Scheduler

# Funciones de sincronización: se suman a las demás para reutilizar roles, empaquetado y despliegue (pasos 6 a 8)
$SyncFunctions = @()
if ($SyncEnabled) {
  $SyncFunctions = @('replicator', 'backfiller', 'reconciler')
  foreach ($f in $SyncFunctions) { $fnName[$f] = "$Prefix-$f" }
  $functions = @($functions) + $SyncFunctions
}

# ---------- 4. Rekognition
Step '[4/10] Rekognition' {
  if (-not (AwsTry rekognition describe-collection --collection-id $Collection)) {
    Aws rekognition create-collection --collection-id $Collection | Out-Null
    Write-Host "  colección creada: $Collection"
  } else { Write-Host "  colección existente: $Collection" }
}

# ---------- 5. Cognito (pool sin triggers, cliente y grupos)
# Atributos estándar de Cognito (OIDC) y atributos personalizados que el cliente usa como custom:*
$StdAttrNames = 'address', 'birthdate', 'email', 'family_name', 'gender', 'given_name', 'locale', 'middle_name', 'name', 'nickname', 'phone_number', 'picture', 'preferred_username', 'profile', 'updated_at', 'website', 'zoneinfo'
$UserPoolSchema = @(((Get-Content "$Root\cognito\user-pool.json" -Raw -Encoding UTF8) | ConvertFrom-Json).Schema)
$CustomAttrNames = @(((Get-Content "$Root\cognito\app-client.json" -Raw -Encoding UTF8) | ConvertFrom-Json).ReadAttributes | Where-Object { $_ -like 'custom:*' } | ForEach-Object { $_.Substring(7) })
Step '[5/10] Cognito' {
  $pid_ = $Outputs['userPoolId']
  if ($pid_ -and -not (AwsTry cognito-idp describe-user-pool --user-pool-id $pid_)) { $pid_ = $null }
  if (-not $pid_) {
    $found = (Aws cognito-idp list-user-pools --max-results 60 --query "UserPools[?Name=='$Prefix-users'].Id | [0]" --output text).Trim()
    if ($found -and $found -ne 'None') { $pid_ = $found }
  }
  if (-not $pid_) {
    $pool = (Template "$Root\cognito\user-pool.json" @{ '__PREFIX__' = $Prefix }) | ConvertFrom-Json
    $pool.PSObject.Properties.Remove('LambdaConfig')   # los triggers se asignan después de crear las Lambdas
    # Un atributo personalizado con nombre de atributo estándar (p. ej. "profile") se crearía como estándar: se agrega después como custom:*
    $pool.Schema = @($pool.Schema | Where-Object { -not ($CustomAttrNames -contains $_.Name -and $StdAttrNames -contains $_.Name) })
    WriteJson "$Build\user-pool.json" $pool
    $pid_ = (Aws cognito-idp create-user-pool --cli-input-json "file://$(Fwd "$Build\user-pool.json")" --query 'UserPool.Id' --output text).Trim()
    Write-Host "  pool creado: $pid_"
  } else { Write-Host "  pool existente: $pid_" }
  $script:PoolId = $pid_
  $script:PoolArn = "arn:aws:cognito-idp:${Region}:${Account}:userpool/$pid_"
  # Atributos personalizados (custom:*) que usa el cliente: se agregan los que falten (también corrige pools existentes)
  $have = @((Aws cognito-idp describe-user-pool --user-pool-id $pid_ --query 'UserPool.SchemaAttributes[].Name' --output json) | ConvertFrom-Json | ForEach-Object { $_ })
  $missing = @($UserPoolSchema | Where-Object { $CustomAttrNames -contains $_.Name -and $have -notcontains "custom:$($_.Name)" })
  if ($missing.Count) {
    WriteJson "$Build\custom-attributes.json" @{ UserPoolId = $pid_; CustomAttributes = $missing }
    Aws cognito-idp add-custom-attributes --cli-input-json "file://$(Fwd "$Build\custom-attributes.json")" | Out-Null
    Write-Host "  atributos personalizados agregados: $(($missing | ForEach-Object { "custom:$($_.Name)" }) -join ', ')"
  }

  $client = (Template "$Root\cognito\app-client.json" @{ '__PREFIX__' = $Prefix }) | ConvertFrom-Json
  $cid = $Outputs['appClientId']
  if ($cid -and -not (AwsTry cognito-idp describe-user-pool-client --user-pool-id $pid_ --client-id $cid)) { $cid = $null }
  if (-not $cid) {
    $found = (Aws cognito-idp list-user-pool-clients --user-pool-id $pid_ --max-results 60 --query "UserPoolClients[?ClientName=='$($client.ClientName)'].ClientId | [0]" --output text).Trim()
    if ($found -and $found -ne 'None') { $cid = $found }
  }
  if ($cid) {
    $client | Add-Member -NotePropertyName UserPoolId -NotePropertyValue $pid_ -Force
    $client | Add-Member -NotePropertyName ClientId -NotePropertyValue $cid -Force
    $client.PSObject.Properties.Remove('GenerateSecret')
    WriteJson "$Build\app-client.json" $client
    Aws cognito-idp update-user-pool-client --cli-input-json "file://$(Fwd "$Build\app-client.json")" | Out-Null
  } else {
    WriteJson "$Build\app-client.json" $client
    $cid = (Aws cognito-idp create-user-pool-client --user-pool-id $pid_ --cli-input-json "file://$(Fwd "$Build\app-client.json")" --query 'UserPoolClient.ClientId' --output text).Trim()
  }
  $script:ClientId = $cid
  foreach ($g in (Get-Content "$Root\cognito\groups.json" -Raw -Encoding UTF8 | ConvertFrom-Json)) {
    if (-not (AwsTry cognito-idp get-group --user-pool-id $pid_ --group-name $g.GroupName)) {
      Aws cognito-idp create-group --user-pool-id $pid_ --group-name $g.GroupName --description $g.Description --precedence $g.Precedence | Out-Null
    }
  }
  $Outputs['userPoolId'] = $pid_; $Outputs['appClientId'] = $cid
}
$PoolId = $script:PoolId; $PoolArn = $script:PoolArn; $ClientId = $script:ClientId

# ---------- 6. IAM: un rol por Lambda
$RoleArn = @{}
Step '[6/10] IAM (un rol por Lambda)' {
  $policies = (Template "$PSScriptRoot\iam-policy.json" @{
    '__REGION__' = $Region; '__ACCOUNT__' = $Account; '__PREFIX__' = $Prefix; '__BUCKET__' = $Bucket
    '__USER_POOL_ID__' = $PoolId; '__REKOGNITION_COLLECTION__' = $Collection
    '__WALLET_BUCKET__' = $WalletBucket; '__WALLET_KEY__' = $WalletKey; '__DLQ_ARN__' = $SyncDlqArn
  }) | ConvertFrom-Json
  if ($SyncEnabled) {
    # Monitor de sincronización: la Admin lee el Wallet y los secretos de Oracle (solo lectura, mismos recursos que la Replicator)
    $policies.admin.Statement = @($policies.admin.Statement) + @($policies.replicator.Statement | Where-Object { $_.Sid -in 'WalletRead', 'OracleSecrets' })
  }
  $created = $false
  foreach ($fn in $functions) {
    $role = "$($fnName[$fn])-role"
    $doc = $policies.$fn
    if (-not $doc) { throw "iam-policy.json no tiene documento para '$fn'" }
    if (-not (AwsTry iam get-role --role-name $role)) {
      Aws iam create-role --role-name $role --assume-role-policy-document "file://$(Fwd "$PSScriptRoot\trust-policy.json")" | Out-Null
      $created = $true
      Write-Host "  rol creado: $role"
    }
    WriteJson "$Build\policy-$fn.json" $doc
    Aws iam put-role-policy --role-name $role --policy-name "$Prefix-inline" --policy-document "file://$(Fwd "$Build\policy-$fn.json")" | Out-Null
    Aws iam attach-role-policy --role-name $role --policy-arn 'arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole' | Out-Null
    $script:RoleArn[$fn] = "arn:aws:iam::${Account}:role/$role"
  }
  if ($created) { Write-Host '  esperando propagación de roles...'; Start-Sleep 12 }
}

# ---------- 7. Empaquetado de Lambdas
Step '[7/10] Empaquetando Lambdas' {
  $fontDir = "$Root\lambdas\poster\fonts"; New-Item -ItemType Directory -Force $fontDir | Out-Null
  foreach ($pair in @(@('NotoSans-Regular.ttf', $FontRegularUrl), @('NotoSans-Bold.ttf', $FontBoldUrl))) {
    if ($pair[1] -and -not (Test-Path "$fontDir\$($pair[0])")) {
      try { Invoke-WebRequest $pair[1] -OutFile "$fontDir\$($pair[0])" } catch { Write-Warning "No se pudo descargar $($pair[0]); coloque un .ttf manualmente en $fontDir" }
    }
  }
  if (-not (Get-ChildItem $fontDir -Filter *.ttf -ErrorAction SilentlyContinue)) { throw "No hay fuentes .ttf en $fontDir (el cartel las necesita)" }
  foreach ($fn in $functions) {
    if ($JavaFunctions -contains $fn) {
      # Lambda Java: Maven compila las plantillas Jasper y arma target\<proyecto>.zip (clases + lib/).
      $proj = "$Root\lambdas\$($fn -replace '_','-')"
      $env:JAVA_HOME = $BuildJavaHome
      Push-Location $proj
      try { & cmd /c 'mvn -q -B -DskipTests clean package'; if ($LASTEXITCODE) { throw "Maven falló en $fn" } } finally { Pop-Location }
      $built = "$proj\target\$($fn -replace '_','-').zip"
      if (-not (Test-Path $built)) { throw "No se generó $built" }
      Copy-Item $built "$Build\$fn.zip" -Force
      continue
    }
    $dir = "$Build\$fn"; if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    Copy-Item -Recurse "$Root\lambdas\$fn" $dir
    Copy-Item -Recurse "$Root\lambdas\shared" "$dir\shared"
    # Algunas Lambdas importan '../shared'; en el paquete shared vive junto a index.js.
    $idx = "$dir\index.js"
    $src = Get-Content $idx -Raw -Encoding UTF8
    WriteText $idx ($src.Replace("require('../shared/", "require('./shared/").Replace('require("../shared/', 'require("./shared/'))
    if ($fn -eq 'poster' -and -not (Get-ChildItem "$dir\fonts" -Filter *.ttf -ErrorAction SilentlyContinue)) { throw 'El paquete poster no incluye lambdas\poster\fonts' }
    if ($fn -eq 'admin' -and $SyncEnabled) {
      # Monitor de sincronización: solo con Oracle habilitado se empaquetan oracledb y sus dependencias (copia de build, no el fuente)
      $pkgPath = "$dir\package.json"
      $pkg = Get-Content $pkgPath -Raw -Encoding UTF8 | ConvertFrom-Json
      $repPkg = Get-Content "$Root\lambdas\replicator\package.json" -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($d in 'oracledb', 'fflate', '@aws-sdk/client-secrets-manager') {
        $pkg.dependencies | Add-Member -NotePropertyName $d -NotePropertyValue $repPkg.dependencies.$d -Force
      }
      WriteText $pkgPath ($pkg | ConvertTo-Json -Depth 5)
    }
    if (Test-Path "$dir\package.json") {
      Push-Location $dir
      try { npm install --omit=dev --os=linux --cpu=x64 --libc=glibc --no-audit --no-fund --loglevel=error; if ($LASTEXITCODE) { throw "npm install falló en $fn" } } finally { Pop-Location }
    }
    $zip = "$Build\$fn.zip"; if (Test-Path $zip) { Remove-Item $zip }
    tar -a -c -f $zip -C $dir .
    if ($LASTEXITCODE) { throw "No se pudo crear $zip" }
  }
}

# ---------- 8. Lambdas
Step '[8/10] Lambdas' {
  $common = @{
    TABLE_CASES = $TableNames['cases']; TABLE_HISTORY = $TableNames['history']; TABLE_SIGHTINGS = $TableNames['sightings']
    TABLE_USERS = $TableNames['users']; TABLE_VERIFICATIONS = $TableNames['verifications']
    TABLE_PHONE_CLAIMS = $TableNames['phone-claims']; TABLE_ACTIVITY = $TableNames['activity']; TABLE_SITE_CONTENT = $TableNames['site-content']
    MEDIA_BUCKET = $Bucket; CORS_ORIGIN = $CorsOrigin; PORTAL_URL = $PortalUrl; PUBLIC_CONTACT = $PublicContact
    FN_NOTIFIER = $fnName['notifier']; FN_PUBLISHER = $fnName['publisher']; FN_POSTER = $fnName['poster']
    FN_REPORT_RENDERER = "$($fnName['jasper_renderer']):live"   # alias que apunta a la versión publicada (SnapStart)
  }
  $kapso = @{ KAPSO_MODE = $KapsoModeValue; KAPSO_API_KEY = $KapsoApiKey; KAPSO_PHONE_NUMBER_ID = $KapsoPhoneNumberId; KAPSO_BASE_URL = $KapsoBaseUrl; KAPSO_MESSAGE_LANG = $KapsoMessageLanguage }
  # Facebook: el entorno de la Lambda se reemplaza completo, así que se leen (solo en memoria, nunca se muestran ni se
  # guardan) FB_PAGE_ID y FB_PAGE_TOKEN actuales de publisher para conservarlos cuando no se proporcionan de nuevo.
  $fbExisting = $null
  try {
    $fbJson = Aws lambda get-function-configuration --function-name $fnName['publisher'] --query Environment.Variables --output json 2>$null
    if ($fbJson) { $fbExisting = ($fbJson -join "`n") | ConvertFrom-Json }
  } catch { $fbExisting = $null }
  $fb = Merge-FacebookEnv -PageId $FbPageId -PageToken $FbPageToken -Existing $fbExisting
  $fbExisting = $null
  if ($fb.Missing.Count -gt 0) {
    $fbHints = @{
      FB_PAGE_ID    = 'FB_PAGE_ID: use -FbPageId, la variable de entorno FB_PAGE_ID o $FbPageId en install\config.ps1'
      FB_PAGE_TOKEN = 'FB_PAGE_TOKEN: use -FbPageToken, la variable de entorno FB_PAGE_TOKEN o la solicitud oculta (nunca config.ps1)'
    }
    Write-Warning ("Facebook queda sin configurar en publisher: la publicación responderá not_configured. Falta: " + (($fb.Missing | ForEach-Object { $fbHints[$_] }) -join '; '))
  }
  $extra = @{
    users        = $kapso + @{ VERIFICATION_HMAC_SECRET = $VerificationHmacSecret }
    admin        = @{ USER_POOL_ID = $PoolId }
    auth_trigger = @{}
    cases        = @{ REKOGNITION_COLLECTION = $Collection; AUTO_PUBLISH = $AutoPublish; VERIFICATION_HMAC_SECRET = $VerificationHmacSecret }
    sightings    = @{ MATCH_THRESHOLD = $MatchThreshold }
    'info-content' = @{}
    poster       = @{ FONT_FAMILY = 'Noto Sans' }
    publisher    = $kapso + @{ WHATSAPP_BROADCAST_TO = $WhatsappBroadcastTo; FB_PAGE_ID = $fb.FB_PAGE_ID; FB_PAGE_TOKEN = $fb.FB_PAGE_TOKEN; TIKTOK_ACCESS_TOKEN = $TiktokAccessToken; TIKTOK_POST_MODE = $TiktokPostMode }
    notifier     = $kapso + @{ SES_FROM_EMAIL = $SesFrom; POLICE_EMAILS = $PoliceEmails; POLICE_PHONES = $PolicePhones }
    report       = @{ TZ_NAME = $ReportTimeZone }
    jasper_renderer = @{ JAVA_TOOL_OPTIONS = '-Djava.awt.headless=true -XX:+TieredCompilation -XX:TieredStopAtLevel=1' }
  }
  if ($SyncEnabled) {
    $keepConn = if (([string]$OracleKeepConnection).Trim()) { ([string]$OracleKeepConnection).Trim().ToLowerInvariant() } else { 'true' }
    $syncEnv = @{
      TABLE_CASES = $TableNames['cases']; TABLE_HISTORY = $TableNames['history']; TABLE_SIGHTINGS = $TableNames['sightings']
      WALLET_BUCKET = $WalletBucket; WALLET_KEY = $WalletKey
      SECRET_WALLET_PASSWORD = $SecretWalletName; SECRET_APP_CREDENTIALS = $SecretAppName
      ORACLE_SERVICE_NAME = [string]$OracleServiceName; ORACLE_KEEP_CONNECTION = $keepConn
      SYNC_PREFIX = $Prefix; SYNC_DLQ_URL = $SyncDlqUrl
    }
    if (([string]$OraclePurgeDays).Trim()) { $syncEnv['ORACLE_PURGE_DAYS'] = ([string]$OraclePurgeDays).Trim() }
    foreach ($f in $SyncFunctions) { $extra[$f] = $syncEnv }
    # Admin (monitor de sincronización): solo variables de conexión a Oracle; no lleva TABLE_* de sincronización
    $extra['admin'] = $extra['admin'] + @{
      ORACLE_SYNC_ENABLED = 'true'
      WALLET_BUCKET = $WalletBucket; WALLET_KEY = $WalletKey
      SECRET_WALLET_PASSWORD = $SecretWalletName; SECRET_APP_CREDENTIALS = $SecretAppName
      ORACLE_SERVICE_NAME = [string]$OracleServiceName; ORACLE_KEEP_CONNECTION = $keepConn
    }
  }
  $spec = @{ users = @(15, 256); admin = @(30, 256); auth_trigger = @(10, 256); cases = @(30, 512); sightings = @(60, 512); poster = @(30, 1024); publisher = @(60, 512); notifier = @(60, 256)
             report = @(60, 512); jasper_renderer = @(60, 1536); 'info-content' = @(10, 256) }   # API Gateway corta a los 29 s
  # Admin con monitor Oracle: 29 s = límite de API Gateway (conexión en frío + consulta de 20 s); 512 MB para el Wallet y oracledb
  if ($SyncEnabled) { $spec['admin'] = @(29, 512) }
  if ($SyncEnabled) { $spec['replicator'] = @(60, 512); $spec['backfiller'] = @(300, 512); $spec['reconciler'] = @(300, 512) }

  foreach ($fn in $functions) {
    $name = $fnName[$fn]
    $vars = @{}
    # Las funciones de sincronización reciben solo sus variables (sin credenciales de Kapso ni de otros servicios)
    if ($SyncFunctions -notcontains $fn) { foreach ($k in $common.Keys) { $vars[$k] = [string]$common[$k] } }
    foreach ($k in $extra[$fn].Keys) { if ($extra[$fn][$k]) { $vars[$k] = [string]$extra[$fn][$k] } }
    $envFile = "$Build\$fn.env.json"
    WriteJson $envFile @{ Variables = $vars }
    $isJava = $JavaFunctions -contains $fn
    $runtime = if ($isJava) { 'java17' } else { 'nodejs20.x' }
    $handler = if ($isJava) { 'com.belenstar.report.ReportHandler::handleRequest' } else { 'index.handler' }
    $snap = if ($isJava) { @('--snap-start', 'ApplyOn=PublishedVersions') } else { @() }
    try {
      $zipArg = "fileb://$(Fwd "$Build\$fn.zip")"
      if (AwsTry lambda get-function --function-name $name) {
        Aws lambda update-function-code --function-name $name --zip-file $zipArg | Out-Null
        Aws lambda wait function-updated --function-name $name
        Aws lambda update-function-configuration --function-name $name --role $RoleArn[$fn] --timeout $spec[$fn][0] --memory-size $spec[$fn][1] --environment "file://$(Fwd $envFile)" @snap | Out-Null
        Aws lambda wait function-updated --function-name $name
        Write-Host "  actualizada: $name"
      } else {
        for ($i = 1; $true; $i++) {
          try {
            Aws lambda create-function --function-name $name --runtime $runtime --handler $handler --role $RoleArn[$fn] --zip-file $zipArg `
              --timeout $spec[$fn][0] --memory-size $spec[$fn][1] --environment "file://$(Fwd $envFile)" @snap | Out-Null
            break
          } catch { if ($i -ge 4 -or $_.Exception.Message -notmatch 'cannot be assumed') { throw }; Start-Sleep 10 }
        }
        Aws lambda wait function-active --function-name $name
        Write-Host "  creada: $name"
      }
      if ($isJava) {
        # SnapStart solo se aplica a versiones publicadas: la Lambda de reportes invoca el alias "live".
        $ver = (Aws lambda publish-version --function-name $name --query Version --output text).Trim()
        Aws lambda wait published-version-active --function-name $name --qualifier $ver
        if (AwsTry lambda get-alias --function-name $name --name live) {
          Aws lambda update-alias --function-name $name --name live --function-version $ver | Out-Null
        } else {
          Aws lambda create-alias --function-name $name --name live --function-version $ver | Out-Null
        }
        Write-Host "  versión $ver publicada con alias live: $name"
      }
      if ($SyncFunctions -contains $fn) {
        # Retención de logs de 30 días (se crea el grupo si aún no existe)
        AwsTry logs create-log-group --log-group-name "/aws/lambda/$name" | Out-Null
        Aws logs put-retention-policy --log-group-name "/aws/lambda/$name" --retention-in-days 30 | Out-Null
        if ($fn -eq 'replicator') {
          $rc = if (([string]$SyncReservedConcurrency).Trim()) { ([string]$SyncReservedConcurrency).Trim() } else { '1' }
          Aws lambda put-function-concurrency --function-name $name --reserved-concurrent-executions $rc | Out-Null
          Write-Host "  concurrencia reservada ${rc}: $name"
        }
      }
    } finally { Remove-Item $envFile -ErrorAction SilentlyContinue }   # contiene secretos
  }
}

# ==========================================================================
# SINCRONIZACIÓN ORACLE (continuación, 9.7): ESM, alarmas, backfill y Scheduler.
# Se ejecuta solo si $OracleSyncEnabled = 'true' y después de desplegar las Lambdas.
# Nombres: alarmas y programaciones "<prefijo>-sync-*", tema SNS "<prefijo>-sync-alarms",
# rol del Scheduler "<prefijo>-sync-scheduler-role" (destroy.ps1 los elimina por ese prefijo).
# ==========================================================================
if ($SyncEnabled) {
  function SyncNum($value, $default) { $v = ([string]$value).Trim(); if ($v -match '^-?\d+$') { [int]$v } else { $default } }
  $SyncTopicArn = "arn:aws:sns:${Region}:${Account}:$Prefix-sync-alarms"
  $SyncNamePrefix = "$Prefix-sync-"

  Step '[Oracle ESM] Event Source Mappings (cases, sightings, history)' {
    $batchSize = SyncNum $SyncBatchSize 100
    $window = SyncNum $SyncBatchWindowSeconds 5
    $retries = SyncNum $SyncMaxRetryAttempts 5   # -1 = reintentos infinitos
    WriteJson "$Build\sync-esm-destination.json" @{ OnFailure = @{ Destination = $SyncDlqArn } }
    $dest = "file://$(Fwd "$Build\sync-esm-destination.json")"
    foreach ($f in 'cases', 'sightings', 'history') {
      $streamArn = (Aws dynamodb describe-table --table-name $TableNames[$f] --query 'Table.LatestStreamArn' --output text).Trim()
      if (-not $streamArn -or $streamArn -eq 'None') { throw "La tabla $($TableNames[$f]) no tiene stream habilitado." }
      $uuid = (Aws lambda list-event-source-mappings --function-name $fnName['replicator'] --event-source-arn $streamArn --query 'EventSourceMappings[0].UUID' --output text).Trim()
      $common = @('--batch-size', $batchSize, '--maximum-batching-window-in-seconds', $window, '--parallelization-factor', 1,
                  '--function-response-types', 'ReportBatchItemFailures', '--bisect-batch-on-function-error',
                  '--maximum-retry-attempts', $retries, '--maximum-record-age-in-seconds', 86400, '--destination-config', $dest)
      if ($uuid -and $uuid -ne 'None') {
        for ($i = 1; $true; $i++) {   # un mapeo en transición (Creating/Updating) rechaza cambios
          try { Aws lambda update-event-source-mapping --uuid $uuid --function-name $fnName['replicator'] @common | Out-Null; break }
          catch { if ($i -ge 8 -or $_.Exception.Message -notmatch 'ResourceInUse') { throw }; Start-Sleep 10 }
        }
        Write-Host "  mapeo actualizado: $f ($uuid)"
      } else {
        for ($i = 1; $true; $i++) {
          try {
            $uuid = (Aws lambda create-event-source-mapping --function-name $fnName['replicator'] --event-source-arn $streamArn `
              --starting-position TRIM_HORIZON @common --query UUID --output text).Trim()
            break
          } catch { if ($i -ge 4 -or $_.Exception.Message -notmatch 'cannot be assumed|InvalidParameterValue|ResourceConflict') { throw }; Start-Sleep 10 }
        }
        Write-Host "  mapeo creado: $f ($uuid)"
      }
    }
  }

  Step '[Oracle SNS] Tema y suscripción de alarmas' {
    $script:SyncTopicArn = (Aws sns create-topic --name "$Prefix-sync-alarms" --query TopicArn --output text).Trim()
    Write-Host "  tema: $($script:SyncTopicArn)"
    $email = ([string]$SyncAlarmEmail).Trim()
    if ($email) {
      Aws sns subscribe --topic-arn $script:SyncTopicArn --protocol email --notification-endpoint $email | Out-Null
      Write-Host "  suscripción solicitada a $(Format-MaskedValue $email) (SyncAlarmEmail; confirme el correo recibido)"
    }
    $Outputs['syncTopicArn'] = $script:SyncTopicArn
  }

  Step '[Oracle Alarmas] CloudWatch' {
    $actions = @('--alarm-actions', $script:SyncTopicArn)
    $ns = "$Prefix/OracleSync"
    # IteratorAge: umbral 300 s (la métrica está en milisegundos)
    Aws cloudwatch put-metric-alarm --alarm-name "$Prefix-sync-iterator-age" --namespace AWS/Lambda --metric-name IteratorAge `
      --dimensions "Name=FunctionName,Value=$($fnName['replicator'])" --statistic Maximum --period 60 --evaluation-periods 1 `
      --threshold 300000 --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching @actions | Out-Null
    # DLQ con mensajes visibles
    Aws cloudwatch put-metric-alarm --alarm-name "$Prefix-sync-dlq-visible" --namespace AWS/SQS --metric-name ApproximateNumberOfMessagesVisible `
      --dimensions "Name=QueueName,Value=$SyncDlqName" --statistic Maximum --period 60 --evaluation-periods 1 `
      --threshold 0 --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching @actions | Out-Null
    # Errores de la Replicator en 5 minutos
    Aws cloudwatch put-metric-alarm --alarm-name "$Prefix-sync-replicator-errors" --namespace AWS/Lambda --metric-name Errors `
      --dimensions "Name=FunctionName,Value=$($fnName['replicator'])" --statistic Sum --period 300 --evaluation-periods 1 `
      --threshold 0 --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching @actions | Out-Null
    # Fallos de autenticación en Oracle (métrica EMF con dimensión Table, una alarma por tabla)
    foreach ($f in 'cases', 'sightings', 'history') {
      Aws cloudwatch put-metric-alarm --alarm-name "$Prefix-sync-auth-failures-$f" --namespace $ns --metric-name AuthFailures `
        --dimensions "Name=Table,Value=$f" --statistic Sum --period 300 --evaluation-periods 1 `
        --threshold 0 --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching @actions | Out-Null
    }
    Write-Host '  alarmas: iterator-age, dlq-visible, replicator-errors, auth-failures-(cases|sightings|history)'
  }

  Step '[Oracle Backfill] Carga inicial de datos existentes' {
    if (([string]$OracleSkipBackfill).Trim().ToLowerInvariant() -eq 'true') { Write-Host '  omitida ($OracleSkipBackfill = true)'; return }
    $table = 'cases'; $startKey = $null; $total = 0
    $payloadFile = "$Build\backfill-payload.json"; $outFile = "$Build\backfill-out.json"
    try {
      while ($table) {
        $payload = @{ table = $table }
        if ($startKey) { $payload['startKey'] = $startKey }
        WriteJson $payloadFile $payload
        $fe = (Aws lambda invoke --function-name $fnName['backfiller'] --payload "fileb://$(Fwd $payloadFile)" --cli-read-timeout 400 --cli-connect-timeout 60 `
          --query FunctionError --output text $outFile).Trim()
        $res = Get-Content $outFile -Raw | ConvertFrom-Json
        if (($fe -and $fe -ne 'None') -or ($res.PSObject.Properties['ok'] -and $res.ok -eq $false)) {
          throw "El Backfiller falló en la tabla ${table}: $(if ($res.error) { $res.error } else { $fe })"
        }
        $total += [int]$res.applied
        if ($res.done) {
          Write-Host "  tabla completada: $table"
          $table = $res.nextTable; $startKey = $null
        } else {
          $startKey = $res.lastEvaluatedKey
          if (-not $startKey) { throw "El Backfiller no devolvió lastEvaluatedKey para continuar la tabla $table." }
        }
      }
      Write-Host "  registros aplicados: $total"
    } finally { Remove-Item $payloadFile, $outFile -ErrorAction SilentlyContinue }
  }

  Step '[Oracle Scheduler] Reconciliación programada' {
    $expr = ([string]$OracleReconcileSchedule).Trim()
    $schedName = "$Prefix-sync-reconcile"
    $roleName = "$Prefix-sync-scheduler-role"
    if (-not $expr) {
      if (AwsTry scheduler get-schedule --name $schedName) { Aws scheduler delete-schedule --name $schedName | Out-Null; Write-Host "  programación eliminada: $schedName" }
      else { Write-Host '  sin $OracleReconcileSchedule: no se crea programación' }
      return
    }
    $reconcilerArn = "arn:aws:lambda:${Region}:${Account}:function:$($fnName['reconciler'])"
    WriteJson "$Build\sync-scheduler-trust.json" @{
      Version = '2012-10-17'
      Statement = @(@{ Effect = 'Allow'; Principal = @{ Service = 'scheduler.amazonaws.com' }; Action = 'sts:AssumeRole'
        Condition = @{ StringEquals = @{ 'aws:SourceAccount' = $Account } } })
    }
    $roleCreated = $false
    if (-not (AwsTry iam get-role --role-name $roleName)) {
      Aws iam create-role --role-name $roleName --assume-role-policy-document "file://$(Fwd "$Build\sync-scheduler-trust.json")" | Out-Null
      $roleCreated = $true
    }
    WriteJson "$Build\sync-scheduler-policy.json" @{
      Version = '2012-10-17'
      Statement = @(@{ Effect = 'Allow'; Action = 'lambda:InvokeFunction'; Resource = @($reconcilerArn, "${reconcilerArn}:*") })
    }
    Aws iam put-role-policy --role-name $roleName --policy-name "$Prefix-inline" --policy-document "file://$(Fwd "$Build\sync-scheduler-policy.json")" | Out-Null
    if ($roleCreated) { Write-Host '  esperando propagación del rol...'; Start-Sleep 12 }
    WriteJson "$Build\sync-scheduler-target.json" @{ Arn = $reconcilerArn; RoleArn = "arn:aws:iam::${Account}:role/$roleName"; Input = '{}' }
    $verb = if (AwsTry scheduler get-schedule --name $schedName) { 'update-schedule' } else { 'create-schedule' }
    for ($i = 1; $true; $i++) {
      try {
        Aws scheduler $verb --name $schedName --schedule-expression $expr --flexible-time-window 'Mode=OFF' `
          --target "file://$(Fwd "$Build\sync-scheduler-target.json")" --state ENABLED | Out-Null
        break
      } catch { if ($i -ge 4 -or $_.Exception.Message -notmatch 'assume|role|not authorized') { throw }; Start-Sleep 10 }
    }
    Write-Host "  programación lista: $schedName ($expr)"
  }
}

# ---------- 9. Triggers de Cognito
Step '[9/10] Triggers de Cognito' {
  $trigArn = "arn:aws:lambda:${Region}:${Account}:function:$($fnName['auth_trigger'])"
  $pool = (Template "$Root\cognito\user-pool.json" @{
    '__PREFIX__' = $Prefix
    '__PRE_SIGN_UP_LAMBDA_ARN__' = $trigArn; '__POST_CONFIRMATION_LAMBDA_ARN__' = $trigArn
    '__PRE_AUTHENTICATION_LAMBDA_ARN__' = $trigArn; '__POST_AUTHENTICATION_LAMBDA_ARN__' = $trigArn
  }) | ConvertFrom-Json
  $upd = [ordered]@{ UserPoolId = $PoolId; LambdaConfig = $pool.LambdaConfig; Policies = $pool.Policies
    AutoVerifiedAttributes = @($pool.AutoVerifiedAttributes); MfaConfiguration = $pool.MfaConfiguration
    AccountRecoverySetting = $pool.AccountRecoverySetting }
  WriteJson "$Build\user-pool-update.json" $upd
  $poolHash = ($PoolId -replace '[^A-Za-z0-9]', '-')
  foreach ($t in 'PreSignUp', 'PostConfirmation', 'PreAuthentication', 'PostAuthentication') {
    AwsTry lambda add-permission --function-name $fnName['auth_trigger'] --statement-id "cognito-$t-$poolHash" --action lambda:InvokeFunction `
      --principal cognito-idp.amazonaws.com --source-arn $PoolArn | Out-Null
  }
  Aws cognito-idp update-user-pool --cli-input-json "file://$(Fwd "$Build\user-pool-update.json")" | Out-Null
}

# ---------- 10. API Gateway
Step '[10/10] API Gateway' {
  $oas = "$Build\openapi.json"
  & node "$Root\api_gateway\build-openapi.js" $Region $Account $Prefix $PoolArn $oas
  if ($LASTEXITCODE) { throw 'No se pudo generar openapi.json' }
  $ApiId = $Outputs['apiId']
  if ($ApiId -and (AwsTry apigateway get-rest-api --rest-api-id $ApiId)) {
    Aws apigateway put-rest-api --rest-api-id $ApiId --mode overwrite --body "fileb://$(Fwd $oas)" | Out-Null
  } else {
    $ApiId = (Aws apigateway import-rest-api --body "fileb://$(Fwd $oas)" --query id --output text).Trim()
    $Outputs['apiId'] = $ApiId
  }
  foreach ($fn in 'users', 'admin', 'cases', 'sightings', 'poster', 'publisher', 'report', 'info-content') {
    AwsTry lambda add-permission --function-name $fnName[$fn] --statement-id apigw-invoke --action lambda:InvokeFunction `
      --principal apigateway.amazonaws.com --source-arn "arn:aws:execute-api:${Region}:${Account}:$ApiId/*/*/*" | Out-Null
  }
  Aws apigateway create-deployment --rest-api-id $ApiId --stage-name prod | Out-Null
  Aws apigateway update-stage --rest-api-id $ApiId --stage-name prod --patch-operations 'op=replace,path=/*/*/throttling/rateLimit,value=50' 'op=replace,path=/*/*/throttling/burstLimit,value=100' | Out-Null
  $Outputs['apiUrl'] = "https://$ApiId.execute-api.$Region.amazonaws.com/prod"
}

$Outputs['region'] = $Region; $Outputs['prefix'] = $Prefix; $Outputs['bucket'] = $Bucket
WriteText $OutFile ($Outputs | ConvertTo-Json)

Write-Host "`nDespliegue completo."
Write-Host "  API URL:      $($Outputs['apiUrl'])"
Write-Host "  User Pool:    $PoolId"
Write-Host "  App Client:   $ClientId"
Write-Host "  Bucket:       $Bucket"
Write-Host "Siguiente: asigne perfiles con cognito\assign-group.ps1 y valide con install\validate.ps1"
