<#
.SYNOPSIS
  Valida que los archivos de configuración versionados no contengan secretos ni datos personales reales
  y que las reglas de .gitignore sean las esperadas.

.DESCRIPTION
  Spec config-secrets-runtime-prompt (tarea 3.2). Analiza con el AST de PowerShell, sin ejecutarlos:
  install/config.ps1, install/config.local.ps1, install/config.example.ps1 y flutter_client/deploy.config.example.ps1
  (y flutter_client/deploy.config.ps1 solo si existe). Revisa install/.outputs.json y las reglas de .gitignore.

  La salida nunca incluye valores: solo "<Variable> en <archivo>" o la ruta y la regla violada.
  Código de salida: 0 sin violaciones, 1 con violaciones.

  Con -DefinitionsOnly (uso con dot-sourcing) solo define las constantes y no valida nada.

.EXAMPLE
  .\install\lib\check-config-secrets.ps1 -RepoRoot .
#>
[CmdletBinding()]
param(
  [string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
  [switch]$DefinitionsOnly
)

# Constantes únicas (design.md).
$SECRET_NAMES = @(
  'FbPageToken', 'VerificationHmacSecret', 'KapsoSandboxApiKey', 'KapsoProductionApiKey', 'TiktokAccessToken',
  'TileApiKey', 'OracleWalletPassword', 'OracleAdminPassword', 'OracleAppPassword', 'OracleReaderPassword'
)
# Variables de entorno equivalentes a SECRET_NAMES (mismo orden).
$ENV_SECRET_NAMES = @(
  'FB_PAGE_TOKEN', 'VERIFICATION_HMAC_SECRET', 'KAPSO_SANDBOX_API_KEY', 'KAPSO_PRODUCTION_API_KEY', 'TIKTOK_ACCESS_TOKEN',
  'TILE_API_KEY', 'ORACLE_WALLET_PASSWORD', 'ORACLE_ADMIN_PASSWORD', 'ORACLE_APP_PASSWORD', 'ORACLE_READER_PASSWORD'
)
$PERSONAL_NAMES = @('PoliceEmails', 'PolicePhones', 'WhatsappBroadcastTo', 'ValidationWhatsappPhone', 'SesFrom', 'SyncAlarmEmail')
# Marcadores permitidos: vacío, correos @example.invalid y teléfonos +1555555xxxx.
$ALLOWED_PLACEHOLDERS = @('', 'example.invalid', '+1555555xxxx')
# URL de teselas: pueden usar apikey={apikey} (o <apikey>) o apikey= vacío, pero nunca una clave real.
$TILE_URL_NAMES = @('TileUrlLight', 'TileUrlDark')
$TILE_KEY_PLACEHOLDERS = @('', '{apikey}', '<apikey>')
$TRACKED_CONFIG_FILES = @('install/config.ps1', 'install/config.local.ps1', 'install/config.example.ps1', 'flutter_client/deploy.config.example.ps1')
$OPTIONAL_LOCAL_CONFIG_FILES = @('flutter_client/deploy.config.ps1')
# Cada regla: archivo .gitignore, ruta (relativa a la raíz del repo) y si debe estar ignorada.
$GITIGNORE_RULES = @(
  @{ GitIgnore = '.gitignore'; Path = 'install/config.ps1'; MustIgnore = $false },
  @{ GitIgnore = '.gitignore'; Path = 'install/config.local.ps1'; MustIgnore = $false },
  @{ GitIgnore = '.gitignore'; Path = 'deploy.config.ps1'; MustIgnore = $true },
  @{ GitIgnore = '.gitignore'; Path = 'install/.outputs.json'; MustIgnore = $true },
  @{ GitIgnore = 'flutter_client/.gitignore'; Path = 'flutter_client/deploy.config.ps1'; MustIgnore = $true }
)

if ($DefinitionsOnly) { return }

$ErrorActionPreference = 'Stop'
$RepoRoot = [IO.Path]::GetFullPath($RepoRoot)
$violations = New-Object 'System.Collections.Generic.List[string]'

function Add-Violation([string]$Message) {
  if (-not $violations.Contains($Message)) { $violations.Add($Message) }
}

function Get-RelPath([string]$Full) {
  $root = $RepoRoot.TrimEnd('\', '/')
  $rel = $Full.Substring($root.Length).TrimStart('\', '/')
  return ($rel -replace '\\', '/')
}

# ---------- Valores ----------

$emailRegex = '[^\s<>,;''"\(\)]+@[^\s<>,;''"\(\)]+'

function Test-AllowedEmail([string]$Email) {
  return ($Email -match '@example\.invalid$')
}

function Test-AllowedPhone([string]$Digits) {
  return ($Digits -match '^\+1555555\d{4}$')
}

# Devuelve la lista de cadenas constantes de la expresión, o $null si no es constante.
function Get-StaticStrings($Expr) {
  if ($null -eq $Expr) { return $null }
  if ($Expr -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return @([string]$Expr.Value) }
  if ($Expr -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
    if ($Expr.NestedExpressions.Count -eq 0) { return @([string]$Expr.Value) }
    return $null
  }
  if ($Expr -is [System.Management.Automation.Language.ConstantExpressionAst]) { return @([string]$Expr.Value) }
  if ($Expr -is [System.Management.Automation.Language.VariableExpressionAst]) {
    $n = $Expr.VariablePath.UserPath
    if ($n -eq 'null') { return ,@() }
    if ($n -eq 'true' -or $n -eq 'false') { return @($n) }
    return $null
  }
  if ($Expr -is [System.Management.Automation.Language.ArrayLiteralAst]) {
    $all = @()
    foreach ($e in $Expr.Elements) {
      $s = Get-StaticStrings $e
      if ($null -eq $s) { return $null }
      $all += $s
    }
    return ,$all
  }
  if ($Expr -is [System.Management.Automation.Language.ParenExpressionAst] -or
      $Expr -is [System.Management.Automation.Language.ArrayExpressionAst]) {
    $stmts = if ($Expr -is [System.Management.Automation.Language.ArrayExpressionAst]) { $Expr.SubExpression.Statements } else { @($Expr.Pipeline) }
    $all = @()
    foreach ($st in $stmts) {
      if ($st -is [System.Management.Automation.Language.PipelineAst] -and $st.PipelineElements.Count -eq 1 -and
          $st.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
        $s = Get-StaticStrings $st.PipelineElements[0].Expression
        if ($null -eq $s) { return $null }
        $all += $s
      } else { return $null }
    }
    return ,$all
  }
  return $null
}

# Indica si algún texto contiene un correo o un teléfono E.164 no permitido.
function Test-PersonalValue([string[]]$Values) {
  foreach ($v in $Values) {
    if ([string]::IsNullOrWhiteSpace($v)) { continue }
    foreach ($m in [regex]::Matches($v, $emailRegex)) {
      if (-not (Test-AllowedEmail $m.Value)) { return $true }
    }
    foreach ($part in ($v -split '[,;]')) {
      $digits = ($part.Trim() -replace '[\s\-\.\(\)]', '')
      if ($digits -match '^\+?\d{8,15}$' -and -not (Test-AllowedPhone $digits)) { return $true }
    }
  }
  return $false
}

# Indica si alguna URL contiene apikey= con un valor distinto de los marcadores permitidos.
function Test-TileUrlWithKey([string[]]$Values) {
  foreach ($v in $Values) {
    if ([string]::IsNullOrEmpty($v)) { continue }
    foreach ($m in [regex]::Matches($v, '(?i)apikey=([^&#\s]*)')) {
      if ($TILE_KEY_PLACEHOLDERS -notcontains $m.Groups[1].Value.Trim().ToLowerInvariant()) { return $true }
    }
  }
  return $false
}

# ---------- Archivos de configuración ----------

function Test-ConfigFile([string]$Full) {
  $rel = Get-RelPath $Full
  $tokens = $null; $errs = $null
  $ast = [System.Management.Automation.Language.Parser]::ParseFile($Full, [ref]$tokens, [ref]$errs)
  if ($errs -and $errs.Count -gt 0) { Add-Violation "$rel : no se pudo analizar el archivo (error de sintaxis)" }
  if ($null -eq $ast) { return }
  Test-VariableCommands $ast $rel
  $assigns = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
  foreach ($a in $assigns) {
    $left = $a.Left
    if ($left -is [System.Management.Automation.Language.ConvertExpressionAst]) { $left = $left.Child }
    if ($left -isnot [System.Management.Automation.Language.VariableExpressionAst]) { continue }
    $name = $left.VariablePath.UserPath
    $isEnv = $false
    if ($left.VariablePath.IsDriveQualified -and $left.VariablePath.DriveName -eq 'env') {
      $name = $name.Substring($name.IndexOf(':') + 1)
      $isEnv = $true
    }
    $isSecret = ($SECRET_NAMES -contains $name) -or ($isEnv -and $ENV_SECRET_NAMES -contains $name)
    $isPersonal = $PERSONAL_NAMES -contains $name
    $isTileUrl = $TILE_URL_NAMES -contains $name
    if (-not ($isSecret -or $isPersonal -or $isTileUrl)) { continue }
    $expr = $null
    if ($a.Right -is [System.Management.Automation.Language.CommandExpressionAst]) { $expr = $a.Right.Expression }
    $vals = Get-StaticStrings $expr
    if ($isTileUrl) {
      if ($null -ne $vals -and (Test-TileUrlWithKey @($vals))) { Add-Violation "$name en $rel" }
      continue
    }
    if ($isSecret) {
      if ($null -eq $vals) { Add-Violation "$name en $rel" ; continue }
      if (@($vals | Where-Object { -not [string]::IsNullOrEmpty($_) }).Count -gt 0) { Add-Violation "$name en $rel" }
    } else {
      if ($null -ne $vals -and (Test-PersonalValue @($vals))) { Add-Violation "$name en $rel" }
    }
  }
}

# Llamadas Set-Variable / New-Variable con nombre sensible y valor no vacío o no constante.
function Test-VariableCommands($Ast, [string]$Rel) {
  $cmds = $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
  foreach ($c in $cmds) {
    $cmdName = $c.GetCommandName()
    if ($cmdName -notin @('Set-Variable', 'New-Variable', 'sv', 'nv')) { continue }
    $nameExpr = $null; $valueExpr = $null; $hasValue = $false
    $positional = New-Object System.Collections.Generic.List[object]
    $els = $c.CommandElements
    for ($i = 1; $i -lt $els.Count; $i++) {
      $e = $els[$i]
      if ($e -is [System.Management.Automation.Language.CommandParameterAst]) {
        $p = $e.ParameterName
        $arg = $e.Argument
        $isName = ($p.Length -ge 1 -and 'Name'.StartsWith($p, [StringComparison]::OrdinalIgnoreCase))
        $isValue = ($p.Length -ge 2 -and 'Value'.StartsWith($p, [StringComparison]::OrdinalIgnoreCase))
        if (($isName -or $isValue) -and $null -eq $arg -and $i + 1 -lt $els.Count) { $i++; $arg = $els[$i] }
        if ($isName) { $nameExpr = $arg } elseif ($isValue) { $valueExpr = $arg; $hasValue = $true }
      } else { $positional.Add($e) }
    }
    if ($null -eq $nameExpr -and $positional.Count -gt 0) { $nameExpr = $positional[0]; $positional.RemoveAt(0) }
    if (-not $hasValue -and $positional.Count -gt 0) { $valueExpr = $positional[0]; $hasValue = $true }
    $names = Get-StaticStrings $nameExpr
    if ($null -eq $names -or -not $hasValue) { continue }
    $vals = Get-StaticStrings $valueExpr
    $sensitive = ($null -eq $vals) -or (@($vals | Where-Object { -not [string]::IsNullOrEmpty($_) }).Count -gt 0)
    if (-not $sensitive) { continue }
    foreach ($n in $names) {
      if (($SECRET_NAMES -contains $n) -or ($ENV_SECRET_NAMES -contains $n)) { Add-Violation "$n en $Rel" }
    }
  }
}

$configFiles = @($TRACKED_CONFIG_FILES)
foreach ($opt in $OPTIONAL_LOCAL_CONFIG_FILES) { $configFiles += $opt }
foreach ($rel in $configFiles) {
  $full = Join-Path $RepoRoot ($rel -replace '/', [IO.Path]::DirectorySeparatorChar)
  if (Test-Path -LiteralPath $full -PathType Leaf) { Test-ConfigFile $full }
}

# ---------- install/.outputs.json ----------

function Test-OutputsNode($Node, [string]$KeyPath, [string]$Rel) {
  if ($null -eq $Node) { return }
  if ($Node -is [string]) {
    $bad = $false
    foreach ($m in [regex]::Matches($Node, $emailRegex)) { if (-not (Test-AllowedEmail $m.Value)) { $bad = $true } }
    $compact = ($Node.Trim() -replace '[\s\-\.\(\)]', '')
    if ($compact -match '^\+\d{8,15}$' -and -not (Test-AllowedPhone $compact)) { $bad = $true }
    if ($bad) { Add-Violation "$KeyPath en $Rel (correo o teléfono)" }
    return
  }
  if ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [System.Management.Automation.PSCustomObject]) {
    $i = 0
    foreach ($item in $Node) { Test-OutputsNode $item "$KeyPath[$i]" $Rel; $i++ }
    return
  }
  if ($Node -is [System.Management.Automation.PSCustomObject]) {
    foreach ($p in $Node.PSObject.Properties) {
      $path = if ($KeyPath) { "$KeyPath.$($p.Name)" } else { $p.Name }
      if ($SECRET_NAMES -contains $p.Name) { Add-Violation "$path en $Rel" }
      Test-OutputsNode $p.Value $path $Rel
    }
  }
}

$outputsFull = Join-Path $RepoRoot 'install\.outputs.json'
if (Test-Path -LiteralPath $outputsFull -PathType Leaf) {
  $outRel = Get-RelPath $outputsFull
  $json = $null
  try { $json = Get-Content -LiteralPath $outputsFull -Raw | ConvertFrom-Json } catch { Add-Violation "$outRel : JSON no válido" }
  if ($null -ne $json) { Test-OutputsNode $json '' $outRel }
}

# ---------- .gitignore ----------

function Test-GitWorkTree {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return $false }
  $ErrorActionPreference = 'Continue'  # stderr de git no debe ser terminante
  $top = & git -C $RepoRoot rev-parse --show-toplevel 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $top) { return $false }
  $a = [IO.Path]::GetFullPath(([string]$top).Trim()).TrimEnd('\', '/')
  $b = $RepoRoot.TrimEnd('\', '/')
  return [string]::Equals($a, $b, [StringComparison]::OrdinalIgnoreCase)
}

function ConvertTo-GitignoreRegex([string]$Pattern) {
  $sb = New-Object System.Text.StringBuilder
  $i = 0
  while ($i -lt $Pattern.Length) {
    $c = $Pattern[$i]
    if ($c -eq '*') {
      if ($i + 1 -lt $Pattern.Length -and $Pattern[$i + 1] -eq '*') { [void]$sb.Append('.*'); $i += 2; continue }
      [void]$sb.Append('[^/]*')
    } elseif ($c -eq '?') { [void]$sb.Append('[^/]') }
    else { [void]$sb.Append([regex]::Escape([string]$c)) }
    $i++
  }
  return $sb.ToString()
}

# Evalúa solo las líneas de un .gitignore. $RelPath es relativa al directorio de ese archivo.
function Test-IgnoredByLines([string]$GitIgnoreFull, [string]$RelPath) {
  if (-not (Test-Path -LiteralPath $GitIgnoreFull -PathType Leaf)) { return $false }
  $ignored = $false
  foreach ($raw in (Get-Content -LiteralPath $GitIgnoreFull)) {
    $line = $raw.TrimEnd()
    if ($line -eq '' -or $line.StartsWith('#')) { continue }
    $neg = $false
    if ($line.StartsWith('!')) { $neg = $true; $line = $line.Substring(1) }
    if ($line.EndsWith('/')) { continue }  # solo directorios
    $anchored = $line.StartsWith('/') -or $line.Substring(0, [Math]::Max(0, $line.Length - 1)).Contains('/')
    $line = $line.TrimStart('/')
    $body = ConvertTo-GitignoreRegex $line
    $rx = if ($anchored) { "^$body$" } else { "(^|.*/)$body$" }
    if ($RelPath -match $rx) { $ignored = -not $neg }
  }
  return $ignored
}

$gitOk = Test-GitWorkTree
foreach ($rule in $GITIGNORE_RULES) {
  $giFull = Join-Path $RepoRoot ($rule.GitIgnore -replace '/', [IO.Path]::DirectorySeparatorChar)
  $isRoot = ($rule.GitIgnore -eq '.gitignore')
  $ignored = $null
  if ($gitOk -and $isRoot) {
    $ErrorActionPreference = 'Continue'
    & git -C $RepoRoot check-ignore -q --no-index -- $rule.Path 2>$null
    if ($LASTEXITCODE -eq 0) { $ignored = $true } elseif ($LASTEXITCODE -eq 1) { $ignored = $false }
  }
  if ($null -eq $ignored) {
    $giDir = (Split-Path -Parent $giFull)
    $relToGi = $rule.Path
    $prefix = (Get-RelPath $giDir)
    if ($prefix -and $relToGi.StartsWith("$prefix/")) { $relToGi = $relToGi.Substring($prefix.Length + 1) }
    $ignored = Test-IgnoredByLines $giFull $relToGi
  }
  if ($rule.MustIgnore -and -not $ignored) {
    Add-Violation "$($rule.GitIgnore) : regla violada, $($rule.Path) debe estar ignorado"
  } elseif (-not $rule.MustIgnore -and $ignored) {
    Add-Violation "$($rule.GitIgnore) : regla violada, $($rule.Path) no debe estar ignorado"
  }
}

# ---------- Resultado ----------

if ($violations.Count -gt 0) {
  Write-Output 'check-config-secrets: violaciones encontradas (no se muestran valores):'
  foreach ($v in $violations) { Write-Output "  - $v" }
  exit 1
}
Write-Output 'check-config-secrets: OK'
exit 0


