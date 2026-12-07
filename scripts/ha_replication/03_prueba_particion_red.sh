#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "${PROJECT_ROOT}"

if [ -f .env ]; then
  set -a
  source .env
  set +a
fi

PG_USER="${POSTGRES_USER:-rodando_admin}"
PG_PASS="${POSTGRES_PASSWORD:?Falta POSTGRES_PASSWORD en .env}"
DB_NORTE="${POSTGRES_DB_NORTE:-rodandoando_norte}"

PROJECT_NAME="$(basename "${PROJECT_ROOT}")"
DOCKER_NET="$(docker network ls --format '{{.Name}}' | grep -E "^(${PROJECT_NAME}_)?rodandoando_net$" | head -n 1 || true)"
DOCKER_NET="${DOCKER_NET:-${PROJECT_NAME}_rodandoando_net}"

PRIMARY_NODE="pg_nodo_norte_primary"
STANDBY_NODE="pg_nodo_replica_standby"

echo "=== PASO 1: PROVOCANDO PARTICION DE RED EN REPLICA (${DOCKER_NET}) ==="
docker network disconnect "${DOCKER_NET}" "${STANDBY_NODE}"
sleep 2

echo "Estado de replicacion visto desde el primario durante la particion:"
docker exec -e PGPASSWORD="${PG_PASS}" "${PRIMARY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT client_addr, state, sent_lsn, replay_lsn FROM pg_stat_replication;"

echo "Escribiendo transaccion en el primario durante la particion de red:"
docker exec -e PGPASSWORD="${PG_PASS}" "${PRIMARY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"INSERT INTO bitacora_personal (id_vehiculo, kilometraje, categoria, monto, notas, region_id)
 SELECT id_vehiculo, kilometraje_actual + 15, 'GASOLINA', 620.00, 'PRUEBA_DURANTE_PARTICION', 1
 FROM vehiculo WHERE region_id = 1 LIMIT 1;"

echo -e "\n=== PASO 2: RESTAURANDO CONECTIVIDAD DE RED ==="
docker network connect --ip 172.28.0.13 "${DOCKER_NET}" "${STANDBY_NODE}"
sleep 4

echo "Verificando reconexion y sincronizacion de LSN en primario:"
docker exec -e PGPASSWORD="${PG_PASS}" "${PRIMARY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT client_addr, state, sync_state, sent_lsn, replay_lsn FROM pg_stat_replication;"

echo "Verificando convergencia del registro en la replica:"
docker exec -e PGPASSWORD="${PG_PASS}" "${STANDBY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT id_registro, id_vehiculo, kilometraje, monto, notas
 FROM bitacora_personal WHERE notas = 'PRUEBA_DURANTE_PARTICION';"