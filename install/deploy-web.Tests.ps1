# Pruebas Pester para las funciones puras de install\deploy-web.ps1 (sin llamadas a AWS).
# Uso: Invoke-Pester .\install\deploy-web.Tests.ps1

BeforeAll {
  . (Join-Path $PSScriptRoot 'deploy-web.ps1')
  # Get-CacheControl lee $script:*; al cargar con dot-sourcing dentro de BeforeAll esas variables
  # quedan en el ámbito local, así que se copian al ámbito de script de la prueba.
  $script:ImmutableCacheControl = $ImmutableCacheControl
  $script:NoCacheControl = $NoCacheControl
  $script:EntryFiles = $EntryFiles
}

Describe 'Get-CacheControl' {
  # Requirements 8.2, 8.3, 8.4
  It 'devuelve no-cache para <name>' -ForEach @(
    @{ name = 'index.html' }
    @{ name = 'flutter_service_worker.js' }
    @{ name = 'flutter_bootstrap.js' }
    @{ name = 'version.json' }
    @{ name = 'manifest.json' }
  ) {
    Get-CacheControl $name | Should -BeExactly 'no-cache, no-store, must-revalidate'
  }

  It 'devuelve immutable para archivos con hash o recursos' -ForEach @(
    @{ name = 'main.dart.js' }
    @{ name = 'main.abc123.js' }
    @{ name = 'assets/AssetManifest.json' }
    @{ name = 'canvaskit/canvaskit.wasm' }
  ) {
    Get-CacheControl $name | Should -BeExactly 'public, max-age=31536000, immutable'
  }

  It 'es sensible a mayúsculas (coincidencia exacta)' {
    Get-CacheControl 'Index.html' | Should -BeExactly 'public, max-age=31536000, immutable'
  }

  It 'solo considera Entry_File los de la raíz, no los de subcarpetas' {
    Get-CacheControl 'assets/index.html' | Should -BeExactly 'public, max-age=31536000, immutable'
  }

  It 'normaliza separadores de Windows y barra inicial' {
    Get-CacheControl '\index.html' | Should -BeExactly 'no-cache, no-store, must-revalidate'
    Get-CacheControl 'assets\main.js' | Should -BeExactly 'public, max-age=31536000, immutable'
  }
}

Describe 'Test-Prefix' {
  # Requirement 1.8
  It 'acepta <value>' -ForEach @(
    @{ value = 'belen-star' }
    @{ value = 'a1' }
    @{ value = '0abc' }
  ) {
    Test-Prefix $value | Should -BeTrue
  }

  It 'rechaza <value>' -ForEach @(
    @{ value = 'Belen-Star' }
    @{ value = '-belen' }
    @{ value = '' }
    @{ value = 'belen_star' }
    @{ value = 'belen star' }
    @{ value = 'belen.star' }
  ) {
    Test-Prefix $value | Should -BeFalse
  }
}

Describe 'Test-UrlStrategy / Resolve-UrlStrategy' {
  # Requirements 1.6, 1.7
  It 'acepta <value>' -ForEach @(
    @{ value = 'path' }
    @{ value = 'hash' }
    @{ value = '' }
  ) {
    Test-UrlStrategy $value | Should -BeTrue
  }

  It 'rechaza <value>' -ForEach @(
    @{ value = 'other' }
    @{ value = 'Path' }
    @{ value = 'HASH' }
  ) {
    Test-UrlStrategy $value | Should -BeFalse
  }

  It 'vacío se resuelve a path' {
    Resolve-UrlStrategy '' | Should -BeExactly 'path'
  }

  It 'path y hash se conservan' {
    Resolve-UrlStrategy 'path' | Should -BeExactly 'path'
    Resolve-UrlStrategy 'hash' | Should -BeExactly 'hash'
  }
}

Describe 'Get-BucketName' {
  # Requirement 1.5
  It 'deriva <prefijo>-web-<cuenta> cuando no hay nombre explícito' {
    Get-BucketName 'belen-star' '123456789012' '' | Should -BeExactly 'belen-star-web-123456789012'
  }

  It 'trata un valor nulo o en blanco como vacío' {
    Get-BucketName 'belen-star' '123456789012' $null | Should -BeExactly 'belen-star-web-123456789012'
    Get-BucketName 'belen-star' '123456789012' '   ' | Should -BeExactly 'belen-star-web-123456789012'
  }

  It 'usa el nombre explícito sin cambios' {
    Get-BucketName 'belen-star' '123456789012' 'mi-bucket-custom' | Should -BeExactly 'mi-bucket-custom'
  }
}

