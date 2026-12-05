# Prueba de Streamplay en Amazon RDS

**5 de diciembre de 2026 · PostgreSQL 18.3**

La demostración de E1 y E2 se ejecutó desde DBeaver con los datos semilla del laboratorio y el mismo flujo de ingesta, limpieza y reconciliación del repositorio. La sesión confirmó TLS mediante `pg_stat_ssl`.

| Fuente | Filas de la carga full inicial | Filas escritas |
| --- | ---: | ---: |
| Contenidos | 4 | 4 |
| Licencias | 3 | 3 |
| Catálogo | 4 | 4 |
| Reseñas | 7 | 7 |

Para probar las reglas de limpieza se agregaron cinco casos defectuosos a un segundo full de licencias. La reconciliación compara las ocho filas de ese segundo full.

| Prueba | Resultado observado |
| --- | --- |
| Delta de reseñas | Marca 7 → 9, 2 filas leídas y 2 escritas. |
| Delta sin cambios | Marca 9 → 9, 0 filas leídas y 0 escritas. |
| Reconciliación de licencias | 8 de origen = 3 curadas + 5 rechazadas. Diferencia 0. |
| Motivo de rechazo | Un motivo por fila, con cinco motivos distintos entre las cinco licencias rechazadas. |

Los resultados quedaron persistidos en el esquema de demostración, `streamplay_s1_demo`. La prueba empleó datos semilla de Oracle y MongoDB.
