#!/usr/bin/env bash
set -euo pipefail

# Copiar certificados montados en /certs a $PGDATA con dueño postgres y permisos 600
cp /certs/server.crt "$PGDATA/server.crt"
cp /certs/server.key "$PGDATA/server.key"
cp /certs/ca.crt "$PGDATA/ca.crt"
chown postgres:postgres "$PGDATA/server.crt" "$PGDATA/server.key" "$PGDATA/ca.crt"
chmod 600 "$PGDATA/server.key"
chmod 644 "$PGDATA/server.crt" "$PGDATA/ca.crt"

# Activar SSL estricto (TLSv1.2+) en postgresql.conf
cat >> "$PGDATA/postgresql.conf" <<EOF

# --- TLS/SSL OBLIGATORIO ([INFRA-003]) ---
ssl = on
ssl_cert_file = 'server.crt'
ssl_key_file = 'server.key'
ssl_ca_file = 'ca.crt'
ssl_min_protocol_version = 'TLSv1.2'
EOF

# Rechazar toda conexión TCP sin SSL y permitir únicamente hostssl con scram-sha-256
cat > "$PGDATA/pg_hba.conf" <<EOF
# Conexiones locales por socket Unix (healthchecks internos)
local   all             all                                     trust
local   replication     all                                     trust

# Rechazar explícitamente cualquier conexión TCP sin cifrar
hostnossl all           all             0.0.0.0/0               reject
hostnossl all           all             ::/0                    reject
hostnossl replication   all             0.0.0.0/0               reject

# Permitir únicamente conexiones cifradas TLS/SSL
hostssl all             all             0.0.0.0/0               scram-sha-256
hostssl all             all             ::/0                    scram-sha-256
hostssl replication     replicator      0.0.0.0/0               scram-sha-256
EOF

pg_ctl -D "$PGDATA" -m fast -w restart