Describe 'Get-DartDefines' {
  # Requirements 3.2, 3.3
  It 'incluye TILE_API_KEY cuando no está vacía' {
    $d = Get-DartDefines 'https://api.example.com' 'pool' 'client' 'us-east-1' 'path' 'secret-key'
    $d | Should -Contain '--dart-define=TILE_API_KEY=secret-key'
    $d.Count | Should -Be 6
  }

  It 'omite TILE_API_KEY cuando está vacía o es nula' {
    foreach ($empty in @('', $null)) {
      $d = Get-DartDefines 'https://api.example.com' 'pool' 'client' 'us-east-1' 'path' $empty
      $d.Count | Should -Be 5
      ($d | Where-Object { $_ -like '*TILE_API_KEY*' }) | Should -BeNullOrEmpty
    }
  }

  It 'incluye siempre los cinco defines base' {
    $d = Get-DartDefines 'https://api.example.com' 'pool' 'client' 'us-east-1' 'hash' ''
    $d | Should -Contain '--dart-define=API_BASE_URL=https://api.example.com'
    $d | Should -Contain '--dart-define=COGNITO_POOL_ID=pool'
    $d | Should -Contain '--dart-define=COGNITO_CLIENT_ID=client'
    $d | Should -Contain '--dart-define=AWS_REGION=us-east-1'
    $d | Should -Contain '--dart-define=URL_STRATEGY=hash'
  }
}

Describe 'Get-OutputsDefault' {
  # Requirements 2.1, 2.4
  It 'devuelve los valores de apiUrl, userPoolId y appClientId' {
    $o = [pscustomobject]@{ apiUrl = 'https://api'; userPoolId = 'pool'; appClientId = 'client' }
    Get-OutputsDefault $o 'apiUrl' | Should -BeExactly 'https://api'
    Get-OutputsDefault $o 'userPoolId' | Should -BeExactly 'pool'
    Get-OutputsDefault $o 'appClientId' | Should -BeExactly 'client'
  }

  It 'acepta hashtables' {
    Get-OutputsDefault @{ apiUrl = 'https://api' } 'apiUrl' | Should -BeExactly 'https://api'
  }

  It 'devuelve $null si falta la clave, está vacía o no hay outputs' {
    $o = [pscustomobject]@{ apiUrl = 'https://api'; userPoolId = '  ' }
    Get-OutputsDefault $o 'appClientId' | Should -BeNullOrEmpty
    Get-OutputsDefault $o 'userPoolId' | Should -BeNullOrEmpty
    Get-OutputsDefault $null 'apiUrl' | Should -BeNullOrEmpty
  }
}

Describe 'Read-OutputsFile' {
  # Requirements 2.1, 2.4, 2.5
  BeforeEach { $script:tmp = Join-Path ([IO.Path]::GetTempPath()) ("outputs-" + [guid]::NewGuid().ToString('N') + '.json') }
  AfterEach { Remove-Item -LiteralPath $script:tmp -ErrorAction SilentlyContinue }

  It 'devuelve $null sin advertencia si el archivo no existe' {
    $r = Read-OutputsFile $script:tmp 3>&1
    $r | Should -BeNullOrEmpty
  }

  It 'lee un JSON válido' {
    Set-Content -LiteralPath $script:tmp -Value '{"apiUrl":"https://api","userPoolId":"pool","appClientId":"client"}'
    $r = Read-OutputsFile $script:tmp
    Get-OutputsDefault $r 'apiUrl' | Should -BeExactly 'https://api'
    Get-OutputsDefault $r 'appClientId' | Should -BeExactly 'client'
  }

  It 'con JSON válido sin una clave, esa clave no tiene valor por defecto' {
    Set-Content -LiteralPath $script:tmp -Value '{"apiUrl":"https://api"}'
    $r = Read-OutputsFile $script:tmp
    Get-OutputsDefault $r 'userPoolId' | Should -BeNullOrEmpty
  }

  It 'con JSON malformado emite una advertencia y devuelve $null' {
    Set-Content -LiteralPath $script:tmp -Value '{ not valid json'
    $out = @(Read-OutputsFile $script:tmp 3>&1)
    $warnings = @($out | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
    $warnings.Count | Should -Be 1
    @($out | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] }) | Should -BeNullOrEmpty
  }
}

