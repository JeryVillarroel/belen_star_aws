# Instala el esquema BELENSTAR en Oracle ADB (usuarios, privilegios y scripts de database\oracle\).
# Requisitos: Node.js 20+ y el paquete npm 'oracledb' (modo thin, solo mTLS con Wallet).
# El nombre del esquema es fijo (BELENSTAR / BELENSTAR_READER); no existe parámetro para cambiarlo.
# Uso:
#   $schema = Read-Host 'Contraseña de BELENSTAR' -AsSecureString
#   .\install\oracle-install.ps1 -SchemaPassword $schema -ReaderPassword $reader `
#     -WalletZipPath C:\ruta\Wallet_X.zip -WalletPassword $walletPwd -ServiceName midb_high `
#     -AdminUser ADMIN -AdminPassword $adminPwd [-TablespaceQuota 1G] [-ResetPassword]
# Aviso: si escribe una contraseña en texto plano en la consola, el historial de PSReadLine la conserva.
# Códigos de salida: 0 correcto | 1 validación | 2 conexión | 3 DDL/usuario/privilegio | 4 propietario.
# -SchemaPassword NO usa Mandatory (PowerShell la pediría de forma interactiva); se comprueba a mano.
[CmdletBinding()]
param(
  [object]$SchemaPassword,
  [object]$ReaderPassword,
  [string]$WalletZipPath,
  [object]$WalletPassword,
  [string]$ServiceName,
  [string]$AdminUser,
  [object]$AdminPassword,
  [string]$TablespaceQuota = '1G',
  [switch]$ResetPassword
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Helper = Join-Path $PSScriptRoot 'lib\oracle-install.js'

function Fail([string]$msg, [int]$code = 1) {
  [Console]::Error.WriteLine("ERROR: $msg")
  exit $code
}

function IsBlank($v) {
  if ($null -eq $v) { return $true }
  if ($v -is [securestring]) { return $v.Length -eq 0 }
  return -not ([string]$v).Length
}

# Acepta SecureString o texto y siempre devuelve SecureString.
function ToSecure($v) {
  if ($v -is [securestring]) { return $v }
  return (ConvertTo-SecureString -String ([string]$v) -AsPlainText -Force)
}

function PlainOf([securestring]$s) {
  $bstr = [IntPtr]::Zero
  try {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
}

# Devuelve $null si cumple la política (Requerimiento 17.4) o el nombre de la regla incumplida.
function PasswordRule([string]$pw) {
  if ($pw.Length -lt 12 -or $pw.Length -gt 30) { return 'LONGITUD (12 a 30 caracteres)' }
  if ($pw -cnotmatch '[A-Z]') { return 'MAYUSCULA (al menos una letra mayúscula)' }
  if ($pw -cnotmatch '[a-z]') { return 'MINUSCULA (al menos una letra minúscula)' }
  if ($pw -notmatch '[0-9]') { return 'DIGITO (al menos un dígito)' }
  if ($pw.Contains('"')) { return 'COMILLAS (sin comillas dobles)' }
  if ($pw -match '\s') { return 'ESPACIOS (sin espacios)' }
  if ($pw.ToUpperInvariant().Contains('BELENSTAR')) { return 'NOMBRE_ESQUEMA (no puede contener el texto BELENSTAR)' }
  return $null
}

# ---------- 1. Validación local (ninguna conexión antes de terminar este bloque)
if (IsBlank $SchemaPassword) { Fail 'Falta el parámetro -SchemaPassword. No hay valor por defecto ni solicitud interactiva.' }
if (IsBlank $ReaderPassword) { Fail 'Falta el parámetro -ReaderPassword.' }
if (IsBlank $WalletZipPath) { Fail 'Falta el parámetro -WalletZipPath.' }
if (IsBlank $WalletPassword) { Fail 'Falta el parámetro -WalletPassword (contraseña elegida al descargar el Wallet).' }
if (IsBlank $ServiceName) { Fail 'Falta el parámetro -ServiceName (alias de servicio de tnsnames.ora).' }
if (IsBlank $AdminUser) { Fail 'Falta el parámetro -AdminUser.' }
if (IsBlank $AdminPassword) { Fail 'Falta el parámetro -AdminPassword.' }

$schemaSecure = ToSecure $SchemaPassword
$readerSecure = ToSecure $ReaderPassword
$walletSecure = ToSecure $WalletPassword
$adminSecure = ToSecure $AdminPassword
$SchemaPassword = $null; $ReaderPassword = $null; $WalletPassword = $null; $AdminPassword = $null

foreach ($item in @(@('SchemaPassword', $schemaSecure), @('ReaderPassword', $readerSecure))) {
  $plain = PlainOf $item[1]
  try { $rule = PasswordRule $plain } finally { $plain = $null }
  if ($rule) { Fail "$($item[0]) incumple la regla $rule." }
}

if ($TablespaceQuota -cnotmatch '^\d+[MG]$') { Fail 'TablespaceQuota inválida (formato esperado: 1G o 500M).' }
if (-not (Test-Path -LiteralPath $WalletZipPath -PathType Leaf)) { Fail "No existe el archivo del Wallet: $WalletZipPath" }
if (-not (Test-Path -LiteralPath $Helper -PathType Leaf)) { Fail 'Falta install\lib\oracle-install.js.' }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail 'No se encontró Node.js (node).' }

Add-Type -AssemblyName System.IO.Compression.FileSystem
$wanted = @('ewallet.pem', 'tnsnames.ora', 'sqlnet.ora')
$zip = $null
try {
  try { $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $WalletZipPath).Path) }
  catch { Fail "El Wallet no es un ZIP válido: $WalletZipPath" }
  $names = @($zip.Entries | ForEach-Object { $_.Name.ToLowerInvariant() })
  foreach ($req in 'ewallet.pem', 'tnsnames.ora') {
    if ($names -notcontains $req) { Fail "El ZIP del Wallet no contiene $req." }
  }
} finally { if ($zip) { $zip.Dispose() } }

