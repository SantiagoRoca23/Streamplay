CREATE SCHEMA IF NOT EXISTS semana1;
SET search_path = semana1, public;

CREATE TABLE IF NOT EXISTS datos_limpios (
    fuente text NOT NULL,
    clave text NOT NULL,
    id_negocio bigint NOT NULL,
    id_contenido bigint NOT NULL,
    titulo text,
    categoria text,
    territorio text,
    fecha_inicio date,
    fecha_vencimiento date,
    calificacion integer,
    PRIMARY KEY (fuente, clave),
    UNIQUE (fuente, id_negocio)
);

CREATE TABLE IF NOT EXISTS rechazados (
    fuente text NOT NULL,
    clave text NOT NULL,
    motivo text NOT NULL,
    payload jsonb NOT NULL,
    PRIMARY KEY (fuente, clave)
);

CREATE TABLE IF NOT EXISTS consultas_curada (
    clave_origen text PRIMARY KEY,
    id_licencia bigint NOT NULL UNIQUE,
    id_contenido bigint NOT NULL,
    titulo text NOT NULL,
    categoria text NOT NULL,
    territorio text NOT NULL,
    fecha_inicio date NOT NULL,
    fecha_vencimiento date NOT NULL,
    total_resenas bigint NOT NULL,
    promedio_calificacion numeric(4,2)
);

CREATE OR REPLACE VIEW perfil_ingesta AS
WITH campos AS (
    SELECT *,
        nullif(btrim(payload ->> CASE fuente WHEN 'licencias' THEN 'id_licencia'
              WHEN 'resenas' THEN 'id_resena' ELSE 'id_contenido' END), '') AS id_txt,
        nullif(btrim(payload ->> 'id_contenido'), '') AS contenido_txt,
        nullif(btrim(payload ->> 'titulo'), '') AS titulo,
        nullif(upper(translate(btrim(coalesce(payload ->> 'categoria', payload ->> 'tipo_medio')),
                    'áéíóúÁÉÍÓÚ', 'aeiouAEIOU')), '') AS categoria,
        nullif(upper(btrim(payload ->> 'territorio')), '') AS territorio,
        nullif(btrim(payload ->> 'fecha_inicio'), '') AS inicio_txt,
        nullif(btrim(payload ->> 'fecha_vencimiento'), '') AS vence_txt,
        nullif(btrim(payload ->> 'calificacion'), '') AS nota_txt
    FROM ingesta
), tipos AS (
    SELECT *,
        CASE WHEN id_txt ~ '^[0-9]+$' AND pg_input_is_valid(id_txt, 'bigint')
             THEN id_txt::bigint END AS id_negocio,
        CASE WHEN contenido_txt ~ '^[0-9]+$' AND pg_input_is_valid(contenido_txt, 'bigint')
             THEN contenido_txt::bigint END AS id_contenido,
        CASE WHEN inicio_txt ~ '^\d{4}-\d{2}-\d{2}$' AND pg_input_is_valid(inicio_txt, 'date')
             THEN inicio_txt::date END AS fecha_inicio,
        CASE WHEN vence_txt ~ '^\d{4}-\d{2}-\d{2}$' AND pg_input_is_valid(vence_txt, 'date')
             THEN vence_txt::date END AS fecha_vencimiento,
        CASE WHEN nota_txt ~ '^[+-]?[0-9]+$' AND pg_input_is_valid(nota_txt, 'integer')
             THEN nota_txt::integer END AS calificacion
    FROM campos
), reglas AS (
    SELECT *, CASE
        WHEN id_txt IS NULL OR contenido_txt IS NULL
          OR (fuente IN ('contenidos', 'catalogo') AND (titulo IS NULL OR categoria IS NULL))
          OR (fuente = 'licencias' AND (territorio IS NULL OR inicio_txt IS NULL OR vence_txt IS NULL))
          OR (fuente = 'resenas' AND nota_txt IS NULL) THEN 'CAMPO_OBLIGATORIO'
        WHEN id_negocio IS NULL OR id_contenido IS NULL
          OR (fuente = 'licencias' AND (fecha_inicio IS NULL OR fecha_vencimiento IS NULL))
          OR (fuente = 'resenas' AND calificacion IS NULL) THEN 'FORMATO_INVALIDO'
        WHEN id_negocio <= 0 OR id_contenido <= 0
          OR (fuente = 'licencias' AND fecha_inicio > fecha_vencimiento)
          OR (fuente = 'resenas' AND calificacion NOT BETWEEN 1 AND 5)
          OR (fuente IN ('contenidos', 'catalogo') AND categoria NOT IN
             ('PELICULA','SERIE','CURSO','DOCUMENTAL')) THEN 'FUERA_DE_RANGO'
        END AS motivo_inicial
    FROM tipos
)
SELECT *, CASE
    WHEN motivo_inicial IS NOT NULL THEN motivo_inicial
    WHEN row_number() OVER (
        PARTITION BY fuente, id_negocio, motivo_inicial ORDER BY clave COLLATE "C"
    ) > 1 THEN 'DUPLICADO'
END AS motivo
FROM reglas;

CREATE OR REPLACE PROCEDURE refrescar_curada()
LANGUAGE plpgsql SET search_path = semana1, pg_temp AS $$
BEGIN
    PERFORM pg_advisory_xact_lock(7104);
    DELETE FROM consultas_curada;
    DELETE FROM datos_limpios;
    DELETE FROM rechazados;

    INSERT INTO datos_limpios
    SELECT fuente, clave, id_negocio, id_contenido, titulo, categoria, territorio,
           fecha_inicio, fecha_vencimiento, calificacion
    FROM perfil_ingesta WHERE motivo IS NULL;

    INSERT INTO rechazados
    SELECT fuente, clave, motivo, payload FROM perfil_ingesta WHERE motivo IS NOT NULL;

    WITH sin_referencia AS (
        DELETE FROM datos_limpios d
        WHERE d.fuente IN ('licencias','resenas')
          AND (NOT EXISTS (
                   SELECT 1 FROM datos_limpios c WHERE c.fuente = 'catalogo'
                       AND c.id_negocio = d.id_contenido
               ) OR (d.fuente = 'licencias' AND NOT EXISTS (
                   SELECT 1 FROM datos_limpios o WHERE o.fuente = 'contenidos'
                       AND o.id_negocio = d.id_contenido
               )))
        RETURNING fuente, clave
    )
    INSERT INTO rechazados
    SELECT r.fuente, r.clave, 'CONTENIDO_SIN_REFERENCIA', i.payload
    FROM sin_referencia r JOIN ingesta i USING (fuente, clave);

    WITH notas AS (
        SELECT id_contenido, count(*) AS total, round(avg(calificacion), 2) AS promedio
        FROM datos_limpios WHERE fuente = 'resenas' GROUP BY id_contenido
    )
    INSERT INTO consultas_curada
    SELECT l.clave, l.id_negocio, l.id_contenido, c.titulo, c.categoria,
           l.territorio, l.fecha_inicio, l.fecha_vencimiento, coalesce(n.total, 0), n.promedio
    FROM datos_limpios l
    JOIN datos_limpios c ON c.fuente = 'catalogo' AND c.id_negocio = l.id_contenido
    LEFT JOIN notas n ON n.id_contenido = l.id_contenido
    WHERE l.fuente = 'licencias';
END;
$$;