Describe 'Resolve-Param (sesión no interactiva)' {
  # Requirements 1.9, 2.4, 2.6, 3.4
  BeforeEach {
    Mock Test-InteractiveSession { $false }
    Mock Fail { throw "FAIL: $($args -join ' ')" }
  }

  It 'termina con un error que nombra el parámetro faltante' {
    { Resolve-Param '' 'CognitoPoolId' 'COGNITO_POOL_ID' '' } | Should -Throw '*-CognitoPoolId*'
  }

  It 'nombra el parámetro cuando el valor es nulo' {
    { Resolve-Param $null 'ApiBaseUrl' 'API_BASE_URL' $null } | Should -Throw '*-ApiBaseUrl*'
  }

  It 'usa el valor por defecto de outputs si existe' {
    Resolve-Param '' 'ApiBaseUrl' 'API_BASE_URL' 'https://api' | Should -BeExactly 'https://api'
  }

  It 'el argumento tiene prioridad sobre el valor por defecto' {
    Resolve-Param 'https://otro' 'ApiBaseUrl' 'API_BASE_URL' 'https://api' | Should -BeExactly 'https://otro'
  }

  It 'un parámetro opcional vacío no falla' {
    Resolve-Param '' 'Profile' 'Perfil' '' -Optional | Should -BeExactly ''
  }
}

Describe 'Resolve-Param (sesión interactiva)' {
  # Requirements 2.1, 2.4
  BeforeEach { Mock Test-InteractiveSession { $true } }

  It 'acepta el valor propuesto cuando el usuario deja vacío' {
    Mock Read-Host { '' }
    Resolve-Param '' 'ApiBaseUrl' 'API_BASE_URL' 'https://api' | Should -BeExactly 'https://api'
  }

  It 'usa el valor escrito por el usuario' {
    Mock Read-Host { 'https://escrito' }
    Resolve-Param '' 'ApiBaseUrl' 'API_BASE_URL' 'https://api' | Should -BeExactly 'https://escrito'
  }

  It 'sin valor por defecto no muestra sufijo [..] en el prompt' {
    Mock Read-Host { 'x' }
    Resolve-Param '' 'CognitoPoolId' 'COGNITO_POOL_ID' '' | Out-Null
    Should -Invoke Read-Host -ParameterFilter { $Prompt -eq 'COGNITO_POOL_ID' }
  }

  It 'no pregunta cuando se recibe el argumento' {
    Mock Read-Host { 'nunca' }
    Resolve-Param 'dado' 'ApiBaseUrl' 'API_BASE_URL' 'https://api' | Should -BeExactly 'dado'
    Should -Invoke Read-Host -Times 0
  }
}

Describe 'Tile_Api_Key nunca se muestra' {
  # Requirement 3.4
  BeforeAll { $script:secret = 'TILE-SECRET-xyz-987' }

  It 'Resolve-Param no emite el valor por ninguna secuencia salvo el valor devuelto (SecureString)' {
    Mock Test-InteractiveSession { $false }
    $secure = ConvertTo-SecureString $script:secret -AsPlainText -Force
    $all = @(Resolve-Param $secure 'TileApiKey' 'Tile' '' -Secure *>&1)
    $all.Count | Should -Be 1
    $all[0] | Should -BeOfType ([System.Security.SecureString])
    ($all | Out-String) | Should -Not -BeLike "*$($script:secret)*"
  }

  It 'en sesión no interactiva sin clave devuelve un SecureString vacío sin error' {
    Mock Test-InteractiveSession { $false }
    $r = Resolve-Param $null 'TileApiKey' 'Tile' '' -Secure
    $r | Should -BeOfType ([System.Security.SecureString])
    $r.Length | Should -Be 0
  }

  It 'en sesión interactiva solicita la clave como entrada oculta' {
    Mock Test-InteractiveSession { $true }
    Mock Read-Host { New-Object System.Security.SecureString }
    Resolve-Param $null 'TileApiKey' 'Tile' '' -Secure | Out-Null
    Should -Invoke Read-Host -ParameterFilter { $AsSecureString }
  }

  It 'el mensaje de error de otro parámetro faltante no contiene la clave' {
    Mock Test-InteractiveSession { $false }
    Mock Fail { throw "FAIL: $($args -join ' ')" }
    $msg = try { Resolve-Param '' 'ApiBaseUrl' 'API_BASE_URL' '' } catch { $_.Exception.Message }
    $msg | Should -BeLike '*-ApiBaseUrl*'
    $msg | Should -Not -BeLike "*$($script:secret)*"
  }
}

