"""Ejecuta E1 y E2 en una base de laboratorio dedicada mediante las variables PG*."""
import argparse
import csv
import json
from pathlib import Path
from tempfile import TemporaryDirectory

from cargar import ROOT, cargar, psql


def probar(carpeta):
    semilla = json.loads((ROOT / "datos-semilla" / "streamplay.json").read_text(encoding="utf-8"))

    def cargar_filas(fuente, filas, marca=None):
        ruta = Path(carpeta) / f"{fuente}.csv"
        with ruta.open("w", encoding="utf-8", newline="") as salida:
            escritor = csv.writer(salida)
            escritor.writerow(["clave", "payload"])
            escritor.writerows((clave, json.dumps(datos, ensure_ascii=False)) for clave, datos in filas)
        cargar(fuente, ruta, len(filas), marca)

    psql("""
\\i sql/01_ingesta.sql
\\i sql/03_transformacion.sql
DO $$ BEGIN
    IF EXISTS (SELECT FROM semana1.control_ingesta) THEN
        RAISE EXCEPTION 'Usar una base dedicada vacía para la demostración';
    END IF;
END $$;
""")
    for fuente, filas in semilla.items():
        cargar_filas(fuente, filas)

    # Diagnóstico deliberado del laboratorio, sobre una copia de las filas documentadas.
    licencias = semilla["licencias"]
    base = licencias[0][1]
    cargar_filas("licencias", licencias + [
        ["9001", dict(base, id_licencia=9001, territorio=" ")],
        ["9002", dict(base, id_licencia=9002, fecha_inicio="2026-02-30")],
        ["9003", dict(base, id_licencia=9003, fecha_vencimiento="2025-01-01")],
        ["9004", dict(base)],
        ["9005", dict(base, id_licencia=9005, id_contenido=9999)],
    ])

    marca = max(int(clave) for clave, _ in semilla["resenas"])
    cambios = [
        [str(marca + 1), {"id_resena": marca + 1, "id_contenido": 1, "calificacion": 5}],
        [str(marca + 2), {"id_resena": marca + 2, "id_contenido": 3, "calificacion": 8}],
    ]
    cargar_filas("resenas", [(k, d) for k, d in cambios if int(k) > marca], marca)
    nueva_marca = max(int(k) for k, _ in cambios)
    cargar_filas("resenas", [(k, d) for k, d in cambios if int(k) > nueva_marca], nueva_marca)
    psql("""
CALL semana1.refrescar_curada();
\\i sql/04_verificacion.sql
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM semana1.bitacora_ingesta WHERE fuente = 'resenas' AND modo = 'incremental'
          AND leidas = 2 AND escritas = 2 AND marca_despues = marca_antes + 2
    ) OR NOT EXISTS (
        SELECT FROM semana1.bitacora_ingesta WHERE fuente = 'resenas' AND modo = 'incremental'
          AND marca_antes = marca_despues AND leidas = 0 AND escritas = 0 AND eliminadas = 0
    ) OR (SELECT count(*) FROM semana1.consultas_curada) <> 3
      OR (SELECT count(DISTINCT motivo) FROM semana1.rechazados WHERE fuente = 'licencias') <> 5
    THEN
        RAISE EXCEPTION 'Falló la prueba de aceptación';
    END IF;
END;
$$;
\\i sql/05_consulta_negocio.sql
""")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--confirmar-base-de-prueba", action="store_true", required=True)
    parser.parse_args()
    with TemporaryDirectory() as carpeta:
        probar(carpeta)
