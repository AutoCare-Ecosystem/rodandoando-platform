#!/usr/bin/env bash
set -euo pipefail

CERT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../certs" && pwd)"
mkdir -p "$CERT_DIR"

echo "Generando autoridad certificadora (CA) y certificados TLS/SSL en $CERT_DIR..."

# 1. CA Raíz
openssl req -new -x509 -days 365 -nodes \
  -subj "/C=MX/ST=Aguascalientes/L=Aguascalientes/O=RodandoAndo/CN=RodandoAndo-Root-CA" \
  -keyout "$CERT_DIR/ca.key" \
  -out "$CERT_DIR/ca.crt"

# 2. Configuración SAN para todos los contenedores y localhost
cat > "$CERT_DIR/san.cnf" <<EOF
[req]
distinguished_name = req_distinguished_name
req_extensions = v3_req
prompt = no

[req_distinguished_name]
C = MX
ST = Aguascalientes
L = Aguascalientes
O = RodandoAndo
CN = rodandoando.local

[v3_req]
subjectAltName = @alt_names

[alt_names]
DNS.1 = localhost
DNS.2 = pg_nodo_norte_primary
DNS.3 = pg_nodo_sur_shard
DNS.4 = pg_nodo_replica_standby
DNS.5 = mongo_analitica
DNS.6 = api_backend_fastapi
IP.1 = 127.0.0.1
EOF

# 3. Certificado y llave del servidor (PostgreSQL + FastAPI)
openssl req -new -nodes \
  -keyout "$CERT_DIR/server.key" \
  -out "$CERT_DIR/server.csr" \
  -config "$CERT_DIR/san.cnf"

openssl x509 -req -in "$CERT_DIR/server.csr" \
  -CA "$CERT_DIR/ca.crt" -CAkey "$CERT_DIR/ca.key" -CAcreateserial \
  -out "$CERT_DIR/server.crt" -days 365 -extensions v3_req -extfile "$CERT_DIR/san.cnf"

# 4. PEM combinado requerido por MongoDB (--tlsCertificateKeyFile)
cat "$CERT_DIR/server.crt" "$CERT_DIR/server.key" > "$CERT_DIR/mongodb.pem"

# 5. Permisos estrictos requeridos por PostgreSQL (UID 999 / postgres exige 600 en llaves)
chmod 644 "$CERT_DIR/ca.crt" "$CERT_DIR/server.crt"
chmod 600 "$CERT_DIR/ca.key" "$CERT_DIR/server.key" "$CERT_DIR/mongodb.pem"
rm -f "$CERT_DIR/server.csr" "$CERT_DIR/san.cnf" "$CERT_DIR/ca.srl"

echo "Certificados TLS/SSL generados correctamente."