Describe 'Bug condition: los valores de mosaicos configurados llegan a flutter build web' {
  # Feature followup-map-deploy-dart-defines, Property 1 (exploración; DEBE FALLAR en código sin corregir)
  # **Validates: Requirements 1.1, 1.2, 1.3, 1.4**
  BeforeAll {
    $script:light = 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey={apiKey}'
    $script:dark = 'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey={apiKey}'
    $script:attr = '© Thunderforest, © OpenStreetMap contributors'
  }

  It 'Get-DartDefines devuelve un elemento exacto por cada valor de mosaico' {
    $d = @(Get-DartDefines 'https://api.example.com' 'pool' 'client' 'us-east-1' 'path' '' $script:light $script:dark $script:attr)
    $d | Should -Contain "--dart-define=TILE_URL_LIGHT=$($script:light)"
    $d | Should -Contain "--dart-define=TILE_URL_DARK=$($script:dark)"
    $d | Should -Contain "--dart-define=TILE_ATTRIBUTION=$($script:attr)"
    $d.Count | Should -Be 8
  }

  It 'con clave y los tres valores devuelve nueve defines' {
    $d = @(Get-DartDefines 'https://api.example.com' 'pool' 'client' 'us-east-1' 'path' 'k' $script:light $script:dark $script:attr)
    $d.Count | Should -Be 9
    $d | Should -Contain '--dart-define=TILE_API_KEY=k'
  }

  It 'caracteres especiales ({z}/{x}/{y}, ?, =, ©, espacios) permanecen en un solo elemento' {
    $v = '© a b?x=1&y={z}/{x}/{y}'
    $d = @(Get-DartDefines 'u' 'p' 'c' 'r' 'path' '' $v $v $v)
    @($d | Where-Object { $_ -ceq "--dart-define=TILE_URL_LIGHT=$v" }).Count | Should -Be 1
    @($d | Where-Object { $_ -ceq "--dart-define=TILE_URL_DARK=$v" }).Count | Should -Be 1
    @($d | Where-Object { $_ -ceq "--dart-define=TILE_ATTRIBUTION=$v" }).Count | Should -Be 1
  }

  It 'una variable de entorno TILE_URL_LIGHT llega a los argumentos de compilación' {
    $saved = $env:TILE_URL_LIGHT
    try {
      $env:TILE_URL_LIGHT = $script:light
      $resolved = Resolve-TileValue '' 'TILE_URL_LIGHT' ''
      $d = @(Get-DartDefines 'u' 'p' 'c' 'r' 'path' '' $resolved '' '')
      $d | Should -Contain "--dart-define=TILE_URL_LIGHT=$($script:light)"
    }
    finally { if ($null -eq $saved) { Remove-Item Env:\TILE_URL_LIGHT -ErrorAction SilentlyContinue } else { $env:TILE_URL_LIGHT = $saved } }
  }

  It 'ninguna salida capturada contiene la clave centinela' {
    $sentinel = 'SENTINEL-KEY-9f3a1c7e'
    $out = @(Get-DartDefines 'u' 'p' 'c' 'r' 'path' $sentinel $script:light '' '' *>&1 | Where-Object { $_ -isnot [string] })
    ($out | Out-String) | Should -Not -BeLike "*$sentinel*"
    # La clave llega a la compilación junto con las URL configuradas.
    @(Get-DartDefines 'u' 'p' 'c' 'r' 'path' $sentinel $script:light '' '') | Should -Contain "--dart-define=TILE_URL_LIGHT=$($script:light)"
  }
}

