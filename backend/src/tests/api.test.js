import assert from "node:assert/strict";
import { once } from "node:events";
import { createServer } from "node:http";
import { after, test } from "node:test";

const [{ createApp }, { models, prisma, Prisma }] = await Promise.all([
  import("../app.js"),
  import("../models/index.js"),
]);
const { toCustomerOrderItem } = await import("../controllers/customerController.js");
const [
  { createResourceService },
  { parseIngredientFilter, parseLotFilters },
  { calculateCurrentStock, listLowStockIngredients },
  { consumeIngredientStock, createOrder },
  { canPrepareProduct, deleteProduct, getProductAvailability, toPublicProduct },
  { findProductCatalogData },
  { detectProductImageMime, getProductImage, saveProductImage, MAX_PRODUCT_IMAGE_SIZE },
  { AppError },
  { errorHandler },
  { createAdminSession, verifyAdminSession },
  { createCustomerSession, verifyCustomerSession },
  { areCompatibleMeasurementUnits, convertMeasurementQuantity },
  { convertSupplierOrderQuantity },
] = await Promise.all([
  import("../services/resourceService.js"),
  import("../controllers/ingredientLotsController.js"),
  import("../controllers/inventoryController.js"),
  import("../services/orderService.js"),
  import("../services/productService.js"),
  import("../repositories/productRepository.js"),
  import("../services/productImageService.js"),
  import("../errors/AppError.js"),
  import("../middlewares/errorHandler.js"),
  import("../services/adminSessionService.js"),
  import("../services/customerSessionService.js"),
  import("../services/measurementUnitService.js"),
  import("../controllers/supplierOrdersController.js"),
]);
const server = createServer(createApp());
server.listen(0, "127.0.0.1");
await once(server, "listening");
const baseUrl = `http://127.0.0.1:${server.address().port}`;

after(async () => {
  await new Promise((resolve, reject) => {
    server.close((error) => (error ? reject(error) : resolve()));
  });
  await prisma.$disconnect();
});

test("agrega el inventario vigente al consultar el catálogo", async () => {
  let productQuery;
  let stockQuery;
  const products = [{ id_producto: 1, recetas: [] }];
  const database = {
    producto: {
      findMany: async (query) => {
        productQuery = query;
        return products;
      },
    },
    loteIngrediente: {
      groupBy: async (query) => {
        stockQuery = query;
        return [{ id_ingrediente: 8, _sum: { cantidad_disponible: "3.000" } }];
      },
    },
  };

  const result = await findProductCatalogData(database);

  assert.deepEqual(result.products, products);
  assert.equal(result.stockByIngredient.get(8), "3.000");
  assert.deepEqual(productQuery.where, { disponible: true });
  assert.deepEqual(productQuery.select.recetas.select, {
    id_ingrediente: true,
    cantidad_necesaria: true,
  });
  assert.deepEqual(stockQuery.by, ["id_ingrediente"]);
  assert.deepEqual(stockQuery.where.cantidad_disponible, { gt: 0 });
  assert.equal(stockQuery.where.fecha_vencimiento.gte.getUTCHours(), 0);
});

test("determina la disponibilidad con cantidades agregadas y sin recetas no vendibles", () => {
  const product = {
    recetas: [
      { id_ingrediente: 1, cantidad_necesaria: "1.250" },
      { id_ingrediente: 2, cantidad_necesaria: "0.500" },
    ],
  };

  assert.equal(
    canPrepareProduct(product, new Map([[1, "2.000"], [2, "0.500"]])),
    true,
  );
  assert.equal(
    canPrepareProduct(product, new Map([[1, "2.000"], [2, "0.499"]])),
    false,
  );
  assert.equal(canPrepareProduct({ recetas: [] }, new Map()), false);
});

