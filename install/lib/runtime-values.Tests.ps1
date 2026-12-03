# Pruebas de preservación (Property 2) de la spec config-secrets-runtime-prompt.
# Capturan el comportamiento que NO debe cambiar con la corrección. Pasan en el código sin corregir y no
# dependen de install\lib\runtime-values.ps1 ni de check-config-secrets.ps1. No llaman a AWS, no ejecutan
# deploy.ps1 ni validate.ps1 y no leen install\config.ps1: solo usan valores ficticios generados aquí.
# Uso: Invoke-Pester .\install\lib\runtime-values.Tests.ps1
# **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10, 3.11, 3.12, 3.13**

BeforeAll {
  $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
  $script:InstallDir = Join-Path $script:RepoRoot 'install'
  $script:Utf8 = New-Object Text.UTF8Encoding($false)

  function script:Get-Ast([string]$Path) {
    $tokens = $null; $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
  }
  function script:New-RandomText([int]$Seed, [int]$Min = 1, [int]$Max = 40) {
    $rng = [System.Random]::new($Seed)
    $chars = [char[]]('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.:@+/ ')
    $len = $rng.Next($Min, $Max)
    -join (1..$len | ForEach-Object { $chars[$rng.Next(0, $chars.Length)] })
  }
  # Referencia independiente de HMAC-SHA256 en hexadecimal (no reutiliza Get-CodeHash).
  function script:Get-ReferenceHmac([string]$Secret, [string]$Message) {
    $h = [System.Security.Cryptography.HMACSHA256]::new([Text.Encoding]::UTF8.GetBytes($Secret))
    try { ([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Message))) -replace '-', '').ToLowerInvariant() }
    finally { $h.Dispose() }
  }

  # Carga Get-CodeHash tal cual está en validate.ps1 (sin ejecutar el script).
  $validateAst = Get-Ast (Join-Path $script:InstallDir 'validate.ps1')
  $fn = $validateAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-CodeHash' }, $true)
  if (-not $fn) { throw 'No se encontró Get-CodeHash en install\validate.ps1' }
  . ([scriptblock]::Create($fn.Extent.Text))

  # Ejecuta oracle-settings.ps1 en un ámbito aislado. $Preset simula valores ya cargados desde un archivo de configuración.
  function script:Invoke-OracleSettings([hashtable]$Cli, [hashtable]$Preset = @{}) {
    $file = Join-Path $script:InstallDir 'lib\oracle-settings.ps1'
    & {
      param($OracleCli, $Preset, $file)
      foreach ($k in $Preset.Keys) { Set-Variable -Name $k -Value $Preset[$k] }
      if (-not $Preset.ContainsKey('OracleSyncEnabled')) { $OracleSyncEnabled = 'false' }
      . $file
      @{
        OracleWalletPassword = $OracleWalletPassword; OracleAdminPassword = $OracleAdminPassword
        OracleAppPassword = $OracleAppPassword; OracleReaderPassword = $OracleReaderPassword
      }
    } $Cli $Preset $file
  }
}

Describe 'Preservación: Get-CodeHash (3.13)' {
  It 'devuelve HMAC-SHA256 hexadecimal en minúsculas sobre purpose:sub:phone:code (60 casos generados)' {
    foreach ($i in 1..60) {
      $script:VerificationHmacSecret = New-RandomText (100 + $i) 8 64
      $purpose = @('whatsapp', 'case', 'phone-claim')[$i % 3]
      $sub = New-RandomText (200 + $i) 4 36
      $phone = '+' + (New-RandomText (300 + $i) 8 14)
      $code = '{0:D6}' -f ((Get-Random -SetSeed (400 + $i) -Maximum 1000000))
      $expected = Get-ReferenceHmac $script:VerificationHmacSecret "${purpose}:${sub}:${phone}:${code}"
      $actual = Get-CodeHash $purpose $sub $phone $code
      $actual | Should -BeExactly $expected
      $actual | Should -Match '^[0-9a-f]{64}$'
    }
  }

  It 'cambia el hash si cambia cualquiera de los cuatro campos o el secreto' {
    $script:VerificationHmacSecret = 'secreto-ficticio-A'
    $base = Get-CodeHash 'p' 's' '+1' '123456'
    (Get-CodeHash 'q' 's' '+1' '123456') | Should -Not -BeExactly $base
    (Get-CodeHash 'p' 't' '+1' '123456') | Should -Not -BeExactly $base
    (Get-CodeHash 'p' 's' '+2' '123456') | Should -Not -BeExactly $base
    (Get-CodeHash 'p' 's' '+1' '123457') | Should -Not -BeExactly $base
    $script:VerificationHmacSecret = 'secreto-ficticio-B'
    (Get-CodeHash 'p' 's' '+1' '123456') | Should -Not -BeExactly $base
  }
}

