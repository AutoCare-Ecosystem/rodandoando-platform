#!/usr/bin/env bash
set -euo pipefail

# Ir a la raíz del proyecto (funciona aunque ejecutes el script desde otra ruta)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "${PROJECT_ROOT}"

CLEAN_VOLUMES=false
SEED_DATA=false
SEED_TOTAL=100000

while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean)
      CLEAN_VOLUMES=true
      shift
      ;;
    --seed|--seed-100k)
      SEED_DATA=true
      SEED_TOTAL=100000
      shift
      ;;
    --seed-count)
      SEED_DATA=true
      SEED_TOTAL="${2:-100000}"
      shift 2
      ;;
    *)
      echo "Uso: $0 [--clean] [--seed | --seed-100k | --seed-count N]"
      exit 1
      ;;
  esac
done

if [ ! -f .env ]; then
  echo "ERROR: No se encontró el archivo .env en ${PROJECT_ROOT}"
  exit 1
fi

set -a
source .env
set +a

PG_USER="${POSTGRES_USER:-rodando_admin}"
PG_PASS="${POSTGRES_PASSWORD:-}"
DB_NORTE="${POSTGRES_DB_NORTE:-rodandoando_norte}"
DB_SUR="${POSTGRES_DB_SUR:-rodandoando_sur}"

PROJECT_NAME="$(basename "${PROJECT_ROOT}")"
DOCKER_NET="$(docker network ls --format '{{.Name}}' | grep -E "^(${PROJECT_NAME}_)?rodandoando_net$" | head -n 1 || true)"
DOCKER_NET="${DOCKER_NET:-${PROJECT_NAME}_rodandoando_net}"

NORTE_VOL="$(docker volume ls --format '{{.Name}}' | grep -E "pg_norte_data$" | head -n 1 || true)"
NORTE_VOL="${NORTE_VOL:-${PROJECT_NAME}_pg_norte_data}"

echo "=== 1. PREPARANDO ENTORNO DE CONTENEDORES ==="
if [ "${CLEAN_VOLUMES}" = true ]; then
  echo "Modo --clean activado: eliminando contenedores auxiliares, volúmenes y red para restaurar topología inicial..."
  docker rm -f pg_norte_standby_reincorp >/dev/null 2>&1 || true
  docker ps -aq --filter "volume=${NORTE_VOL}" | xargs -r docker rm -f >/dev/null 2>&1 || true
  docker ps -aq --filter "network=${DOCKER_NET}" | xargs -r docker rm -f >/dev/null 2>&1 || true
  docker compose down -v --remove-orphans
  docker volume rm -f "${NORTE_VOL}" >/dev/null 2>&1 || true
  docker network rm "${DOCKER_NET}" >/dev/null 2>&1 || true
  docker compose up -d
else
  docker compose up -d --remove-orphans
fi

echo -e "\n=== 2. ESPERANDO A QUE LOS SERVICIOS ESTÉN HEALTHY ==="
SERVICES=(
  "pg_nodo_norte_primary"
  "pg_nodo_sur_shard"
  "pg_nodo_replica_standby"
  "mongo_analitica"
  "api_backend_fastapi"
)

MAX_WAIT=90
ELAPSED=0
until [ "${ELAPSED}" -ge "${MAX_WAIT}" ]; do
  ALL_HEALTHY=true
  for svc in "${SERVICES[@]}"; do
    STATUS="$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "${svc}" 2>/dev/null || echo "missing")"
    if [[ "${STATUS}" != "healthy" && "${STATUS}" != "running" ]]; then
      ALL_HEALTHY=false
      break
    fi
  done

  if [ "${ALL_HEALTHY}" = true ]; then
    break
  fi

  sleep 3
  ELAPSED=$((ELAPSED + 3))
  echo "Esperando servicios... (${ELAPSED}s/${MAX_WAIT}s)"
done

echo -e "\n=== 3. ESTADO FINAL DE LOS CONTENEDORES ==="
docker compose ps

if [ "${SEED_DATA}" = true ]; then
  echo -e "\n=== 4. CARGANDO REGISTROS SINTÉTICOS CON FAKER (${SEED_TOTAL} SQL) ==="
  if [ -z "${PG_PASS}" ]; then
    echo "ERROR: POSTGRES_PASSWORD no está definido en .env" >&2
    exit 1
  fi

  if [ "${CLEAN_VOLUMES}" = false ]; then
    TRUNCATE_SQL="TRUNCATE TABLE email_verification_token, servicio_taller, bitacora_personal, vehiculo, taller, usuario RESTART IDENTITY CASCADE;"
    docker compose exec -T -e PGPASSWORD="${PG_PASS}" pg_nodo_norte_primary \
      psql -U "${PG_USER}" -d "${DB_NORTE}" -c "$TRUNCATE_SQL"
    docker compose exec -T -e PGPASSWORD="${PG_PASS}" pg_nodo_sur_shard \
      psql -U "${PG_USER}" -d "${DB_SUR}" -c "$TRUNCATE_SQL"
  fi

  docker compose exec -T api_backend_fastapi python3 -c \
    "import asyncio, app.services.seeder_faker as s; asyncio.run(s.run_seeder(total_sql_records=${SEED_TOTAL}))"

  echo -e "\nConteo en PostgreSQL (Norte / Sur):"
  for tbl in usuario vehiculo bitacora_personal taller servicio_taller; do
    norte_cnt="$(docker compose exec -T -e PGPASSWORD="${PG_PASS}" pg_nodo_norte_primary \
      psql -U "${PG_USER}" -d "${DB_NORTE}" -t -A -c "SELECT count(*) FROM $tbl;")"
    sur_cnt="$(docker compose exec -T -e PGPASSWORD="${PG_PASS}" pg_nodo_sur_shard \
      psql -U "${PG_USER}" -d "${DB_SUR}" -t -A -c "SELECT count(*) FROM $tbl;")"
    total_cnt=$((norte_cnt + sur_cnt))
    printf "  %-20s Norte: %-7s Sur: %-7s Total: %s\n" "$tbl" "$norte_cnt" "$sur_cnt" "$total_cnt"
  done
fi

echo -e "\n=== 5. VERIFICACIÓN RÁPIDA DE REPLICACIÓN WAL ==="
docker exec pg_nodo_norte_primary psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
  "SELECT client_addr, application_name, state, sync_state, sent_lsn, replay_lsn FROM pg_stat_replication;" || true

docker exec pg_nodo_replica_standby psql -U "${PG_USER}" -d "${DB_NORTE}" -c \
  "SELECT pg_is_in_recovery() AS en_recuperacion, pg_last_wal_receive_lsn() AS wal_recibido, pg_last_wal_replay_lsn() AS wal_aplicado;" || true