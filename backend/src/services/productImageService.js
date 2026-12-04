import { prisma } from "../database/prisma.js";
import { AppError } from "../errors/AppError.js";

export const MAX_PRODUCT_IMAGE_SIZE = 5 * 1024 * 1024;
const uploadedImagePath = (productId) => `/api/products/${productId}/image`;

export function detectProductImageMime(image) {
  if (!Buffer.isBuffer(image) || image.length === 0) {
    throw new AppError(400, "Adjunta un archivo de imagen.");
  }
  if (image.length > MAX_PRODUCT_IMAGE_SIZE) {
    throw new AppError(413, "La imagen no puede superar los 5 MB.");
  }
  if (image.length >= 3 && image[0] === 0xff && image[1] === 0xd8 && image[2] === 0xff) {
    return "image/jpeg";
  }
  if (image.length >= 8 && image.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) {
    return "image/png";
  }
  if (
    image.length >= 12 &&
    image.toString("ascii", 0, 4) === "RIFF" &&
    image.toString("ascii", 8, 12) === "WEBP"
  ) {
    return "image/webp";
  }
  throw new AppError(400, "Usa una imagen JPG, PNG o WebP válida.");
}

function parseProductId(id) {
  const productId = Number(id);
  if (!Number.isSafeInteger(productId) || productId < 1) {
    throw new AppError(400, "El identificador del producto no es válido.");
  }
  return productId;
}

export async function saveProductImage(id, image, database = prisma) {
  const productId = parseProductId(id);
  const tipo_mime = detectProductImageMime(image);
  const product = await database.producto.findUnique({
    where: { id_producto: productId },
    select: { id_producto: true },
  });
  if (!product) throw new AppError(404, "No se encontró el producto.");

  const imagen_url = uploadedImagePath(productId);
  await database.$transaction(async (transaction) => {
    await transaction.productoImagen.upsert({
      where: { id_producto: productId },
      create: { id_producto: productId, contenido: image, tipo_mime },
      update: { contenido: image, tipo_mime },
    });
    await transaction.producto.update({
      where: { id_producto: productId },
      data: { imagen_url },
    });
  });

  return { imagen_url };
}

export async function getProductImage(id, database = prisma) {
  const productId = parseProductId(id);
  const image = await database.productoImagen.findUnique({
    where: { id_producto: productId },
    select: { contenido: true, tipo_mime: true },
  });
  if (!image) throw new AppError(404, "El producto no tiene una imagen adjunta.");
  return image;
}