Describe 'Preservación: prioridad de los parámetros de Oracle (3.2)' {
  BeforeEach { Mock Read-Host { throw 'Read-Host no debe invocarse con OracleSyncEnabled=false' } }

  It 'un parámetro de texto gana sobre el valor ya cargado de la configuración (30 casos)' {
    foreach ($i in 1..30) {
      $cli = @{
        OracleWalletPassword = "w-$(New-RandomText (10 + $i))"; OracleAdminPassword = "a-$(New-RandomText (50 + $i))"
        OracleAppPassword = "p-$(New-RandomText (90 + $i))"; OracleReaderPassword = "r-$(New-RandomText (130 + $i))"
      }
      $preset = @{ OracleWalletPassword = 'cfg-w'; OracleAdminPassword = 'cfg-a'; OracleAppPassword = 'cfg-p'; OracleReaderPassword = 'cfg-r' }
      $r = Invoke-OracleSettings $cli $preset
      foreach ($k in $cli.Keys) { $r[$k] | Should -BeExactly $cli[$k] }
    }
  }

  It 'un SecureString se convierte a texto y gana sobre la configuración (20 casos)' {
    foreach ($i in 1..20) {
      $plain = "s-$(New-RandomText (700 + $i) 6 30)"
      $cli = @{ OracleAdminPassword = (ConvertTo-SecureString $plain -AsPlainText -Force) }
      $r = Invoke-OracleSettings $cli @{ OracleAdminPassword = 'cfg-a' }
      $r.OracleAdminPassword | Should -BeExactly $plain
    }
  }

  It 'sin parámetro conserva el valor disponible y las contraseñas ausentes quedan vacías' {
    $r = Invoke-OracleSettings @{} @{ OracleAdminPassword = 'valor-ficticio' }
    $r.OracleAdminPassword | Should -BeExactly 'valor-ficticio'
    $r.OracleWalletPassword | Should -BeExactly ''
    $r.OracleReaderPassword | Should -BeExactly ''
  }

  It 'con OracleSyncEnabled=false no se solicita nada por consola' {
    Invoke-OracleSettings @{} @{} | Out-Null
    Should -Invoke Read-Host -Times 0 -Exactly
  }
}