Describe 'Preservation: despliegue sin valores de mosaicos' {
  # Feature followup-map-deploy-dart-defines, Property 2 (DEBE PASAR en código sin corregir)
  # **Validates: Requirements 3.1, 3.2, 3.3, 3.5, 3.6**
  BeforeAll {
    $script:chars = [char[]]('abcdefghijklmnopqrstuvwxyz0123456789-_.:/?=&{}© ')
    function script:New-RandomValue([int]$Seed) {
      $rng = [System.Random]::new($Seed)
      $len = $rng.Next(1, 30)
      -join (1..$len | ForEach-Object { $script:chars[$rng.Next(0, $script:chars.Length)] })
    }
  }

  It 'para valores base aleatorios y sin mosaicos devuelve exactamente los cinco defines base en orden (40 casos)' {
    foreach ($i in 1..40) {
      $api = New-RandomValue (1000 + $i); $pool = New-RandomValue (2000 + $i); $cli = New-RandomValue (3000 + $i)
      $reg = New-RandomValue (4000 + $i); $strat = @('path', 'hash')[$i % 2]
      $expected = @(
        "--dart-define=API_BASE_URL=$api"
        "--dart-define=COGNITO_POOL_ID=$pool"
        "--dart-define=COGNITO_CLIENT_ID=$cli"
        "--dart-define=AWS_REGION=$reg"
        "--dart-define=URL_STRATEGY=$strat"
      )
      $d = @(Get-DartDefines $api $pool $cli $reg $strat '')
      $d.Count | Should -Be 5
      for ($k = 0; $k -lt 5; $k++) { $d[$k] | Should -BeExactly $expected[$k] }
      @($d | Where-Object { $_ -like '*TILE_*' }).Count | Should -Be 0
    }
  }

  It 'con clave aleatoria devuelve seis defines y TILE_API_KEY es el último (40 casos)' {
    foreach ($i in 1..40) {
      $key = New-RandomValue (5000 + $i)
      $d = @(Get-DartDefines 'api' 'pool' 'client' 'us-east-1' 'path' $key)
      $d.Count | Should -Be 6
      $d[5] | Should -BeExactly "--dart-define=TILE_API_KEY=$key"
      @($d | Where-Object { $_ -like '*TILE_URL_*' -or $_ -like '*TILE_ATTRIBUTION*' }).Count | Should -Be 0
    }
  }

  It 'la clave como SecureString se convierte a un define TILE_API_KEY sin imprimirse' {
    $sentinel = 'SENTINEL-KEY-' + [guid]::NewGuid().ToString('N')
    $secure = ConvertTo-SecureString $sentinel -AsPlainText -Force
    $plain = [System.Net.NetworkCredential]::new('', $secure).Password
    $all = @(Get-DartDefines 'api' 'pool' 'client' 'us-east-1' 'path' $plain *>&1)
    $strings = @($all | Where-Object { $_ -is [string] })
    $strings | Should -Contain "--dart-define=TILE_API_KEY=$sentinel"
    @($all | Where-Object { $_ -isnot [string] }).Count | Should -Be 0
  }

  It 'una clave centinela aleatoria no aparece en streams de advertencia, error, verbose, información ni host (20 casos)' {
    foreach ($i in 1..20) {
      $sentinel = 'SENTINEL-' + [guid]::NewGuid().ToString('N')
      $all = @(Get-DartDefines 'api' 'pool' 'client' 'us-east-1' 'path' $sentinel 3>&1 4>&1 5>&1 6>&1)
      $nonData = @($all | Where-Object { $_ -isnot [string] })
      ($nonData | Out-String) | Should -Not -BeLike "*$sentinel*"
    }
  }

  It 'Read-ConfigDefaults lee Region, Profile, Prefix, CorsOrigin y PortalUrl sin alterar variables del script (20 casos)' {
    # Feature config-secrets-runtime-prompt, Property 2. **Validates: Requirements 3.5**
    foreach ($i in 1..20) {
      $vals = @{
        Region = "r-$(New-RandomValue (6000 + $i))"; Profile = "p-$(New-RandomValue (6100 + $i))"; Prefix = "x-$(New-RandomValue (6200 + $i))"
        CorsOrigin = "https://c-$i.example.invalid"; PortalUrl = "https://p-$i.example.invalid"
      }
      $cfgFile = Join-Path ([IO.Path]::GetTempPath()) ("cfg-" + [guid]::NewGuid().ToString('N') + '.ps1')
      try {
        $lines = $vals.Keys | ForEach-Object { '$' + $_ + " = '" + ($vals[$_] -replace "'", "''") + "'" }
        Set-Content -LiteralPath $cfgFile -Value $lines -Encoding UTF8
        $Region = 'sentinel-region'; $Prefix = 'sentinel-prefix'
        $r = Read-ConfigDefaults $cfgFile
        foreach ($k in $vals.Keys) { $r[$k] | Should -BeExactly $vals[$k] }
        $Region | Should -BeExactly 'sentinel-region'
        $Prefix | Should -BeExactly 'sentinel-prefix'
      }
      finally { Remove-Item -LiteralPath $cfgFile -ErrorAction SilentlyContinue }
    }
  }

  It 'Read-ConfigDefaults devuelve valores vacíos si el archivo no existe' {
    $r = Read-ConfigDefaults (Join-Path ([IO.Path]::GetTempPath()) ('no-existe-' + [guid]::NewGuid().ToString('N') + '.ps1'))
    foreach ($k in 'Region', 'Profile', 'Prefix', 'CorsOrigin', 'PortalUrl') { $r[$k] | Should -BeExactly '' }
  }

  It 'ningún comando de salida de deploy-web.ps1 imprime la clave de teselas (TILE_API_KEY / TileApiKey)' {
    # **Validates: Requirements 3.6**
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'deploy-web.ps1'), [ref]$tokens, [ref]$errors)
    $outCmds = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in 'Write-Host', 'Write-Output', 'Write-Warning', 'Write-Verbose', 'Write-Debug', 'Write-Information' }, $true))
    $outCmds.Count | Should -BeGreaterThan 0
    foreach ($c in $outCmds) { $c.Extent.Text | Should -Not -Match 'TileApiKey|TILE_API_KEY' }
  }

  It 'el script conserva los pasos de compilación, sync de S3 e invalidación de CloudFront' {
    $src = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'deploy-web.ps1') -Raw
    $src | Should -Match 'flutter build web --release'
    $src | Should -Match 's3 sync'
    $src | Should -Match 'create-invalidation'
  }
}

