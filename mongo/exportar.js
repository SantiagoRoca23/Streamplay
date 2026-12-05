/* mongosh [conexión] --quiet --norc --file mongo/exportar.js
 * STREAMPLAY_FUENTE=catalogo|resenas. STREAMPLAY_MARCA define el delta de reseñas.
 * Ejecutar desde la base Streamplay en la conexión. El conteo se escribe en stderr.
 */
const fuente = process.env.STREAMPLAY_FUENTE;
const marca = process.env.STREAMPLAY_MARCA;
const colecciones = {catalogo: "catalogo_contenido", resenas: "resenas_usuarios"};
if (!Object.hasOwn(colecciones, fuente) || (marca !== undefined &&
    (fuente !== "resenas" || !/^(0|[1-9][0-9]*)$/.test(marca)))) {
    throw new Error("Fuente o marca inválida");
}
const coleccion = db.getCollection(colecciones[fuente]);
const filtro = marca === undefined ? {} : {_id: {$gt: NumberLong(marca)}};
const cursor = coleccion.find(filtro).sort({_id: 1});
const csv = valor => '"' + String(valor).replaceAll('"', '""') + '"';
let leidas = 0;
print("clave,payload");
for (const documento of cursor) {
    const clave = String(documento._id);
    if (fuente === "resenas" && !/^[1-9][0-9]*$/.test(clave)) {
        throw new Error("El _id de las reseñas debe ser numérico, entero y positivo");
    }
    print([csv(clave), csv(EJSON.stringify(documento, {relaxed: true}))].join(","));
    leidas++;
}
console.error("origen_exportado=" + leidas);