test("elimina el producto y conserva su nombre en el historial de pedidos", async () => {
  const operations = [];
  const database = {
    $transaction: async (run) => run({
      producto: {
        findUnique: async () => ({ id_producto: 12, nombre: "La Brasa" }),
        delete: async ({ where }) => operations.push(["product", where.id_producto]),
      },
      detallePedido: {
        updateMany: async (args) => operations.push(["details", args]),
      },
      receta: {
        deleteMany: async ({ where }) => operations.push(["recipes", where.id_producto]),
      },
    }),
  };

  await deleteProduct(12, database);

  assert.deepEqual(operations, [
    ["details", {
      where: { id_producto: 12, producto_nombre_historico: null },
      data: { producto_nombre_historico: "La Brasa" },
    }],
    ["details", {
      where: { id_producto: 12 },
      data: { id_producto: null },
    }],
    ["recipes", 12],
    ["product", 12],
  ]);
});

test("rechaza identificadores inválidos al eliminar productos", async () => {
  await assert.rejects(deleteProduct("0"), {
    statusCode: 400,
    message: /identificador del producto/,
  });
});

test("marca los productos eliminados en el historial sin perder el total", () => {
  assert.deepEqual(toCustomerOrderItem({
    id_producto: null,
    producto: null,
    producto_nombre_historico: "La Brasa",
    cantidad: 2,
    precio_unitario_historico: "12.50",
  }), {
    name: "La Brasa (este producto fue eliminado por el administrador)",
    quantity: 2,
    unitPrice: 12.5,
  });
});

test("expone el estado de salud sin requerir una base de datos", async () => {
  const response = await fetch(`${baseUrl}/api/health`);
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(body.status, "ok");
});

test("permite el origen de GitHub Pages y responde solicitudes CORS", async () => {
  const response = await fetch(`${baseUrl}/api/health`, {
    method: "OPTIONS",
    headers: {
      Origin: "https://juanfercaicedo.github.io",
      "Access-Control-Request-Method": "POST",
    },
  });

  assert.equal(response.status, 204);
  assert.equal(
    response.headers.get("access-control-allow-origin"),
    "https://juanfercaicedo.github.io",
  );
  assert.match(response.headers.get("access-control-allow-methods"), /POST/);
  assert.match(response.headers.get("access-control-allow-headers"), /Authorization/);
});

test("rechaza orígenes web que no estén configurados", async () => {
  const response = await fetch(`${baseUrl}/api/health`, {
    headers: { Origin: "https://sitio-no-autorizado.example" },
  });
  const body = await response.json();

  assert.equal(response.status, 403);
  assert.match(body.error, /origen no está autorizado/);
});

test("registra las entidades administrativas y las relaciones Prisma del pedido", () => {
  assert.equal(Object.keys(models).length, 18);
  assert.equal(Prisma.dmmf.datamodel.models.length, 22);
  assert.equal(models.UsuarioRol.fields.join(","), "id_usuario,id_rol");
  const pedido = Prisma.dmmf.datamodel.models.find((model) => model.name === "Pedido");
  const relations = pedido.fields.filter((field) => field.kind === "object").map((field) => field.name);
  assert.deepEqual(relations, ["cliente", "cuentaCliente", "tipo", "estado", "detalles", "pago", "factura", "ordenSalida"]);
  const detail = Prisma.dmmf.datamodel.models.find((model) => model.name === "DetallePedido");
  assert.equal(detail.fields.find((field) => field.name === "id_producto").isRequired, false);
  assert.equal(detail.fields.find((field) => field.name === "producto").isRequired, false);
  assert.equal(models.Usuario.fields.includes("contrasena_hash"), true);
});

test("protege recursos administrativos si falta la clave", async () => {
  delete process.env.ADMIN_API_KEY;
  const response = await fetch(`${baseUrl}/api/ingredients`);
  const body = await response.json();

  assert.equal(response.status, 503);
  assert.match(body.error, /ADMIN_API_KEY/);
});

