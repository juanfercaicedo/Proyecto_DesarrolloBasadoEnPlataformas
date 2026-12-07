import bcrypt from "bcryptjs";
import { AppError } from "../errors/AppError.js";
import { createResourceRepository } from "../repositories/resourceRepository.js";
import { isSupportedMeasurementUnit } from "./measurementUnitService.js";

const nullableIdFields = new Set([
  "Usuario.id_supervisor",
  "Pago.id_usuario_admin",
  "OrdenSalida.id_usuario_despacha",
]);
const positiveDecimalFields = new Set(["cantidad_inicial", "cantidad_necesaria", "cantidad_por_pedido"]);
const nonNegativeDecimalFields = new Set([
  "precio_venta_actual",
  "stock_minimo",
  "cantidad_inicial",
  "cantidad_disponible",
  "cantidad_necesaria",
  "cantidad_por_pedido",
  "total",
  "precio_unitario_historico",
  "monto",
  "subtotal_facturado",
  "impuestos_facturados",
  "total_facturado",
]);

export function parsePagination(query = {}) {
  const parseValue = (value, fallback, name) => {
    if (value === undefined) return fallback;
    if (typeof value !== "string" || !/^[1-9]\d*$/.test(value)) {
      throw new AppError(400, `El parámetro ${name} debe ser un entero positivo.`);
    }
    return Number(value);
  };
  const page = parseValue(query.page, 1, "page");
  const limit = parseValue(query.limit, 50, "limit");
  const skip = (page - 1) * limit;
  if (!Number.isSafeInteger(page) || !Number.isSafeInteger(limit) || limit > 100 || !Number.isSafeInteger(skip)) {
    throw new AppError(400, "La página debe ser válida y el límite no puede superar 100.");
  }
  return { page, limit, skip, take: limit };
}

function validateValue(modelName, field, value) {
  if (modelName === "Producto" && value !== null) {
    const textLimits = {
      nombre: 120,
      descripcion: 255,
      imagen_url: 500,
      imagen_alt: 180,
      etiqueta: 40,
    };
    if (Object.hasOwn(textLimits, field)) {
      if (typeof value !== "string" || value.length > textLimits[field]) {
        throw new AppError(400, `${field} debe ser texto de hasta ${textLimits[field]} caracteres.`);
      }
      if (field === "nombre" && value.trim().length === 0) {
        throw new AppError(400, "El nombre del producto es obligatorio.");
      }
      if (field === "imagen_url" && value !== "") {
        if (/^\/api\/products\/[1-9]\d*\/image$/.test(value)) return;
        let url;
        try {
          url = new URL(value);
        } catch {
          throw new AppError(400, "La URL de imagen no es válida.");
        }
        if (!new Set(["http:", "https:"]).has(url.protocol)) {
          throw new AppError(400, "La URL de imagen debe usar HTTP o HTTPS.");
        }
      }
    }
    if (field === "clase_etiqueta" && !["", "spicy", "veggie"].includes(value)) {
      throw new AppError(400, "La clase de etiqueta no es válida.");
    }
    if (field === "duracion_etiqueta_dias" && value !== null &&
      (!Number.isSafeInteger(value) || value < 1 || value > 365)) {
      throw new AppError(400, "La duración de la etiqueta debe estar entre 1 y 365 días.");
    }
  }
  if (modelName === "Proveedor" && field === "telefono") {
    const digits = typeof value === "string" ? value.replace(/\D/g, "").length : 0;
    if (
      typeof value !== "string" ||
      !/^\+?[0-9 ()-]{7,20}$/.test(value) ||
      digits < 7 ||
      digits > 15
    ) {
      throw new AppError(400, "El teléfono del proveedor debe tener entre 7 y 15 dígitos.");
    }
    return;
  }
  if (
    (modelName === "Ingrediente" || modelName === "Proveedor") &&
    field === "unidad_medida"
  ) {
    if (!isSupportedMeasurementUnit(value)) {
      throw new AppError(400, "Selecciona una unidad de medida válida.");
    }
    return;
  }
  if (field.startsWith("id_")) {
    if (value === null && nullableIdFields.has(`${modelName}.${field}`)) return;
    if (!Number.isSafeInteger(value) || value < 1) {
      throw new AppError(400, `${field} debe ser un entero positivo.`);
    }
    return;
  }
  if (field === "cantidad") {
    if (!Number.isSafeInteger(value) || value < 1) {
      throw new AppError(400, "La cantidad debe ser un entero positivo.");
    }
    return;
  }
  if (nonNegativeDecimalFields.has(field)) {
    const numericValue = typeof value === "number" || typeof value === "string"
      ? Number(value)
      : Number.NaN;
    if ((typeof value === "string" && value.trim() === "") || !Number.isFinite(numericValue) || numericValue < 0) {
      throw new AppError(400, `${field} debe ser un número mayor o igual a cero.`);
    }
    if (positiveDecimalFields.has(field) && numericValue === 0) {
      throw new AppError(400, `${field} debe ser mayor que cero.`);
    }
  }
}

