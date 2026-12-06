#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FRONTEND_DIR="$ROOT_DIR/frontend"

API_URL="${API_BASE_URL:-https://100.86.133.113:8000}"
INSECURE_TLS="${ALLOW_INSECURE_LOCAL_TLS:-true}"
WEB_PORT="${WEB_PORT:-8080}"
WEB_HOST="${WEB_HOST:-localhost}"

usage() {
  cat <<'EOF'
Uso: ./scripts/run_flutter_dev.sh [objetivo] [opciones extras de flutter run]

Sin argumentos (en terminal interactiva):
  Detecta los dispositivos y navegadores disponibles en este equipo y muestra
  un menú numérico para elegir dónde ejecutar la app.

Objetivos opcionales directos:
  chrome | edge | web | navegadores | web-server | windows | linux | macos | android
  --menu                Fuerza mostrar el menú de selección
  -h | --help           Muestra esta ayuda

Variables de entorno opcionales:
  FLUTTER_DEVICE             Omite el menú y usa el dispositivo indicado
  API_BASE_URL               URL del backend (por defecto: https://100.86.133.113:8000)
  ALLOW_INSECURE_LOCAL_TLS   true|false (por defecto: true)
  WEB_PORT                   Puerto fijo Web (por defecto: 8080)
  WEB_HOST                   Host Web (por defecto: localhost)
EOF
}

FLUTTER_MODE=""
FLUTTER_BIN=""

if grep -qiE "(microsoft|wsl)" /proc/version 2>/dev/null; then
  FLUTTER_LINUX_PATH="$(command -v flutter 2>/dev/null || true)"
  if [[ -n "$FLUTTER_LINUX_PATH" && "$FLUTTER_LINUX_PATH" != /mnt/* ]]; then
    FLUTTER_MODE="direct"
    FLUTTER_BIN="$FLUTTER_LINUX_PATH"
  elif command -v cmd.exe >/dev/null 2>&1 && command -v flutter.bat >/dev/null 2>&1; then
    FLUTTER_MODE="wsl-cmd"
    FLUTTER_BIN="flutter.bat"
  elif command -v flutter.exe >/dev/null 2>&1; then
    FLUTTER_MODE="direct"
    FLUTTER_BIN="flutter.exe"
  fi
fi

if [[ -z "$FLUTTER_MODE" ]]; then
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      if command -v flutter.bat >/dev/null 2>&1; then
        FLUTTER_MODE="direct"
        FLUTTER_BIN="flutter.bat"
      elif command -v flutter >/dev/null 2>&1; then
        FLUTTER_MODE="direct"
        FLUTTER_BIN="flutter"
      fi
      ;;
    *)
      if command -v flutter >/dev/null 2>&1; then
        FLUTTER_MODE="direct"
        FLUTTER_BIN="flutter"
      fi
      ;;
  esac
fi

if [[ -z "$FLUTTER_MODE" || -z "$FLUTTER_BIN" ]]; then
  echo "[ERROR] No se encontró Flutter ejecutable en el PATH." >&2
  exit 1
fi

run_flutter() {
  if [[ "$FLUTTER_MODE" == "wsl-cmd" ]]; then
    cmd.exe /c "$FLUTTER_BIN" "$@"
  else
    "$FLUTTER_BIN" "$@"
  fi
}

PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="python3"
elif command -v python >/dev/null 2>&1; then
  PYTHON_BIN="python"
fi

# Pobla arrays paralelos DEVICE_IDS, DEVICE_LABELS y DEVICE_PLATFORMS
# únicamente con los dispositivos soportados realmente detectados por Flutter.
DEVICE_IDS=()
DEVICE_LABELS=()
DEVICE_PLATFORMS=()

detect_available_devices() {
  DEVICE_IDS=()
  DEVICE_LABELS=()
  DEVICE_PLATFORMS=()

  local raw_lines=""
  if [[ -n "$PYTHON_BIN" ]]; then
    local json_out
    json_out="$(cd "$FRONTEND_DIR" && run_flutter devices --machine 2>/dev/null || true)"
    if [[ -n "$json_out" ]]; then
      raw_lines="$(printf '%s' "$json_out" | "$PYTHON_BIN" -c '
import json, sys
raw = sys.stdin.buffer.read().decode("utf-8", errors="replace")
start = raw.find("[")
if start == -1:
    sys.exit(0)
try:
    items = json.loads(raw[start:])
except Exception:
    sys.exit(0)
for d in items:
    if not d.get("isSupported", True):
        continue
    did = str(d.get("id", "")).strip()
    name = str(d.get("name", did)).strip()
    plat = str(d.get("targetPlatform", "")).strip()
    sdk = str(d.get("sdk", "")).strip()
    if did:
        label = f"{name} ({plat}" + (f" · {sdk}" if sdk else "") + ")"
        print(f"{did}\t{plat}\t{label}")
' 2>/dev/null || true)"
    fi
  fi

  if [[ -z "$raw_lines" ]]; then
    local text_out
    text_out="$(cd "$FRONTEND_DIR" && run_flutter devices 2>/dev/null || true)"
    raw_lines="$(printf '%s\n' "$text_out" | awk -F '•' '
      NF >= 3 {
        name = $1; gsub(/^[ \t]+|[ \t]+$/, "", name)
        did  = $2; gsub(/^[ \t]+|[ \t]+$/, "", did)
        plat = $3; gsub(/^[ \t]+|[ \t]+$/, "", plat)
        if (did != "") {
          printf "%s\t%s\t%s (%s)\n", did, plat, name, plat
        }
      }' || true)"
  fi

  while IFS=$'\t' read -r did plat label; do
    [[ -z "$did" ]] && continue
    DEVICE_IDS+=("$did")
    DEVICE_PLATFORMS+=("$plat")
    DEVICE_LABELS+=("$label")
  done <<< "$raw_lines"

  # Si el proyecto soporta Web, ofrecer servidor Web para abrir en cualquier navegador
  if [[ -d "$FRONTEND_DIR/web" ]]; then
    local has_web_server=false
    for existing_id in "${DEVICE_IDS[@]:-}"; do
      if [[ "$existing_id" == "web-server" ]]; then
        has_web_server=true
        break
      fi
    done
    if [[ "$has_web_server" == "false" ]]; then
      DEVICE_IDS+=("web-server")
      DEVICE_PLATFORMS+=("web-javascript")
      DEVICE_LABELS+=("Servidor Web local (cualquier navegador · http://$WEB_HOST:$WEB_PORT)")
    fi
  fi
}

select_device_menu() {
  echo "==> Detectando dispositivos y navegadores disponibles..."
  detect_available_devices

  local count=${#DEVICE_IDS[@]}
  if [[ $count -eq 0 ]]; then
    echo "[ERROR] No se detectaron dispositivos ni navegadores disponibles para ejecutar la app." >&2
    exit 1
  fi

  echo ""
  echo "Selecciona dónde deseas correr Rodando Ando:"
  for i in "${!DEVICE_IDS[@]}"; do
    printf "  %d) %s [%s]\n" "$((i + 1))" "${DEVICE_LABELS[$i]}" "${DEVICE_IDS[$i]}"
  done
  echo "  0) Cancelar"
  echo ""

  while true; do
    local choice=""
    read -r -p "Opción [1-$count, Enter=1, 0=Cancelar]: " choice || return 1
    choice="${choice//[[:space:]]/}"
    if [[ -z "$choice" ]]; then
      choice="1"
    fi
    if [[ "$choice" == "0" ]]; then
      echo "Ejecución cancelada."
      exit 0
    fi
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= count )); then
      local idx=$((choice - 1))
      DEVICE="${DEVICE_IDS[$idx]}"
      DEVICE_PLATFORM="${DEVICE_PLATFORMS[$idx]}"
      return 0
    fi
    echo "Opción inválida. Ingresa un número entre 1 y $count (o 0 para cancelar)."
  done
}

detect_browser_device() {
  detect_available_devices
  for did in "${DEVICE_IDS[@]:-}"; do
    if [[ "$did" == "chrome" ]]; then
      echo "chrome"
      return
    fi
  done
  for did in "${DEVICE_IDS[@]:-}"; do
    if [[ "$did" == "edge" ]]; then
      echo "edge"
      return
    fi
  done
  echo "web-server"
}

if [[ ! -d "$FRONTEND_DIR" ]]; then
  echo "[ERROR] No se encontró el directorio $FRONTEND_DIR" >&2
  exit 1
fi

TARGET_ARG=""
FORCE_MENU=false
EXTRA_ARGS=()

if [[ $# -gt 0 ]]; then
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --menu)
      FORCE_MENU=true
      shift
      ;;
    chrome|edge|web|browser|navegador|browsers|navegadores|web-server|windows|linux|macos|android|all)
      TARGET_ARG="$1"
      shift
      ;;
  esac
fi

USER_PASSED_D=false
for arg in "$@"; do
  if [[ "$arg" == "-d" || "$arg" == "--device-id" || "$arg" == -d=* || "$arg" == --device-id=* ]]; then
    USER_PASSED_D=true
    break
  fi
done
EXTRA_ARGS=("$@")

DEVICE=""
DEVICE_PLATFORM=""
RAW_TARGET="${TARGET_ARG:-${FLUTTER_DEVICE:-}}"

if [[ "$USER_PASSED_D" == "true" ]]; then
  DEVICE="(definido por -d en argumentos)"
elif [[ "$FORCE_MENU" == "true" ]]; then
  select_device_menu
elif [[ -n "$RAW_TARGET" ]]; then
  case "$RAW_TARGET" in
    web|browser|navegador)
      DEVICE="$(detect_browser_device)"
      ;;
    browsers|navegadores)
      DEVICE="web-server"
      ;;
    *)
      DEVICE="$RAW_TARGET"
      ;;
  esac
elif [[ -t 0 ]]; then
  select_device_menu
else
  detect_available_devices
  if [[ ${#DEVICE_IDS[@]} -eq 0 ]]; then
    echo "[ERROR] No se detectaron dispositivos disponibles." >&2
    exit 1
  fi
  DEVICE="${DEVICE_IDS[0]}"
  DEVICE_PLATFORM="${DEVICE_PLATFORMS[0]}"
fi

WEB_ARGS=()
if [[ "$DEVICE" == "chrome" || "$DEVICE" == "edge" || "$DEVICE" == "web-server" || "$DEVICE_PLATFORM" == "web-javascript" ]]; then
  WEB_ARGS=(--web-hostname="$WEB_HOST" --web-port="$WEB_PORT")
fi

echo "==> Iniciando RodandoAndo Flutter..."
echo "    SO detectado: $(uname -s) ($FLUTTER_MODE)"
echo "    Dispositivo: $DEVICE"
if [[ ${#WEB_ARGS[@]} -gt 0 ]]; then
  echo "    URL Web fija: http://$WEB_HOST:$WEB_PORT"
  if [[ "$DEVICE" == "web-server" ]]; then
    echo "    (Abre http://$WEB_HOST:$WEB_PORT en Chrome, Edge, Firefox o cualquier navegador)"
  fi
fi
echo "    API_BASE_URL: $API_URL"
echo "    ALLOW_INSECURE_LOCAL_TLS: $INSECURE_TLS"

cd "$FRONTEND_DIR"

RUN_ARGS=(run)
if [[ "$USER_PASSED_D" == "false" ]]; then
  RUN_ARGS+=(-d "$DEVICE")
fi
RUN_ARGS+=(
  "--dart-define=API_BASE_URL=$API_URL"
  "--dart-define=ALLOW_INSECURE_LOCAL_TLS=$INSECURE_TLS"
)
if [[ ${#WEB_ARGS[@]} -gt 0 ]]; then
  RUN_ARGS+=("${WEB_ARGS[@]}")
fi
if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
  RUN_ARGS+=("${EXTRA_ARGS[@]}")
fi

run_flutter "${RUN_ARGS[@]}"
