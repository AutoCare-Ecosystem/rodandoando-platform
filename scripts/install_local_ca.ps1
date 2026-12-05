# Ejecutar en PowerShell como Administrador en la misma carpeta donde esté ca.crt
$ErrorActionPreference = "Stop"

$CertPath = Join-Path $PSScriptRoot "ca.crt"
if (-not (Test-Path $CertPath)) {
    Write-Error "No se encontró el archivo ca.crt junto a este script ($CertPath)."
    exit 1
}

Write-Host "==> Instalando CA local de RodandoAndo en el almacén raíz de confianza de Windows..."
Import-Certificate -FilePath $CertPath -CertStoreLocation "Cert:\LocalMachine\Root" | Out-Null

Write-Host "[OK] Certificado CA instalado correctamente."
Write-Host "==> Probando conexión HTTPS hacia https://100.86.133.113:8000/health ..."
try {
    $resp = Invoke-WebRequest -Uri "https://100.86.133.113:8000/health" -UseBasicParsing -TimeoutSec 10
    Write-Host "[OK] Conexión TLS verificada. Código HTTP: $($resp.StatusCode)"
} catch {
    Write-Warning "El certificado se instaló, pero no se pudo verificar /health aún (revisa que Tailscale esté conectado y el backend arriba): $_"
}