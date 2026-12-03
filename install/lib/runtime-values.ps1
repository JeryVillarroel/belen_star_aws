# Resolución en ejecución de secretos y datos personales para deploy.ps1 y validate.ps1.
# Se carga con dot-source. Prioridad: 1) parámetro, 2) variable de entorno, 3) solicitud por consola.
# Las funciones se definen en ámbito global para que sigan visibles al cargarse con dot-source desde otra función.
# Los valores nunca se escriben en disco, .outputs.json ni logs, y no se imprimen.

function global:Test-InteractiveSession {
  [Environment]::UserInteractive -and -not [Console]::IsInputRedirected
}

function global:ConvertFrom-RuntimeSecret($v) {
  if ($v -is [Security.SecureString]) {
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($v)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
  }
  if ($null -eq $v) { return '' }
  [string]$v
}

function global:New-RandomSecret([int]$Bytes = 48) {
  $buf = New-Object byte[] $Bytes
  $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($buf) } finally { $rng.Dispose() }
  [Convert]::ToBase64String($buf)
}

# Devuelve el primer valor no vacío entre $CliValue, $env:<EnvName> y la solicitud. Sin sesión interactiva y sin valor
# devuelve $Default (vacío por defecto) y deja la decisión al llamador.
function global:Resolve-RuntimeValue {
  param(
    [string]$Name,
    [string]$EnvName,
    $CliValue,
    [switch]$Secret,
    [string]$Prompt,
    [string]$Default = ''
  )
  $v = ConvertFrom-RuntimeSecret $CliValue
  if ($v.Trim()) { return $v }
  if ($EnvName) {
    $e = [Environment]::GetEnvironmentVariable($EnvName)
    if ($e -and $e.Trim()) { return $e }
  }
  if (Test-InteractiveSession) {
    $label = if ($Prompt) { $Prompt } else { $Name }
    $in = if ($Secret) { ConvertFrom-RuntimeSecret (Read-Host $label -AsSecureString) } else { [string](Read-Host $label) }
    if ($in -and $in.Trim()) { return $in }
  }
  $Default
}

# Fusiona los valores de Facebook del despliegue con los que ya tiene la Lambda publisher.
# Regla por variable: el valor nuevo no vacío (tras Trim) gana; si no, gana el existente; si no, queda vacío y su nombre
# entra en Missing. -Existing admite hashtable, PSCustomObject o $null. Función pura: no imprime ni persiste valores.
function global:Merge-FacebookEnv {
  param($PageId, $PageToken, $Existing)
  $get = {
    param($o, $k)
    if ($null -eq $o) { return '' }
    $v = if ($o -is [System.Collections.IDictionary]) { $o[$k] } else { $p = $o.PSObject.Properties[$k]; if ($p) { $p.Value } }
    if ($null -eq $v) { '' } else { [string]$v }
  }
  $pick = {
    param($new, $old)
    $n = if ($null -eq $new) { '' } else { ConvertFrom-RuntimeSecret $new }
    if ($n.Trim()) { return $n }
    if (([string]$old).Trim()) { return [string]$old }
    ''
  }
  $id = & $pick $PageId (& $get $Existing 'FB_PAGE_ID')
  $tok = & $pick $PageToken (& $get $Existing 'FB_PAGE_TOKEN')
  $missing = @()
  if (-not $id.Trim()) { $missing += 'FB_PAGE_ID' }
  if (-not $tok.Trim()) { $missing += 'FB_PAGE_TOKEN' }
  @{ FB_PAGE_ID = $id; FB_PAGE_TOKEN = $tok; Missing = $missing }
}

