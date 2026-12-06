# Ejecutar en PowerShell (recomendado como Administrador; sin permisos de Admin usará CurrentUser\Root)
param(
    [string]$CertPath
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$DefaultRepoCert = Join-Path $RepoRoot "backend\docker\certs\ca.crt"
$FallbackLocalCert = Join-Path $PSScriptRoot "ca.crt"

if (-not $CertPath) {
    if (Test-Path $DefaultRepoCert) {
        $CertPath = $DefaultRepoCert
    } elseif (Test-Path $FallbackLocalCert) {
        $CertPath = $FallbackLocalCert
    } else {
        $CertPath = $DefaultRepoCert
    }
}

if (-not (Test-Path $CertPath)) {
    Write-Error "No se encontró el archivo de certificado CA ($CertPath)."
    exit 1
}

$IsAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
$CertStore = if ($IsAdmin) { "Cert:\LocalMachine\Root" } else { "Cert:\CurrentUser\Root" }

Write-Host "==> Certificado CA encontrado: $CertPath"
Write-Host "==> Instalando CA local de RodandoAndo en $CertStore ..."
Import-Certificate -FilePath $CertPath -CertStoreLocation $CertStore | Out-Null

Write-Host "[OK] Certificado CA instalado correctamente en $CertStore."
Write-Host "==> Probando conexión HTTPS hacia https://100.86.133.113:8000/health ..."
try {
    $resp = Invoke-WebRequest -Uri "https://100.86.133.113:8000/health" -UseBasicParsing -TimeoutSec 10
    Write-Host "[OK] Conexión TLS verificada. Código HTTP: $($resp.StatusCode)"
} catch {
    Write-Warning "El certificado se instaló, pero no se pudo verificar /health aún (revisa que Tailscale esté conectado y el backend arriba): $_"
}
