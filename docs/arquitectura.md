# Arquitectura y plan de trabajo

## Equipo

| Rol | Responsable | Actividad |
| --- | --- | --- |
| Arquitectura | Santiago Roca | Figura 1, contratos de fuentes y consulta de negocio |
| Datos | Luis Andrés Suárez | Exportaciones, ingesta, perfilado y reconciliación |
| Seguridad | Fabricio Domínguez | Reglas de acceso, cifrado, privilegios y alerta de presupuesto |
| Operación | Elvis Martínez | Ejecución, bitácora, evidencias y validación del laboratorio |

Distribución de trabajo para los cuatro integrantes consignados en el Avance 1. Santiago coordina la integración en el repositorio. Tablero [Streamplay - Semana 1](https://github.com/users/SantiagoRoca23/projects/2).

## Figura 1 · Arquitectura híbrida de Streamplay

```mermaid
flowchart LR
    O["Oracle · TABLA_CONTENIDOS y TABLA_LICENCIAS"] -->|Full| CSV["Exportaciones CSV UTF-8"]
    M["MongoDB · catalogo_contenido"] -->|Full| CSV
    R["MongoDB · resenas_usuarios"] -->|Full inicial y delta por _id| CSV
    subgraph RDS["Amazon RDS · PostgreSQL"]
        A["Aterrizaje temporal"] --> I["Ingesta cruda"]
        I --> C["Control y bitácora"]
        I --> L["Datos limpios"]
        I --> X["Rechazados · un motivo por fila"]
        L --> Q["CONSULTAS_CURADA · una fila por licencia"]
    end
    CSV -->|Conexión TLS desde IP autorizada| A
    C -. "Marca para la próxima exportación" .-> R
    Q --> B["Consulta SQL · prioridad de renovación"]
```

## Frecuencia y referencia de cambio

| Fuente | Estrategia | Marca | Decisión |
| --- | --- | --- | --- |
| Oracle `TABLA_CONTENIDOS` | Full diaria | Sin marca incremental | Volumen pequeño y modelo sin última modificación. El snapshot detecta ediciones y bajas. |
| Oracle `TABLA_LICENCIAS` | Full diaria | Sin marca incremental | El vencimiento se actualiza sobre el mismo ID y la fecha de negocio puede cambiar en ambas direcciones. |
| MongoDB `catalogo_contenido` | Full diaria | Sin marca incremental | Metadata mutable y categorías con atributos distintos. |
| MongoDB `resenas_usuarios` | Full inicial y delta diario | Máximo `_id` efectivamente cargado | Reseñas append-only en el laboratorio. Los IDs enteros positivos deben hacerse visibles en orden creciente. |

Las colecciones existentes corresponden a `xxx_catalogo` y `xxx_catalago2` del enunciado. La carga full reemplaza el estado de su fuente por el snapshot mediante inserción, actualización y eliminación. El máximo de una carga inicial vacía de reseñas es cero. La extracción usa el índice de `_id` y el filtro `$gt`. Si se permiten ediciones, bajas o inserciones tardías con IDs inferiores a la marca, se requiere una carga full de resincronización o un mecanismo de captura de cambios. Cada CSV se aplica en una transacción y la marca avanza junto a los datos. La validación de la marca de partida evita aplicar deltas obsoletos. Opera las cargas full con un solo exportador por fuente para conservar el orden de snapshots.

## Reglas de limpieza

El perfilado cuenta nulos, formatos inválidos, valores fuera de rango y duplicados de negocio. Las claves técnicas del sobre CSV identifican filas físicas y deben ser únicas dentro de cada archivo. Un CSV mal formado o con claves técnicas ambiguas se rechaza como lote. El JSON conserva los atributos de origen en ingesta.

Se quitan espacios externos. En categoría se unifica a mayúsculas y se retiran tildes. En territorio se unifica a mayúsculas. Los identificadores numéricos, calificaciones y fechas ISO válidas se convierten a tipos PostgreSQL. Se agrupan las reseñas antes de unirlas a las licencias para mantener el grano.

El primer motivo aplicable es el que queda registrado:

1. `CAMPO_OBLIGATORIO` si falta un identificador requerido, título o categoría en contenidos y catálogo, territorio o fechas en la licencia, o calificación en la reseña.
2. `FORMATO_INVALIDO` si el identificador, fecha ISO o nota entera no se puede interpretar.
3. `FUERA_DE_RANGO` para identificadores no positivos, fechas invertidas, calificaciones fuera de 1 a 5 y categorías ajenas al catálogo del caso.
4. `DUPLICADO` para filas posteriores a la primera clave técnica válida en orden lexicográfico dentro de la misma fuente e identificador de negocio.
5. `CONTENIDO_SIN_REFERENCIA` para licencias sin contenido limpio en Oracle y MongoDB, o reseñas sin contenido limpio en el catálogo MongoDB.

La curada usa las licencias aceptadas y el catálogo limpio. Una reseña rechazada queda fuera del cálculo del promedio. La verificación recorre las mismas claves técnicas de origen y exige una sola salida por fila.