Describe 'Preservación: despliegue (análisis estático de deploy.ps1; 3.3, 3.8, 3.11)' {
  BeforeAll {
    $script:DeployPath = Join-Path $script:InstallDir 'deploy.ps1'
    $script:DeploySrc = Get-Content -LiteralPath $script:DeployPath -Raw
    $script:DeployAst = Get-Ast $script:DeployPath
  }

  It 'los mapas de variables de entorno por Lambda conservan <env> = <var>' -ForEach @(
    @{ env = 'FB_PAGE_TOKEN'; var = '$fb.FB_PAGE_TOKEN' }
    @{ env = 'FB_PAGE_ID'; var = '$fb.FB_PAGE_ID' }
    @{ env = 'VERIFICATION_HMAC_SECRET'; var = '$VerificationHmacSecret' }
    @{ env = 'KAPSO_API_KEY'; var = '$KapsoApiKey' }
    @{ env = 'KAPSO_MODE'; var = '$KapsoModeValue' }
    @{ env = 'KAPSO_PHONE_NUMBER_ID'; var = '$KapsoPhoneNumberId' }
    @{ env = 'KAPSO_BASE_URL'; var = '$KapsoBaseUrl' }
    @{ env = 'TIKTOK_ACCESS_TOKEN'; var = '$TiktokAccessToken' }
    @{ env = 'POLICE_EMAILS'; var = '$PoliceEmails' }
    @{ env = 'POLICE_PHONES'; var = '$PolicePhones' }
    @{ env = 'SES_FROM_EMAIL'; var = '$SesFrom' }
    @{ env = 'WHATSAPP_BROADCAST_TO'; var = '$WhatsappBroadcastTo' }
  ) {
    $src = $script:DeploySrc
    $src | Should -Match ([regex]::Escape("$env = $var"))
  }

  It 'users y cases reciben VERIFICATION_HMAC_SECRET y publisher recibe FB_PAGE_TOKEN' {
    $script:DeploySrc | Should -Match 'users\s*=\s*\$kapso \+ @\{ VERIFICATION_HMAC_SECRET = \$VerificationHmacSecret \}'
    $script:DeploySrc | Should -Match 'cases\s*=\s*@\{[^}]*VERIFICATION_HMAC_SECRET = \$VerificationHmacSecret'
    $script:DeploySrc | Should -Match 'publisher\s*=\s*\$kapso \+ @\{[^}]*FB_PAGE_TOKEN = \$fb\.FB_PAGE_TOKEN'
  }

  It 'todo Read-Host de deploy.ps1 está protegido por la comprobación de sesión interactiva (sin entrada en sesiones no interactivas)' {
    $calls = @($script:DeployAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Read-Host' }, $true))
    $calls.Count | Should -BeGreaterThan 0
    foreach ($c in $calls) {
      $p = $c.Parent; $guarded = $false
      while ($p) {
        if ($p -is [System.Management.Automation.Language.IfStatementAst] -and ($p.Clauses | Where-Object { $_.Item1.Extent.Text -match 'UserInteractive' })) { $guarded = $true; break }
        $p = $p.Parent
      }
      $guarded | Should -BeTrue -Because "Read-Host en la línea $($c.Extent.StartLineNumber) debe estar bajo UserInteractive"
    }
  }

  It 'la solicitud de la API key de Kapso es oculta (Read-Host -AsSecureString)' {
    $script:DeploySrc | Should -Match 'Read-Host "Kapso \(\$KapsoModeValue\): API key" -AsSecureString'
  }

  It 'los datos personales opcionales no están en la lista de obligatorios y no hay StrictMode (sin definir se despliegan vacíos)' {
    $assign = $script:DeployAst.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$required' }, $true)
    $assign | Should -Not -BeNullOrEmpty
    foreach ($name in 'PoliceEmails', 'PolicePhones', 'WhatsappBroadcastTo', 'SesFrom', 'SyncAlarmEmail') {
      $assign.Right.Extent.Text | Should -Not -Match "\b$name\b"
    }
    $script:DeploySrc | Should -Not -Match 'Set-StrictMode'
  }

  It 'el mensaje de obligatorios vacíos solo concatena nombres de variable, no valores' {
    $script:DeploySrc | Should -Match '\$empty -join'
    $script:DeploySrc | Should -Not -Match 'Fail ".*\$VerificationHmacSecret[^"]*"'
  }
}

Describe 'Preservación: .gitignore y plantillas locales (3.9, 3.12)' {
  It '<file> lista deploy.config.ps1 como archivo local ignorado' -ForEach @(
    @{ file = '.gitignore' }
    @{ file = 'flutter_client\.gitignore' }
  ) {
    $lines = @(Get-Content -LiteralPath (Join-Path $script:RepoRoot $file) | ForEach-Object { $_.Trim() })
    $lines | Should -Contain 'deploy.config.ps1'
  }

  It 'el .gitignore de la raíz conserva install/.outputs.json, .env y las reglas de wallet' {
    $lines = @(Get-Content -LiteralPath (Join-Path $script:RepoRoot '.gitignore') | ForEach-Object { $_.Trim() })
    foreach ($rule in 'install/.outputs.json', '.env', 'Wallet_*.zip', 'wallet/') { $lines | Should -Contain $rule }
  }

  It 'flutter_client\deploy.config.example.ps1 sigue versionado como plantilla (existe)' {
    Test-Path -LiteralPath (Join-Path $script:RepoRoot 'flutter_client\deploy.config.example.ps1') | Should -BeTrue
  }

  It 'config.example.ps1 conserva las variables no sensibles con el mismo nombre (3.1)' -ForEach @(
    @{ name = 'Region' }, @{ name = 'Prefix' }, @{ name = 'Profile' }, @{ name = 'CorsOrigin' }, @{ name = 'PortalUrl' }
    @{ name = 'KapsoMode' }, @{ name = 'KapsoBaseUrl' }, @{ name = 'AutoPublish' }, @{ name = 'MatchThreshold' }
    @{ name = 'OracleSyncEnabled' }, @{ name = 'SyncBatchSize' }
  ) {
    $ast = Get-Ast (Join-Path $script:InstallDir 'config.example.ps1')
    $found = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.Left.VariablePath.UserPath -eq $name }, $true))
    $found.Count | Should -BeGreaterThan 0
  }
}

