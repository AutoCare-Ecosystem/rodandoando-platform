#!/usr/bin/env bash
set -euo pipefail

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- 1. Columna cifrada en reposo (BYTEA) para datos sensibles del taller
    ALTER TABLE taller
        ADD COLUMN IF NOT EXISTS telefono_cifrado BYTEA;

    -- 2. Trigger que cifra automáticamente el teléfono al insertar o actualizar
    CREATE OR REPLACE FUNCTION fn_trg_cifrar_telefono_taller()
    RETURNS TRIGGER
    LANGUAGE plpgsql
    AS \$\$
    BEGIN
        IF NEW.telefono IS NOT NULL AND NEW.telefono <> '' THEN
            NEW.telefono_cifrado := pgp_sym_encrypt(NEW.telefono, '${DB_SYMMETRIC_KEY}');
        ELSE
            NEW.telefono_cifrado := NULL;
        END IF;
        RETURN NEW;
    END;
    \$\$;

    DROP TRIGGER IF EXISTS trg_cifrar_telefono_taller ON taller;
    CREATE TRIGGER trg_cifrar_telefono_taller
    BEFORE INSERT OR UPDATE OF telefono ON taller
    FOR EACH ROW
    EXECUTE FUNCTION fn_trg_cifrar_telefono_taller();

    -- 3. Función controlada para descifrar únicamente con la llave autorizada
    CREATE OR REPLACE FUNCTION fn_descifrar_telefono_taller(
        p_id_taller INTEGER,
        p_llave TEXT
    )
    RETURNS TEXT
    LANGUAGE plpgsql
    SECURITY DEFINER
    AS \$\$
    DECLARE
        v_cifrado BYTEA;
    BEGIN
        SELECT telefono_cifrado INTO v_cifrado
        FROM taller
        WHERE id_taller = p_id_taller;

        IF v_cifrado IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN pgp_sym_decrypt(v_cifrado, p_llave);
    END;
    \$\$;

    GRANT EXECUTE ON FUNCTION fn_descifrar_telefono_taller(INTEGER, TEXT) TO ${DB_APP_USER};
EOSQL