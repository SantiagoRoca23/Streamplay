# Streamplay · Semana 1
**Grupo 7 · Base de Datos III · Universidad Privada del Valle**

Streamplay es una plataforma boliviana de suscripción con películas, series, cursos y documentales. Las licencias están en Oracle y la metadata variable y las reseñas están en MongoDB. La dirección necesita cruzar el vencimiento de los derechos con la valoración del público para priorizar las renovaciones.

**Pregunta de negocio**

¿Qué licencias vigentes vencen dentro de los próximos 90 días y cuáles se priorizan para renovar según la calificación promedio y el volumen de reseñas válidas de cada título y territorio?

Cada fila de `semana1.consultas_curada` representa una licencia Oracle de un contenido y territorio. MongoDB aporta el título, la categoría y las reseñas agrupadas por contenido. La valoración se calcula por título con todas las reseñas válidas disponibles. El territorio corresponde a los derechos de la licencia. Si un título carece de reseñas válidas, su total es cero y su promedio es nulo. [Consulta de negocio](sql/05_consulta_negocio.sql)

## Entregables

| Entrega | Archivos |
| --- | --- |
| E1 · Ingesta full e incremental | [Exportación Oracle](oracle/exportar.sql), [exportación MongoDB](mongo/exportar.js), [control y bitácora](sql/01_ingesta.sql), [cargador CSV](scripts/cargar.py) |
| E2 · Limpieza y tabla curada | [Transformación](sql/03_transformacion.sql), [pruebas y reconciliación](sql/04_verificacion.sql), [consulta de negocio](sql/05_consulta_negocio.sql) |
| Evidencia reproducible | [Datos semilla](datos-semilla/streamplay.json), [demostración](scripts/demo.py), [salida local](evidencias/demo-postgresql.txt), [resultados en RDS](evidencias/demo-rds.md) |
| Arquitectura, equipo y AWS | [Figura 1 y decisiones](docs/arquitectura.md), [verificación RDS](docs/rds.md), [tablero GitHub](https://github.com/users/SantiagoRoca23/projects/2) |

La estructura del repositorio sigue la guía local del Laboratorio 2. La carpeta `plantilla-repositorio` del kit no estaba disponible en los materiales localizados. Los nombres de Oracle y MongoDB se tomaron de los avances del Grupo 7. La semilla reproduce el estado final documentado del CRUD Oracle y los JSON de MongoDB del Avance 3. En la semilla de reseñas se conservaron únicamente los campos necesarios para la práctica.

## Ejecución con las fuentes

Requisitos de destino: PostgreSQL 16 o posterior, cliente `psql` y Python 3. Configure `PGHOST`, `PGPORT`, `PGDATABASE` y `PGUSER`. En RDS configure también `PGSSLMODE=verify-full` y `PGSSLROOTCERT` con el certificado CA de RDS.

Desde la raíz del repositorio:

```powershell
psql -X -v ON_ERROR_STOP=1 -f sql/01_ingesta.sql -f sql/03_transformacion.sql
```

1. Ejecute los dos SELECT de exportación Oracle, con el origen estable mientras hace los conteos. Exporte en UTF-8 a `entrada/contenidos.csv` y `entrada/licencias.csv`.
2. En PowerShell 7, exporte las dos colecciones desde una conexión `mongosh` a la base Streamplay. Use el conteo `origen_exportado` que se muestra en stderr. Aplique un archivo solo cuando la exportación termine con código 0.
3. Cargue cada archivo con su conteo observado. Estos comandos muestran los conteos de la semilla como ejemplo.

```powershell
New-Item -ItemType Directory -Force entrada
$env:STREAMPLAY_FUENTE = 'catalogo'
mongosh '<conexión a la base Streamplay>' --quiet --norc --file mongo/exportar.js |
    Set-Content -Encoding utf8 entrada/catalogo.csv
$env:STREAMPLAY_FUENTE = 'resenas'
Remove-Item Env:STREAMPLAY_MARCA -ErrorAction SilentlyContinue
mongosh '<conexión a la base Streamplay>' --quiet --norc --file mongo/exportar.js |
    Set-Content -Encoding utf8 entrada/resenas.csv

python scripts/cargar.py contenidos entrada/contenidos.csv 4
python scripts/cargar.py licencias entrada/licencias.csv 3
python scripts/cargar.py catalogo entrada/catalogo.csv 4
python scripts/cargar.py resenas entrada/resenas.csv 7
```

Para el delta, consulte `SELECT marca FROM semana1.control_ingesta WHERE fuente = 'resenas'`. Asigne ese valor a `STREAMPLAY_MARCA` y repita la exportación de reseñas a `entrada/resenas_delta.csv`. Ejecute `python scripts/cargar.py resenas entrada/resenas_delta.csv CONTEO --marca MARCA` sustituyendo los dos valores. Repita la exportación con la marca actualizada y el origen sin cambios. El CSV contendrá solo el encabezado. El lote registra cero filas leídas y cero escritas.

Después de aplicar las fuentes:

```powershell
psql -X -v ON_ERROR_STOP=1 -c "CALL semana1.refrescar_curada()"
psql -X -v ON_ERROR_STOP=1 -f sql/04_verificacion.sql -f sql/05_consulta_negocio.sql
```

Los conteos de la bitácora comprueban la transferencia. `04_verificacion.sql` comprueba la partición de las filas ingestadas por su clave. Para el origen de la curada, la ecuación es **filas de TABLA_LICENCIAS en el último full = filas de CONSULTAS_CURADA + licencias rechazadas**. Para las fuentes de apoyo se comprueba **origen ingestado = filas limpias + filas rechazadas**.

## Demostración local

Configure la conexión a una base vacía de práctica y ejecute:

```powershell
python scripts/demo.py --confirmar-base-de-prueba
```

El ejercicio carga las cuatro fuentes, agrega cinco licencias defectuosas de forma deliberada y aplica dos reseñas nuevas. Repite el delta sin cambios y consulta las licencias con fecha de corte 5 de diciembre de 2026. Las aserciones SQL fallan si hay pérdidas, duplicados o diferencias en los resultados de aceptación.
