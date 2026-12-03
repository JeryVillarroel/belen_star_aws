# Prueba de exploración de la condición de bug (Property 1) de la spec facebook-publish-not-configured-fix.
# Carga install\deploy.ps1 como texto, extrae la construcción de $extra/$vars del paso 8 y la simula en memoria
# con entradas generadas (vacío, solo espacios, texto) para PageId, PageToken y entorno existente de `publisher`.
# No llama a AWS (Aws/AwsTry son simulacros), no ejecuta deploy.ps1 ni validate.ps1 y no lee config.ps1.
# Comportamiento esperado (design.md): FB_PAGE_ID y FB_PAGE_TOKEN = valor proporcionado o, si no hay, el existente;
# advertencia que nombra cada variable vacía; ningún valor secreto en la salida.
# EN CÓDIGO SIN CORREGIR ESTA PRUEBA DEBE FALLAR (confirma el bug).
# Uso: Invoke-Pester .\install\lib\facebook-env.Tests.ps1
# **Validates: Requirements 1.1, 1.2, 1.3, 1.4**

BeforeDiscovery {
  # Valores ficticios. 'SENTINEL' hace de secreto para comprobar que no se imprime.
  $ids = @('', '   ', 'page-111')
  $tokens = @('', '   ', 'SENTINEL-TOKEN-NEW')
  $exIds = @($null, '', 'page-OLD')
  $exTokens = @($null, '', 'SENTINEL-TOKEN-OLD')
  $script:Cases = foreach ($i in $ids) { foreach ($t in $tokens) { foreach ($ei in $exIds) { foreach ($et in $exTokens) {
    $bug = ((-not $i.Trim()) -and (-not $ei)) -or ((-not $t.Trim()) -and (-not $et)) -or ((-not $t.Trim()) -and $et) -or ((-not $i.Trim()) -and $ei)
    if ($bug) { @{ PageId = $i; PageToken = $t; ExId = $ei; ExToken = $et } }
  } } } }
}

BeforeAll {
  $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
  $deployText = [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'install\deploy.ps1'), (New-Object Text.UTF8Encoding($false)))
  # Fragmento del paso 8: desde la definición de $kapso hasta antes del bucle `foreach ($fn in $functions)`.
  $m = [regex]::Match($deployText, '(?s)(\r?\n\s*\$kapso = @\{.*?)(\r?\n\s*foreach \(\$fn in \$functions\))')
  if (-not $m.Success) { throw 'No se encontró la construcción de $extra del paso 8 en install\deploy.ps1' }
  $script:PreLoop = $m.Groups[1].Value
  # Línea que arma $vars a partir de $extra[$fn].
  $v = [regex]::Match($deployText, '(?m)^\s*foreach \(\$k in \$extra\[\$fn\]\.Keys\).*$')
  if (-not $v.Success) { throw 'No se encontró el armado de $vars del paso 8 en install\deploy.ps1' }
  $script:VarsLine = $v.Value
  $script:RuntimeValues = Join-Path $script:RepoRoot 'install\lib\runtime-values.ps1'

  # Simula el paso 8 solo para `publisher`. Devuelve @{ Vars; Warnings; Output }.
  function script:Invoke-Step8([string]$PageId, [string]$PageToken, $ExistingId, $ExistingToken) {
    $sim = {
      param($PreLoop, $VarsLine, $RuntimeValues, $FbPageId, $FbPageToken, $ExistingId, $ExistingToken)
      $script:warnings = [System.Collections.Generic.List[string]]::new()
      $script:output = [System.Collections.Generic.List[string]]::new()
      function Write-Warning { param([Parameter(ValueFromRemainingArguments)]$Message) $script:warnings.Add(($Message -join ' ')) }
      function Write-Host { param([Parameter(ValueFromRemainingArguments)]$Object) $script:output.Add(($Object -join ' ')) }
      if (Test-Path $RuntimeValues) { . $RuntimeValues }
      # Simulacros de AWS: devuelven el entorno existente de la Lambda sin tocar la red.
      $existing = @{}
      if ($null -ne $ExistingId -and $ExistingId -ne '') { $existing['FB_PAGE_ID'] = $ExistingId }
      if ($null -ne $ExistingToken -and $ExistingToken -ne '') { $existing['FB_PAGE_TOKEN'] = $ExistingToken }
      function AwsTry { $true }
      function Aws {
        if (($args -join ' ') -match 'get-function-configuration') {
          if ($existing.Count) { return ($existing | ConvertTo-Json -Compress) } else { return 'null' }
        }
      }
      $fn = 'publisher'; $SyncFunctions = @(); $SyncEnabled = $false; $common = @{}
      $fnName = @{ publisher = 'x-publisher' }
      Invoke-Expression $PreLoop
      $vars = @{}
      Invoke-Expression $VarsLine
      @{ Vars = $vars; Warnings = @($script:warnings); Output = @($script:output) }
    }
    & $sim $script:PreLoop $script:VarsLine $script:RuntimeValues $PageId $PageToken $ExistingId $ExistingToken
  }
}

Describe 'Bug condition: entorno de publisher con valores de Facebook' {
  It 'PageId=<PageId>|Token=<PageToken>|Existente id=<ExId> token=<ExToken>' -ForEach $script:Cases {
    $r = Invoke-Step8 $PageId $PageToken $ExId $ExToken

    $expId = if ($PageId.Trim()) { $PageId } elseif ($ExId) { $ExId } else { $null }
    $expTok = if ($PageToken.Trim()) { $PageToken } elseif ($ExToken) { $ExToken } else { $null }

    # Valores esperados en el entorno (las claves vacías se descartan, como en $vars).
    $r.Vars['FB_PAGE_ID'] | Should -Be $expId -Because 'FB_PAGE_ID debe ser el proporcionado o el existente'
    $r.Vars['FB_PAGE_TOKEN'] | Should -Be $expTok -Because 'FB_PAGE_TOKEN debe ser el proporcionado o el existente'

    # Advertencia que nombra cada variable que sigue vacía.
    $text = ($r.Warnings -join "`n")
    if (-not $expId) { $text | Should -Match 'FB_PAGE_ID' -Because 'debe avisar que falta FB_PAGE_ID' }
    if (-not $expTok) { $text | Should -Match 'FB_PAGE_TOKEN' -Because 'debe avisar que falta FB_PAGE_TOKEN' }

    # Ningún secreto en la salida.
    $all = ($r.Warnings + $r.Output) -join "`n"
    $all | Should -Not -Match 'SENTINEL-TOKEN'
  }
}