test("limita y valida las cargas de imágenes administrativas", async () => {
  const previousKey = process.env.ADMIN_API_KEY;
  process.env.ADMIN_API_KEY = "test-image-upload-key";
  try {
    const invalidImage = await fetch(`${baseUrl}/api/products/manage/1/image`, {
      method: "POST",
      headers: {
        "Content-Type": "image/png",
        "x-admin-key": process.env.ADMIN_API_KEY,
      },
      body: Buffer.from("not an image"),
    });
    assert.equal(invalidImage.status, 400);
    assert.match((await invalidImage.json()).error, /JPG, PNG o WebP/);

    const oversizedImage = await fetch(`${baseUrl}/api/products/manage/1/image`, {
      method: "POST",
      headers: {
        "Content-Type": "image/png",
        "x-admin-key": process.env.ADMIN_API_KEY,
      },
      body: Buffer.alloc(MAX_PRODUCT_IMAGE_SIZE + 1),
    });
    assert.equal(oversizedImage.status, 413);
    assert.match((await oversizedImage.json()).error, /5 MB/);
  } finally {
    if (previousKey === undefined) delete process.env.ADMIN_API_KEY;
    else process.env.ADMIN_API_KEY = previousKey;
  }
});

test("acepta sesiones individuales firmadas para consultar la sesión administrativa", async () => {
  process.env.ADMIN_API_KEY = "test-admin-session-secret";
  const { token } = createAdminSession({
    id_usuario: 7,
    nombres: "Ana",
    apellidos: "Pérez",
    correo: "ana@example.com",
  });
  const response = await fetch(`${baseUrl}/api/admin/session`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(body.user.sub, 7);
  assert.equal(body.user.email, "ana@example.com");
  delete process.env.ADMIN_API_KEY;
});

test("rechaza sesiones administrativas vencidas o alteradas", () => {
  const { token } = createAdminSession({
    id_usuario: 7,
    nombres: "Ana",
    apellidos: "Pérez",
    correo: "ana@example.com",
  }, "test-admin-session-secret", 1_000);

  assert.equal(token.split(".").length, 3);
  assert.deepEqual(
    JSON.parse(Buffer.from(token.split(".")[0], "base64url").toString("utf8")),
    { alg: "HS256", typ: "JWT" },
  );
  assert.equal(verifyAdminSession(token, "test-admin-session-secret", 1_000 + 8 * 60 * 60 * 1000), null);
  assert.equal(verifyAdminSession(`${token}x`, "test-admin-session-secret", 2_000), null);
});

test("firma y valida sesiones temporales de clientes", () => {
  const account = {
    id_cuenta_cliente: 7,
    nombres: "Ana",
    apellidos: "Pérez",
    correo: "ana@example.com",
    telefono: "123456789",
  };
  const { token } = createCustomerSession(account, "test-customer-session-secret", 1_000);

  assert.equal(token.split(".").length, 3);
  assert.equal(
    verifyCustomerSession(token, "test-customer-session-secret", 1_001).email,
    "ana@example.com",
  );
  assert.equal(
    verifyCustomerSession(token, "test-customer-session-secret", 1_000 + 7 * 24 * 60 * 60 * 1000),
    null,
  );
  assert.equal(verifyCustomerSession(`${token}x`, "test-customer-session-secret", 2_000), null);
});

test("rechaza el registro de clientes con contraseñas débiles antes de acceder a la base", async () => {
  const response = await fetch(`${baseUrl}/api/customer/register`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      name: "Ana",
      surname: "Pérez",
      email: "ana@example.com",
      phone: "123456789",
      password: "corta",
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /entre 12 y 72 bytes/);
});

test("requiere configurar el secreto antes de habilitar el login de clientes", async () => {
  delete process.env.CUSTOMER_SESSION_SECRET;
  const response = await fetch(`${baseUrl}/api/customer/session`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email: "ana@example.com", password: "una-clave-valida" }),
  });
  const body = await response.json();

  assert.equal(response.status, 503);
  assert.match(body.error, /CUSTOMER_SESSION_SECRET/);
});

test("protege el historial de pedidos y rechaza sesiones de cliente inválidas", async () => {
  process.env.CUSTOMER_SESSION_SECRET = "test-customer-session-secret";
  const response = await fetch(`${baseUrl}/api/customer/orders`, {
    headers: { Authorization: "Bearer token-invalido" },
  });
  const body = await response.json();

  assert.equal(response.status, 401);
  assert.match(body.error, /Inicia sesión/);
  delete process.env.CUSTOMER_SESSION_SECRET;
});

