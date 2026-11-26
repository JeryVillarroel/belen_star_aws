# Feature: flutter-web-client, Property 42: Cache-Control classification
# Validates: Requirements 20.5, 20.6
# Pester 3 syntax.

$deployScript = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'deploy.ps1'
. $deployScript

Describe 'Get-CacheControl (Property 42)' {
  $noCache = 'no-cache, no-store, must-revalidate'
  $immutable = 'public, max-age=31536000, immutable'
  $entry = @('index.html', 'flutter_service_worker.js', 'flutter_bootstrap.js', 'version.json', 'manifest.json')

  $seed = Get-Random -Maximum 2147483647
  Write-Host "Property 42 RNG seed: $seed"
  $rng = New-Object System.Random $seed

  $alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789_-.'.ToCharArray()
  $exts = @('', '.js', '.json', '.html', '.png', '.wasm', '.otf', '.ttf', '.txt', '.map')
  $seps = @('/', '\')

  function New-Word($r, $min, $max) {
    $n = $r.Next($min, $max + 1)
    $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $n; $i++) { [void]$sb.Append($alphabet[$r.Next(0, $alphabet.Length)]) }
    $sb.ToString().Trim('.')
  }
  function Get-CaseVariant($r, [string]$s) {
    $o = ''
    foreach ($ch in $s.ToCharArray()) { if ($r.Next(0, 2) -eq 0) { $o += [string]$ch.ToString().ToUpperInvariant() } else { $o += [string]$ch } }
    $o
  }
  function New-Path($r, [string]$leaf, [int]$depth) {
    $sep = $seps[$r.Next(0, 2)]
    $lead = @('', '/', '\', '//')[$r.Next(0, 4)]
    $dirs = @()
    for ($i = 0; $i -lt $depth; $i++) { $d = New-Word $r 1 8; if ($d) { $dirs += $d } }
    $lead + (($dirs + $leaf) -join $sep)
  }

  It 'assigns no-cache to the five entry files at the root (any leading slashes/separators)' {
    $count = 0
    foreach ($i in 1..120) {
      $leaf = $entry[$rng.Next(0, $entry.Length)]
      $p = New-Path $rng $leaf 0
      Get-CacheControl $p | Should BeExactly $noCache
      $count++
    }
    $count | Should BeGreaterThan 99
  }

  It 'assigns immutable to entry file names nested in any directory' {
    foreach ($i in 1..120) {
      $leaf = $entry[$rng.Next(0, $entry.Length)]
      $p = New-Path $rng $leaf ($rng.Next(1, 5))
      Get-CacheControl $p | Should BeExactly $immutable
    }
  }

  It 'assigns immutable to case variants of entry files (S3 keys are case-sensitive)' {
    $tested = 0
    foreach ($i in 1..150) {
      $leaf = Get-CaseVariant $rng $entry[$rng.Next(0, $entry.Length)]
      if ($entry -ccontains $leaf) { continue }
      $p = New-Path $rng $leaf ($rng.Next(0, 3))
      Get-CacheControl $p | Should BeExactly $immutable
      $tested++
    }
    $tested | Should BeGreaterThan 99
  }

  It 'assigns immutable to random non-entry paths' {
    foreach ($i in 1..150) {
      $leaf = (New-Word $rng 1 12) + $exts[$rng.Next(0, $exts.Length)]
      if ($entry -ccontains $leaf) { continue }
      $p = New-Path $rng $leaf ($rng.Next(0, 5))
      Get-CacheControl $p | Should BeExactly $immutable
    }
  }

  It 'classifies near-miss names as immutable' {
    foreach ($leaf in @('index.html.map', 'xindex.html', 'index.htm', 'version.json.gz', 'manifest.json5', 'main.dart.js', 'flutter.js')) {
      Get-CacheControl $leaf | Should BeExactly $immutable
    }
  }
}
