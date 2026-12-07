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
REPL_USER="${DB_REPLICATOR_USER:?Falta DB_REPLICATOR_USER en .env}"
REPL_PASS="${DB_REPLICATOR_PASSWORD:?Falta DB_REPLICATOR_PASSWORD en .env}"

# Detectar nombres reales de red y volumen en Docker Compose (con fallback al prefijo del proyecto)
PROJECT_NAME="$(basename "${PROJECT_ROOT}")"
DOCKER_NET="$(docker network ls --format '{{.Name}}' | grep -E "^(${PROJECT_NAME}_)?rodandoando_net$" | head -n 1 || true)"
DOCKER_NET="${DOCKER_NET:-${PROJECT_NAME}_rodandoando_net}"

NORTE_VOL="$(docker volume ls --format '{{.Name}}' | grep -E "pg_norte_data$" | head -n 1 || true)"
NORTE_VOL="${NORTE_VOL:-${PROJECT_NAME}_pg_norte_data}"

STANDBY_NODE="pg_nodo_replica_standby"
PRIMARY_NODE="pg_nodo_norte_primary"
REINCORP_CONTAINER="pg_norte_standby_reincorp"

echo "=== PASO 1: ESCRITURA PREVIA EN PRIMARIO Y VERIFICACION EN REPLICA ==="
docker exec -e PGPASSWORD="${PG_PASS}" "${PRIMARY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"BEGIN;
 INSERT INTO bitacora_personal (id_vehiculo, kilometraje, categoria, monto, notas, region_id)
 SELECT id_vehiculo, kilometraje_actual + 5, 'GASOLINA', 550.00, 'PRUEBA_PRE_FALLA', 1
 FROM vehiculo WHERE region_id = 1 LIMIT 1;
 COMMIT;"

sleep 2
docker exec -e PGPASSWORD="${PG_PASS}" "${STANDBY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT id_registro, id_vehiculo, kilometraje, monto, notas
 FROM bitacora_personal WHERE notas = 'PRUEBA_PRE_FALLA';"

echo -e "\n=== PASO 2: SIMULANDO PERDIDA DEL NODO PRIMARIO ==="
docker compose stop -t 5 "${PRIMARY_NODE}"

echo "Intentando escribir en el primario caido (se espera fallo - postura CP):"
if docker exec -e PGPASSWORD="${PG_PASS}" "${PRIMARY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c "SELECT 1;" 2>/dev/null; then
  echo "ADVERTENCIA: El nodo sigue respondiendo"
else
  echo "OK: Escritura/conexion rechazada porque ${PRIMARY_NODE} esta fuera de linea."
fi

echo -e "\n=== PASO 3: ELECCION Y PROMOCION DEL NUEVO PRIMARIO ==="
docker exec "${STANDBY_NODE}" su - postgres -c "pg_ctl promote -D /var/lib/postgresql/data"
sleep 2

docker exec -e PGPASSWORD="${PG_PASS}" "${STANDBY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT pg_is_in_recovery() AS en_recuperacion, pg_current_wal_lsn() AS nuevo_lsn_primario;"

echo "Insertando transaccion en el nuevo primario promovido:"
docker exec -e PGPASSWORD="${PG_PASS}" "${STANDBY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"BEGIN;
 INSERT INTO bitacora_personal (id_vehiculo, kilometraje, categoria, monto, notas, region_id)
 SELECT id_vehiculo, kilometraje_actual + 10, 'REFACCION', 1200.00, 'PRUEBA_POST_PROMOCION', 1
 FROM vehiculo WHERE region_id = 1 LIMIT 1;
 COMMIT;"

echo -e "\n=== PASO 4: REINCORPORACION Y SINCRONIZACION DEL NODO CAIDO COMO NUEVA REPLICA ==="
docker compose stop -t 5 "${PRIMARY_NODE}" >/dev/null 2>&1 || true
docker rm -f "${REINCORP_CONTAINER}" >/dev/null 2>&1 || true

# Tomar basebackup desde el nuevo primario (pg_nodo_replica_standby) limpiando completamente el volumen
docker run --rm \
  --network "${DOCKER_NET}" \
  -e PGPASSWORD="${REPL_PASS}" \
  -e PGSSLMODE=require \
  -v "${NORTE_VOL}:/var/lib/postgresql/data" \
  -v "${PROJECT_ROOT}/backend/docker/certs:/certs:ro" \
  postgres:16-alpine \
  sh -c "
    find /var/lib/postgresql/data -mindepth 1 -exec rm -rf {} + &&
    pg_basebackup -v --checkpoint=fast -h ${STANDBY_NODE} -p 5432 -U '${REPL_USER}' -D /var/lib/postgresql/data -Fp -Xs -R &&
    cp /certs/server.crt /certs/server.key /certs/ca.crt /var/lib/postgresql/data/ &&
    chown -R 70:70 /var/lib/postgresql/data &&
    chmod 0700 /var/lib/postgresql/data &&
    chmod 0600 /var/lib/postgresql/data/server.key
  "

# Levantar el nodo reincorporado en modo standby con su IP estática en la red del proyecto
docker run -d \
  --name "${REINCORP_CONTAINER}" \
  --network "${DOCKER_NET}" \
  --ip 172.28.0.11 \
  --security-opt no-new-privileges:true \
  -e POSTGRES_DB="${DB_NORTE}" \
  -e POSTGRES_USER="${PG_USER}" \
  -e POSTGRES_PASSWORD="${PG_PASS}" \
  -v "${NORTE_VOL}:/var/lib/postgresql/data" \
  -v "${PROJECT_ROOT}/backend/docker/certs:/certs:ro" \
  postgres:16-alpine \
  postgres -c hot_standby=on -c ssl=on

# Esperar a que PostgreSQL acepte conexiones en el nodo reincorporado (con timeout de 30s)
MAX_WAIT=30
WAITED=0
until docker exec "${REINCORP_CONTAINER}" pg_isready -U "${PG_USER}" -d "${DB_NORTE}" >/dev/null 2>&1; do
  if ! docker ps --format '{{.Names}}' | grep -q "^${REINCORP_CONTAINER}$"; then
    echo "ERROR: El contenedor ${REINCORP_CONTAINER} se detuvo inesperadamente. Logs:" >&2
    docker logs "${REINCORP_CONTAINER}" 2>&1 || true
    exit 1
  fi
  if [ "${WAITED}" -ge "${MAX_WAIT}" ]; then
    echo "ERROR: Tiempo de espera agotado (${MAX_WAIT}s) esperando a ${REINCORP_CONTAINER}." >&2
    docker logs "${REINCORP_CONTAINER}" 2>&1 || true
    exit 1
  fi
  sleep 1
  WAITED=$((WAITED + 1))
done
sleep 2

echo "Estado de replicacion visto desde el nuevo primario (${STANDBY_NODE}):"
docker exec -e PGPASSWORD="${PG_PASS}" "${STANDBY_NODE}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT client_addr, application_name, state, sync_state, sent_lsn, replay_lsn
 FROM pg_stat_replication;"

echo "Verificando que el nodo reincorporado sincronizo el registro escrito tras la promocion:"
docker exec -e PGPASSWORD="${PG_PASS}" "${REINCORP_CONTAINER}" psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
"SELECT pg_is_in_recovery() AS ahora_es_replica;
 SELECT id_registro, id_vehiculo, kilometraje, monto, notas
 FROM bitacora_personal WHERE notas IN ('PRUEBA_PRE_FALLA', 'PRUEBA_POST_PROMOCION');"