test("rechaza un identificador de dirección guardada inválido antes de guardar el pedido", async () => {
  await assert.rejects(
    createOrder(
      {
        mode: "Delivery",
        addressId: 0,
        items: [{ name: "La Brasa", quantity: 1, extra: 0 }],
      },
      { sub: 7, role: "Cliente" },
    ),
    (error) => error.statusCode === 400 && /identificador de dirección/.test(error.message),
  );
});

test("requiere una sesión individual para crear solicitudes a proveedores", async () => {
  process.env.ADMIN_API_KEY = "test-admin-session-secret";
  const headers = { "Content-Type": "application/json" };
  const body = JSON.stringify({ id_proveedor: 1, cantidad: 2 });
  const apiKeyResponse = await fetch(`${baseUrl}/api/supplier-orders`, {
    method: "POST",
    headers: { ...headers, "x-admin-key": process.env.ADMIN_API_KEY },
    body,
  });
  assert.equal(apiKeyResponse.status, 401);

  const { token } = createAdminSession({
    id_usuario: 7,
    nombres: "Ana",
    apellidos: "Pérez",
    correo: "ana@example.com",
  });
  const invalidRequestResponse = await fetch(`${baseUrl}/api/supplier-orders`, {
    method: "POST",
    headers: { ...headers, Authorization: `Bearer ${token}` },
    body: JSON.stringify({ id_proveedor: 0, cantidad: 0.5 }),
  });
  const invalidRequest = await invalidRequestResponse.json();
  assert.equal(invalidRequestResponse.status, 400);
  assert.match(invalidRequest.error, /id_proveedor debe ser un entero positivo/);
  delete process.env.ADMIN_API_KEY;
});

test("rechaza el alta de usuarios sin contraseña", async () => {
  process.env.ADMIN_API_KEY = "test-admin-key";
  const response = await fetch(`${baseUrl}/api/users`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-admin-key": process.env.ADMIN_API_KEY,
    },
    body: JSON.stringify({
      id_rol: 1,
      nombres: "Ana",
      apellidos: "Pérez",
      correo: "ana@example.com",
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /contraseña debe tener al menos 10 caracteres/);
  delete process.env.ADMIN_API_KEY;
});

test("asigna el rol principal a USUARIO_ROL al crear un usuario", async () => {
  const service = createResourceService({
    delegate: { create: async ({ data }) => data },
    idField: "id_usuario",
    fields: ["id_rol", "nombres", "apellidos", "correo", "telefono", "contrasena_hash"],
    name: "Usuario",
  });

  const created = await service.create({
    id_rol: 3,
    nombres: "Ana",
    apellidos: "Pérez",
    correo: "ana@example.com",
    password: "una-clave-segura",
  });

  assert.deepEqual(created.rolesUsuario, {
    create: {
      rol: { connect: { id_rol: 3 } },
      es_principal: true,
    },
  });
  assert.notEqual(created.contrasena_hash, "una-clave-segura");
});

test("al cambiar el rol principal conserva las asignaciones secundarias", async () => {
  const service = createResourceService({
    delegate: { update: async ({ data }) => data },
    idField: "id_usuario",
    fields: ["id_rol"],
    name: "Usuario",
  });

  const updated = await service.update(7, { id_rol: 4 });

  assert.deepEqual(updated.rolesUsuario, {
    deleteMany: { es_principal: true },
    upsert: {
      where: { id_usuario_id_rol: { id_usuario: 7, id_rol: 4 } },
      create: { rol: { connect: { id_rol: 4 } }, es_principal: true },
      update: { es_principal: true },
    },
  });
});

test("exige dirección para delivery antes de conectar a la base de datos", async () => {
  const response = await fetch(`${baseUrl}/api/orders`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      customer: { name: "Ana Pérez", phone: "123456789", email: "ana@example.com" },
      mode: "Delivery",
      items: [{ name: "La Brasa", quantity: 1, extra: 0 }],
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /dirección es obligatoria/);
});

test("rechaza direcciones que exceden el tamaño que se puede guardar", async () => {
  const response = await fetch(`${baseUrl}/api/orders`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      customer: { name: "Ana Pérez", phone: "123456789", email: "ana@example.com" },
      mode: "Delivery",
      address: "C".repeat(256),
      items: [{ name: "La Brasa", quantity: 1, extra: 0 }],
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /entre 5 y 255 caracteres/);
});

test("rechaza pedidos que superan el máximo de 99 unidades por producto", async () => {
  const response = await fetch(`${baseUrl}/api/orders`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      customer: { name: "Ana Pérez", phone: "123456789", email: "ana@example.com" },
      mode: "Para llevar",
      items: [{ name: "La Brasa", quantity: 100, extra: 0 }],
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /productos del pedido no es válido/);
});

test("rechaza cantidades negativas en recursos administrativos", async () => {
  process.env.ADMIN_API_KEY = "test-admin-key";
  const response = await fetch(`${baseUrl}/api/ingredients`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-admin-key": process.env.ADMIN_API_KEY,
    },
    body: JSON.stringify({
      nombre: "Harina",
      unidad_medida: "KG",
      stock_minimo: -1,
    }),
  });
  const body = await response.json();

  assert.equal(response.status, 400);
  assert.match(body.error, /stock_minimo debe ser un número/);
  delete process.env.ADMIN_API_KEY;
});

