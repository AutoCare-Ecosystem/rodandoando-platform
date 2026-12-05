#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FRONTEND_DIR="$ROOT_DIR/frontend"

if [[ -z "${FLUTTER_DEVICE:-}" ]]; then
  case "$(uname -s)" in
    Linux*)
      if grep -qiE "(microsoft|wsl)" /proc/version 2>/dev/null && command -v flutter.exe >/dev/null 2>&1; then
        DEVICE="windows"
      else
        DEVICE="linux"
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      DEVICE="windows"
      ;;
    *)
      echo "[ERROR] Sistema operativo no soportado por este script: $(uname -s)" >&2
      exit 1
      ;;
  esac
else
  DEVICE="$FLUTTER_DEVICE"
fi

API_URL="${API_BASE_URL:-https://100.86.133.113:8000}"
INSECURE_TLS="${ALLOW_INSECURE_LOCAL_TLS:-true}"

if [[ ! -d "$FRONTEND_DIR" ]]; then
  echo "[ERROR] No se encontró el directorio $FRONTEND_DIR" >&2
  exit 1
fi

echo "==> Iniciando RodandoAndo Flutter..."
echo "    SO detectado: $(uname -s)"
echo "    Dispositivo: $DEVICE"
echo "    API_BASE_URL: $API_URL"
echo "    ALLOW_INSECURE_LOCAL_TLS: $INSECURE_TLS"

cd "$FRONTEND_DIR"
flutter run -d "$DEVICE" \
  --dart-define=API_BASE_URL="$API_URL" \
  --dart-define=ALLOW_INSECURE_LOCAL_TLS="$INSECURE_TLS" \
  "$@"