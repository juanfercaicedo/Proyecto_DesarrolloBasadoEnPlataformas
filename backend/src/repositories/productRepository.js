import { prisma } from "../database/prisma.js";

export async function findProductCatalogData(database = prisma) {
  const now = new Date();
  const currentDay = new Date(Date.UTC(
    now.getUTCFullYear(),
    now.getUTCMonth(),
    now.getUTCDate(),
  ));
  const [products, ingredientLots] = await Promise.all([
    database.producto.findMany({
      where: { disponible: true },
      select: {
        id_producto: true,
        id_categoria: true,
        nombre: true,
        precio_venta_actual: true,
        descripcion: true,
        imagen_url: true,
        imagen_alt: true,
        etiqueta: true,
        clase_etiqueta: true,
        fecha_etiqueta_fin: true,
        categoria: { select: { nombre_categoria: true } },
        recetas: {
          select: {
            id_ingrediente: true,
            cantidad_necesaria: true,
          },
        },
      },
      orderBy: { id_producto: "asc" },
    }),
    database.loteIngrediente.groupBy({
      by: ["id_ingrediente"],
      where: {
        fecha_vencimiento: { gte: currentDay },
        cantidad_disponible: { gt: 0 },
      },
      _sum: { cantidad_disponible: true },
    }),
  ]);

  const stockByIngredient = new Map(
    ingredientLots.map(({ id_ingrediente, _sum }) => [
      id_ingrediente,
      _sum.cantidad_disponible ?? 0,
    ]),
  );

  return { products, stockByIngredient };
}