#!/usr/bin/env bash
set -euo pipefail

# Cargar variables de .env si existe
if [ -f .env ]; then
  set -a; source .env; set +a
fi

echo "=== 1. ESTADO DE CONTENEDORES ==="
docker compose ps pg_nodo_norte_primary pg_nodo_replica_standby

echo -e "\n=== 2. ESTADO EN PRIMARIO (pg_stat_replication) ==="
docker exec pg_nodo_norte_primary psql -U "${POSTGRES_USER}" -d rodandoando_norte -c \
"SELECT client_addr, application_name, state, sync_state,
        sent_lsn, write_lsn, flush_lsn, replay_lsn
 FROM pg_stat_replication;"

echo -e "\n=== 3. ESTADO EN REPLICA (hot_standby / LSN) ==="
docker exec pg_nodo_replica_standby psql -U "${POSTGRES_USER}" -d rodandoando_norte -c \
"SELECT pg_is_in_recovery() AS en_recuperacion,
        pg_last_wal_receive_lsn() AS wal_recibido,
        pg_last_wal_replay_lsn() AS wal_aplicado;"