SET search_path = semana1, public;

SELECT fuente, modo, marca_antes, marca_despues, leidas, escritas, eliminadas, destino
FROM bitacora_ingesta ORDER BY lote;

SELECT fuente, count(*) AS origen_ingestado,
       count(*) FILTER (WHERE motivo = 'CAMPO_OBLIGATORIO') AS nulos,
       count(*) FILTER (WHERE motivo = 'FORMATO_INVALIDO') AS formato,
       count(*) FILTER (WHERE motivo = 'FUERA_DE_RANGO') AS fuera_de_rango,
       count(*) FILTER (WHERE motivo = 'DUPLICADO') AS duplicados
FROM perfil_ingesta GROUP BY fuente ORDER BY fuente;

SELECT fuente, motivo, count(*) FROM rechazados GROUP BY fuente, motivo ORDER BY 1, 2;

SELECT c.fuente, c.total AS origen_ingestado,
       (SELECT count(*) FROM datos_limpios l WHERE l.fuente = c.fuente) AS limpias,
       (SELECT count(*) FROM rechazados r WHERE r.fuente = c.fuente) AS rechazadas
FROM control_ingesta c ORDER BY c.fuente;

WITH conteos AS (
    SELECT (SELECT total FROM control_ingesta WHERE fuente = 'licencias') AS origen,
           (SELECT count(*) FROM consultas_curada) AS curadas,
           (SELECT count(*) FROM rechazados WHERE fuente = 'licencias') AS rechazadas
)
SELECT *, origen - curadas - rechazadas AS diferencia FROM conteos;

DO $$
BEGIN
    IF (SELECT count(*) FROM control_ingesta) <> 4 OR EXISTS (
        SELECT FROM control_ingesta c WHERE c.total <>
            (SELECT count(*) FROM ingesta i WHERE i.fuente = c.fuente)
    ) THEN
        RAISE EXCEPTION 'Conciliación entre origen e ingesta incompleta';
    END IF;

    IF EXISTS (
        SELECT FROM ingesta i
        LEFT JOIN datos_limpios l USING (fuente, clave)
        LEFT JOIN rechazados r USING (fuente, clave)
        LEFT JOIN consultas_curada c ON i.fuente = 'licencias' AND c.clave_origen = i.clave
        WHERE (l.clave IS NULL) = (r.clave IS NULL)
           OR (i.fuente = 'licencias' AND (l.clave IS NULL) <> (c.clave_origen IS NULL))
    ) OR EXISTS (
        SELECT fuente, clave FROM datos_limpios
        EXCEPT SELECT fuente, clave FROM ingesta
    ) OR EXISTS (
        SELECT fuente, clave FROM rechazados
        EXCEPT SELECT fuente, clave FROM ingesta
    ) OR EXISTS (
        SELECT clave_origen FROM consultas_curada
        EXCEPT SELECT clave FROM ingesta WHERE fuente = 'licencias'
    ) THEN
        RAISE EXCEPTION 'Error de reconciliación por fila';
    END IF;
END;
$$;
