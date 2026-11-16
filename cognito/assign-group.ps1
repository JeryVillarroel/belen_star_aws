# Asigna un usuario existente a un perfil (Administrador | Policia | Denunciante | Reportador).
# Uso: .\assign-group.ps1 -Email policia@dominio.org -Group Policia
# Sale con 0 si el usuario fue agregado; distinto de 0 (sin cambios) si el usuario o el grupo no existen.
param(
  [Parameter(Mandatory)][string]$Email,
  [Parameter(Mandatory)][ValidateSet('Administrador','Policia','Denunciante','Reportador')][string]$Group,
  [string]$UserPoolId,
  [string]$Region
)
if (-not $UserPoolId -or -not $Region) {
  $outputs = Get-Content "$PSScriptRoot\..\install\.outputs.json" -Raw | ConvertFrom-Json
  if (-not $UserPoolId) { $UserPoolId = $outputs.userPoolId }
  if (-not $Region) { $Region = $outputs.region }
}

# Verifica que el grupo exista
$null = aws cognito-idp get-group --user-pool-id $UserPoolId --group-name $Group --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
  Write-Error "Grupo no encontrado: $Group"
  exit 1
}

# Verifica que el usuario exista
$null = aws cognito-idp admin-get-user --user-pool-id $UserPoolId --username $Email --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
  Write-Error "Usuario no encontrado: $Email"
  exit 1
}

$null = aws cognito-idp admin-add-user-to-group --user-pool-id $UserPoolId --username $Email --group-name $Group --region $Region 2>&1
if ($LASTEXITCODE -ne 0) {
  Write-Error "No se pudo agregar $Email a $Group"
  exit 1
}
Write-Host "$Email agregado a $Group"
exit 0
