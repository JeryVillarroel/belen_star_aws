# Pester 3.x. Ejecuta deploy.ps1 en un proceso hijo con stubs de flutter y aws en el PATH.
# Valida: orden de pasos, Cache-Control, código de salida y paso fallido (Requisitos 20.10, 20.11).
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:DeploySource = (Resolve-Path (Join-Path $here '..\..\deploy.ps1')).Path

function Invoke-DeployDryRun([string]$FailStep = '') {
  $root = Join-Path ([IO.Path]::GetTempPath()) ("deploy-dryrun-" + [guid]::NewGuid().ToString('N'))
  $shim = Join-Path $root 'shim'
  $proj = Join-Path $root 'proj'
  New-Item -ItemType Directory -Path $shim, $proj | Out-Null
  Copy-Item $script:DeploySource (Join-Path $proj 'deploy.ps1')
  $log = Join-Path $root 'calls.log'

  $flutter = @(
    '@echo off',
    'echo flutter %*>>"%DEPLOY_TEST_LOG%"',
    'if "%FAIL_STEP%"=="build" exit /b 3',
    'mkdir build\web 2>nul',
    'for %%F in (index.html flutter_service_worker.js flutter_bootstrap.js version.json manifest.json main.dart.js) do echo x>build\web\%%F',
    'exit /b 0'
  )
  $aws = @(
    '@echo off',
    'echo aws %*>>"%DEPLOY_TEST_LOG%"',
    'if "%1 %2"=="s3 sync" ( if "%FAIL_STEP%"=="sync" exit /b 4 )',
    'if "%1 %2"=="s3 cp" ( if "%FAIL_STEP%"=="cp" exit /b 5 )',
    'if "%2"=="create-invalidation" ( if "%FAIL_STEP%"=="invalidation" exit /b 6 )',
    'if "%2"=="get-distribution" ( if "%FAIL_STEP%"=="domain" exit /b 7 )',
    'if "%2"=="get-distribution" echo d111111abcdef8.cloudfront.net',
    'exit /b 0'
  )
  Set-Content -LiteralPath (Join-Path $shim 'flutter.cmd') -Value $flutter -Encoding ASCII
  Set-Content -LiteralPath (Join-Path $shim 'aws.cmd') -Value $aws -Encoding ASCII

  $oldPath = $env:PATH
  try {
    $env:PATH = "$shim;$oldPath"
    $env:DEPLOY_TEST_LOG = $log
    $env:FAIL_STEP = $FailStep
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $proj 'deploy.ps1') `
      -BucketName test-bucket -DistributionId EDIST123 -Region us-east-1 2>&1 | Out-String
    $code = $LASTEXITCODE
  }
  finally {
    $env:PATH = $oldPath
    Remove-Item Env:\DEPLOY_TEST_LOG, Env:\FAIL_STEP -ErrorAction SilentlyContinue
  }
  $calls = @()
  if (Test-Path -LiteralPath $log) { $calls = @(Get-Content -LiteralPath $log) }
  Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
  return [pscustomobject]@{ ExitCode = $code; Output = $out; Calls = $calls }
}

Describe 'deploy.ps1 dry-run con flutter y aws simulados' {

  Context 'ejecución exitosa' {
    $r = Invoke-DeployDryRun

    It 'termina con código 0' { $r.ExitCode | Should Be 0 }

    It 'ejecuta los pasos en orden: build, sync, cp x5, invalidación, consulta de dominio' {
      $r.Calls.Count | Should Be 9
      $r.Calls[0] | Should Match '^flutter build web --release'
      $r.Calls[1] | Should Match '^aws s3 sync '
      2..6 | ForEach-Object { $r.Calls[$_] | Should Match '^aws s3 cp ' }
      $r.Calls[7] | Should Match '^aws cloudfront create-invalidation '
      $r.Calls[8] | Should Match '^aws cloudfront get-distribution '
    }

    It 'sync usa Cache-Control inmutable y excluye los Entry_Files' {
      $r.Calls[1] | Should Match 'public, max-age=31536000, immutable'
      $r.Calls[1] | Should Match '--exclude index.html'
      $r.Calls[1] | Should Match '--exclude manifest.json'
    }

    It 'cada cp de Entry_Files usa no-cache' {
      2..6 | ForEach-Object {
        $r.Calls[$_] | Should Match 'no-cache, no-store, must-revalidate'
        $r.Calls[$_] | Should Not Match 'immutable'
      }
    }

    It 'invalida las rutas de los Entry_Files' {
      $r.Calls[7] | Should Match '/index.html'
      $r.Calls[7] | Should Match '--distribution-id EDIST123'
    }

    It 'imprime la URL de origen de CloudFront al final' {
      $r.Output | Should Match 'CloudFront_Origin: https://d111111abcdef8\.cloudfront\.net'
    }
  }

  $cases = @(
    @{ Step = 'build';        Name = '1/5'; Expected = 1; Code = 3 },
    @{ Step = 'sync';         Name = '2/5'; Expected = 2; Code = 4 },
    @{ Step = 'cp';           Name = '3/5'; Expected = 3; Code = 5 },
    @{ Step = 'invalidation'; Name = '4/5'; Expected = 8; Code = 6 },
    @{ Step = 'domain';       Name = '5/5'; Expected = 9; Code = 7 }
  )
  foreach ($c in $cases) {
    Context "fallo en el paso $($c.Step)" {
      $r = Invoke-DeployDryRun -FailStep $c.Step

      It 'devuelve el código distinto de cero del paso fallido' { $r.ExitCode | Should Be $c.Code }

      It 'imprime el nombre del paso fallido' {
        $r.Output | Should Match ("ERROR en el paso '" + [regex]::Escape($c.Name))
      }

      It 'no ejecuta los pasos posteriores' { $r.Calls.Count | Should Be $c.Expected }

      It 'no imprime el mensaje de despliegue completado' {
        $r.Output | Should Not Match 'Despliegue completado'
      }
    }
  }
}

Describe 'deploy.ps1 manejo de TILE_API_KEY' {
  $script:savedKey = $env:TILE_API_KEY
  . $script:DeploySource

  Context 'Get-BuildDefines' {
    It 'incluye el define TILE_API_KEY cuando la variable está definida (Req 7.1)' {
      $env:TILE_API_KEY = 'abc123'
      $d = Get-BuildDefines 'path'
      ($d -contains '--dart-define=TILE_API_KEY=abc123') | Should Be $true
      ($d -contains '--dart-define=URL_STRATEGY=path') | Should Be $true
    }
    It 'omite el define cuando la variable está vacía (Req 7.2)' {
      $env:TILE_API_KEY = ''
      $d = Get-BuildDefines 'path'
      @($d | Where-Object { $_ -like '*TILE_API_KEY*' }).Count | Should Be 0
    }
    It 'omite el define cuando la variable no existe (Req 7.2)' {
      Remove-Item Env:\TILE_API_KEY -ErrorAction SilentlyContinue
      $d = Get-BuildDefines 'path'
      @($d | Where-Object { $_ -like '*TILE_API_KEY*' }).Count | Should Be 0
    }
  }

  Context 'dry run con clave centinela' {
    $sentinel = 'SENTINEL-KEY-9f3a1c7e'
    $env:TILE_API_KEY = $sentinel
    try { $r = Invoke-DeployDryRun } finally { }

    It 'el despliegue termina con código 0' { $r.ExitCode | Should Be 0 }
    It 'la clave no aparece en la salida capturada (Req 7.3)' {
      $r.Output.Contains($sentinel) | Should Be $false
    }
    It 'la clave sí llega a flutter como define' {
      $r.Calls[0].Contains("--dart-define=TILE_API_KEY=$sentinel") | Should Be $true
    }
  }

  if ($null -eq $script:savedKey) { Remove-Item Env:\TILE_API_KEY -ErrorAction SilentlyContinue }
  else { $env:TILE_API_KEY = $script:savedKey }
}