test("pagina recursos y limita el tamaño de página", async () => {
  const service = createResourceService({
    delegate: {
      findMany: async (options) => [options],
      count: async () => 205,
    },
    idField: "id_ingrediente",
    fields: ["nombre"],
    name: "Ingrediente",
  });

  const result = await service.list({ page: "3", limit: "25" });
  assert.deepEqual(result.records, [{ skip: 50, take: 25, orderBy: { id_ingrediente: "asc" } }]);
  assert.deepEqual(result.pagination, { page: 3, limit: 25, total: 205, totalPages: 9 });
  await assert.rejects(service.list({ limit: "101" }), { statusCode: 400 });
  await assert.rejects(
    createResourceService({
      delegate: {},
      idField: "id_producto",
      fields: ["id_usuario_admin"],
      name: "Producto",
    }).create({ id_usuario_admin: null }),
    { statusCode: 400 },
  );
});

test("valida teléfono y cantidad habitual de proveedores", async () => {
  const supplierService = createResourceService({
    delegate: { create: async ({ data }) => data },
    idField: "id_proveedor",
    fields: ["nombre", "telefono", "id_ingrediente", "unidad_medida", "cantidad_por_pedido"],
    name: "Proveedor",
  });
  const supplier = {
    nombre: "Proveedor central",
    telefono: "+57 300 123 4567",
    id_ingrediente: 1,
    unidad_medida: "KG",
    cantidad_por_pedido: "2.500",
  };

  await assert.rejects(
    supplierService.create({ ...supplier, telefono: "123" }),
    { statusCode: 400 },
  );
  await assert.rejects(
    supplierService.create({ ...supplier, telefono: "abc 123 4567" }),
    { statusCode: 400 },
  );
  await assert.rejects(
    supplierService.create({ ...supplier, telefono: "1234567+8" }),
    { statusCode: 400 },
  );
  await assert.rejects(
    supplierService.create({ ...supplier, unidad_medida: "galón" }),
    { statusCode: 400 },
  );
  assert.deepEqual(await supplierService.create(supplier), supplier);
});

test("convierte unidades de la misma familia y rechaza unidades incompatibles", () => {
  assert.equal(convertMeasurementQuantity(1, "oz", "g"), "28.350");
  assert.equal(convertMeasurementQuantity(2.5, "L", "mL"), "2500.000");
  assert.equal(convertMeasurementQuantity(3, "Unidad", "unidad"), "3.000");
  assert.equal(areCompatibleMeasurementUnits("KG", "g"), true);
  assert.equal(areCompatibleMeasurementUnits("g", "mL"), false);
  assert.throws(
    () => convertMeasurementQuantity(1, "oz", "fl oz"),
    { statusCode: 400 },
  );
});

test("registra una recepción en la unidad del ingrediente usando la unidad guardada en la solicitud", () => {
  const receipt = convertSupplierOrderQuantity({
    cantidad: "2.000",
    unidad_medida: "oz",
    proveedor: { unidad_medida: "lb" },
    ingrediente: { unidad_medida: "g" },
  });

  assert.deepEqual(receipt, {
    receivedUnit: "oz",
    inventoryUnit: "g",
    inventoryQuantity: "56.699",
  });
});