# Tarea 3.9 (Requisitos 1.13, 2.15, 3.14): valores enmascarados y argumentos redactados. Solo centinelas ficticios.
Describe 'Enmascarado de datos personales y redacción de argumentos de Aws (1.13, 2.15, 3.14)' {
  BeforeAll {
    . (Join-Path $script:InstallDir 'lib\runtime-values.ps1')
    $script:DeployAstMask = Get-Ast (Join-Path $script:InstallDir 'deploy.ps1')
    $script:DeploySrcMask = Get-Content -LiteralPath (Join-Path $script:InstallDir 'deploy.ps1') -Raw
    $script:ValidateSrcMask = Get-Content -LiteralPath (Join-Path $script:InstallDir 'validate.ps1') -Raw
  }

  It 'Format-MaskedValue no devuelve el centinela completo de correo, teléfono ni userSub' {
    $email = 'centinela.mask@example.invalid'; $phone = '+15555550123'; $sub = 'a1b2c3d4-0000-4000-8000-123456789abc'
    foreach ($v in $email, $phone, $sub) {
      $m = Format-MaskedValue $v
      $m | Should -Not -BeNullOrEmpty
      $m | Should -Not -BeExactly $v
      $m | Should -Not -Match ([regex]::Escape($v))
      $m | Should -Match '\*\*\*'
    }
    (Format-MaskedValue $email) | Should -Match '@example\.invalid$'
    (Format-MaskedValue $phone) | Should -BeExactly '+1***0123'
  }

  It 'Format-MaskedValue devuelve vacío para vacío y *** para valores muy cortos' {
    Format-MaskedValue '' | Should -BeExactly ''
    Format-MaskedValue $null | Should -BeExactly ''
    Format-MaskedValue 'abc' | Should -BeExactly '***'
  }

  It 'propiedad: ningún valor generado reaparece completo tras enmascararlo (80 casos)' {
    foreach ($i in 1..80) {
      $kind = $i % 3
      $core = (New-RandomText (900 + $i) 6 30) -replace '[ @]', 'x'
      $v = switch ($kind) { 0 { "$core@example.invalid" } 1 { '+1555555' + ('{0:D4}' -f ($i * 37 % 10000)) } default { [guid]::NewGuid().ToString() } }
      $m = Format-MaskedValue $v
      $m | Should -Not -BeExactly $v
      $m.Contains($v) | Should -BeFalse
    }
  }

  It 'Redact-AwsArgs sustituye por *** el valor de --notification-endpoint y de otras opciones sensibles' {
    $email = 'centinela.alarma@example.invalid'
    $r = @(Redact-AwsArgs @('sns', 'subscribe', '--topic-arn', 'arn:aws:sns:us-east-1:000000000000:t', '--protocol', 'email', '--notification-endpoint', $email))
    ($r -join ' ') | Should -Not -Match ([regex]::Escape($email))
    $r[$r.IndexOf('--notification-endpoint') + 1] | Should -BeExactly '***'
    $r[0..5] | Should -Be @('sns', 'subscribe', '--topic-arn', 'arn:aws:sns:us-east-1:000000000000:t', '--protocol', 'email')
    $r2 = @(Redact-AwsArgs @('x', '--password', 'centinela-pass', '--notification-endpoint=otro@example.invalid'))
    ($r2 -join ' ') | Should -Not -Match 'centinela-pass|otro@example'
  }

  It 'Redact-AwsArgs deja intactos los argumentos sin opciones sensibles' {
    $a = @('s3', 'ls', 's3://bucket', '--region', 'us-east-1')
    @(Redact-AwsArgs $a) | Should -Be $a
  }

  It 'el wrapper Aws informa comando y código de salida sin exponer el endpoint' {
    $fn = $script:DeployAstMask.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Aws' }, $true)
    $na = $script:DeployAstMask.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'NativeArgs' }, $true)
    $fn | Should -Not -BeNullOrEmpty
    . ([scriptblock]::Create($na.Extent.Text))
    . ([scriptblock]::Create($fn.Extent.Text))
    $cmd = Join-Path ([IO.Path]::GetTempPath()) "fake-aws-$([guid]::NewGuid().ToString('N')).cmd"
    Set-Content -LiteralPath $cmd -Value "@echo off`r`necho fallo simulado 1>&2`r`nexit /b 3" -Encoding ASCII
    try {
      $script:AwsExe = $cmd
      $email = 'centinela.wrapper@example.invalid'
      $msg = try { Aws sns subscribe --protocol email --notification-endpoint $email; '' } catch { $_.Exception.Message }
      $msg | Should -Match 'sns subscribe --protocol email'
      $msg | Should -Match 'fall.+ \(c.digo 3\)'
      $msg | Should -Not -Match ([regex]::Escape($email))
      $msg2 = try { Aws s3 ls; '' } catch { $_.Exception.Message }
      $msg2 | Should -Match '^aws s3 ls fall'
    } finally { Remove-Item -LiteralPath $cmd -Force -ErrorAction SilentlyContinue }
  }

  It 'deploy.ps1 no imprime $SyncAlarmEmail y validate.ps1 no imprime teléfono, userSub ni correo' {
    $script:DeploySrcMask | Should -Not -Match 'suscripción solicitada a \$email'
    $script:DeploySrcMask | Should -Not -Match 'Write-Host[^\r\n]*\$SyncAlarmEmail'
    $script:ValidateSrcMask | Should -Not -Match 'Write-Host[^\r\n]*(?<!Format-MaskedValue )\$ValidationWhatsappPhone'
    $script:ValidateSrcMask | Should -Not -Match 'teléfono de pruebas \$ValidationWhatsappPhone'
    $script:ValidateSrcMask | Should -Not -Match '\$\(\$cj\.Item\.userSub\.S\)'
    $script:ValidateSrcMask | Should -Not -Match 'manualmente a \$\(\$DisabledProfile\.Email\)'
  }
}

