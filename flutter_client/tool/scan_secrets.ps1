<#
.SYNOPSIS
  Scans the Flutter client sources and Build_Output for secrets (Req 1.6, 9.25, 20.13).

.DESCRIPTION
  Scans `lib/` and `build/web` (when present) under -Root for AWS credentials,
  Cognito client secrets, Kapso/Facebook/TikTok tokens, private keys and tile
  provider API keys. Prints each finding as file:line [rule] with the matched
  value redacted, and exits 1 when anything is found, 0 otherwise.

  The public Cognito pool id and app client id, and the API host in AppConfig,
  are allowlisted. The allowlist only suppresses findings whose matched text
  contains one of those exact values.

.PARAMETER Root
  Client root (the folder that holds lib/ and build/). Defaults to the parent of tool/.

.PARAMETER ScanPath
  Optional explicit list of directories to scan, replacing lib/ and build/web.
#>
[CmdletBinding()]
param(
  [string]$Root,
  [string[]]$ScanPath
)

$ErrorActionPreference = 'Stop'

if (-not $Root) {
  $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
}

# Public identifiers that are not secrets (see lib/core/config/app_config.dart).
$Allowlist = @(
  'us-east-1_2qFNA7KQh',
  '7tsidvffs8jsj3r5icgqg2ktef',
  '02hzhng6m8.execute-api.us-east-1.amazonaws.com'
)

$Rules = @(
  @{ Name = 'aws-access-key-id';     Pattern = '\b(AKIA|ASIA)[0-9A-Z]{16}\b' },
  @{ Name = 'aws-secret-access-key'; Pattern = '(?i)aws_?secret_?access_?key\s*["'']?\s*[:=]' },
  @{ Name = 'aws-session-token';      Pattern = '(?i)aws_?session_?token\s*["'']?\s*[:=]' },
  @{ Name = 'private-key';            Pattern = '-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----' },
  @{ Name = 'cognito-client-secret';  Pattern = '(?i)(cognito[_-]?)?client_?secret\s*["'']?\s*[:=]\s*["''][^"'']{8,}["'']' },
  @{ Name = 'cognito-client-secret-env'; Pattern = 'COGNITO_CLIENT_SECRET' },
  @{ Name = 'kapso-token';            Pattern = '(?i)kapso[_-]?(api[_-]?key|token|secret)\s*["'']?\s*[:=]\s*["''][^"'']{8,}["'']' },
  @{ Name = 'facebook-token';         Pattern = '\bEAA[A-Za-z0-9]{40,}\b' },
  @{ Name = 'facebook-secret';        Pattern = '(?i)(facebook|fb)[_-]?(app[_-]?)?(secret|access[_-]?token)\s*["'']?\s*[:=]\s*["''][^"'']{8,}["'']' },
  @{ Name = 'tiktok-token';           Pattern = '(?i)tiktok[_-]?(client[_-]?)?(secret|access[_-]?token|token|key)\s*["'']?\s*[:=]\s*["''][^"'']{8,}["'']' },
  @{ Name = 'mapbox-key';             Pattern = '\b[ps]k\.eyJ[A-Za-z0-9_\-]{20,}' },
  @{ Name = 'tile-api-key-param';     Pattern = '(?i)[?&;](api_?key|apikey|key|access_?token)=(?!\{|\$|%7B)[A-Za-z0-9_\-]{8,}' },
  @{ Name = 'tile-api-key-literal';   Pattern = '(?i)(stadia|maptiler|mapbox|thunderforest|tile)[_-]?(api[_-]?)?(key|token)\s*["'']?\s*[:=]\s*["''][A-Za-z0-9_\-\.]{12,}["'']' }
)

$TextExtensions = @('.dart', '.js', '.html', '.json', '.txt', '.yaml', '.yml', '.map', '.css', '.xml', '.env', '.md', '.ps1')

if (-not $ScanPath -or $ScanPath.Count -eq 0) {
  $ScanPath = @((Join-Path $Root 'lib'), (Join-Path $Root 'build\web'))
}

$findings = New-Object System.Collections.Generic.List[string]
$scanned = 0

function Format-Redacted([string]$text) {
  $t = $text.Trim()
  if ($t.Length -le 8) { return '****' }
  return $t.Substring(0, 4) + '****' + ' (' + $t.Length + ' chars)'
}

# Build_Output may contain the one expected tile key (Req 8.3). Never printed.
$BuildKey = "$env:TILE_API_KEY".Trim()
$BuildRoot = [System.IO.Path]::GetFullPath((Join-Path $Root 'build')).TrimEnd('\', '/')

foreach ($dir in $ScanPath) {
  if (-not (Test-Path -LiteralPath $dir)) { continue }
  $fullDir = [System.IO.Path]::GetFullPath($dir).TrimEnd('\', '/')
  $isBuildDir = $fullDir.StartsWith($BuildRoot + '\', [System.StringComparison]::OrdinalIgnoreCase) -or
    $fullDir.StartsWith($BuildRoot + '/', [System.StringComparison]::OrdinalIgnoreCase) -or
    $fullDir -match '[\\/]build[\\/]web$'
  $files = Get-ChildItem -LiteralPath $dir -Recurse -File -Force |
    Where-Object { $TextExtensions -contains $_.Extension.ToLowerInvariant() -or $_.Name -like '.env*' }
  foreach ($file in $files) {
    $scanned++
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($file.FullName)) {
      $lineNo++
      foreach ($rule in $Rules) {
        foreach ($m in [regex]::Matches($line, $rule.Pattern)) {
          $allowed = $false
          foreach ($a in $Allowlist) { if ($m.Value.Contains($a)) { $allowed = $true; break } }
          if (-not $allowed -and $isBuildDir -and $BuildKey -and $m.Value.Contains($BuildKey)) { $allowed = $true }
          if ($allowed) { continue }
          $findings.Add(('{0}:{1} [{2}] {3}' -f $file.FullName, $lineNo, $rule.Name, (Format-Redacted $m.Value)))
        }
      }
    }
  }
}

if ($findings.Count -gt 0) {
  Write-Host "Secret scan FAILED: $($findings.Count) finding(s)" -ForegroundColor Red
  $findings | ForEach-Object { Write-Host $_ }
  exit 1
}

Write-Host "Secret scan passed ($scanned file(s) scanned)."
exit 0
