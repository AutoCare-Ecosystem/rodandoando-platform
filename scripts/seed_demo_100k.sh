#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi

PG_USER="${POSTGRES_USER:-rodando_admin}"
PG_PASS="${POSTGRES_PASSWORD:-}"
DB_NORTE="${POSTGRES_DB_NORTE:-rodandoando_norte}"
DB_SUR="${POSTGRES_DB_SUR:-rodandoando_sur}"
RESET_BEFORE="${1:-true}"

if [[ -z "$PG_PASS" ]]; then
  echo "[ERROR] POSTGRES_PASSWORD no está definido (revisa tu .env)." >&2
  exit 1
fi

if [[ "$RESET_BEFORE" == "true" ]]; then
  echo "==> Limpiando registros previos en shards Norte y Sur para dejar una carga limpia de 100,000..."
  TRUNCATE_SQL="TRUNCATE TABLE email_verification_token, servicio_taller, bitacora_personal, vehiculo, taller, usuario RESTART IDENTITY CASCADE;"
  docker compose exec -T -e PGPASSWORD="$PG_PASS" pg_nodo_norte_primary \
    psql -U "$PG_USER" -d "$DB_NORTE" -c "$TRUNCATE_SQL"
  docker compose exec -T -e PGPASSWORD="$PG_PASS" pg_nodo_sur_shard \
    psql -U "$PG_USER" -d "$DB_SUR" -c "$TRUNCATE_SQL"
fi

echo "==> Ejecutando seeder Faker (100,000 registros sintéticos)..."
docker compose exec -T api_backend_fastapi python3 -c "import asyncio, app.services.seeder_faker as s; asyncio.run(s.run_seeder())"

echo "==> Conteo final en PostgreSQL (Norte / Sur):"
for tbl in usuario vehiculo bitacora_personal taller servicio_taller; do
  norte_cnt="$(docker compose exec -T -e PGPASSWORD="$PG_PASS" pg_nodo_norte_primary \
    psql -U "$PG_USER" -d "$DB_NORTE" -t -A -c "SELECT count(*) FROM $tbl;")"
  sur_cnt="$(docker compose exec -T -e PGPASSWORD="$PG_PASS" pg_nodo_sur_shard \
    psql -U "$PG_USER" -d "$DB_SUR" -t -A -c "SELECT count(*) FROM $tbl;")"
  total_cnt=$((norte_cnt + sur_cnt))
  printf "  %-20s Norte: %-7s Sur: %-7s Total: %s\n" "$tbl" "$norte_cnt" "$sur_cnt" "$total_cnt"
done