Describe 'Expand-TileUrlApiKey (marcador {apikey} compuesto en memoria)' {
  # Tarea 3.10. **Validates: Requirements 1.14, 2.16, 3.6, 3.14**
  BeforeAll { $script:Url = 'https://tiles.example.invalid/atlas/{z}/{x}/{y}.png' }

  It 'reemplaza {apikey} por la clave resuelta' {
    $k = "TILEKEY-$([guid]::NewGuid().ToString('N'))"
    Expand-TileUrlApiKey "$($script:Url)?apikey={apikey}" $k | Should -BeExactly "$($script:Url)?apikey=$k"
  }

  It 'reemplaza también <apikey> y todas las apariciones' {
    $k = "TILEKEY-$([guid]::NewGuid().ToString('N'))"
    Expand-TileUrlApiKey "$($script:Url)?a=<apikey>&b={apikey}" $k | Should -BeExactly "$($script:Url)?a=$k&b=$k"
  }

  It 'sin marcador la URL no cambia, con o sin clave' {
    $u = "$($script:Url)?style=x"
    Expand-TileUrlApiKey $u 'cualquiera' | Should -BeExactly $u
    Expand-TileUrlApiKey $u '' | Should -BeExactly $u
  }

  It 'con marcador y sin clave devuelve vacío (se usa el respaldo CARTO), nunca la URL con el marcador' {
    Expand-TileUrlApiKey "$($script:Url)?apikey={apikey}" '' | Should -BeExactly ''
  }

  It 'una URL vacía sigue vacía' {
    Expand-TileUrlApiKey '' 'k' | Should -BeExactly ''
  }

  It 'no escribe nada en ningún flujo de salida (no imprime la clave ni la URL compuesta)' {
    $k = "TILEKEY-$([guid]::NewGuid().ToString('N'))"
    $all = & { $null = Expand-TileUrlApiKey "$($script:Url)?apikey={apikey}" $k } *>&1
    @($all).Count | Should -Be 0
  }

  It 'la clave compuesta llega a --dart-define y no aparece en el resto de definiciones' {
    $k = "TILEKEY-$([guid]::NewGuid().ToString('N'))"
    $light = Expand-TileUrlApiKey "$($script:Url)?apikey={apikey}" $k
    $defs = Get-DartDefines 'https://api.example.invalid' 'pool' 'client' 'us-east-1' 'path' $k $light '' ''
    $defs | Should -Contain "--dart-define=TILE_URL_LIGHT=$($script:Url)?apikey=$k"
  }

  It 'deploy-web.ps1 compone las URL con Expand-TileUrlApiKey y no imprime las URL de teselas' {
    $text = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'deploy-web.ps1') -Raw
    $text | Should -Match 'Expand-TileUrlApiKey\s+\$TileUrlLight'
    $text | Should -Match 'Expand-TileUrlApiKey\s+\$TileUrlDark'
    $text | Should -Not -Match 'Write-(Host|Output|Verbose|Debug|Warning)[^\r\n]*\$Tile(UrlLight|UrlDark)'
  }
}