# Función única para deploy.ps1 y validate.ps1. -AllowGenerate (solo deploy.ps1) ofrece generar un valor aleatorio.
function global:Resolve-VerificationHmacSecret {
  param($CliValue, [switch]$AllowGenerate)
  # Un valor recibido por parámetro o por entorno se usa tal cual: no hay menú y el entorno no se modifica.
  $v = ConvertFrom-RuntimeSecret $CliValue
  if ($v.Trim()) { return $v }
  $e = $env:VERIFICATION_HMAC_SECRET
  if ($e -and $e.Trim()) { return $e }
  if (-not (Test-InteractiveSession)) { return '' }

  # Desde aquí el valor viene de una solicitud o de una generación: se deja en el entorno de este proceso
  # para que validate.ps1 lo reutilice en la misma sesión.
  if ($AllowGenerate) {
    Write-Host 'VERIFICATION_HMAC_SECRET no está definido. Cambiarlo invalida los códigos y caseToken pendientes.' -ForegroundColor Yellow
    Write-Host '  1) Escribirlo (entrada oculta) [por defecto]'
    Write-Host '  2) Generar un valor aleatorio'
    $choice = ([string](Read-Host 'Opción [1]')).Trim()
    if ($choice -eq '2') {
      Write-Host 'Generar un valor nuevo invalida los códigos de verificación y los caseToken pendientes.' -ForegroundColor Yellow
      $ok = ([string](Read-Host '¿Confirma generar un valor nuevo? [s/N]')).Trim().ToLowerInvariant()
      if ($ok -in @('s', 'si', 'sí', 'y', 'yes')) {
        $s = New-RandomSecret
        $env:VERIFICATION_HMAC_SECRET = $s
        Write-Host 'Valor generado (no se muestra). Quedó en VERIFICATION_HMAC_SECRET solo para este proceso; guárdelo para validate.ps1.' -ForegroundColor Yellow
        return $s
      }
      Write-Host 'Generación cancelada. Escriba el valor.' -ForegroundColor Yellow
    }
  }
  $s = ConvertFrom-RuntimeSecret (Read-Host 'VERIFICATION_HMAC_SECRET (debe coincidir con el desplegado en las Lambdas users y cases)' -AsSecureString)
  if ($s.Trim()) { $env:VERIFICATION_HMAC_SECRET = $s; return $s }
  ''
}

# Enmascara un dato personal (correo, teléfono, userSub) para mostrarlo en consola sin revelarlo completo.
# Correo: primer carácter + *** + @dominio (a***@dominio). Otros valores: dos primeros + *** + últimos cuatro (+1***0100);
# los de 8 caracteres o menos dejan solo los dos primeros y los dos últimos, y los de 4 o menos se sustituyen por ***.
function global:Format-MaskedValue($Value) {
  $v = ([string]$Value).Trim()
  if (-not $v) { return '' }
  $at = $v.LastIndexOf('@')
  if ($at -ge 1) { return $v.Substring(0, 1) + '***' + $v.Substring($at) }
  if ($v.Length -le 4) { return '***' }
  if ($v.Length -le 8) { return $v.Substring(0, 2) + '***' + $v.Substring($v.Length - 2) }
  $v.Substring(0, 2) + '***' + $v.Substring($v.Length - 4)
}

# Devuelve los argumentos de aws con el valor de las opciones sensibles sustituido por ***, para mensajes de error.
# Acepta "--opcion valor" y "--opcion=valor". El resto de argumentos no cambia.
function global:Redact-AwsArgs([object[]]$CliArgs) {
  $sensitive = @('--notification-endpoint', '--password', '--master-user-password', '--temporary-password', '--secret-string',
    '--secret-access-key', '--session-token', '--phone-number', '--client-secret', '--access-token', '--token')
  $out = New-Object System.Collections.Generic.List[object]
  $redactNext = $false
  foreach ($a in @($CliArgs)) {
    if ($redactNext) { $out.Add('***'); $redactNext = $false; continue }
    $s = [string]$a
    if ($sensitive -contains $s) { $out.Add($a); $redactNext = $true; continue }
    $eq = $s.IndexOf('=')
    if ($s.StartsWith('--') -and $eq -gt 0 -and ($sensitive -contains $s.Substring(0, $eq))) { $out.Add($s.Substring(0, $eq) + '=***'); continue }
    $out.Add($a)
  }
  $out.ToArray()
}
