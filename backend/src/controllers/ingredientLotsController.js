import { AppError } from "../errors/AppError.js";
import { models } from "../models/index.js";
import { prisma } from "../database/prisma.js";
import { parsePagination } from "../services/resourceService.js";
import { createResourceController } from "./resourceControllerFactory.js";

const resourceController = createResourceController(models.LoteIngrediente);

export function parseIngredientFilter(rawIngredientId) {
	if (rawIngredientId === undefined) return undefined;
	if (typeof rawIngredientId !== "string" || !/^[1-9]\d*$/.test(rawIngredientId)) {
		throw new AppError(400, "El parámetro id_ingrediente debe ser un entero positivo.");
	}
	const ingredientId = Number(rawIngredientId);
	if (!Number.isSafeInteger(ingredientId)) {
		throw new AppError(400, "El parámetro id_ingrediente debe ser un entero positivo.");
	}
	return { id_ingrediente: ingredientId };
}

export function parseLotFilters(query = {}) {
	const where = parseIngredientFilter(query.id_ingrediente) ?? {};
	if (query.id_producto !== undefined) {
		if (typeof query.id_producto !== "string" || !/^[1-9]\d*$/.test(query.id_producto)) {
			throw new AppError(400, "El parámetro id_producto debe ser un entero positivo.");
		}
		const productId = Number(query.id_producto);
		if (!Number.isSafeInteger(productId)) {
			throw new AppError(400, "El parámetro id_producto debe ser un entero positivo.");
		}
		where.ingrediente = { recetas: { some: { id_producto: productId } } };
	}
	return Object.keys(where).length ? where : undefined;
}

export const ingredientLotsController = {
	...resourceController,
	list: async (request, response, next) => {
		try {
			const { page, limit, skip, take } = parsePagination(request.query);
			const where = parseLotFilters(request.query);

			const [records, total] = await Promise.all([
				prisma.loteIngrediente.findMany({
					where,
					skip,
					take,
					orderBy: { id_lote: "asc" },
				}),
				prisma.loteIngrediente.count({ where }),
			]);
			response.json({
				data: records,
				pagination: { page, limit, total, totalPages: Math.ceil(total / limit) },
			});
		} catch (error) {
			next(error);
		}
	},
};