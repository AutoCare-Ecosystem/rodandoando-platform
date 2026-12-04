#!/usr/bin/env bash
set -euo pipefail

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. CREACIÓN DE ROLES DE MÍNIMO PRIVILEGIO
    
    DO \$\$
    BEGIN
        -- Rol operativo para FastAPI (sin SUPERUSER, CREATEDB ni CREATEROLE)
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${DB_APP_USER}') THEN
            CREATE ROLE ${DB_APP_USER} LOGIN PASSWORD '${DB_APP_PASSWORD}' NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
        END IF;

        -- Rol exclusivo para replicación WAL entre primario y standby
        IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${DB_REPLICATOR_USER}') THEN
            CREATE ROLE ${DB_REPLICATOR_USER} WITH REPLICATION LOGIN PASSWORD '${DB_REPLICATOR_PASSWORD}' NOSUPERUSER NOCREATEDB NOCREATEROLE;
        END IF;
    END
    \$\$;

    -- 2. REVOCACIÓN DE PERMISOS POR DEFECTO (PUBLIC) Y ASIGNACIÓN GRANULAR

    REVOKE ALL ON DATABASE ${POSTGRES_DB} FROM PUBLIC;
    REVOKE ALL ON SCHEMA public FROM PUBLIC;

    GRANT CONNECT ON DATABASE ${POSTGRES_DB} TO ${DB_APP_USER};
    GRANT USAGE ON SCHEMA public TO ${DB_APP_USER};

    -- Permisos DML estrictos sobre las tablas operativas (solo SELECT, INSERT, UPDATE; sin DELETE/TRUNCATE/ALTER/DROP)
    GRANT SELECT, INSERT, UPDATE ON TABLE
        usuario, vehiculo, taller, bitacora_personal, servicio_taller, email_verification_token
    TO ${DB_APP_USER};

    -- Necesario para columnas SERIAL al hacer INSERT
    GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${DB_APP_USER};

    -- Ejecución de funciones y procedimientos almacenados del negocio
    GRANT EXECUTE ON FUNCTION fn_calcular_costo_por_km(INTEGER) TO ${DB_APP_USER};
    GRANT EXECUTE ON FUNCTION fn_calcular_hash_servicio(INTEGER, INTEGER, NUMERIC, TEXT) TO ${DB_APP_USER};
    GRANT EXECUTE ON PROCEDURE sp_registrar_servicio_taller(INTEGER, INTEGER, INTEGER, VARCHAR, NUMERIC, TEXT, INTEGER) TO ${DB_APP_USER};
    GRANT EXECUTE ON PROCEDURE sp_cerrar_orden_taller(INTEGER, TEXT, NUMERIC) TO ${DB_APP_USER};

    -- 3. VISTAS CON ENMASCARAMIENTO / SEUDONIMIZACIÓN DE DATOS PERSONALES (LFPDPPP)
   
    -- Enmascara correo (ej. d***@rodandoando.mx) y VIN (ej. 1HGCM********4352)
    CREATE OR REPLACE VIEW vw_analitica_vehiculos_enmascarada AS
    SELECT
        u.id_usuario,
        CONCAT(LEFT(u.nombre, 2), '***') AS nombre_enmascarado,
        CONCAT(
            LEFT(SPLIT_PART(u.email, '@', 1), 1),
            '***@',
            SPLIT_PART(u.email, '@', 2)
        ) AS email_enmascarado,
        u.rol,
        u.region_id,
        v.id_vehiculo,
        CONCAT(LEFT(v.vin, 5), '********', RIGHT(v.vin, 4)) AS vin_enmascarado,
        v.marca,
        v.modelo,
        v.anio,
        v.kilometraje_actual
    FROM usuario u
    JOIN vehiculo v ON v.id_usuario = u.id_usuario;

    -- Enmascara teléfono del taller (ej. ******4567) y VIN en reportes de servicio
    CREATE OR REPLACE VIEW vw_reporte_servicios_enmascarada AS
    SELECT
        s.id_servicio,
        s.fecha,
        s.region_id,
        CONCAT(LEFT(v.vin, 5), '********', RIGHT(v.vin, 4)) AS vin_enmascarado,
        v.marca,
        v.modelo,
        t.nombre AS taller_nombre,
        CASE
            WHEN t.telefono IS NOT NULL AND LENGTH(t.telefono) >= 4
            THEN CONCAT(REPEAT('*', LENGTH(t.telefono) - 4), RIGHT(t.telefono, 4))
            ELSE '****'
        END AS telefono_taller_enmascarado,
        s.tipo_servicio,
        s.kilometraje,
        s.costo_total,
        s.estatus,
        s.hash_integridad
    FROM servicio_taller s
    JOIN vehiculo v ON v.id_vehiculo = s.id_vehiculo
    JOIN taller t ON t.id_taller = s.id_taller;

    -- Permitir a rodando_app consultar las vistas enmascaradas
    GRANT SELECT ON vw_analitica_vehiculos_enmascarada, vw_reporte_servicios_enmascarada TO ${DB_APP_USER};
EOSQL