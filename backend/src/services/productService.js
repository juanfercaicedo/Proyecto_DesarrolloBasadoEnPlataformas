import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { findAvailableProducts } from "../repositories/productRepository.js";

const catalogPath = fileURLToPath(
  new URL("../../../frontend/src/assets/data/hamburguesas.json", import.meta.url),
);
const fallbackImage = "https://images.unsplash.com/photo-1550547660-d9450f859349?auto=format&fit=crop&w=800&q=85";

export function toPublicProduct(product, catalogEntry) {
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
  };
}

export async function listProducts() {
  const [catalog, products] = await Promise.all([
    readFile(catalogPath, "utf8").then(JSON.parse),
    findAvailableProducts(),
  ]);
  const catalogByName = new Map(catalog.map((entry) => [entry.name, entry]));

  return products.flatMap((product) => {
    const entry = catalogByName.get(product.nombre);
    if (!product || !product.recetas.length) return [];
    const canPrepare = product.recetas.every((recipe) => {
      const availableMilli = recipe.ingrediente.lotes.reduce(
        (sum, lot) => sum + Math.round(Number(lot.cantidad_disponible) * 1000),
        0,
      );
      return availableMilli >= Math.round(Number(recipe.cantidad_necesaria) * 1000);
    });
    if (!canPrepare) return [];

    return [toPublicProduct(product, entry)];
  });
}