# Feature: flutter-map-activation, config files hygiene
# Validates: Requirements 7.4, 7.5
# Pester 3 syntax. Patterns are built by concatenation so this file holds no literal key samples.

$root = Split-Path -Parent $PSScriptRoot

Describe 'Config files' {
  It 'gitignore lists deploy.config.ps1' {
    $lines = Get-Content -LiteralPath (Join-Path $root '.gitignore') | ForEach-Object { $_.Trim() }
    ($lines -contains 'deploy.config.ps1') | Should Be $true
  }

  It 'deploy.config.example.ps1 has no line with a literal key value' {
    $q = '[?' + '&]'
    $patterns = @(
      ($q + 'ke' + 'y=[^\s''"&]+'),
      ($q + 'api' + '_key=[^\s''"&]+'),
      ($q + 'api' + 'key=[^\s''"&]+'),
      ($q + 'access' + '_token=[^\s''"&]+')
    )
    $lines = Get-Content -LiteralPath (Join-Path $root 'deploy.config.example.ps1')
    $hits = @()
    foreach ($line in $lines) {
      foreach ($p in $patterns) {
        if ($line -match $p) { $hits += $line }
      }
    }
    $hits.Count | Should Be 0
  }
}
