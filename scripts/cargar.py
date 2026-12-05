"""Importa un CSV UTF-8 y aplica un lote atómico usando psql y las variables PG*."""
import argparse
import csv
import io
from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parents[1]
FUENTES = ("contenidos", "licencias", "catalogo", "resenas")


def psql(sql):
    return subprocess.run(
        ["psql", "-X", "-v", "ON_ERROR_STOP=1"],
        input=sql.encode("utf-8"), check=True, cwd=ROOT,
    )


def cargar(fuente, archivo, conteo, marca=None):
    with archivo.open(encoding="utf-8-sig", newline="") as entrada:
        lector = csv.reader(entrada, strict=True)
        if [columna.strip().lower() for columna in next(lector, [])] != ["clave", "payload"]:
            raise ValueError(f"Cabecera inválida en {archivo}: se requiere clave,payload")
        copia = io.StringIO(newline="")
        escritor = csv.writer(copia, lineterminator="\r\n")
        for fila in lector:
            if len(fila) != 2:
                raise ValueError(f"Fila {lector.line_num} sin dos columnas en {archivo}")
            escritor.writerow(fila)

    modo = "full" if marca is None else "incremental"
    sql = (
        "SET client_encoding = 'UTF8';\nBEGIN;\n"
        "\\i sql/02_aterrizaje.sql\n"
        "COPY pg_temp.aterrizaje FROM STDIN WITH (FORMAT CSV);\n"
        + copia.getvalue()
        + "\\.\n"
        + f"SELECT * FROM semana1.aplicar_lote('{fuente}', '{modo}', "
        f"{'NULL' if marca is None else marca}, {conteo});\n"
        "COMMIT;\n"
    )
    psql(sql)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fuente", choices=FUENTES)
    parser.add_argument("archivo", type=Path)
    parser.add_argument("conteo", type=int, help="Filas reportadas por la exportación")
    parser.add_argument("--marca", type=int, help="Marca usada para exportar el delta")
    args = parser.parse_args()
    cargar(args.fuente, args.archivo, args.conteo, args.marca)
