-- Ejecutar cada SELECT en SQL Developer y exportar UTF-8 CSV con encabezado.
-- Orden de columnas obligatorio: clave, payload. La cabecera puede ir en mayúsculas.
SELECT to_char(c.id_contenido, 'TM9') AS clave,
       json_object('id_contenido' VALUE c.id_contenido, 'titulo' VALUE c.titulo,
                   'tipo_medio' VALUE c.tipo_medio, 'genero' VALUE c.genero,
                   'anio' VALUE c.anio RETURNING VARCHAR2(4000)) AS payload
FROM tabla_contenidos c
ORDER BY c.id_contenido;

SELECT to_char(l.id_licencia, 'TM9') AS clave,
       json_object('id_licencia' VALUE l.id_licencia, 'id_contenido' VALUE c.id_contenido,
                   'titular' VALUE l.titular, 'territorio' VALUE l.territorio,
                   'fecha_inicio' VALUE to_char(l.fecha_inicio, 'YYYY-MM-DD'),
                   'fecha_vencimiento' VALUE to_char(l.fecha_vencimiento, 'YYYY-MM-DD')
                   RETURNING VARCHAR2(4000)) AS payload
FROM tabla_licencias l
LEFT JOIN tabla_contenidos c ON l.contenido_ref = REF(c)
ORDER BY l.id_licencia;

SELECT 'contenidos' AS fuente, count(*) AS origen FROM tabla_contenidos
UNION ALL SELECT 'licencias', count(*) FROM tabla_licencias;