test("no incluye en el stock utilizable los lotes vencidos", () => {
  const today = new Date("2026-11-23T12:00:00.000Z");
  const stock = calculateCurrentStock([
    { fecha_vencimiento: new Date("2026-11-22T00:00:00.000Z"), cantidad_disponible: "20.000" },
    { fecha_vencimiento: new Date("2026-11-23T00:00:00.000Z"), cantidad_disponible: "3.500" },
    { fecha_vencimiento: new Date("2026-11-30T00:00:00.000Z"), cantidad_disponible: "2.000" },
  ], today);

  assert.equal(stock, 5.5);
});

test("filtra las solicitudes pendientes al consultar ingredientes por reponer", async () => {
  let ingredientQuery;
  const database = {
    ingrediente: {
      findMany: async (query) => {
        ingredientQuery = query;
        return [{
          id_ingrediente: 8,
          nombre: "Queso",
          unidad_medida: "KG",
          stock_minimo: "5.000",
          lotes: [{
            cantidad_disponible: "2.000",
            fecha_vencimiento: new Date("2026-12-10T00:00:00.000Z"),
          }],
        }];
      },
    },
  };

  const result = await listLowStockIngredients(
    database,
    new Date("2026-12-07T12:00:00.000Z"),
  );

  assert.deepEqual(ingredientQuery.where, {
    solicitudesProveedor: { none: { estado: "Pendiente" } },
  });
  assert.equal(result[0].stock_actual, 2);
});

test("consume primero los lotes más antiguos y conserva la precisión de milésimas", async () => {
  const balances = new Map([[1, 1], [2, 2]]);
  const transaction = {
    loteIngrediente: {
      findMany: async ({ where, orderBy }) => {
        assert.deepEqual(orderBy, [{ fecha_vencimiento: "asc" }, { id_lote: "asc" }]);
        assert.equal(where.fecha_vencimiento.gte.toISOString(), "2026-11-23T00:00:00.000Z");
        return [...balances].map(([id_lote, amount]) => ({
          id_lote,
          cantidad_disponible: amount.toFixed(3),
        }));
      },
      updateMany: async ({ where, data }) => {
        const required = data.cantidad_disponible.decrement;
        const available = balances.get(where.id_lote);
        if (available < required) return { count: 0 };
        balances.set(where.id_lote, available - required);
        return { count: 1 };
      },
    },
  };

  await consumeIngredientStock(transaction, [
    { id_ingrediente: 1, name: "Carne", quantityMilli: 2500 },
  ], new Date("2026-11-23T12:00:00.000Z"));

  assert.equal(balances.get(1), 0);
  assert.equal(balances.get(2), 0.5);
});

test("devuelve el detalle del ingrediente cuando el pedido queda sin stock", () => {
  let statusCode;
  let responseBody;
  errorHandler(
    new AppError(409, "Inventario insuficiente para Carne."),
    {},
    {
      status(code) {
        statusCode = code;
        return this;
      },
      json(body) {
        responseBody = body;
      },
    },
    () => {},
  );

  assert.equal(statusCode, 409);
  assert.equal(responseBody.error, "Inventario insuficiente para Carne.");
});

test("rechaza el pedido si no hay suficiente inventario", async () => {
  const transaction = {
    loteIngrediente: {
      findMany: async () => [{ id_lote: 1, cantidad_disponible: "0.500" }],
      updateMany: async () => ({ count: 0 }),
    },
  };

  await assert.rejects(
    consumeIngredientStock(transaction, [
      { id_ingrediente: 1, name: "Carne", quantityMilli: 1000 },
    ]),
    { statusCode: 409, message: "Inventario insuficiente para Carne." },
  );
});