# Tarea 3.11 (Requisitos 1.15, 2.3, 2.13, 2.17, 3.15): menu de Resolve-VerificationHmacSecret -AllowGenerate y entorno.
# Solo centinelas ficticios; Read-Host y Test-InteractiveSession estan simulados. No llama a AWS.
Describe 'Resolve-VerificationHmacSecret -AllowGenerate: menu y entorno (1.15, 2.17, 3.15)' {
  BeforeAll {
    . (Join-Path $script:InstallDir 'lib\runtime-values.ps1')
    function script:New-HmacSentinel([string]$Prefix) { "$Prefix-$([guid]::NewGuid().ToString('N'))" }
  }
  BeforeEach {
    $script:SavedHmacEnv = $env:VERIFICATION_HMAC_SECRET
    Remove-Item Env:\VERIFICATION_HMAC_SECRET -ErrorAction SilentlyContinue
    $script:MenuAnswers = [System.Collections.Generic.Queue[string]]::new()
    $script:Typed = New-HmacSentinel 'TYPED'
    Mock Test-InteractiveSession { $true }
    # Respuestas del menu y de la confirmacion (texto) salen de la cola; la entrada oculta devuelve $script:Typed.
    Mock Read-Host { if ($script:MenuAnswers.Count) { $script:MenuAnswers.Dequeue() } else { '' } } -ParameterFilter { -not $AsSecureString }
    Mock Read-Host { ConvertTo-SecureString $script:Typed -AsPlainText -Force } -ParameterFilter { $AsSecureString }
  }
  AfterEach {
    if ($null -ne $script:SavedHmacEnv) { $env:VERIFICATION_HMAC_SECRET = $script:SavedHmacEnv }
    else { Remove-Item Env:\VERIFICATION_HMAC_SECRET -ErrorAction SilentlyContinue }
  }

  It 'Enter en el menu elige escribir el valor oculto y no genera' {
    $script:MenuAnswers.Enqueue('')
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null)
    $r | Should -BeExactly $script:Typed
    Should -Invoke Read-Host -ParameterFilter { $AsSecureString } -Times 1 -Exactly
  }

  It 'una opcion no reconocida tampoco genera: pide el valor oculto' {
    $script:MenuAnswers.Enqueue('zzz')
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null)
    $r | Should -BeExactly $script:Typed
  }

  It 'generar exige elegir la opcion explicita y confirmarla; devuelve 32 caracteres o mas' {
    $script:MenuAnswers.Enqueue('2')
    $script:MenuAnswers.Enqueue('s')
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null)
    $r.Length | Should -BeGreaterOrEqual 32
    $r | Should -Not -BeExactly $script:Typed
    Should -Invoke Read-Host -ParameterFilter { -not $AsSecureString } -Times 2 -Exactly
    Should -Invoke Read-Host -ParameterFilter { $AsSecureString } -Times 0 -Exactly
  }

  It 'si no se confirma la generacion no se genera: se pide el valor oculto' {
    $script:MenuAnswers.Enqueue('2')
    $script:MenuAnswers.Enqueue('')   # Enter en la confirmacion = no
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null)
    $r | Should -BeExactly $script:Typed
    $env:VERIFICATION_HMAC_SECRET | Should -BeExactly $script:Typed
  }

  It 'el aviso de invalidacion se muestra y el valor generado no se imprime' {
    $script:MenuAnswers.Enqueue('2')
    $script:MenuAnswers.Enqueue('s')
    $out = New-Object System.Collections.Generic.List[object]
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.InformationRecord]) { $out.Add([string]$_.MessageData) } else { $_ } })
    $text = $out -join "`n"
    $text | Should -Match 'caseToken'
    $text | Should -Not -Match ([regex]::Escape($r))
  }

  It 'el valor solicitado queda en VERIFICATION_HMAC_SECRET para validate.ps1 en la misma sesion' {
    $script:MenuAnswers.Enqueue('')
    Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null | Out-Null
    $env:VERIFICATION_HMAC_SECRET | Should -BeExactly $script:Typed
  }

  It 'el valor generado queda en VERIFICATION_HMAC_SECRET en la misma sesion' {
    $script:MenuAnswers.Enqueue('2')
    $script:MenuAnswers.Enqueue('s')
    $r = [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null)
    $env:VERIFICATION_HMAC_SECRET | Should -BeExactly $r
  }

  It 'con el valor recibido por parametro no hay menu y el entorno no se modifica (texto y SecureString)' {
    $s = New-HmacSentinel 'PARAM'
    [string](Resolve-VerificationHmacSecret -CliValue $s -AllowGenerate) | Should -BeExactly $s
    $env:VERIFICATION_HMAC_SECRET | Should -BeNullOrEmpty
    $sec = ConvertTo-SecureString $s -AsPlainText -Force
    [string](Resolve-VerificationHmacSecret -CliValue $sec -AllowGenerate) | Should -BeExactly $s
    $env:VERIFICATION_HMAC_SECRET | Should -BeNullOrEmpty
    Should -Invoke Read-Host -Times 0 -Exactly
  }

  It 'con el valor ya presente en el entorno no hay menu y el entorno se conserva' {
    $e = New-HmacSentinel 'ENV'
    $env:VERIFICATION_HMAC_SECRET = $e
    [string](Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate) | Should -BeExactly $e
    $env:VERIFICATION_HMAC_SECRET | Should -BeExactly $e
    Should -Invoke Read-Host -Times 0 -Exactly
  }

  It 'sin -AllowGenerate no ofrece generar: pide oculto directamente' {
    $r = [string](Resolve-VerificationHmacSecret -CliValue '')
    $r | Should -BeExactly $script:Typed
    Should -Invoke Read-Host -ParameterFilter { -not $AsSecureString } -Times 0 -Exactly
  }
}

