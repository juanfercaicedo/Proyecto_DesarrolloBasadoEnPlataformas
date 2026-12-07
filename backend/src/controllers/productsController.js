import { models } from "../models/index.js";
import { deleteProduct, listProducts } from "../services/productService.js";
import { getProductImage, saveProductImage } from "../services/productImageService.js";
import { prisma } from "../database/prisma.js";
import { createResourceController } from "./resourceControllerFactory.js";

const resourceController = createResourceController(models.Producto);

export const productsController = {
	...resourceController,
	remove: async (request, response, next) => {
		try {
			await deleteProduct(request.params.id);
			response.status(204).end();
		} catch (error) {
			next(error);
		}
	},
	listPublic: async (_request, response, next) => {
		try {
			const [products, categories] = await Promise.all([
				listProducts(),
				prisma.categoriaProducto.findMany({
					select: { id_categoria: true, nombre_categoria: true },
					orderBy: { id_categoria: "asc" },
				}),
			]);
			response.json({ products, categories });
		} catch (error) {
			next(error);
		}
	},
	getImage: async (request, response, next) => {
		try {
			const image = await getProductImage(request.params.id);
			response
				.set("Cache-Control", "no-cache")
				.set("X-Content-Type-Options", "nosniff")
				.type(image.tipo_mime)
				.send(Buffer.from(image.contenido));
		} catch (error) {
			next(error);
		}
	},
	uploadImage: async (request, response, next) => {
		try {
			const data = await saveProductImage(request.params.id, request.body);
			response.json({ data });
		} catch (error) {
			next(error);
		}
	},
};