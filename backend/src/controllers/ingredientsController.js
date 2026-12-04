import { AppError } from "../errors/AppError.js";
import { prisma } from "../database/prisma.js";
import { models } from "../models/index.js";
import { createResourceController } from "./resourceControllerFactory.js";
import {
  areCompatibleMeasurementUnits,
  normalizeMeasurementUnit,
} from "../services/measurementUnitService.js";

const resourceController = createResourceController(models.Ingrediente);

async function validateUnitChange(request) {
  const ingredientId = Number(request.params.id);
  if (!Number.isSafeInteger(ingredientId) || ingredientId < 1) return;
  const ingredient = await prisma.ingrediente.findUnique({
    where: { id_ingrediente: ingredientId },
    select: { unidad_medida: true },
  });
  const nextUnit = request.body?.unidad_medida;
  if (
    !ingredient ||
    typeof nextUnit !== "string" ||
    normalizeMeasurementUnit(nextUnit) ===
      normalizeMeasurementUnit(ingredient.unidad_medida)
  ) {
    return;
  }

  const [lotCount, recipeCount, pendingOrderCount, suppliers] = await Promise.all([
    prisma.loteIngrediente.count({ where: { id_ingrediente: ingredientId } }),
    prisma.receta.count({ where: { id_ingrediente: ingredientId } }),
    prisma.solicitudProveedor.count({
      where: { id_ingrediente: ingredientId, estado: "Pendiente" },
    }),
    prisma.proveedor.findMany({
      where: { id_ingrediente: ingredientId },
      select: { unidad_medida: true },
    }),
  ]);
  if (lotCount || recipeCount || pendingOrderCount) {
    throw new AppError(
      409,
      "No se puede cambiar la unidad de un ingrediente que ya tiene lotes, recetas o solicitudes pendientes.",
    );
  }
  if (
    suppliers.some(
      (supplier) =>
        !areCompatibleMeasurementUnits(
          supplier.unidad_medida ?? ingredient.unidad_medida,
          nextUnit,
        ),
    )
  ) {
    throw new AppError(
      409,
      "Actualiza primero la unidad de compra de sus proveedores.",
    );
  }
}

export const ingredientsController = {
  ...resourceController,
  update: async (request, response, next) => {
    try {
      await validateUnitChange(request);
      await resourceController.update(request, response, next);
    } catch (error) {
      next(error);
    }
  },
};