# Preservación (Property 2) de la spec facebook-publish-not-configured-fix: observado sobre deploy.ps1 SIN corregir.
# Con ambos valores de Facebook proporcionados el entorno de publisher no cambia, las demás Lambdas no reciben variables
# de Facebook y check-config-secrets.ps1 sigue rechazando $FbPageToken (sin imprimirlo) y permitiendo $FbPageId.
# No llama a AWS ni ejecuta deploy.ps1. **Validates: Requirements 3.4, 3.5, 3.6, 3.7**
Describe 'Preservación: entorno de Facebook en deploy.ps1 (facebook-publish-not-configured-fix)' {
  BeforeAll {
    $deployText = [IO.File]::ReadAllText((Join-Path $script:InstallDir 'deploy.ps1'), $script:Utf8)
    $m = [regex]::Match($deployText, '(?s)(\r?\n\s*\$kapso = @\{.*?)(\r?\n\s*foreach \(\$fn in \$functions\))')
    if (-not $m.Success) { throw 'No se encontró la construcción de $extra del paso 8 en install\deploy.ps1' }
    $script:Step8Pre = $m.Groups[1].Value
    $v = [regex]::Match($deployText, '(?m)^\s*foreach \(\$k in \$extra\[\$fn\]\.Keys\).*$')
    if (-not $v.Success) { throw 'No se encontró el armado de $vars del paso 8' }
    $script:Step8VarsLine = $v.Value

    # Devuelve el $vars (valores no vacíos) de cada Lambda según el paso 8, con valores ficticios.
    function script:Get-Step8Vars([string]$PageId, [string]$PageToken) {
      & {
        param($Pre, $VarsLine, $FbPageId, $FbPageToken)
        $KapsoModeValue = 'sandbox'; $KapsoApiKey = 'kapso-key'; $KapsoPhoneNumberId = 'kapso-phone'; $KapsoBaseUrl = 'https://kapso.invalid'
        $KapsoMessageLanguage = 'es'; $WhatsappBroadcastTo = '+15555550001'; $TiktokAccessToken = 'tiktok-tok'; $TiktokPostMode = 'MEDIA_UPLOAD'
        $VerificationHmacSecret = 'hmac'; $SesFrom = 'a@example.invalid'; $PoliceEmails = 'p@example.invalid'; $PolicePhones = '+15555550002'
        $PoolId = 'pool'; $Collection = 'col'; $AutoPublish = 'true'; $MatchThreshold = '90'; $ReportTimeZone = 'UTC'
        $SyncEnabled = $false; $SyncFunctions = @(); $common = @{}
        . (Join-Path $script:InstallDir 'lib\runtime-values.ps1')
        function Aws { 'null' }   # simulacro: la Lambda no tiene entorno previo; no se llama a AWS
        Invoke-Expression $Pre
        $res = @{}
        foreach ($fn in $extra.Keys) { $vars = @{}; Invoke-Expression $VarsLine; $res[$fn] = $vars }
        $res
      } $script:Step8Pre $script:Step8VarsLine $PageId $PageToken
    }
  }

  It 'con ambos valores, publisher incluye FB_PAGE_ID, FB_PAGE_TOKEN y las claves de Kapso y TikTok' {
    $r = Get-Step8Vars 'page-111' 'SENTINEL-FBTOKEN'
    $p = $r['publisher']
    $p['FB_PAGE_ID'] | Should -BeExactly 'page-111'
    $p['FB_PAGE_TOKEN'] | Should -BeExactly 'SENTINEL-FBTOKEN'
    foreach ($k in 'KAPSO_MODE', 'KAPSO_API_KEY', 'KAPSO_PHONE_NUMBER_ID', 'KAPSO_BASE_URL', 'KAPSO_MESSAGE_LANG', 'WHATSAPP_BROADCAST_TO', 'TIKTOK_ACCESS_TOKEN', 'TIKTOK_POST_MODE') {
      $p.ContainsKey($k) | Should -BeTrue -Because "publisher debe conservar $k"
    }
    $p['TIKTOK_ACCESS_TOKEN'] | Should -BeExactly 'tiktok-tok'
  }

  It 'las demás Lambdas no reciben variables de Facebook (valores generados, 12 casos)' {
    foreach ($i in 1..12) {
      $r = Get-Step8Vars (New-RandomText (1000 + $i) 4 20) "SENTINEL-$(New-RandomText (1100 + $i) 8 30)"
      foreach ($fn in ($r.Keys | Where-Object { $_ -ne 'publisher' })) {
        $r[$fn].ContainsKey('FB_PAGE_ID') | Should -BeFalse -Because "$fn no debe recibir FB_PAGE_ID"
        $r[$fn].ContainsKey('FB_PAGE_TOKEN') | Should -BeFalse -Because "$fn no debe recibir FB_PAGE_TOKEN"
      }
    }
    $r['users']['VERIFICATION_HMAC_SECRET'] | Should -BeExactly 'hmac'
    $r['notifier']['SES_FROM_EMAIL'] | Should -BeExactly 'a@example.invalid'
  }
}

