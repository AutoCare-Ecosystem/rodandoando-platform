#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi

echo "==> Reiniciando servicios de RodandoAndo..."
docker compose down --remove-orphans
docker compose up -d

echo "==> Esperando a que los contenedores entren en estado healthy/running..."
for service in pg_nodo_norte_primary pg_nodo_sur_shard mongo_analitica api_backend_fastapi; do
  for i in $(seq 1 30); do
    status="$(docker compose ps --format '{{.Service}} {{.Health}} {{.State}}' | awk -v s="$service" '$1 == s {print $2, $3}')"
    if [[ "$status" == *"healthy"* ]] || [[ "$status" == *"running"* && "$status" != *"starting"* ]]; then
      echo "  [OK] $service -> $status"
      break
    fi
    sleep 2
    if [[ "$i" -eq 30 ]]; then
      echo "  [ERROR] Tiempo de espera agotado para $service ($status)" >&2
      docker compose ps
      exit 1
    fi
  done
done

echo "==> Verificando /health de FastAPI..."
curl -sk --fail "https://127.0.0.1:8000/health" >/dev/null && echo "  [OK] API respondiendo en https://127.0.0.1:8000/health"

echo "==> Estado final de contenedores:"
docker compose ps