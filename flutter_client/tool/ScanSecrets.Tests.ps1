# Pester tests for tool/scan_secrets.ps1 (Req 8.1, 8.2, 8.3).
# Fixture strings are built by concatenation so this file holds no literal key pattern.

Describe 'scan_secrets.ps1' {
  BeforeEach {

  $script:Scanner = Join-Path $PSScriptRoot 'scan_secrets.ps1'
  $script:Shell = (Get-Process -Id $PID).Path
  $script:Param = '?ke' + 'y='
  $script:KeyA = 'abcdEFGH' + '1234'
  $script:KeyB = 'zyxwVUTS' + '9876'
  $script:SavedKey = $env:TILE_API_KEY

  function script:New-Fixture([string]$RelPath, [string]$Content) {
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
    $file = Join-Path $root $RelPath
    New-Item -ItemType Directory -Path (Split-Path $file -Parent) -Force | Out-Null
    Set-Content -LiteralPath $file -Value $Content
    return @{ Root = $root; File = $file }
  }

  function script:Invoke-Scanner([string]$Root) {
    $out = & $script:Shell -NoProfile -File $script:Scanner -Root $Root 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Output = $out }
  }
    Remove-Item Env:TILE_API_KEY -ErrorAction SilentlyContinue
    $script:Roots = @()
  }
  AfterEach {
    foreach ($r in $script:Roots) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue }
    if ($null -eq $script:SavedKey) { Remove-Item Env:TILE_API_KEY -ErrorAction SilentlyContinue }
    else { $env:TILE_API_KEY = $script:SavedKey }
  }

  It 'flags a literal key in lib/, names the file, and redacts the key (Req 8.1)' {
    $fx = New-Fixture 'lib\tiles.dart' ("const u = 'https://tiles.example.com/{z}/{x}/{y}.png" + $script:Param + $script:KeyA + "';")
    $script:Roots += $fx.Root
    $r = Invoke-Scanner $fx.Root
    $r.Code | Should Be 1
    $r.Output | Should Match 'tiles\.dart'
    $r.Output | Should Not Match ([regex]::Escape($script:KeyA))
  }

  It 'accepts the {apiKey} placeholder in lib/ (Req 8.2)' {
    $fx = New-Fixture 'lib\tiles.dart' ("const u = 'https://tiles.example.com/{z}/{x}/{y}.png" + $script:Param + "{apiKey}';")
    $script:Roots += $fx.Root
    (Invoke-Scanner $fx.Root).Code | Should Be 0
  }

  It 'accepts the TILE_API_KEY value in build/web (Req 8.3)' {
    $fx = New-Fixture 'build\web\main.dart.js' ("var u='https://tiles.example.com/t.png" + $script:Param + $script:KeyA + "';")
    $script:Roots += $fx.Root
    $env:TILE_API_KEY = $script:KeyA
    (Invoke-Scanner $fx.Root).Code | Should Be 0
  }

  It 'reports a different key in build/web (Req 8.3)' {
    $fx = New-Fixture 'build\web\main.dart.js' ("var u='https://tiles.example.com/t.png" + $script:Param + $script:KeyB + "';")
    $script:Roots += $fx.Root
    $env:TILE_API_KEY = $script:KeyA
    $r = Invoke-Scanner $fx.Root
    $r.Code | Should Be 1
    $r.Output | Should Not Match ([regex]::Escape($script:KeyB))
  }
}