# ---------- 2. Wallet temporal con ACL restringida, eliminado siempre en finally
$walletDir = Join-Path $env:TEMP ('belenstar-wallet-' + [guid]::NewGuid().ToString('N'))
$exitCode = 1
$payloadBytes = $null
try {
  New-Item -ItemType Directory -Path $walletDir | Out-Null
  $me = [Security.Principal.WindowsIdentity]::GetCurrent().User
  $acl = New-Object Security.AccessControl.DirectorySecurity
  $acl.SetAccessRuleProtection($true, $false)
  $rule = New-Object Security.AccessControl.FileSystemAccessRule($me, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
  $acl.AddAccessRule($rule)
  (Get-Item -LiteralPath $walletDir).SetAccessControl($acl)

  $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $WalletZipPath).Path)
  try {
    foreach ($e in $zip.Entries) {
      if ($wanted -contains $e.Name.ToLowerInvariant()) {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $walletDir $e.Name.ToLowerInvariant()), $true)
      }
    }
  } finally { $zip.Dispose() }

  # ---------- 3. Entrega de secretos al ayudante por entrada estándar (JSON)
  $secrets = New-Object Collections.Generic.List[string]
  $doc = [ordered]@{
    schemaPassword = PlainOf $schemaSecure
    readerPassword = PlainOf $readerSecure
    adminUser      = $AdminUser
    adminPassword  = PlainOf $adminSecure
    walletPassword = PlainOf $walletSecure
    serviceName    = $ServiceName
    walletDir      = $walletDir
    tablespaceQuota = $TablespaceQuota
    resetPassword  = [bool]$ResetPassword
  }
  foreach ($k in 'schemaPassword', 'readerPassword', 'adminPassword', 'walletPassword') { $secrets.Add([string]$doc[$k]) }
  $payloadBytes = (New-Object Text.UTF8Encoding($false)).GetBytes(($doc | ConvertTo-Json -Compress))
  $doc = $null

  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = (Get-Command node).Source
  $psi.Arguments = '"' + $Helper + '"'
  $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.CreateNoWindow = $true
  $proc = [Diagnostics.Process]::Start($psi)
  $errTask = $proc.StandardError.ReadToEndAsync()
  $outTask = $proc.StandardOutput.ReadToEndAsync()
  $proc.StandardInput.BaseStream.Write($payloadBytes, 0, $payloadBytes.Length)
  $proc.StandardInput.BaseStream.Flush()
  $proc.StandardInput.Close()
  $proc.WaitForExit()
  $stdout = $outTask.Result
  $stderr = $errTask.Result
  $exitCode = $proc.ExitCode
  $proc.Dispose()

  # Redacción adicional por si algún texto del ayudante contuviera un secreto.
  foreach ($s in ($secrets | Where-Object { $_ } | Sort-Object Length -Descending)) {
    $stdout = $stdout.Replace($s, '***'); $stderr = $stderr.Replace($s, '***')
  }
  if ($stdout.Trim()) { [Console]::Out.WriteLine($stdout.TrimEnd()) }
  if ($stderr.Trim()) { [Console]::Error.WriteLine($stderr.TrimEnd()) }
  if ($exitCode -ne 0) { [Console]::Error.WriteLine("ERROR: la instalación de Oracle terminó con el código $exitCode.") }
}
finally {
  if ($payloadBytes) { [Array]::Clear($payloadBytes, 0, $payloadBytes.Length) }
  $secrets = $null
  if (Test-Path -LiteralPath $walletDir) { Remove-Item -LiteralPath $walletDir -Recurse -Force -ErrorAction SilentlyContinue }
}
exit $exitCode
