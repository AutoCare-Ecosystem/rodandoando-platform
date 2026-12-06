#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_CA="$ROOT_DIR/backend/docker/certs/ca.crt"
CA_PATH="${1:-$DEFAULT_CA}"
CERT_NICKNAME="RodandoAndo-Local-CA"
NSSDB_DIR="$HOME/.pki/nssdb"

if [[ ! -f "$CA_PATH" ]]; then
  echo "[ERROR] No se encontró el certificado CA en: $CA_PATH" >&2
  echo "        Genera primero los certificados con: ./backend/docker/certs/generate_certs.sh" >&2
  exit 1
fi

echo "==> 1. Instalando CA en el almacén del sistema Linux..."
sudo cp "$CA_PATH" /usr/local/share/ca-certificates/rodandoando-ca.crt
sudo chmod 644 /usr/local/share/ca-certificates/rodandoando-ca.crt
sudo update-ca-certificates

echo "==> 2. Verificando herramientas NSS (certutil) para Chrome..."
if ! command -v certutil >/dev/null 2>&1; then
  echo "    Instalando libnss3-tools..."
  sudo apt-get update -qq && sudo apt-get install -y libnss3-tools
fi

echo "==> 3. Instalando CA en el almacén de Chrome ($NSSDB_DIR)..."
mkdir -p "$NSSDB_DIR"
if [[ ! -f "$NSSDB_DIR/cert9.db" ]]; then
  certutil -d "sql:$NSSDB_DIR" -N --empty-password
fi

# Elimina cualquier entrada previa con el mismo alias para evitar duplicados al regenerar certs
if certutil -d "sql:$NSSDB_DIR" -L -n "$CERT_NICKNAME" >/dev/null 2>&1; then
  certutil -d "sql:$NSSDB_DIR" -D -n "$CERT_NICKNAME"
fi

certutil -d "sql:$NSSDB_DIR" -A -t "C,," -n "$CERT_NICKNAME" -i "$CA_PATH"

echo ""
echo "==> Verificación en Chrome NSS DB:"
certutil -d "sql:$NSSDB_DIR" -L | grep -E "Certificate Nickname|$CERT_NICKNAME" || true

echo ""
echo "[OK] Certificado CA instalado correctamente en Linux y Chrome."
echo "     Nota: Reinicia Google Chrome por completo si ya estaba abierto para que tome el cambio."