test("permite crear productos con contenido para el catálogo público", async () => {
  const productService = createResourceService({
    delegate: { create: async ({ data }) => data },
    idField: "id_producto",
    fields: [
      "id_categoria",
      "id_usuario_admin",
      "nombre",
      "precio_venta_actual",
      "disponible",
      "descripcion",
      "imagen_url",
      "imagen_alt",
      "etiqueta",
      "clase_etiqueta",
      "duracion_etiqueta_dias",
      "fecha_etiqueta_fin",
    ],
    name: "Producto",
  });
  const payload = {
    id_categoria: 1,
    id_usuario_admin: 4,
    nombre: "La Nueva",
    precio_venta_actual: "14.50",
    disponible: true,
    descripcion: "Carne a la parrilla y salsa de la casa.",
    imagen_url: "https://example.com/la-nueva.jpg",
    imagen_alt: "Hamburguesa La Nueva",
    etiqueta: "Nuevo",
    clase_etiqueta: "",
    duracion_etiqueta_dias: 7,
  };

  const createdProduct = await productService.create(payload);
  assert.equal(createdProduct.duracion_etiqueta_dias, payload.duracion_etiqueta_dias);
  assert.ok(createdProduct.fecha_etiqueta_fin instanceof Date);
  await assert.rejects(
    productService.create({ ...payload, imagen_url: "javascript:alert(1)" }),
    { statusCode: 400 },
  );
  assert.equal(
    (await productService.create({ ...payload, imagen_url: "/api/products/12/image" })).imagen_url,
    "/api/products/12/image",
  );
  await assert.rejects(
    productService.create({ ...payload, clase_etiqueta: "unknown" }),
    { statusCode: 400 },
  );
  await assert.rejects(
    productService.create({ ...payload, duracion_etiqueta_dias: 0 }),
    { statusCode: 400 },
  );
});

test("valida formatos y tamaño de imágenes de producto", () => {
  assert.equal(
    detectProductImageMime(Buffer.from([0xff, 0xd8, 0xff, 0x00])),
    "image/jpeg",
  );
  assert.equal(
    detectProductImageMime(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])),
    "image/png",
  );
  assert.equal(
    detectProductImageMime(Buffer.from("RIFF0000WEBP")),
    "image/webp",
  );
  assert.throws(() => detectProductImageMime(Buffer.from("not-an-image")), { statusCode: 400 });
  assert.throws(
    () => detectProductImageMime(Buffer.alloc(MAX_PRODUCT_IMAGE_SIZE + 1)),
    { statusCode: 413 },
  );
});

test("guarda una imagen binaria asociada al producto en PostgreSQL", async () => {
  const stored = new Map();
  const updatedProducts = [];
  const database = {
    producto: {
      findUnique: async () => ({ id_producto: 12 }),
    },
    productoImagen: {
      findUnique: async () => stored.get(12),
    },
    $transaction: async (callback) => callback({
      productoImagen: {
        upsert: async ({ create, update }) => {
          const image = stored.has(12) ? update : create;
          stored.set(12, image);
          return image;
        },
      },
      producto: {
        update: async ({ data }) => {
          updatedProducts.push(data);
          return data;
        },
      },
    }),
  };
  const bytes = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

  const result = await saveProductImage(12, bytes, database);
  const storedImage = await getProductImage(12, database);

  assert.deepEqual(result, { imagen_url: "/api/products/12/image" });
  assert.equal(stored.get(12).contenido, bytes);
  assert.equal(stored.get(12).tipo_mime, "image/png");
  assert.equal(updatedProducts[0].imagen_url, result.imagen_url);
  assert.equal(storedImage.tipo_mime, "image/png");
});

