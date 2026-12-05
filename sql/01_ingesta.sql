CREATE SCHEMA IF NOT EXISTS semana1;
SET search_path = semana1, public;

CREATE TABLE IF NOT EXISTS control_ingesta (
    fuente text PRIMARY KEY,
    marca bigint,
    total bigint NOT NULL CHECK (total >= 0),
    actualizado_en timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS ingesta (
    fuente text NOT NULL,
    clave text NOT NULL,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
    PRIMARY KEY (fuente, clave)
);

CREATE TABLE IF NOT EXISTS bitacora_ingesta (
    lote bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    fuente text NOT NULL,
    modo text NOT NULL,
    marca_antes bigint,
    marca_despues bigint,
    leidas bigint NOT NULL,
    escritas bigint NOT NULL,
    eliminadas bigint NOT NULL,
    destino bigint NOT NULL,
    ejecutado_en timestamptz NOT NULL DEFAULT clock_timestamp()
);

-- Una llamada por CSV, en la misma transacción que su importación.
-- p_marca es la marca utilizada por el exportador, incluso si el CSV está vacío.
CREATE OR REPLACE FUNCTION aplicar_lote(
    p_fuente text, p_modo text, p_marca bigint, p_conteo bigint
) RETURNS bitacora_ingesta
LANGUAGE plpgsql SET search_path = semana1, pg_temp AS $$
DECLARE
    v_antes bigint;
    v_despues bigint;
    v_leidas bigint;
    v_escritas bigint;
    v_eliminadas bigint := 0;
    v_destino bigint;
    v_resultado bitacora_ingesta;
BEGIN
    IF p_fuente IS NULL OR p_fuente NOT IN ('contenidos', 'licencias', 'catalogo', 'resenas')
       OR p_modo IS NULL OR p_modo NOT IN ('full', 'incremental') THEN
        RAISE EXCEPTION 'Fuente o modo inválido';
    END IF;

    PERFORM pg_advisory_xact_lock(7104);
    SELECT marca INTO v_antes FROM control_ingesta WHERE fuente = p_fuente;
    SELECT count(*) INTO v_leidas FROM pg_temp.aterrizaje;
    IF v_leidas IS DISTINCT FROM p_conteo THEN
        RAISE EXCEPTION 'Conteo exportado %, recibido %', p_conteo, v_leidas;
    END IF;

    IF p_fuente = 'resenas' THEN
        IF EXISTS (SELECT FROM pg_temp.aterrizaje
                   WHERE clave !~ '^[1-9][0-9]*$' OR NOT pg_input_is_valid(clave, 'bigint')) THEN
            RAISE EXCEPTION 'El _id técnico de reseñas debe ser bigint positivo';
        END IF;
        SELECT max(clave::bigint) INTO v_despues FROM pg_temp.aterrizaje;
        IF p_modo = 'full' THEN
            v_despues := coalesce(v_despues, 0);
        END IF;
    END IF;

    IF p_modo = 'incremental' THEN
        IF p_fuente <> 'resenas' OR v_antes IS NULL OR p_marca IS DISTINCT FROM v_antes THEN
            RAISE EXCEPTION 'Marca incorrecta o se requiere carga full inicial';
        END IF;
        IF EXISTS (SELECT FROM pg_temp.aterrizaje WHERE clave::bigint <= v_antes) THEN
            RAISE EXCEPTION 'El delta contiene IDs anteriores o iguales a la marca';
        END IF;
        v_despues := coalesce(v_despues, v_antes);
    ELSE
        DELETE FROM ingesta i
        WHERE i.fuente = p_fuente
          AND NOT EXISTS (SELECT FROM pg_temp.aterrizaje a WHERE a.clave = i.clave);
        GET DIAGNOSTICS v_eliminadas = ROW_COUNT;
    END IF;

    INSERT INTO ingesta AS i (fuente, clave, payload)
    SELECT p_fuente, clave, payload FROM pg_temp.aterrizaje
    ON CONFLICT (fuente, clave) DO UPDATE SET payload = excluded.payload
    WHERE i.payload IS DISTINCT FROM excluded.payload;
    GET DIAGNOSTICS v_escritas = ROW_COUNT;

    SELECT count(*) INTO v_destino FROM ingesta WHERE fuente = p_fuente;
    INSERT INTO control_ingesta (fuente, marca, total)
    VALUES (p_fuente, v_despues, v_destino)
    ON CONFLICT (fuente) DO UPDATE SET marca = excluded.marca, total = excluded.total,
        actualizado_en = clock_timestamp()
    WHERE (control_ingesta.marca, control_ingesta.total)
          IS DISTINCT FROM (excluded.marca, excluded.total);

    INSERT INTO bitacora_ingesta
        (fuente, modo, marca_antes, marca_despues, leidas, escritas, eliminadas, destino)
    VALUES (p_fuente, p_modo, v_antes, v_despues, v_leidas, v_escritas, v_eliminadas, v_destino)
    RETURNING * INTO v_resultado;
    RETURN v_resultado;
END;
$$;
