import { AppError } from "../errors/AppError.js";

const units = [
  { value: "mg", label: "mg · miligramos", family: "mass", factor: 0.001 },
  { value: "g", label: "g · gramos", family: "mass", factor: 1 },
  { value: "KG", label: "kg · kilogramos", family: "mass", factor: 1000 },
  { value: "oz", label: "oz · onza de masa", family: "mass", factor: 28.349523125 },
  { value: "lb", label: "lb · libras", family: "mass", factor: 453.59237 },
  { value: "mL", label: "mL · mililitros", family: "volume", factor: 1 },
  { value: "L", label: "L · litros", family: "volume", factor: 1000 },
  { value: "fl oz", label: "fl oz · onza líquida", family: "volume", factor: 29.5735295625 },
  { value: "Unidad", label: "Unidad · conteo", family: "count", factor: 1 },
];

const unitsByValue = new Map(
  units.map((unit) => [unit.value.toLowerCase(), unit]),
);

function getUnit(value) {
  if (typeof value !== "string") return undefined;
  return unitsByValue.get(value.trim().toLowerCase());
}

export const measurementUnitOptions = units.map(({ value, label }) => ({
  value,
  label,
}));

export function isSupportedMeasurementUnit(value) {
  return Boolean(getUnit(value));
}

export function normalizeMeasurementUnit(value) {
  return getUnit(value)?.value;
}

export function areCompatibleMeasurementUnits(first, second) {
  const firstUnit = getUnit(first);
  const secondUnit = getUnit(second);
  return Boolean(firstUnit && secondUnit && firstUnit.family === secondUnit.family);
}

export function convertMeasurementQuantity(quantity, from, to) {
  const sourceUnit = getUnit(from);
  const targetUnit = getUnit(to);
  if (!sourceUnit || !targetUnit) {
    throw new AppError(400, "La unidad de medida no está soportada.");
  }
  if (sourceUnit.family !== targetUnit.family) {
    throw new AppError(400, "No se pueden convertir unidades de familias diferentes.");
  }
  if (!Number.isFinite(quantity) || quantity <= 0) {
    throw new AppError(400, "La cantidad a convertir debe ser mayor que cero.");
  }

  const converted = Math.round(
    ((quantity * sourceUnit.factor) / targetUnit.factor + Number.EPSILON) * 1000,
  ) / 1000;
  if (converted < 0.001 || converted > 9_999_999.999) {
    throw new AppError(400, "La cantidad convertida excede la precisión del inventario.");
  }
  return converted.toFixed(3);
}