test("completa los productos nuevos con una presentación pública predeterminada", () => {
  const product = toPublicProduct({
    id_producto: 9,
    id_categoria: 3,
    nombre: "La Nueva",
    precio_venta_actual: "14.50",
    descripcion: null,
    imagen_url: null,
    imagen_alt: null,
    etiqueta: null,
    clase_etiqueta: null,
    categoria: { nombre_categoria: "Hamburguesas" },
  });

  assert.equal(product.name, "La Nueva");
  assert.equal(product.categoryId, 3);
  assert.equal(product.price, 1450);
  assert.equal(product.category, "Hamburguesas");
  assert.equal(product.badge, "Nuevo");
  assert.equal(product.isOrderable, false);
  assert.equal(product.availabilityReason, "recipe");
  assert.match(product.image, /^https:\/\//);
  assert.equal(product.imageAlt, "Producto La Nueva de Brasa Viva");
  const orderableProduct = toPublicProduct(
    {
      ...product,
      nombre: product.name,
      precio_venta_actual: "14.50",
      recetas: [{ id_ingrediente: 2, cantidad_necesaria: "1.000" }],
    },
    undefined,
    new Map([[2, "1.000"]]),
  );
  assert.equal(orderableProduct.isOrderable, true);
  assert.equal(orderableProduct.availabilityReason, null);
  assert.deepEqual(
    getProductAvailability(
      { recetas: [{ id_ingrediente: 2, cantidad_necesaria: "1.001" }] },
      new Map([[2, "1.000"]]),
    ),
    { isOrderable: false, availabilityReason: "stock" },
  );
  assert.equal(toPublicProduct({
    ...product,
    etiqueta: "Nuevo",
    fecha_etiqueta_fin: new Date(Date.now() - 1_000),
  }).badge, "");
});

test("valida el filtro de lotes por ingrediente", () => {
  assert.equal(parseIngredientFilter(undefined), undefined);
  assert.deepEqual(parseIngredientFilter("12"), { id_ingrediente: 12 });
  assert.throws(() => parseIngredientFilter("0"), { statusCode: 400 });
  assert.throws(() => parseIngredientFilter("1.5"), { statusCode: 400 });
  assert.deepEqual(parseLotFilters({ id_producto: "4" }), {
    ingrediente: { recetas: { some: { id_producto: 4 } } },
  });
  assert.deepEqual(parseLotFilters({ id_ingrediente: "2", id_producto: "4" }), {
    id_ingrediente: 2,
    ingrediente: { recetas: { some: { id_producto: 4 } } },
  });
  assert.throws(() => parseLotFilters({ id_producto: "nope" }), { statusCode: 400 });
});

test("explica por qué no se puede eliminar un registro relacionado", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("foreign key constraint"), { code: "P2003" });
      },
    },
    idField: "id_categoria",
    fields: ["nombre_categoria"],
    name: "CategoriaProducto",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este registro porque otros datos dependen de él.",
  });
});

test("explica que los proveedores con solicitudes asociadas no se pueden eliminar", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("foreign key constraint"), { code: "P2003" });
      },
    },
    idField: "id_proveedor",
    fields: ["nombre"],
    name: "Proveedor",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este proveedor porque tiene solicitudes de compra asociadas; se conserva para mantener ese historial.",
  });
});

test("traduce el código PostgreSQL 23001 al mensaje de historial del proveedor", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("integrity constraint violation"), { code: "23001" });
      },
    },
    idField: "id_proveedor",
    fields: ["nombre"],
    name: "Proveedor",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este proveedor porque tiene solicitudes de compra asociadas; se conserva para mantener ese historial.",
  });
});

test("explica que los usuarios con pedidos asociados no se pueden eliminar", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("foreign key constraint"), { code: "P2003" });
      },
    },
    idField: "id_usuario",
    fields: ["nombres"],
    name: "Usuario",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este usuario porque tiene órdenes o pedidos asociados; se conserva para mantener ese historial.",
  });
});

test("traduce una violación Prisma de relación requerida al mensaje de historial del proveedor", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("required relation violation"), { code: "P2014" });
      },
    },
    idField: "id_proveedor",
    fields: ["nombre"],
    name: "Proveedor",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este proveedor porque tiene solicitudes de compra asociadas; se conserva para mantener ese historial.",
  });
});

test("traduce una restricción de clave foránea P2004 al mensaje de historial del proveedor", async () => {
  const service = createResourceService({
    delegate: {
      delete: async () => {
        throw Object.assign(new Error("database constraint failed"), {
          code: "P2004",
          meta: { database_error: "Foreign key constraint violated" },
        });
      },
    },
    idField: "id_proveedor",
    fields: ["nombre"],
    name: "Proveedor",
  });

  await assert.rejects(service.remove(1), {
    statusCode: 409,
    message: "No se puede eliminar este proveedor porque tiene solicitudes de compra asociadas; se conserva para mantener ese historial.",
  });
});