Describe 'Preservación: check-config-secrets.ps1 y Facebook (facebook-publish-not-configured-fix, 3.4)' {
  BeforeAll {
    $script:Validator = Join-Path $script:InstallDir 'lib\check-config-secrets.ps1'
    $script:PwshExe2 = (Get-Process -Id $PID).Path
    function script:New-FbRepo([string]$ConfigLine) {
      $root = Join-Path ([IO.Path]::GetTempPath()) ("fbcfg-" + [guid]::NewGuid().ToString('N'))
      New-Item -ItemType Directory -Path (Join-Path $root 'install') -Force | Out-Null
      New-Item -ItemType Directory -Path (Join-Path $root 'flutter_client') -Force | Out-Null
      Set-Content -LiteralPath (Join-Path $root 'install\config.ps1') -Value $ConfigLine -Encoding UTF8
      Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value "deploy.config.ps1`ninstall/.outputs.json" -Encoding UTF8
      Set-Content -LiteralPath (Join-Path $root 'flutter_client\.gitignore') -Value 'deploy.config.ps1' -Encoding UTF8
      $root
    }
    function script:Invoke-FbValidator([string]$Root) {
      $out = & $script:PwshExe2 -NoProfile -NonInteractive -File $script:Validator -RepoRoot $Root *>&1 | Out-String
      @{ Exit = $LASTEXITCODE; Output = $out }
    }
  }

  It 'rechaza $FbPageToken no vacío sin imprimir el valor' {
    $s = "FBTOKEN-$([guid]::NewGuid().ToString('N'))"
    $root = New-FbRepo "`$FbPageToken = '$s'"
    try {
      $r = Invoke-FbValidator $root
      $r.Exit | Should -Not -Be 0
      $r.Output | Should -Match 'FbPageToken'
      $r.Output | Should -Not -Match ([regex]::Escape($s))
    } finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
  }

  It 'permite $FbPageId con valor (no es secreto)' {
    $root = New-FbRepo "`$FbPageId = '123456789012345'`n`$FbPageToken = ''"
    try { (Invoke-FbValidator $root).Exit | Should -Be 0 } finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
  }
}

