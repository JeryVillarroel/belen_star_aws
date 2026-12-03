# Prueba de exploraciÃ³n de la condiciÃ³n de error (spec config-secrets-runtime-prompt, tarea 1).
# Property 1: Bug Condition - secretos y datos personales en archivos versionados y resoluciÃ³n solo desde config.ps1.
#
# IMPORTANTE: en el cÃ³digo SIN corregir esta prueba DEBE FALLAR (el validador y la resoluciÃ³n comÃºn aÃºn no existen,
# y deploy-web.ps1 lee la clave de teselas desde el archivo). Tras la correcciÃ³n (tareas 3.x) debe pasar.
#
# Reglas: solo centinelas ficticios generados aquÃ­; no llama a AWS; no ejecuta install/validate.ps1 ni deploy.ps1;
# no lee config.ps1 real (todo se hace sobre archivos temporales).
#
# Interfaz asumida (design.md, tareas 3.1 y 3.2):
#   install/lib/check-config-secrets.ps1 -RepoRoot <ruta>  -> cÃ³digo de salida distinto de 0 si hay violaciones; la salida
#                                                             solo contiene "<Variable> en <archivo>" o ruta y regla.
#   install/lib/runtime-values.ps1 define Resolve-VerificationHmacSecret -CliValue [-AllowGenerate] y Test-InteractiveSession.
#
# Uso: Invoke-Pester .\install\lib\check-config-secrets.Tests.ps1

BeforeAll {
  $script:InstallDir = Split-Path -Parent $PSScriptRoot
  $script:RepoDir = Split-Path -Parent $script:InstallDir
  $script:ValidatorPath = Join-Path $PSScriptRoot 'check-config-secrets.ps1'
  $script:RuntimePath = Join-Path $PSScriptRoot 'runtime-values.ps1'
  $script:PwshExe = (Get-Process -Id $PID).Path

  function New-Sentinel([string]$Prefix = 'SENTINEL') { "$Prefix-$([guid]::NewGuid().ToString('N'))" }

  # Crea un repositorio temporal mÃ­nimo y limpio (sin secretos, .gitignore correcto).
  function New-TempRepo {
    $root = Join-Path ([IO.Path]::GetTempPath()) ("cfgsec-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $root 'install') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $root 'flutter_client') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $root 'install\config.ps1') -Value '$Region = ''us-east-1''' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root 'install\config.example.ps1') -Value '$Prefix = ''belen-star''' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root 'flutter_client\deploy.config.example.ps1') -Value '$Region = ''us-east-1''' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root 'install\.outputs.json') -Value '{"apiUrl":"https://example.invalid"}' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value "deploy.config.ps1`ninstall/.outputs.json`n.env" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root 'flutter_client\.gitignore') -Value 'deploy.config.ps1' -Encoding UTF8
    return $root
  }

  # Ejecuta el validador en un proceso hijo; devuelve @{ Exit; Output }. Falla si el validador no existe.
  function Invoke-Validator([string]$Root) {
    if (-not (Test-Path -LiteralPath $script:ValidatorPath)) {
      throw "No existe install/lib/check-config-secrets.ps1 (el validador no estÃ¡ implementado)"
    }
    $out = & $script:PwshExe -NoProfile -NonInteractive -File $script:ValidatorPath -RepoRoot $Root *>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Output = $out }
  }

  # Dot-source de runtime-values.ps1; falla si no existe.
  function Import-RuntimeValues {
    if (-not (Test-Path -LiteralPath $script:RuntimePath)) {
      throw "No existe install/lib/runtime-values.ps1 (la resoluciÃ³n comÃºn no estÃ¡ implementada)"
    }
    . $script:RuntimePath
  }

  # deploy-web.ps1 se carga con dot-sourcing como en deploy-web.Tests.ps1 (solo define funciones).
  . (Join-Path $script:InstallDir 'deploy-web.ps1')
}

