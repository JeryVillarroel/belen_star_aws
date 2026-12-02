# Pruebas de integración de install\deploy-web.ps1 con shims falsos de aws y flutter (sin llamadas reales).
# Se ejecuta una copia del script en un proceso hijo de PowerShell con los shims al inicio del PATH.
# Uso: Invoke-Pester .\install\deploy-web.Integration.Tests.ps1
BeforeAll {
  $script:ScriptSource = Join-Path $PSScriptRoot 'deploy-web.ps1'
  $script:PsExe = (Get-Process -Id $PID).Path
  if (-not $script:PsExe) { $script:PsExe = 'powershell.exe' }

  $script:Sandbox = Join-Path ([IO.Path]::GetTempPath()) "deploy-web-it-$([guid]::NewGuid().ToString('N'))"
  $installDir = Join-Path $script:Sandbox 'install'
  $flutterDir = Join-Path $script:Sandbox 'flutter_client'
  $script:ShimDir = Join-Path $script:Sandbox 'shims'
  $script:StateDir = Join-Path $script:Sandbox 'state'
  $script:LogFile = Join-Path $script:Sandbox 'calls.log'
  foreach ($d in $installDir, $flutterDir, $script:ShimDir, $script:StateDir) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
  Copy-Item -LiteralPath $script:ScriptSource -Destination (Join-Path $installDir 'deploy-web.ps1')
  Set-Content -LiteralPath (Join-Path $flutterDir 'pubspec.yaml') -Value 'name: fake'
  $script:SandboxScript = Join-Path $installDir 'deploy-web.ps1'

  # aws falso: registra los argumentos y simula el estado de bucket y distribución con archivos.
  $awsPs1 = @'
$line = 'aws ' + ($args -join ' ')
Add-Content -LiteralPath $env:FAKE_LOG -Value $line
$state = $env:FAKE_STATE
$a = @($args)
$svc = $a[0]; $op = $a[1]
if ($svc -eq 'sts') { 'ACCT123456'; exit 0 }
if ($svc -eq 's3api' -and $op -eq 'head-bucket') { if (Test-Path (Join-Path $state 'bucket')) { exit 0 } else { exit 254 } }
if ($svc -eq 's3api' -and $op -eq 'create-bucket') { New-Item -ItemType File -Path (Join-Path $state 'bucket') -Force | Out-Null; exit 0 }
if ($svc -eq 'cloudfront' -and $op -eq 'list-distributions') {
  if (Test-Path (Join-Path $state 'dist')) {
    '{"DistributionList":{"Items":[{"Id":"EDIST1","ARN":"arn:aws:cloudfront::1:distribution/EDIST1","DomainName":"d111.cloudfront.net","Comment":"belen-star-web:test-bucket"}]}}'
  } else { '{"DistributionList":{"Quantity":0}}' }
  exit 0
}
if ($svc -eq 'cloudfront' -and $op -eq 'list-origin-access-controls') { 'None'; exit 0 }
if ($svc -eq 'cloudfront' -and $op -eq 'create-origin-access-control') { 'EOAC1'; exit 0 }
if ($svc -eq 'cloudfront' -and $op -eq 'create-distribution') {
  New-Item -ItemType File -Path (Join-Path $state 'dist') -Force | Out-Null
  '{"Distribution":{"Id":"EDIST1","ARN":"arn:aws:cloudfront::1:distribution/EDIST1","DomainName":"d111.cloudfront.net"}}'
  exit 0
}
if ($svc -eq 'cloudfront' -and $op -eq 'create-invalidation') { 'INV1'; exit 0 }
exit 0
'@
  Set-Content -LiteralPath (Join-Path $script:ShimDir 'aws-shim.ps1') -Value $awsPs1
  Set-Content -LiteralPath (Join-Path $script:ShimDir 'aws.cmd') -Value "@echo off`r`n`"$script:PsExe`" -NoProfile -ExecutionPolicy Bypass -File `"%~dp0aws-shim.ps1`" %*`r`nexit /b %ERRORLEVEL%"

  # flutter falso: registra, y crea build\web (o falla si FAKE_FLUTTER_FAIL=1).
  $flutterPs1 = @'
Add-Content -LiteralPath $env:FAKE_LOG -Value ('flutter ' + ($args -join ' '))
if ($env:FAKE_FLUTTER_FAIL -eq '1') { exit 3 }
$out = Join-Path (Get-Location) 'build\web'
New-Item -ItemType Directory -Path $out -Force | Out-Null
foreach ($f in 'index.html', 'main.dart.js', 'flutter_service_worker.js') { Set-Content -LiteralPath (Join-Path $out $f) -Value 'x' }
exit 0
'@
  Set-Content -LiteralPath (Join-Path $script:ShimDir 'flutter-shim.ps1') -Value $flutterPs1
  Set-Content -LiteralPath (Join-Path $script:ShimDir 'flutter.cmd') -Value "@echo off`r`n`"$script:PsExe`" -NoProfile -ExecutionPolicy Bypass -File `"%~dp0flutter-shim.ps1`" %*`r`nexit /b %ERRORLEVEL%"

  function script:Invoke-Deploy([switch]$FlutterFails) {
    $env:FAKE_LOG = $script:LogFile
    $env:FAKE_STATE = $script:StateDir
    $env:FAKE_FLUTTER_FAIL = if ($FlutterFails) { '1' } else { '0' }
    $oldPath = $env:PATH
    $env:PATH = "$script:ShimDir;$env:PATH"
    try {
      # stdin redirigido: la sesión se considera no interactiva y nunca se pregunta.
      $out = $null | & $script:PsExe -NoProfile -ExecutionPolicy Bypass -File $script:SandboxScript `
        -Region us-east-1 -Profile fake -Prefix belen-star -BucketName test-bucket `
        -ApiBaseUrl https://api.example.com -CognitoPoolId pool1 -CognitoClientId client1 `
        -UrlStrategy path -TileApiKey SECRETKEY123 2>&1
      $code = $LASTEXITCODE
    }
    finally { $env:PATH = $oldPath }
    $calls = if (Test-Path $script:LogFile) { @(Get-Content -LiteralPath $script:LogFile) } else { @() }
    [pscustomobject]@{ ExitCode = $code; Output = (($out | Out-String)); Calls = $calls }
  }
}