# Merge-FacebookEnv (facebook-publish-not-configured-fix). Función pura: no llama a AWS ni imprime valores.
# **Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5**
Describe 'Merge-FacebookEnv' {
  BeforeAll { . (Join-Path $script:InstallDir 'lib\runtime-values.ps1') }

  It 'PageId=<id>|Token=<tok>|Existente=<ex> => id=<expId> token=<expTok> faltan=<miss>' -ForEach @(
    @{ id = 'p1'; tok = 't1'; ex = @{ FB_PAGE_ID = 'oldp'; FB_PAGE_TOKEN = 'oldt' }; expId = 'p1'; expTok = 't1'; miss = '' }
    @{ id = ''; tok = ''; ex = @{ FB_PAGE_ID = 'oldp'; FB_PAGE_TOKEN = 'oldt' }; expId = 'oldp'; expTok = 'oldt'; miss = '' }
    @{ id = '   '; tok = '   '; ex = @{ FB_PAGE_ID = 'oldp'; FB_PAGE_TOKEN = 'oldt' }; expId = 'oldp'; expTok = 'oldt'; miss = '' }
    @{ id = ''; tok = 't1'; ex = $null; expId = ''; expTok = 't1'; miss = 'FB_PAGE_ID' }
    @{ id = 'p1'; tok = $null; ex = @{}; expId = 'p1'; expTok = ''; miss = 'FB_PAGE_TOKEN' }
    @{ id = ''; tok = ''; ex = $null; expId = ''; expTok = ''; miss = 'FB_PAGE_ID,FB_PAGE_TOKEN' }
    @{ id = ''; tok = ''; ex = ([pscustomobject]@{ FB_PAGE_TOKEN = 'oldt' }); expId = ''; expTok = 'oldt'; miss = 'FB_PAGE_ID' }
  ) {
    $r = Merge-FacebookEnv -PageId $id -PageToken $tok -Existing $ex
    $r.FB_PAGE_ID | Should -BeExactly $expId
    $r.FB_PAGE_TOKEN | Should -BeExactly $expTok
    ($r.Missing -join ',') | Should -BeExactly $miss
  }

  It 'acepta SecureString como token' {
    $ss = ConvertTo-SecureString 'SENTINEL-SS' -AsPlainText -Force
    (Merge-FacebookEnv -PageId 'p' -PageToken $ss -Existing $null).FB_PAGE_TOKEN | Should -BeExactly 'SENTINEL-SS'
  }
}

Describe 'deploy.ps1: advertencia de Facebook sin configurar (facebook-publish-not-configured-fix)' {
  It 'nombra las variables faltantes y no contiene el valor del token' {
    $deployText = [IO.File]::ReadAllText((Join-Path $script:InstallDir 'deploy.ps1'), $script:Utf8)
    $m = [regex]::Match($deployText, '(?s)(\r?\n\s*\$fbExisting = \$null.*?)(\r?\n\s*\$extra = @\{)')
    $m.Success | Should -BeTrue
    $warn = & {
      param($Pre, $RV)
      . $RV
      $script:w = @()
      function Write-Warning { param([Parameter(ValueFromRemainingArguments)]$M) $script:w += ($M -join ' ') }
      function Aws { '{"FB_PAGE_TOKEN":"SENTINEL-OLD"}' }
      $fnName = @{ publisher = 'x-publisher' }; $FbPageId = ''; $FbPageToken = ''
      Invoke-Expression $Pre
      $script:w -join "`n"
    } $m.Groups[1].Value (Join-Path $script:InstallDir 'lib\runtime-values.ps1')
    $warn | Should -Match 'FB_PAGE_ID'
    $warn | Should -Not -Match 'FB_PAGE_TOKEN:'
    $warn | Should -Not -Match 'SENTINEL'
  }
}
