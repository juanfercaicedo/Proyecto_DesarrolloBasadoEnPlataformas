import { AppError } from "../errors/AppError.js";
import { prisma } from "../database/prisma.js";
import { models } from "../models/index.js";
import { createResourceController } from "./resourceControllerFactory.js";
import { areCompatibleMeasurementUnits } from "../services/measurementUnitService.js";

const resourceController = createResourceController(models.Proveedor);

async function validateUnit(request) {
  const supplierId = Number(request.params.id);
  const existingSupplier = Number.isSafeInteger(supplierId) && supplierId > 0
    ? await prisma.proveedor.findUnique({ where: { id_proveedor: supplierId } })
    : null;
  const ingredientId = request.body?.id_ingrediente ?? existingSupplier?.id_ingrediente;
  const supplierUnit = request.body?.unidad_medida ?? existingSupplier?.unidad_medida;
  if (
    !Number.isSafeInteger(Number(ingredientId)) ||
    Number(ingredientId) < 1 ||
    typeof supplierUnit !== "string"
  ) {
    return;
  }

  const ingredient = await prisma.ingrediente.findUnique({
    where: { id_ingrediente: Number(ingredientId) },
    select: { unidad_medida: true },
  });
  if (
    ingredient &&
    !areCompatibleMeasurementUnits(supplierUnit, ingredient.unidad_medida)
  ) {
    throw new AppError(
      400,
      "La unidad del proveedor debe pertenecer a la misma familia de medida del ingrediente.",
    );
  }
}

function withUnitValidation(handler) {
  return async (request, response, next) => {
    try {
      await validateUnit(request);
      await handler(request, response, next);
    } catch (error) {
      next(error);
    }
  };
}

export const suppliersController = {
  ...resourceController,
  create: withUnitValidation(resourceController.create),
  update: withUnitValidation(resourceController.update),
};
