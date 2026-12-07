#!/usr/bin/env bash
# ==============================================================================
# RODANDOANDO - MONITOREO DE NODOS, CONEXIONES, ALMACENAMIENTO Y RESPALDO/RECUPERACION
# Requerimiento IV.a.6 - Ingenieria de Datos I
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
BACKUP_DIR="${PROJECT_ROOT}/backups/$(date +%Y%m%d_%H%M%S)"
ENV_FILE="${PROJECT_ROOT}/.env"

# Cargar variables de entorno si existen (sin imprimir secretos)
if [[ -f "${ENV_FILE}" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
  set +a
fi

PG_USER="${POSTGRES_USER:-rodando_admin}"
PG_PASS="${POSTGRES_PASSWORD:-}"
PG_DB_NORTE="${POSTGRES_DB_NORTE:-rodandoando_norte}"
PG_DB_SUR="${POSTGRES_DB_SUR:-rodandoando_sur}"

MONGO_USER="${MONGO_INITDB_ROOT_USERNAME:-rodando_mongo_admin}"
MONGO_PASS="${MONGO_INITDB_ROOT_PASSWORD:-}"
MONGO_DB="${MONGO_DB:-${MONGO_INITDB_DATABASE:-rodandoando_analytics}}"
MONGO_TLS_FLAGS=(--tls --tlsCAFile /certs/ca.crt)

NODO_NORTE="pg_nodo_norte_primary"
NODO_SUR="pg_nodo_sur_shard"
NODO_REPLICA="pg_nodo_replica_standby"
NODO_MONGO="mongo_analitica"
NODO_API="api_backend_fastapi"

mkdir -p "${BACKUP_DIR}"

mongo_eval() {
  local db_target="$1"
  local js_code="$2"
  if [[ -n "${MONGO_PASS}" ]]; then
    docker exec "${NODO_MONGO}" mongosh --quiet "${MONGO_TLS_FLAGS[@]}" \
      -u "${MONGO_USER}" -p "${MONGO_PASS}" --authenticationDatabase admin "${db_target}" \
      --eval "${js_code}"
  else
    docker exec "${NODO_MONGO}" mongosh --quiet "${MONGO_TLS_FLAGS[@]}" "${db_target}" \
      --eval "${js_code}"
  fi
}

mongo_dump_cmd() {
  local out_file="$1"
  if [[ -n "${MONGO_PASS}" ]]; then
    local uri="mongodb://${MONGO_USER}:${MONGO_PASS}@localhost:27017/${MONGO_DB}?authSource=admin&tls=true&tlsCAFile=/certs/ca.crt"
    docker exec "${NODO_MONGO}" mongodump --uri="${uri}" --archive --gzip > "${out_file}"
  else
    local uri="mongodb://localhost:27017/${MONGO_DB}?tls=true&tlsCAFile=/certs/ca.crt"
    docker exec "${NODO_MONGO}" mongodump --uri="${uri}" --archive --gzip > "${out_file}"
  fi
}

mongo_restore_cmd() {
  local target_db="$1"
  local in_file="$2"
  if [[ -n "${MONGO_PASS}" ]]; then
    local uri="mongodb://${MONGO_USER}:${MONGO_PASS}@localhost:27017/admin?authSource=admin&tls=true&tlsCAFile=/certs/ca.crt"
    docker exec -i "${NODO_MONGO}" mongorestore --uri="${uri}" \
      --nsFrom="${MONGO_DB}.*" --nsTo="${target_db}.*" \
      --drop --archive --gzip < "${in_file}"
  else
    local uri="mongodb://localhost:27017/admin?tls=true&tlsCAFile=/certs/ca.crt"
    docker exec -i "${NODO_MONGO}" mongorestore --uri="${uri}" \
      --nsFrom="${MONGO_DB}.*" --nsTo="${target_db}.*" \
      --drop --archive --gzip < "${in_file}"
  fi
}

echo "=============================================================================="
echo " 1. MONITOREO DE ESTADO Y SALUD DE LOS NODOS"
echo "=============================================================================="
docker compose -f "${PROJECT_ROOT}/docker-compose.yml" ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "--- Inspeccion detallada de contenedores (salud y arranque) ---"
docker inspect --format '  * {{.Name}} | Estado: {{.State.Status}} | Salud: {{if .State.Health}}{{.State.Health.Status}}{{else}}N/A{{end}} | Inicio: {{.State.StartedAt}}' \
  "${NODO_NORTE}" "${NODO_SUR}" "${NODO_REPLICA}" "${NODO_MONGO}" "${NODO_API}"

echo ""
echo "--- Rol y estado de recuperacion en nodos PostgreSQL ---"
for NODO in "${NODO_NORTE}" "${NODO_SUR}" "${NODO_REPLICA}"; do
  if docker ps --format '{{.Names}}' | grep -q "^${NODO}$"; then
    DB_NAME="${PG_DB_NORTE}"
    [[ "${NODO}" == "${NODO_SUR}" ]] && DB_NAME="${PG_DB_SUR}"
    IN_REC=$(docker exec -e PGPASSWORD="${PG_PASS}" "${NODO}" \
      psql -U "${PG_USER}" -d "${DB_NAME}" -tAc "SELECT pg_is_in_recovery();" | tr -d '[:space:]')
    ROL="PRIMARIO (Lectura/Escritura)"
    [[ "${IN_REC}" == "t" ]] && ROL="REPLICA STANDBY (Solo Lectura)"
    echo "  * ${NODO} [${DB_NAME}]: pg_is_in_recovery()=${IN_REC} -> ${ROL}"
  else
    echo "  * ${NODO}: DETENIDO / NO DISPONIBLE"
  fi
done

echo ""
echo "--- Estado de MongoDB (${NODO_MONGO}) ---"
if docker ps --format '{{.Names}}' | grep -q "^${NODO_MONGO}$"; then
  mongo_eval "admin" 'const p = db.adminCommand({ ping: 1 }); print("  * mongo_analitica ping ok:", p.ok);'
else
  echo "  * ${NODO_MONGO}: DETENIDO / NO DISPONIBLE"
fi

echo ""
echo "=============================================================================="
echo " 2. MONITOREO DE CONEXIONES ACTIVAS Y REPLICACION"
echo "=============================================================================="
for NODO in "${NODO_NORTE}" "${NODO_SUR}" "${NODO_REPLICA}"; do
  if docker ps --format '{{.Names}}' | grep -q "^${NODO}$"; then
    DB_NAME="${PG_DB_NORTE}"
    [[ "${NODO}" == "${NODO_SUR}" ]] && DB_NAME="${PG_DB_SUR}"
    echo "--- Sesiones activas (pg_stat_activity) en ${NODO} ---"
    docker exec -e PGPASSWORD="${PG_PASS}" "${NODO}" \
      psql -U "${PG_USER}" -d "${DB_NAME}" -c "
        SELECT pid,
               datname AS base_datos,
               usename AS usuario,
               COALESCE(client_addr::text, 'local') AS ip_cliente,
               state AS estado,
               to_char(query_start, 'YYYY-MM-DD HH24:MI:SS') AS inicio_consulta,
               LEFT(REGEXP_REPLACE(query, '\s+', ' ', 'g'), 65) AS consulta_actual
        FROM pg_stat_activity
        WHERE datname IS NOT NULL
        ORDER BY query_start DESC NULLS LAST;"
  fi
done

if docker ps --format '{{.Names}}' | grep -q "^${NODO_NORTE}$"; then
  echo "--- Estado de enlaces de replicacion (pg_stat_replication en ${NODO_NORTE}) ---"
  docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
    psql -U "${PG_USER}" -d "${PG_DB_NORTE}" -c "
      SELECT application_name, client_addr, state, sync_state,
             sent_lsn, write_lsn, flush_lsn, replay_lsn,
             pg_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes
      FROM pg_stat_replication;"
fi

echo "--- Conexiones activas en MongoDB (${NODO_MONGO}) ---"
if docker ps --format '{{.Names}}' | grep -q "^${NODO_MONGO}$"; then
  mongo_eval "admin" 'printjson(db.serverStatus().connections);'
fi

echo ""
echo "=============================================================================="
echo " 3. CRECIMIENTO DEL ALMACENAMIENTO (BASES, TABLAS, INDICES Y VOLUMENES)"
echo "=============================================================================="
for NODO in "${NODO_NORTE}" "${NODO_SUR}"; do
  if docker ps --format '{{.Names}}' | grep -q "^${NODO}$"; then
    DB_NAME="${PG_DB_NORTE}"
    [[ "${NODO}" == "${NODO_SUR}" ]] && DB_NAME="${PG_DB_SUR}"
    echo "--- Tamano de base de datos y tablas en ${NODO} (${DB_NAME}) ---"
    docker exec -e PGPASSWORD="${PG_PASS}" "${NODO}" \
      psql -U "${PG_USER}" -d "${DB_NAME}" -c "
        SELECT datname AS base_datos,
               pg_size_pretty(pg_database_size(datname)) AS tamano_total
        FROM pg_database
        WHERE datname = '${DB_NAME}';"

    docker exec -e PGPASSWORD="${PG_PASS}" "${NODO}" \
      psql -U "${PG_USER}" -d "${DB_NAME}" -c "
        SELECT relname AS tabla,
               n_live_tup AS filas_estimadas,
               pg_size_pretty(pg_relation_size(relid)) AS tamano_datos,
               pg_size_pretty(pg_indexes_size(relid)) AS tamano_indices,
               pg_size_pretty(pg_total_relation_size(relid)) AS tamano_total
        FROM pg_stat_user_tables
        ORDER BY pg_total_relation_size(relid) DESC;"
  fi
done

echo "--- Tamano de almacenamiento en MongoDB (${MONGO_DB}) ---"
if docker ps --format '{{.Names}}' | grep -q "^${NODO_MONGO}$"; then
  mongo_eval "${MONGO_DB}" '
    const s = db.stats(1024*1024);
    print("  * Base:", s.db, "| Colecciones:", s.collections, "| Documentos:", s.objects,
          "| Datos (MB):", s.dataSize.toFixed(2), "| Almacenamiento (MB):", s.storageSize.toFixed(2),
          "| Indices (MB):", s.indexSize.toFixed(2));
    if (db.getCollectionNames().includes("logs_y_metricas_analiticas")) {
      const cs = db.logs_y_metricas_analiticas.stats(1024*1024);
      print("  * Coleccion logs_y_metricas_analiticas -> Docs:", cs.count,
            "| Datos (MB):", cs.size.toFixed(2), "| Storage (MB):", cs.storageSize.toFixed(2),
            "| Indices (MB):", cs.totalIndexSize.toFixed(2));
    }
  '
fi

echo "--- Uso de disco en volumenes Docker ---"
docker system df -v | grep -E "VOLUME NAME|rodandoando" || docker system df

echo ""
echo "=============================================================================="
echo " 4. ESQUEMA DE RESPALDO LOGICO Y FISICO"
echo "=============================================================================="
echo "[4.1] Generando respaldo logico (pg_dump -Fc) de ${PG_DB_NORTE} y ${PG_DB_SUR}..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  pg_dump -U "${PG_USER}" -Fc -d "${PG_DB_NORTE}" > "${BACKUP_DIR}/${PG_DB_NORTE}.dump"

docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_SUR}" \
  pg_dump -U "${PG_USER}" -Fc -d "${PG_DB_SUR}" > "${BACKUP_DIR}/${PG_DB_SUR}.dump"

echo "[4.2] Generando respaldo fisico acelerado (pg_basebackup --checkpoint=fast) desde ${NODO_NORTE}..."
mkdir -p "${BACKUP_DIR}/pg_basebackup_norte"
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  pg_basebackup -U "${PG_USER}" -D /tmp/basebackup_tmp -Ft -z -Xs --checkpoint=fast -P
docker cp "${NODO_NORTE}:/tmp/basebackup_tmp/." "${BACKUP_DIR}/pg_basebackup_norte/"
docker exec "${NODO_NORTE}" rm -rf /tmp/basebackup_tmp

echo "[4.3] Generando respaldo de MongoDB (mongodump --archive --gzip)..."
mongo_dump_cmd "${BACKUP_DIR}/${MONGO_DB}.archive.gz"

ls -lh "${BACKUP_DIR}"
ls -lh "${BACKUP_DIR}/pg_basebackup_norte"

echo ""
echo "=============================================================================="
echo " 5. PRUEBA DE RECUPERACION DE REGISTRO BORRADO/MODIFICADO Y VERIFICACION"
echo "=============================================================================="
TEST_DB="rodandoando_restore_test"
REG_ID=1

echo "[5.1] Imprimiendo registro id_registro=${REG_ID} en '${PG_DB_NORTE}' (estado original)..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${PG_DB_NORTE}" -c "
    SELECT id_registro, id_vehiculo, fecha, kilometraje, categoria, monto
    FROM bitacora_personal
    WHERE id_registro = ${REG_ID};"

MUESTRA_ORIG=$(docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${PG_DB_NORTE}" -tAc "
    SELECT id_registro || '|' || id_vehiculo || '|' || fecha || '|' || kilometraje || '|' || categoria || '|' || monto
    FROM bitacora_personal
    WHERE id_registro = ${REG_ID};")

echo "[5.2] Creando base de datos temporal '${TEST_DB}' en ${NODO_NORTE}..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d postgres -c "DROP DATABASE IF EXISTS ${TEST_DB};"
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d postgres -c "CREATE DATABASE ${TEST_DB};"

echo "[5.3] Restaurando ${PG_DB_NORTE}.dump con pg_restore en '${TEST_DB}'..."
docker exec -i -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  pg_restore -U "${PG_USER}" -d "${TEST_DB}" --no-owner < "${BACKUP_DIR}/${PG_DB_NORTE}.dump"

echo "[5.4] Simulando modificacion y borrado del registro id_registro=${REG_ID} en '${TEST_DB}'..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "
    UPDATE bitacora_personal SET monto = 999999.99 WHERE id_registro = ${REG_ID};
    SELECT id_registro, id_vehiculo, fecha, kilometraje, categoria, monto AS monto_alterado
    FROM bitacora_personal WHERE id_registro = ${REG_ID};

    DELETE FROM bitacora_personal WHERE id_registro = ${REG_ID};
    SELECT COUNT(*) AS filas_tras_delete
    FROM bitacora_personal WHERE id_registro = ${REG_ID};"

echo "[5.5] Recuperando registro id_registro=${REG_ID} desde '${PG_DB_NORTE}.dump' e imprimiendo resultado..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "ALTER TABLE bitacora_personal DISABLE TRIGGER ALL;"

pg_restore --data-only --table=bitacora_personal -f - "${BACKUP_DIR}/${PG_DB_NORTE}.dump" 2>/dev/null | awk -v id="${REG_ID}" '
  /^COPY public\.bitacora_personal / { in_copy=1; next }
  /^\\\./ { in_copy=0; next }
  in_copy && $1 == id { print }
' | docker exec -i -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "COPY bitacora_personal (id_registro, id_vehiculo, fecha, kilometraje, categoria, monto, notas, region_id) FROM STDIN;"

docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "ALTER TABLE bitacora_personal ENABLE TRIGGER ALL;"

echo "--- Comparacion visual: Registro id_registro=${REG_ID} recuperado en '${TEST_DB}' ---"
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "
    SELECT id_registro, id_vehiculo, fecha, kilometraje, categoria, monto
    FROM bitacora_personal
    WHERE id_registro = ${REG_ID};"

MUESTRA_RECUP=$(docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -tAc "
    SELECT id_registro || '|' || id_vehiculo || '|' || fecha || '|' || kilometraje || '|' || categoria || '|' || monto
    FROM bitacora_personal
    WHERE id_registro = ${REG_ID};")

echo "  * Original : ${MUESTRA_ORIG}"
echo "  * Recuperado: ${MUESTRA_RECUP}"
if [[ "${MUESTRA_ORIG}" == "${MUESTRA_RECUP}" ]]; then
  echo "  * VERIFICACION EXITOSA: El registro borrado/modificado coincide exactamente con el respaldo."
else
  echo "  * ADVERTENCIA: Valores difieren -> orig='${MUESTRA_ORIG}' vs recup='${MUESTRA_RECUP}'"
fi

echo "[5.6] Verificando conteo total de registros en '${TEST_DB}'..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d "${TEST_DB}" -c "
    SELECT 'usuario' AS tabla, COUNT(*) AS registros FROM usuario
    UNION ALL SELECT 'vehiculo', COUNT(*) FROM vehiculo
    UNION ALL SELECT 'taller', COUNT(*) FROM taller
    UNION ALL SELECT 'bitacora_personal', COUNT(*) FROM bitacora_personal
    UNION ALL SELECT 'servicio_taller', COUNT(*) FROM servicio_taller;"

echo "[5.7] Limpiando base temporal '${TEST_DB}'..."
docker exec -e PGPASSWORD="${PG_PASS}" "${NODO_NORTE}" \
  psql -U "${PG_USER}" -d postgres -c "DROP DATABASE ${TEST_DB};"

TEST_MONGO_DB="rodandoando_analytics_restore_test"
echo "[5.8] Probando restauracion de MongoDB con mongorestore en '${TEST_MONGO_DB}'..."
mongo_restore_cmd "${TEST_MONGO_DB}" "${BACKUP_DIR}/${MONGO_DB}.archive.gz"

echo "[5.9] Verificando documentos recuperados en '${TEST_MONGO_DB}' y limpiando base temporal..."
mongo_eval "${TEST_MONGO_DB}" '
  const count = db.logs_y_metricas_analiticas.countDocuments();
  print("  * Documentos recuperados en logs_y_metricas_analiticas:", count);
  db.dropDatabase();
  print("  * Base temporal de MongoDB eliminada correctamente.");
'

echo ""
echo "=============================================================================="
echo " PROCESO COMPLETADO EXITOSAMENTE. Respaldos guardados en: ${BACKUP_DIR}"
echo "=============================================================================="