AfterAll {
  Remove-Item -LiteralPath $script:Sandbox -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item Env:FAKE_LOG, Env:FAKE_STATE, Env:FAKE_FLUTTER_FAIL -ErrorAction SilentlyContinue
}

Describe 'deploy-web.ps1 de extremo a extremo (aws y flutter simulados)' {
  BeforeEach {
    Remove-Item -LiteralPath $script:LogFile -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $script:StateDir | Remove-Item -Force
    Remove-Item -LiteralPath (Join-Path $script:Sandbox 'flutter_client\build') -Recurse -Force -ErrorAction SilentlyContinue
  }

  Context 'primera ejecución exitosa' {
    It 'ejecuta los pasos en orden y muestra la URL (5.3, 11.5)' {
      $r = Invoke-Deploy
      $r.ExitCode | Should -Be 0
      $r.Output | Should -Match 'https://d111\.cloudfront\.net'
      $r.Output | Should -Not -Match 'SECRETKEY123'
      $idx = @('sts get-caller-identity', 'flutter build web', 'head-bucket', 'create-bucket', 'put-public-access-block',
        'put-bucket-encryption', 'list-distributions', 'create-distribution', 'distribution-deployed',
        'put-bucket-policy', 's3 sync', 's3 cp', 'create-invalidation') | ForEach-Object {
        $p = $_
        $i = 0; foreach ($c in $r.Calls) { if ($c -like "*$p*") { break }; $i++ }
        if ($i -ge $r.Calls.Count) { throw "No se encontró la llamada '$p'" }
        $i
      }
      for ($k = 1; $k -lt $idx.Count; $k++) { $idx[$k] | Should -BeGreaterThan $idx[$k - 1] }
      # Pasos numerados 1..8 en orden.
      $nums = [regex]::Matches($r.Output, '\[(\d)/8\]') | ForEach-Object { [int]$_.Groups[1].Value }
      ($nums -join ',') | Should -Be '1,2,3,4,5,6,7,8'
    }
  }

  Context 'fallo de la compilación' {
    It 'termina con error y no llama a S3 ni CloudFront (5.3, 8.6)' {
      $r = Invoke-Deploy -FlutterFails
      $r.ExitCode | Should -Be 3
      @($r.Calls | Where-Object { $_ -like 'flutter*' }).Count | Should -Be 1
      @($r.Calls | Where-Object { $_ -match '^aws (s3|s3api|cloudfront)\b' }).Count | Should -Be 0
    }
  }

  Context 're-ejecución' {
    It 'reutiliza el bucket y la distribución existentes (9.1, 9.2, 9.5)' {
      (Invoke-Deploy).ExitCode | Should -Be 0
      Remove-Item -LiteralPath $script:LogFile -Force
      $r = Invoke-Deploy
      $r.ExitCode | Should -Be 0
      @($r.Calls | Where-Object { $_ -like '*create-bucket*' }).Count | Should -Be 0
      @($r.Calls | Where-Object { $_ -like '*create-distribution*' }).Count | Should -Be 0
      @($r.Calls | Where-Object { $_ -like '*create-origin-access-control*' }).Count | Should -Be 0
      @($r.Calls | Where-Object { $_ -like '*distribution-deployed*' }).Count | Should -Be 0
      @($r.Calls | Where-Object { $_ -like '*put-bucket-policy*' }).Count | Should -Be 1
      @($r.Calls | Where-Object { $_ -like '*create-invalidation*' }).Count | Should -Be 1
      $r.Output | Should -Match 'ya existe'
      $r.Output | Should -Match 'Reutilizando la distribución EDIST1'
    }
  }
}