export function createResourceService({ delegate, idField, fields, name }) {
  const repository = createResourceRepository(delegate, idField);
  const allowedFields = fields.filter((field) => field !== "contrasena_hash");

  async function sanitize(payload, { requirePassword = false } = {}) {
    if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
      throw new AppError(400, "El cuerpo de la solicitud no es válido.");
    }
    const values = Object.fromEntries(allowedFields
      .filter((field) => Object.hasOwn(payload, field))
      .map((field) => {
        validateValue(name, field, payload[field]);
        return [field, payload[field]];
      }));
    if (name === "Producto" && Object.hasOwn(values, "duracion_etiqueta_dias")) {
      const duration = values.duracion_etiqueta_dias;
      values.fecha_etiqueta_fin = duration === null
        ? null
        : new Date(Date.now() + duration * 86_400_000);
    }
    if (name === "Usuario") {
      if (typeof payload.password === "string" && payload.password.length >= 10) {
        values.contrasena_hash = await bcrypt.hash(payload.password, 12);
      } else if (requirePassword || payload.password !== undefined) {
        throw new AppError(400, "La contraseña debe tener al menos 10 caracteres.");
      }
    }
    if (Object.keys(values).length === 0) throw new AppError(400, "No hay campos permitidos para guardar.");
    return values;
  }

  return {
    list: async (query) => {
      const { page, limit, skip, take } = parsePagination(query);
      const [records, total] = await repository.list({ skip, take });
      return { records, pagination: { page, limit, total, totalPages: Math.ceil(total / limit) } };
    },
    get: async (id) => {
      const record = await repository.findById(id);
      if (!record) throw new AppError(404, "No se encontró el registro.");
      return record;
    },
    create: async (payload) => {
      const values = await sanitize(payload, { requirePassword: true });
      if (name === "Usuario") {
        values.rolesUsuario = {
          create: { rol: { connect: { id_rol: values.id_rol } }, es_principal: true },
        };
      }
      return repository.create(values);
    },
    update: async (id, payload) => {
      try {
        const values = await sanitize(payload);
        if (name === "Usuario" && Object.hasOwn(values, "id_rol")) {
          values.rolesUsuario = {
            deleteMany: { es_principal: true },
            upsert: {
              where: {
                id_usuario_id_rol: { id_usuario: Number(id), id_rol: values.id_rol },
              },
              create: {
                rol: { connect: { id_rol: values.id_rol } },
                es_principal: true,
              },
              update: { es_principal: true },
            },
          };
        }
        return await repository.update(id, values);
      } catch (error) {
        if (error.code === "P2025") throw new AppError(404, "No se encontró el registro.");
        throw error;
      }
    },
    remove: async (id) => {
      try {
        await repository.remove(id);
      } catch (error) {
        if (error.code === "P2025") throw new AppError(404, "No se encontró el registro.");
        const databaseError = String(error.meta?.database_error ?? "");
        const isRelationConstraint = error.code === "P2003" ||
          error.code === "P2014" ||
          error.code === "23503" ||
          error.code === "23001" ||
          (error.code === "P2004" && /foreign key|referential integrity|integrity constraint|23001/i.test(databaseError));
        if (isRelationConstraint) {
          const historyMessages = {
            Usuario: "No se puede eliminar este usuario porque tiene órdenes o pedidos asociados; se conserva para mantener ese historial.",
            Proveedor: "No se puede eliminar este proveedor porque tiene solicitudes de compra asociadas; se conserva para mantener ese historial.",
          };
          if (historyMessages[name]) {
            throw new AppError(
              409,
              historyMessages[name],
            );
          }
          throw new AppError(409, "No se puede eliminar este registro porque otros datos dependen de él.");
        }
        throw error;
      }
    },
  };
}