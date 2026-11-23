# Resuelve los valores de Oracle para deploy.ps1 y validate.ps1. Se carga con dot-source DESPUÉS de config.ps1.
# Prioridad: 1) argumentos de la llamada ($OracleCli), 2) install\config.ps1, 3) solicitud por consola.
# Las contraseñas se piden ocultas y nunca se muestran ni se escriben en archivos.
# Requiere en el ámbito del llamador: $OracleCli (hashtable con los parámetros recibidos).

foreach ($k in @($OracleCli.Keys)) { Set-Variable -Name $k -Value $OracleCli[$k] }

function ConvertFrom-OracleSecret($v) {
  if ($v -is [Security.SecureString]) {
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($v)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
  }
  if ($null -eq $v) { return '' }
  [string]$v
}
function Read-OracleSecret([string]$label, [bool]$confirm) {
  while ($true) {
    $a = ConvertFrom-OracleSecret (Read-Host "$label" -AsSecureString)
    if (-not $a) { Write-Host '  el valor no puede estar vacío' -ForegroundColor Yellow; continue }
    if (-not $confirm) { return $a }
    $b = ConvertFrom-OracleSecret (Read-Host "$label (confirmar)" -AsSecureString)
    if ($a -ceq $b) { return $a }
    Write-Host '  los valores no coinciden; intente de nuevo' -ForegroundColor Yellow
  }
}

foreach ($n in 'OracleWalletPassword', 'OracleAdminPassword', 'OracleAppPassword', 'OracleReaderPassword') {
  Set-Variable -Name $n -Value (ConvertFrom-OracleSecret (Get-Variable -Name $n -ValueOnly -ErrorAction SilentlyContinue))
}

$OracleInteractive = [Environment]::UserInteractive -and -not [Console]::IsInputRedirected
if ((([string]$OracleSyncEnabled).Trim().ToLowerInvariant() -eq 'true') -and $OracleInteractive) {
  if (-not ([string]$OracleWalletZipPath).Trim()) { $OracleWalletZipPath = (Read-Host 'Oracle: ruta del ZIP del Wallet').Trim().Trim('"') }
  if (-not ([string]$OracleServiceName).Trim()) {
    $v = (Read-Host 'Oracle: alias de tnsnames.ora [belenstardb_medium]').Trim()
    $OracleServiceName = if ($v) { $v } else { 'belenstardb_medium' }
  }
  if (-not ([string]$OracleAdminUser).Trim()) {
    $v = (Read-Host 'Oracle: usuario administrador [ADMIN]').Trim()
    $OracleAdminUser = if ($v) { $v } else { 'ADMIN' }
  }
  if (-not $OracleWalletPassword) { $OracleWalletPassword = Read-OracleSecret 'Oracle: contraseña del Wallet (la elegida al descargarlo)' $false }
  if (-not $OracleAdminPassword) { $OracleAdminPassword = Read-OracleSecret "Oracle: contraseña de $OracleAdminUser" $false }
  if (-not $OracleAppPassword) { $OracleAppPassword = Read-OracleSecret 'Oracle: contraseña del esquema BELENSTAR' $true }
  if (-not $OracleReaderPassword) { $OracleReaderPassword = Read-OracleSecret 'Oracle: contraseña del usuario de lectura BELENSTAR_READER' $true }
}