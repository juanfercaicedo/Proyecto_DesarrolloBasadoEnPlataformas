import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { AppError } from "../errors/AppError.js";
import { prisma } from "../database/prisma.js";
import { findProductCatalogData } from "../repositories/productRepository.js";

const catalogPath = fileURLToPath(
  new URL("../../../frontend/src/assets/data/hamburguesas.json", import.meta.url),
);
const fallbackImage = "https://images.unsplash.com/photo-1550547660-d9450f859349?auto=format&fit=crop&w=800&q=85";

export function toPublicProduct(
  product,
  catalogEntry,
  stockByIngredient = new Map(),
) {
  const badge = product.etiqueta || catalogEntry?.badge || "Nuevo";
  const badgeHasExpired = product.fecha_etiqueta_fin &&
    new Date(product.fecha_etiqueta_fin).getTime() <= Date.now() && badge === "Nuevo";
  return {
    ...catalogEntry,
    name: product.nombre,
    description: product.descripcion || catalogEntry?.description || "Preparada al momento en Brasa Viva.",
    image: product.imagen_url || catalogEntry?.image || fallbackImage,
    imageAlt: product.imagen_alt || catalogEntry?.imageAlt || `Producto ${product.nombre} de Brasa Viva`,
    badge: badgeHasExpired ? "" : badge,
    badgeClass: product.clase_etiqueta || catalogEntry?.badgeClass || "",
    id: product.id_producto,
    categoryId: product.id_categoria,
    price: Math.round(Number(product.precio_venta_actual) * 100),
    category: product.categoria?.nombre_categoria,
    ...getProductAvailability(product, stockByIngredient),
  };
}

export function getProductAvailability(product, stockByIngredient) {
  if (!product.recetas?.length) {
    return { isOrderable: false, availabilityReason: "recipe" };
  }
  const hasSufficientStock = product.recetas.every((recipe) => {
    const availableMilli = Math.round(
      Number(stockByIngredient.get(recipe.id_ingrediente) ?? 0) * 1000,
    );
    return availableMilli >= Math.round(Number(recipe.cantidad_necesaria) * 1000);
  });
  return hasSufficientStock
    ? { isOrderable: true, availabilityReason: null }
    : { isOrderable: false, availabilityReason: "stock" };
}

export function canPrepareProduct(product, stockByIngredient) {
  return getProductAvailability(product, stockByIngredient).isOrderable;
}

export async function deleteProduct(id, database = prisma) {
  const productId = Number(id);
  if (!Number.isSafeInteger(productId) || productId < 1) {
    throw new AppError(400, "El identificador del producto no es válido.");
  }

  try {
    await database.$transaction(async (transaction) => {
      const product = await transaction.producto.findUnique({
        where: { id_producto: productId },
        select: { id_producto: true, nombre: true },
      });
      if (!product) throw new AppError(404, "No se encontró el producto.");

      await transaction.detallePedido.updateMany({
        where: { id_producto: productId, producto_nombre_historico: null },
        data: { producto_nombre_historico: product.nombre },
      });
      await transaction.detallePedido.updateMany({
        where: { id_producto: productId },
        data: {
          id_producto: null,
        },
      });
      await transaction.receta.deleteMany({
        where: { id_producto: productId },
      });
      await transaction.producto.delete({
        where: { id_producto: productId },
      });
    });
  } catch (error) {
    if (error.code === "P2003") {
      throw new AppError(
        409,
        "No se puede eliminar este producto porque todavía tiene registros relacionados.",
      );
    }
    if (error.code === "P2025") {
      throw new AppError(404, "No se encontró el producto.");
    }
    throw error;
  }
}

export async function listProducts() {
  const [catalog, catalogData] = await Promise.all([
    readFile(catalogPath, "utf8").then(JSON.parse),
    findProductCatalogData(),
  ]);
  const { products, stockByIngredient } = catalogData;
  const catalogByName = new Map(catalog.map((entry) => [entry.name, entry]));

  return products.map((product) => {
    const entry = catalogByName.get(product.nombre);
    return toPublicProduct(product, entry, stockByIngredient);
  });
}