CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE usuario (
    id_usuario       SERIAL PRIMARY KEY,
    nombre           VARCHAR(120) NOT NULL,
    email            VARCHAR(150) NOT NULL UNIQUE,
    password_hash    TEXT         NOT NULL,
    rol              VARCHAR(20)  NOT NULL CHECK (rol IN ('CONDUCTOR', 'TALLER')),
    region_id        INTEGER      NOT NULL,
    email_verificado BOOLEAN      NOT NULL DEFAULT FALSE,
    fecha_registro   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE email_verification_token (
    id_token        SERIAL PRIMARY KEY,
    id_usuario      INTEGER      NOT NULL REFERENCES usuario(id_usuario) ON DELETE CASCADE,
    email_objetivo  VARCHAR(150) NOT NULL,
    token_hash      VARCHAR(64)  NOT NULL UNIQUE,
    used            BOOLEAN      NOT NULL DEFAULT FALSE,
    expires_at      TIMESTAMP    NOT NULL,
    created_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    region_id       INTEGER      NOT NULL
);

CREATE TABLE vehiculo (
    id_vehiculo         SERIAL PRIMARY KEY,
    id_usuario          INTEGER      NOT NULL REFERENCES usuario(id_usuario) ON DELETE CASCADE,
    vin                 VARCHAR(17)  NOT NULL UNIQUE,
    marca               VARCHAR(60)  NOT NULL,
    modelo              VARCHAR(60)  NOT NULL,
    anio                SMALLINT     NOT NULL CHECK (anio >= 1950 AND anio <= 2030),
    apodo               VARCHAR(80),
    carroceria          VARCHAR(30),
    color_hex           VARCHAR(12),
    kilometraje_actual  INTEGER      NOT NULL DEFAULT 0 CHECK (kilometraje_actual >= 0),
    region_id           INTEGER      NOT NULL,
    activo              BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE TABLE taller (
    id_taller       SERIAL PRIMARY KEY,
    id_usuario      INTEGER       NOT NULL REFERENCES usuario(id_usuario) ON DELETE CASCADE,
    nombre          VARCHAR(120)  NOT NULL,
    direccion       TEXT          NOT NULL,
    latitud         NUMERIC(9, 6) NOT NULL,
    longitud        NUMERIC(9, 6) NOT NULL,
    region_id       INTEGER       NOT NULL,
    telefono        VARCHAR(20)
);

CREATE TABLE bitacora_personal (
    id_registro     SERIAL PRIMARY KEY,
    id_vehiculo     INTEGER        NOT NULL REFERENCES vehiculo(id_vehiculo) ON DELETE CASCADE,
    fecha           DATE           NOT NULL DEFAULT CURRENT_DATE,
    kilometraje     INTEGER        NOT NULL CHECK (kilometraje >= 0),
    categoria       VARCHAR(30)    NOT NULL CHECK (categoria IN ('GASOLINA', 'REFACCION', 'MANTENIMIENTO_PROPIO', 'SEGURO')),
    monto           NUMERIC(10, 2) NOT NULL CHECK (monto > 0),
    notas           TEXT,
    region_id       INTEGER        NOT NULL
);

CREATE TABLE servicio_taller (
    id_servicio         SERIAL PRIMARY KEY,
    id_vehiculo         INTEGER        NOT NULL REFERENCES vehiculo(id_vehiculo) ON DELETE CASCADE,
    id_taller           INTEGER        NOT NULL REFERENCES taller(id_taller) ON DELETE RESTRICT,
    fecha               TIMESTAMP      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    kilometraje         INTEGER        NOT NULL CHECK (kilometraje >= 0),
    tipo_servicio       VARCHAR(100)   NOT NULL,
    costo_total         NUMERIC(10, 2) NOT NULL CHECK (costo_total >= 0),
    diagnostico_tecnico TEXT,
    estatus             VARCHAR(20)    NOT NULL DEFAULT 'PENDIENTE' CHECK (estatus IN ('PENDIENTE', 'EN_PROCESO', 'FINALIZADO')),
    hash_integridad     VARCHAR(64)    NOT NULL,
    region_id           INTEGER        NOT NULL
);

CREATE INDEX idx_usuario_region    ON usuario(region_id);
CREATE INDEX idx_vehiculo_usuario  ON vehiculo(id_usuario);
CREATE INDEX idx_vehiculo_region   ON vehiculo(region_id);
CREATE INDEX idx_vehiculo_activo   ON vehiculo(activo);
CREATE INDEX idx_taller_region     ON taller(region_id);
CREATE INDEX idx_bitacora_vehiculo ON bitacora_personal(id_vehiculo);
CREATE INDEX idx_bitacora_region   ON bitacora_personal(region_id);
CREATE INDEX idx_servicio_vehiculo ON servicio_taller(id_vehiculo);
CREATE INDEX idx_servicio_taller   ON servicio_taller(id_taller);
CREATE INDEX idx_servicio_region   ON servicio_taller(region_id);
CREATE INDEX idx_evt_usuario       ON email_verification_token(id_usuario);
CREATE INDEX idx_evt_email         ON email_verification_token(email_objetivo);
CREATE INDEX idx_evt_region        ON email_verification_token(region_id);

-- Aislamiento horizontal: Nodo Norte solo admite region_id = 1
ALTER TABLE usuario ADD CONSTRAINT chk_usuario_region_norte CHECK (region_id = 1);
ALTER TABLE vehiculo ADD CONSTRAINT chk_vehiculo_region_norte CHECK (region_id = 1);
ALTER TABLE taller ADD CONSTRAINT chk_taller_region_norte CHECK (region_id = 1);
ALTER TABLE bitacora_personal ADD CONSTRAINT chk_bitacora_region_norte CHECK (region_id = 1);
ALTER TABLE servicio_taller ADD CONSTRAINT chk_servicio_region_norte CHECK (region_id = 1);
ALTER TABLE email_verification_token ADD CONSTRAINT chk_evt_region_norte CHECK (region_id = 1);

-- FUNCIONES ALMACENADAS (PL/pgSQL)

CREATE OR REPLACE FUNCTION fn_calcular_costo_por_km(p_id_vehiculo INTEGER)
RETURNS NUMERIC(10, 4)
LANGUAGE plpgsql
AS $$
DECLARE
    v_gasto_personal   NUMERIC(12, 2) := 0;
    v_gasto_taller     NUMERIC(12, 2) := 0;
    v_km_min           INTEGER := 0;
    v_km_max           INTEGER := 0;
    v_recorrido        INTEGER := 0;
BEGIN
    SELECT COALESCE(SUM(monto), 0) INTO v_gasto_personal
    FROM bitacora_personal
    WHERE id_vehiculo = p_id_vehiculo;

    SELECT COALESCE(SUM(costo_total), 0) INTO v_gasto_taller
    FROM servicio_taller
    WHERE id_vehiculo = p_id_vehiculo AND estatus = 'FINALIZADO';

    SELECT kilometraje_actual INTO v_km_max
    FROM vehiculo
    WHERE id_vehiculo = p_id_vehiculo;

    SELECT COALESCE(LEAST(
        (SELECT MIN(kilometraje) FROM bitacora_personal WHERE id_vehiculo = p_id_vehiculo),
        (SELECT MIN(kilometraje) FROM servicio_taller WHERE id_vehiculo = p_id_vehiculo)
    ), 0) INTO v_km_min;

    v_recorrido := GREATEST(v_km_max - v_km_min, 1);

    RETURN ROUND((v_gasto_personal + v_gasto_taller) / v_recorrido, 4);
END;
$$;

CREATE OR REPLACE FUNCTION fn_calcular_hash_servicio(
    p_id_vehiculo INTEGER,
    p_id_taller INTEGER,
    p_costo NUMERIC,
    p_diagnostico TEXT
)
RETURNS VARCHAR(64)
LANGUAGE plpgsql
AS $$
DECLARE
    v_payload TEXT;
BEGIN
    v_payload := CONCAT_WS('|',
        p_id_vehiculo::TEXT,
        p_id_taller::TEXT,
        COALESCE(p_costo, 0)::TEXT,
        COALESCE(p_diagnostico, '')
    );
    RETURN encode(digest(v_payload, 'sha256'), 'hex');
END;
$$;

-- PROCEDIMIENTOS ALMACENADOS

CREATE OR REPLACE PROCEDURE sp_registrar_servicio_taller(
    p_id_vehiculo   INTEGER,
    p_id_taller     INTEGER,
    p_kilometraje   INTEGER,
    p_tipo_servicio VARCHAR,
    p_costo_total   NUMERIC,
    p_diagnostico   TEXT,
    p_region_id     INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_region_vehiculo INTEGER;
    v_region_taller   INTEGER;
BEGIN
    SELECT region_id INTO v_region_vehiculo FROM vehiculo WHERE id_vehiculo = p_id_vehiculo;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El vehículo con ID % no existe.', p_id_vehiculo;
    END IF;

    SELECT region_id INTO v_region_taller FROM taller WHERE id_taller = p_id_taller;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El taller con ID % no existe.', p_id_taller;
    END IF;

    IF v_region_vehiculo <> p_region_id OR v_region_taller <> p_region_id THEN
        RAISE EXCEPTION 'Inconsistencia regional: el vehículo, taller y servicio deben coincidir en region_id.';
    END IF;

    INSERT INTO servicio_taller (
        id_vehiculo, id_taller, kilometraje, tipo_servicio,
        costo_total, diagnostico_tecnico, estatus, region_id
    ) VALUES (
        p_id_vehiculo, p_id_taller, p_kilometraje, p_tipo_servicio,
        p_costo_total, p_diagnostico, 'PENDIENTE', p_region_id
    );
END;
$$;

CREATE OR REPLACE PROCEDURE sp_cerrar_orden_taller(
    p_id_servicio       INTEGER,
    p_diagnostico_final TEXT,
    p_costo_final       NUMERIC
)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE servicio_taller
    SET estatus = 'FINALIZADO',
        diagnostico_tecnico = p_diagnostico_final,
        costo_total = p_costo_final,
        fecha = CURRENT_TIMESTAMP
    WHERE id_servicio = p_id_servicio;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se encontró la orden de servicio con ID %.', p_id_servicio;
    END IF;
END;
$$;

-- TRIGGERS

CREATE OR REPLACE FUNCTION fn_trg_actualizar_kilometraje()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_km_actual INTEGER;
BEGIN
    SELECT kilometraje_actual INTO v_km_actual
    FROM vehiculo
    WHERE id_vehiculo = NEW.id_vehiculo;

    IF NEW.kilometraje < v_km_actual THEN
        RAISE EXCEPTION 'Kilometraje inconsistente (% km): no puede ser menor al odómetro actual (% km).',
            NEW.kilometraje, v_km_actual;
    END IF;

    IF NEW.kilometraje > v_km_actual THEN
        UPDATE vehiculo
        SET kilometraje_actual = NEW.kilometraje
        WHERE id_vehiculo = NEW.id_vehiculo;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_actualizar_kilometraje_bitacora
AFTER INSERT ON bitacora_personal
FOR EACH ROW
EXECUTE FUNCTION fn_trg_actualizar_kilometraje();

CREATE TRIGGER trg_actualizar_kilometraje_servicio
AFTER INSERT OR UPDATE OF kilometraje, estatus ON servicio_taller
FOR EACH ROW
EXECUTE FUNCTION fn_trg_actualizar_kilometraje();

CREATE OR REPLACE FUNCTION fn_trg_auditoria_integridad_servicio()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.hash_integridad := fn_calcular_hash_servicio(
        NEW.id_vehiculo,
        NEW.id_taller,
        NEW.costo_total,
        NEW.diagnostico_tecnico
    );
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_auditoria_integridad_servicio
BEFORE INSERT OR UPDATE ON servicio_taller
FOR EACH ROW
EXECUTE FUNCTION fn_trg_auditoria_integridad_servicio();