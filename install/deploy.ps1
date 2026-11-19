# Despliegue completo con AWS CLI. Idempotente: se puede ejecutar varias veces.
# Requisitos: AWS CLI v2 configurado, Node.js 20+ y npm, tar (incluido en Windows 10+),
# y para la Lambda Java de reportes (JasperReports): JDK 17 o superior y Apache Maven 3.9+.
# Maven usa $JavaHome de install\config.ps1 (o la variable de entorno JAVA_HOME) para compilar.
# Uso: .\install\deploy.ps1
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Utf8 = New-Object Text.UTF8Encoding($false)

function Fail($msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

# ---------- 0. Validación local (ninguna llamada a AWS antes de terminar este bloque)
if (-not (Test-Path "$PSScriptRoot\config.ps1")) { Fail 'Falta install\config.ps1. Copie install\config.example.ps1 a install\config.ps1 y complételo.' }
. "$PSScriptRoot\config.ps1"
$required = [ordered]@{
  Region = $Region; Prefix = $Prefix; CorsOrigin = $CorsOrigin
  KapsoApiKey = $KapsoApiKey; KapsoPhoneNumberId = $KapsoPhoneNumberId
  KapsoVerifyTemplateId = $KapsoVerifyTemplateId; VerificationHmacSecret = $VerificationHmacSecret
  ValidationWhatsappPhone = $ValidationWhatsappPhone
}
$empty = @($required.Keys | Where-Object { -not ([string]$required[$_]).Trim() })
if ($empty.Count) { Fail "Valores obligatorios vacíos en install\config.ps1: $($empty -join ', ')" }
if ($Prefix -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail 'Prefix inválido: use minúsculas, números y guiones.' }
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
$TableFiles = 'cases', 'history', 'sightings', 'users', 'verifications', 'activity', 'phone-claims'
$TableNames = @{}
foreach ($f in $TableFiles) {
  $out = "$Build\$f.table.json"
  & node "$Root\install\lib\prefix.js" $Prefix "$Root\database\$f.table.json" $out
  if ($LASTEXITCODE) { Fail "Sustitución de prefijo fallida para la tabla $f (prefijo vacío o marcador restante)." }
  $TableNames[$f] = (Get-Content $out -Raw | ConvertFrom-Json).TableName
}

# ---------- Utilidades
function Aws {
  $ErrorActionPreference = 'Continue'
  $o = & aws @args 2>&1
  if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') falló: $(($o | Out-String).Trim())" }
  ($o | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] }) -join "`n"
}
function AwsTry { $ErrorActionPreference = 'Continue'; $o = & aws @args 2>$null; if ($LASTEXITCODE -eq 0) { if ($o) { $o } else { ' ' } } else { $null } }
function Step($label, [scriptblock]$body) {
  Write-Host $label
  try { . $body } catch { Write-Host "ERROR en el paso '$label': $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}
function Fwd($p) { ($p -replace '\\', '/') }
function WriteText($path, $text) { [IO.File]::WriteAllText($path, $text, $Utf8) }
function WriteJson($path, $obj) { WriteText $path ($obj | ConvertTo-Json -Depth 20 -Compress) }
function Template($file, $map) { $t = Get-Content $file -Raw -Encoding UTF8; foreach ($k in $map.Keys) { $t = $t.Replace($k, $map[$k]) }; $t }

$env:AWS_DEFAULT_REGION = $Region; if ($Profile) { $env:AWS_PROFILE = $Profile }

$functions = 'users', 'admin', 'auth_trigger', 'cases', 'sightings', 'poster', 'publisher', 'notifier', 'report', 'jasper_renderer'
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
Step '[3/10] DynamoDB (7 tablas)' {
  foreach ($f in $TableFiles) {
    $name = $TableNames[$f]
    if (-not (AwsTry dynamodb describe-table --table-name $name)) {
      Aws dynamodb create-table --cli-input-json "file://$(Fwd "$Build\$f.table.json")" | Out-Null
      Aws dynamodb wait table-exists --table-name $name
      Write-Host "  tabla creada: $name"
    } else { Write-Host "  tabla existente: $name" }
  }
  $vt = $TableNames['verifications']
  $ttl = (Aws dynamodb describe-time-to-live --table-name $vt --query 'TimeToLiveDescription.TimeToLiveStatus' --output text).Trim()
  if ($ttl -in 'ENABLED', 'ENABLING') { Write-Host "  TTL ya activo en $vt" }
  else {
    Aws dynamodb update-time-to-live --table-name $vt --time-to-live-specification 'Enabled=true,AttributeName=ttl' | Out-Null
    Write-Host "  TTL activado en $vt (atributo ttl)"
  }
}

# ---------- 4. Rekognition
Step '[4/10] Rekognition' {
  if (-not (AwsTry rekognition describe-collection --collection-id $Collection)) {
    Aws rekognition create-collection --collection-id $Collection | Out-Null
    Write-Host "  colección creada: $Collection"
  } else { Write-Host "  colección existente: $Collection" }
}

# ---------- 5. Cognito (pool sin triggers, cliente y grupos)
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
    WriteJson "$Build\user-pool.json" $pool
    $pid_ = (Aws cognito-idp create-user-pool --cli-input-json "file://$(Fwd "$Build\user-pool.json")" --query 'UserPool.Id' --output text).Trim()
    Write-Host "  pool creado: $pid_"
  } else { Write-Host "  pool existente: $pid_" }
  $script:PoolId = $pid_
  $script:PoolArn = "arn:aws:cognito-idp:${Region}:${Account}:userpool/$pid_"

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
  }) | ConvertFrom-Json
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
    TABLE_PHONE_CLAIMS = $TableNames['phone-claims']; TABLE_ACTIVITY = $TableNames['activity']
    MEDIA_BUCKET = $Bucket; CORS_ORIGIN = $CorsOrigin; PORTAL_URL = $PortalUrl; PUBLIC_CONTACT = $PublicContact
    FN_NOTIFIER = $fnName['notifier']; FN_PUBLISHER = $fnName['publisher']; FN_POSTER = $fnName['poster']
    FN_REPORT_RENDERER = "$($fnName['jasper_renderer']):live"   # alias que apunta a la versión publicada (SnapStart)
  }
  $kapso = @{ KAPSO_API_KEY = $KapsoApiKey; KAPSO_PHONE_NUMBER_ID = $KapsoPhoneNumberId; KAPSO_BASE_URL = $KapsoBaseUrl }
  $extra = @{
    users        = $kapso + @{ KAPSO_VERIFY_TEMPLATE_ID = $KapsoVerifyTemplateId; VERIFICATION_HMAC_SECRET = $VerificationHmacSecret }
    admin        = @{ USER_POOL_ID = $PoolId }
    auth_trigger = @{}
    cases        = @{ REKOGNITION_COLLECTION = $Collection; AUTO_PUBLISH = $AutoPublish; VERIFICATION_HMAC_SECRET = $VerificationHmacSecret }
    sightings    = @{ MATCH_THRESHOLD = $MatchThreshold }
    poster       = @{ FONT_FAMILY = 'Noto Sans' }
    publisher    = $kapso + @{ WHATSAPP_BROADCAST_TO = $WhatsappBroadcastTo; FB_PAGE_ID = $FbPageId; FB_PAGE_TOKEN = $FbPageToken; TIKTOK_ACCESS_TOKEN = $TiktokAccessToken; TIKTOK_POST_MODE = $TiktokPostMode }
    notifier     = $kapso + @{ SES_FROM_EMAIL = $SesFrom; POLICE_EMAILS = $PoliceEmails; POLICE_PHONES = $PolicePhones }
    report       = @{ TZ_NAME = $ReportTimeZone }
    jasper_renderer = @{ JAVA_TOOL_OPTIONS = '-Djava.awt.headless=true -XX:+TieredCompilation -XX:TieredStopAtLevel=1' }
  }
  $spec = @{ users = @(15, 256); admin = @(30, 256); auth_trigger = @(10, 256); cases = @(30, 512); sightings = @(60, 512); poster = @(30, 1024); publisher = @(60, 512); notifier = @(60, 256)
             report = @(60, 512); jasper_renderer = @(60, 1536) }   # API Gateway corta a los 29 s

  foreach ($fn in $functions) {
    $name = $fnName[$fn]
    $vars = @{}; foreach ($k in $common.Keys) { $vars[$k] = [string]$common[$k] }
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
    } finally { Remove-Item $envFile -ErrorAction SilentlyContinue }   # contiene secretos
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
  foreach ($fn in 'users', 'admin', 'cases', 'sightings', 'poster', 'publisher', 'report') {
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
