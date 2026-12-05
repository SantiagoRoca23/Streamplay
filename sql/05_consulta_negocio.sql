-- Fecha de corte y horizonte inclusivo. Cambiar la fecha para nuevas consultas.
WITH parametros AS (SELECT DATE '2026-12-05' AS corte, 90 AS horizonte_dias)
SELECT id_licencia, titulo, categoria, territorio, fecha_vencimiento,
       fecha_vencimiento - corte AS dias_para_vencer,
       total_resenas, promedio_calificacion
FROM semana1.consultas_curada
CROSS JOIN parametros
WHERE fecha_inicio <= corte
  AND fecha_vencimiento BETWEEN corte AND corte + horizonte_dias
ORDER BY promedio_calificacion DESC NULLS LAST, total_resenas DESC, fecha_vencimiento, id_licencia;