Describe 'Validador de configuraciÃ³n versionada (check-config-secrets.ps1)' {
  BeforeEach { $script:Root = New-TempRepo }
  AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

  It 'caso base: un repositorio limpio pasa' {
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'rechaza config.ps1 con $FbPageToken no vacÃ­o y no imprime el centinela' {
    $s = New-Sentinel 'FBTOKEN'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$FbPageToken = '$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'FbPageToken'
    $r.Output | Should -Match 'config\.ps1'
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'rechaza config.local.ps1 con $PoliceEmails real sin imprimir el valor' {
    $mail = "qa-$([guid]::NewGuid().ToString('N').Substring(0,8))@correo-real.test"
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$PoliceEmails = '$mail'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'PoliceEmails'
    $r.Output | Should -Match 'config\.local\.ps1'
    $r.Output | Should -Not -Match ([regex]::Escape($mail))
  }

  It 'rechaza config.local.ps1 con $PolicePhones E.164 no permitido sin imprimir el valor' {
    $phone = '+34600' + (Get-Random -Minimum 100000 -Maximum 999999)
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$PolicePhones = '$phone'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'PolicePhones'
    $r.Output | Should -Not -Match ([regex]::Escape($phone))
  }

  It 'acepta marcadores permitidos (example.invalid y +1555555xxxx)' {
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$PoliceEmails = 'policia@example.invalid'`n`$PolicePhones = '+15555550100'" -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'falla si .gitignore de la raÃ­z ignora install/config.ps1' {
    Add-Content -LiteralPath (Join-Path $script:Root '.gitignore') -Value 'install/config.ps1'
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'install/config\.ps1'
  }

  It 'falla si .gitignore de la raÃ­z no lista deploy.config.ps1' {
    Set-Content -LiteralPath (Join-Path $script:Root '.gitignore') -Value "install/.outputs.json" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'deploy\.config\.ps1'
  }

  It 'falla si .gitignore de la raÃ­z no lista install/.outputs.json' {
    Set-Content -LiteralPath (Join-Path $script:Root '.gitignore') -Value "deploy.config.ps1" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match '\.outputs\.json'
  }

  It 'falla si flutter_client/.gitignore no lista deploy.config.ps1' {
    Set-Content -LiteralPath (Join-Path $script:Root 'flutter_client\.gitignore') -Value 'build/' -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'flutter_client'
  }
}

Describe 'deploy-web.ps1: Read-ConfigDefaults no devuelve TileApiKey desde config.ps1' {
  It 'devuelve TileApiKey vacÃ­o aunque el archivo la defina' {
    $s = New-Sentinel 'TILEKEY'
    $cfg = Join-Path ([IO.Path]::GetTempPath()) ("cfg-" + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
      Set-Content -LiteralPath $cfg -Value "`$Region = 'us-east-1'`n`$TileApiKey = '$s'" -Encoding UTF8
      $d = Read-ConfigDefaults $cfg
      $d.TileApiKey | Should -BeNullOrEmpty
    } finally { Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }
  }
}

Describe 'ResoluciÃ³n de VERIFICATION_HMAC_SECRET (runtime-values.ps1)' {
  BeforeEach {
    $script:SavedEnv = $env:VERIFICATION_HMAC_SECRET
    Remove-Item Env:\VERIFICATION_HMAC_SECRET -ErrorAction SilentlyContinue
  }
  AfterEach {
    if ($null -ne $script:SavedEnv) { $env:VERIFICATION_HMAC_SECRET = $script:SavedEnv }
    else { Remove-Item Env:\VERIFICATION_HMAC_SECRET -ErrorAction SilentlyContinue }
  }

  It 'resuelve desde el entorno sin config.ps1 (mismo valor para deploy y validate)' {
    Import-RuntimeValues
    $s = New-Sentinel 'HMAC'
    $env:VERIFICATION_HMAC_SECRET = $s
    [string](Resolve-VerificationHmacSecret -CliValue '') | Should -BeExactly $s
  }

  It 'sin ninguna fuente lo pide oculto y nunca lo genera (sin -AllowGenerate)' {
    Import-RuntimeValues
    if (-not (Get-Command Test-InteractiveSession -ErrorAction SilentlyContinue)) { function global:Test-InteractiveSession { $true } }
    $typed = New-Sentinel 'TYPED'
    Mock Test-InteractiveSession { $true }
    Mock Read-Host { ConvertTo-SecureString $typed -AsPlainText -Force }
    $r = Resolve-VerificationHmacSecret -CliValue ''
    $plain = if ($r -is [securestring]) { [System.Net.NetworkCredential]::new('', $r).Password } else { [string]$r }
    $plain | Should -BeExactly $typed
    Should -Invoke Read-Host -ParameterFilter { $AsSecureString } -Times 1 -Exactly
  }

  It 'en sesiÃ³n no interactiva y sin fuente devuelve vacÃ­o (no genera)' {
    Import-RuntimeValues
    if (-not (Get-Command Test-InteractiveSession -ErrorAction SilentlyContinue)) { function global:Test-InteractiveSession { $false } }
    Mock Test-InteractiveSession { $false }
    Mock Read-Host { throw 'no debe solicitar' }
    [string](Resolve-VerificationHmacSecret -CliValue '') | Should -BeNullOrEmpty
  }

  It 'con -AllowGenerate interactivo ofrece generar o pedir en lugar de abortar' {
    Import-RuntimeValues
    if (-not (Get-Command Test-InteractiveSession -ErrorAction SilentlyContinue)) { function global:Test-InteractiveSession { $true } }
    Mock Test-InteractiveSession { $true }
    # Nuevo menu (tarea 3.11): Enter = escribir oculto; generar exige elegir '2' y confirmar.
    $script:Answers = [System.Collections.Generic.Queue[string]]::new()
    $script:Answers.Enqueue('2'); $script:Answers.Enqueue('s')
    Mock Read-Host { $script:Answers.Dequeue() } -ParameterFilter { -not $AsSecureString }
    $r = Resolve-VerificationHmacSecret -CliValue '' -AllowGenerate 6>$null
    ([string]$r).Length | Should -BeGreaterOrEqual 32
    Should -Invoke Read-Host -Times 2 -Exactly  }
}

Describe 'Scripts de despliegue y validaciÃ³n usan la resoluciÃ³n comÃºn' {
  It 'validate.ps1 resuelve el secreto con Resolve-VerificationHmacSecret y no depende de config.ps1' {
    $text = Get-Content -LiteralPath (Join-Path $script:InstallDir 'validate.ps1') -Raw
    $text | Should -Match 'Resolve-VerificationHmacSecret'
    $text | Should -Not -Match 'VerificationHmacSecret vacÃ­o en config\.ps1'
  }

  It 'deploy.ps1 acepta -VerificationHmacSecret y ofrece generar/pedir en vez de abortar' {
    $path = Join-Path $script:InstallDir 'deploy.ps1'
    $tokens = $null; $errs = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errs)
    $params = @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    $params | Should -Contain 'VerificationHmacSecret'
    $text = Get-Content -LiteralPath $path -Raw
    $text | Should -Match 'Resolve-VerificationHmacSecret\s+[^\r\n]*-AllowGenerate'
  }
}

# ---------------------------------------------------------------------------------------------------------------
# Tarea 3.2: casos por nombre y propiedades generadas del validador.
# Property 1: Expected Behavior. Valida: Requirements 2.6, 2.7, 2.10, 2.11, 2.12, 3.9, 3.12
# Todo con centinelas ficticios generados aquÃ­; el validador nunca debe imprimirlos.
# ---------------------------------------------------------------------------------------------------------------

# Las constantes Ãºnicas se leen del validador (discovery) para no duplicar listas.
$defsPath = Join-Path $PSScriptRoot 'check-config-secrets.ps1'
. $defsPath -DefinitionsOnly
$secretCases = @($SECRET_NAMES | ForEach-Object { @{ Name = $_ } })
$personalCases = @($PERSONAL_NAMES | ForEach-Object { @{ Name = $_ } })

Describe 'check-config-secrets: casos por nombre de variable' {
  BeforeEach { $script:Root = New-TempRepo }
  AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

  It 'SECRET_NAMES: <Name> con valor falla, nombra variable y archivo, y no imprime el centinela' -ForEach $secretCases {
    $s = New-Sentinel 'SECRET'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$$Name = '$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'SECRET_NAMES: <Name> vacÃ­o o $null pasa' -ForEach $secretCases {
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$$Name = ''`n`$$Name = `$null" -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'SECRET_NAMES: <Name> con expresiÃ³n no constante falla' -ForEach $secretCases {
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$$Name = `$env:ALGUNA_VARIABLE" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.local.ps1"))
  }

  It 'PERSONAL_NAMES: <Name> con correo real falla sin imprimir el valor' -ForEach $personalCases {
    $mail = "qa-$([guid]::NewGuid().ToString('N').Substring(0,8))@correo-real.test"
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.example.ps1') -Value "`$$Name = '$mail'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.example.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($mail))
  }

  It 'PERSONAL_NAMES: <Name> con telÃ©fono E.164 real falla sin imprimir el valor' -ForEach $personalCases {
    $phone = '+34600' + (Get-Random -Minimum 100000 -Maximum 999999)
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$$Name = '$phone'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($phone))
  }

  It 'PERSONAL_NAMES: <Name> con vacÃ­o o marcadores permitidos pasa' -ForEach $personalCases {
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$$Name = ''" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$$Name = 'a@example.invalid,+15555550123'" -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'revisa deploy.config.ps1 de flutter_client solo si existe' {
    (Invoke-Validator $script:Root).Exit | Should -Be 0
    $s = New-Sentinel 'TILE'
    Set-Content -LiteralPath (Join-Path $script:Root 'flutter_client\deploy.config.ps1') -Value "`$TileApiKey = '$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'TileApiKey en flutter_client/deploy\.config\.ps1'
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'rechaza una clave de SECRET_NAMES en .outputs.json sin imprimir el valor' {
    $s = New-Sentinel 'OUT'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\.outputs.json') -Value "{`"FbPageToken`":`"$s`"}" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'FbPageToken'
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'rechaza un correo o telÃ©fono real en .outputs.json sin imprimirlo' {
    $mail = "qa-$([guid]::NewGuid().ToString('N').Substring(0,8))@correo-real.test"
    Set-Content -LiteralPath (Join-Path $script:Root 'install\.outputs.json') -Value "{`"contacto`":`"$mail`"}" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Not -Match ([regex]::Escape($mail))
  }

  It 'falla si .gitignore ignora install/config.local.ps1' {
    Add-Content -LiteralPath (Join-Path $script:Root '.gitignore') -Value 'install/config.local.ps1'
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match 'config\.local\.ps1'
  }
}

Describe 'check-config-secrets: propiedades generadas' {
  BeforeAll {
    . (Join-Path $PSScriptRoot 'check-config-secrets.ps1') -DefinitionsOnly
    $script:Secrets = @($SECRET_NAMES)
    $script:Personal = @($PERSONAL_NAMES)
  }
  BeforeEach { $script:Root = New-TempRepo }
  AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

  It 'subconjuntos de secretos: se reportan exactamente las variables con valor y ningÃºn centinela' {
    foreach ($i in 1..6) {
      $subset = @($script:Secrets | Get-Random -Count (Get-Random -Minimum 1 -Maximum ($script:Secrets.Count + 1)))
      $sentinels = @{}
      $lines = foreach ($n in $script:Secrets) {
        if ($subset -contains $n) { $sentinels[$n] = New-Sentinel 'S'; "`$$n = '$($sentinels[$n])'" } else { "`$$n = ''" }
      }
      Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value $lines -Encoding UTF8
      $r = Invoke-Validator $script:Root
      $r.Exit | Should -Not -Be 0
      foreach ($n in $script:Secrets) {
        $found = $r.Output -match "(?m)^\s*- $n en install/config\.ps1\s*$"
        $found | Should -Be ($subset -contains $n)
      }
      foreach ($v in $sentinels.Values) { $r.Output | Should -Not -Match ([regex]::Escape($v)) }
    }
  }

  It 'correos y telÃ©fonos generados: falla si y solo si hay alguno fuera de los marcadores permitidos' {
    foreach ($i in 1..8) {
      $items = @()
      $anyReal = $false
      foreach ($k in 1..(Get-Random -Minimum 1 -Maximum 5)) {
        switch (Get-Random -Maximum 4) {
          0 { $items += "u$k-$([guid]::NewGuid().ToString('N').Substring(0,6))@example.invalid" }
          1 { $items += '+1555555' + (Get-Random -Minimum 1000 -Maximum 9999) }
          2 { $items += "p$k-$([guid]::NewGuid().ToString('N').Substring(0,6))@real-$k.test"; $anyReal = $true }
          3 { $items += '+3460' + (Get-Random -Minimum 1000000 -Maximum 9999999); $anyReal = $true }
        }
      }
      $name = $script:Personal | Get-Random
      $value = $items -join ','
      Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$$name = '$value'" -Encoding UTF8
      $r = Invoke-Validator $script:Root
      if ($anyReal) { $r.Exit | Should -Not -Be 0 } else { $r.Exit | Should -Be 0 }
      foreach ($it in $items) { $r.Output | Should -Not -Match ([regex]::Escape($it)) }
    }
  }

  It 'combinaciones de reglas de .gitignore: falla si y solo si alguna regla se viola' {
    # Bits: 0 raÃ­z ignora config.ps1, 1 raÃ­z ignora config.local.ps1, 2 raÃ­z sin deploy.config.ps1,
    #       3 raÃ­z sin .outputs.json, 4 flutter_client sin deploy.config.ps1.
    foreach ($mask in (0..31 | Get-Random -Count 10)) {
      $root = @()
      if (-not ($mask -band 4)) { $root += 'deploy.config.ps1' }
      if (-not ($mask -band 8)) { $root += 'install/.outputs.json' }
      if ($mask -band 1) { $root += 'install/config.ps1' }
      if ($mask -band 2) { $root += 'install/config.local.ps1' }
      Set-Content -LiteralPath (Join-Path $script:Root '.gitignore') -Value (@('.env') + $root) -Encoding UTF8
      $flutter = if ($mask -band 16) { 'build/' } else { 'deploy.config.ps1' }
      Set-Content -LiteralPath (Join-Path $script:Root 'flutter_client\.gitignore') -Value $flutter -Encoding UTF8
      $r = Invoke-Validator $script:Root
      if ($mask -eq 0) { $r.Exit | Should -Be 0 } else { $r.Exit | Should -Not -Be 0 }
    }
  }
}

# ---------------------------------------------------------------------------------------------------------------
# Tarea 3.10: clave de teselas dentro de TileUrlLight y TileUrlDark.
# Valida: Requirements 1.14, 2.16, 3.6, 3.14. Solo centinelas ficticios; el validador nunca debe imprimirlos.
# ---------------------------------------------------------------------------------------------------------------
Describe 'check-config-secrets: apikey= en TileUrlLight y TileUrlDark' {
  BeforeEach { $script:Root = New-TempRepo }
  AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

  It '<Name> con apikey y valor falla, nombra variable y archivo, y no imprime el centinela' -ForEach @(@{ Name = 'TileUrlLight' }, @{ Name = 'TileUrlDark' }) {
    $s = New-Sentinel 'TILEURLKEY'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$$Name = 'https://tiles.example.invalid/atlas/{z}/{x}/{y}.png?apikey=$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'detecta apikey= con valor aunque haya mÃ¡s parÃ¡metros y distinta capitalizaciÃ³n' {
    $s = New-Sentinel 'TILEURLKEY'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.example.ps1') -Value "`$TileUrlDark = 'https://tiles.example.invalid/{z}/{x}/{y}.png?style=dark&ApiKey=$s&x=1'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape('TileUrlDark en install/config.example.ps1'))
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It '<Name> con el marcador {apikey}, <apikey>, apikey= vacÃ­o, sin apikey o vacÃ­o pasa' -ForEach @(@{ Name = 'TileUrlLight' }, @{ Name = 'TileUrlDark' }) {
    $lines = @(
      "`$$Name = 'https://tiles.example.invalid/{z}/{x}/{y}.png?apikey={apikey}'",
      "`$$Name = 'https://tiles.example.invalid/{z}/{x}/{y}.png?apikey=<apikey>'",
      "`$$Name = 'https://tiles.example.invalid/{z}/{x}/{y}.png?apikey='",
      "`$$Name = 'https://tiles.example.invalid/{z}/{x}/{y}.png'",
      "`$$Name = ''"
    )
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value $lines -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'propiedad: con centinelas generados falla si y solo si algÃºn apikey= lleva valor real, sin imprimirlos' {
    foreach ($i in 1..8) {
      $withValue = [bool](Get-Random -Maximum 2)
      $s = New-Sentinel 'GENKEY'
      $v = if ($withValue) { $s } else { @('{apikey}', '<apikey>', '')[(Get-Random -Maximum 3)] }
      $name = @('TileUrlLight', 'TileUrlDark') | Get-Random
      Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "`$$name = 'https://tiles.example.invalid/{z}/{x}/{y}.png?apikey=$v'" -Encoding UTF8
      $r = Invoke-Validator $script:Root
      if ($withValue) { $r.Exit | Should -Not -Be 0 } else { $r.Exit | Should -Be 0 }
      $r.Output | Should -Not -Match ([regex]::Escape($s))
    }
  }

  It 'el config.example.ps1 del repositorio usa el marcador y no tiene apikey= con valor' {
    $text = Get-Content -LiteralPath (Join-Path $script:InstallDir 'config.example.ps1') -Raw
    $text | Should -Match '\$TileUrlLight\s*=\s*''[^'']*apikey=\{apikey\}'
    $text | Should -Match '\$TileUrlDark\s*=\s*''[^'']*apikey=\{apikey\}'
  }
}

# Tarea 3.12: documentacion de Kapso alineada con las variables que lee deploy.ps1.
Describe 'config.example.ps1: documentacion de las API keys de Kapso' {
  BeforeAll { $script:ExampleText = Get-Content -LiteralPath (Join-Path $script:InstallDir 'config.example.ps1') -Raw }

  It 'no menciona KAPSO_API_KEY' {
    $script:ExampleText | Should -Not -Match 'KAPSO_API_KEY'
  }

  It 'documenta KAPSO_SANDBOX_API_KEY y KAPSO_PRODUCTION_API_KEY' {
    $script:ExampleText | Should -Match 'KAPSO_SANDBOX_API_KEY'
    $script:ExampleText | Should -Match 'KAPSO_PRODUCTION_API_KEY'
  }
}

# ---------------------------------------------------------------------------------------------------------------
# Tarea 3.13: asignaciones $env:<NOMBRE> y Set-Variable / New-Variable sensibles.
# Valida: Requirements 1.17, 2.6, 2.19, 3.9. Solo centinelas ficticios; el validador nunca debe imprimirlos.
# ---------------------------------------------------------------------------------------------------------------
$envSecretCases = @(
  'FB_PAGE_TOKEN', 'VERIFICATION_HMAC_SECRET', 'KAPSO_SANDBOX_API_KEY', 'KAPSO_PRODUCTION_API_KEY', 'TIKTOK_ACCESS_TOKEN',
  'TILE_API_KEY', 'ORACLE_WALLET_PASSWORD', 'ORACLE_ADMIN_PASSWORD', 'ORACLE_APP_PASSWORD', 'ORACLE_READER_PASSWORD'
) | ForEach-Object { @{ Name = $_ } }

Describe 'check-config-secrets: $env: y Set-Variable sensibles' {
  BeforeAll {
    $script:EnvNames = @(
      'FB_PAGE_TOKEN', 'VERIFICATION_HMAC_SECRET', 'KAPSO_SANDBOX_API_KEY', 'KAPSO_PRODUCTION_API_KEY', 'TIKTOK_ACCESS_TOKEN',
      'TILE_API_KEY', 'ORACLE_WALLET_PASSWORD', 'ORACLE_ADMIN_PASSWORD', 'ORACLE_APP_PASSWORD', 'ORACLE_READER_PASSWORD'
    )
  }
  BeforeEach { $script:Root = New-TempRepo }
  AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

  It 'ENV_SECRET_NAMES contiene exactamente las variables de entorno equivalentes' {
    . (Join-Path $PSScriptRoot 'check-config-secrets.ps1') -DefinitionsOnly
    @($ENV_SECRET_NAMES) | Should -Be $script:EnvNames
  }

  It '$env:<Name> = valor falla, nombra variable y archivo, y no imprime el centinela' -ForEach $envSecretCases {
    $s = New-Sentinel 'ENVSECRET'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$env:$Name = '$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'Set-Variable -Name <Name> -Value valor falla sin imprimir el centinela' -ForEach $envSecretCases {
    $s = New-Sentinel 'SETVAR'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.local.ps1') -Value "Set-Variable -Name $Name -Value '$s'" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape("$Name en install/config.local.ps1"))
    $r.Output | Should -Not -Match ([regex]::Escape($s))
  }

  It 'Set-Variable / New-Variable con nombre de SECRET_NAMES (-Name, -Value o posicionales) falla' -ForEach $secretCases {
    $s = New-Sentinel 'SETVAR'
    $lines = @(
      "Set-Variable -Name $Name -Value '$s'",
      "Set-Variable '$Name' '$s'",
      "New-Variable -Name '$Name' -Value '$s'",
      "New-Variable $Name '$s'",
      "Set-Variable -Value '$s' -Name $Name -Scope Script"
    )
    foreach ($line in $lines) {
      Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value $line -Encoding UTF8
      $r = Invoke-Validator $script:Root
      $r.Exit | Should -Not -Be 0
      $r.Output | Should -Match ([regex]::Escape("$Name en install/config.ps1"))
      $r.Output | Should -Not -Match ([regex]::Escape($s))
    }
  }

  It '$env:<Name> y Set-Variable con valor vacío o $null pasan' -ForEach $envSecretCases {
    $lines = @("`$env:$Name = ''", "`$env:$Name = `$null", "Set-Variable -Name $Name -Value ''", "Set-Variable -Name $Name -Value `$null")
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value $lines -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'variables ajenas a la lista (env y Set-Variable) pasan' {
    $s = New-Sentinel 'OTHER'
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$env:AWS_REGION = '$s'`nSet-Variable -Name Region -Value '$s'" -Encoding UTF8
    (Invoke-Validator $script:Root).Exit | Should -Be 0
  }

  It 'valor no constante en $env:<Name> falla sin imprimir expresión' {
    Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value "`$env:FB_PAGE_TOKEN = (Get-Content algo.txt)" -Encoding UTF8
    $r = Invoke-Validator $script:Root
    $r.Exit | Should -Not -Be 0
    $r.Output | Should -Match ([regex]::Escape('FB_PAGE_TOKEN en install/config.ps1'))
    $r.Output | Should -Not -Match 'algo\.txt'
  }

  It 'propiedad: con subconjuntos y centinelas generados se reportan exactamente los nombres con valor, sin imprimirlos' {
    $names = @($script:EnvNames)
    foreach ($i in 1..6) {
      $subset = @($names | Get-Random -Count (Get-Random -Minimum 1 -Maximum ($names.Count + 1)))
      $sentinels = @()
      $lines = foreach ($n in $names) {
        $withValue = $subset -contains $n
        $s = New-Sentinel 'GEN'
        if ($withValue) { $sentinels += $s }
        $v = if ($withValue) { $s } else { '' }
        if ((Get-Random -Maximum 2) -eq 0) { "`$env:$n = '$v'" } else { "Set-Variable -Name $n -Value '$v'" }
      }
      Set-Content -LiteralPath (Join-Path $script:Root 'install\config.ps1') -Value $lines -Encoding UTF8
      $r = Invoke-Validator $script:Root
      $r.Exit | Should -Not -Be 0
      foreach ($n in $names) {
        ($r.Output -match "(?m)^\s*- $n en install/config\.ps1\s*$") | Should -Be ($subset -contains $n)
      }
      foreach ($s in $sentinels) { $r.Output | Should -Not -Match ([regex]::Escape($s)) }
    }
  }
}
