$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$FrontendDir = Join-Path $RootDir "frontend"

$Device = if ($env:FLUTTER_DEVICE) { $env:FLUTTER_DEVICE } else { "windows" }
$ApiUrl = if ($env:API_BASE_URL) { $env:API_BASE_URL } else { "https://100.86.133.113:8000" }
$InsecureTls = if ($env:ALLOW_INSECURE_LOCAL_TLS) { $env:ALLOW_INSECURE_LOCAL_TLS } else { "true" }

if (-not (Test-Path $FrontendDir)) {
    Write-Error "No se encontró el directorio $FrontendDir"
    exit 1
}

Write-Host "==> Iniciando RodandoAndo Flutter..."
Write-Host "    Dispositivo: $Device"
Write-Host "    API_BASE_URL: $ApiUrl"
Write-Host "    ALLOW_INSECURE_LOCAL_TLS: $InsecureTls"

Set-Location $FrontendDir
flutter run -d $Device `
    --dart-define=API_BASE_URL="$ApiUrl" `
    --dart-define=ALLOW_INSECURE_LOCAL_TLS="$InsecureTls" `
    @args