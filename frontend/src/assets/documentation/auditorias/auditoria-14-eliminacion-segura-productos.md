# Auditoría 14 — Eliminación segura de productos

**Alcance:** acción de eliminación permanente desde el panel administrativo y
protección de las relaciones de datos del producto.

## Cambios

- Se agregó **Eliminar** junto a Editar y Retirar en cada fila de productos.
  La confirmación informa que los productos con pedidos históricos no pueden
  eliminarse y que Retirar conserva las ventas.
- El panel llama a `DELETE /products/manage/:id`. Tras una respuesta exitosa,
  quita el producto de la lista y de las opciones de productos usadas por el
  administrador, e invalida el catálogo público.
- La eliminación en la API se ejecuta en una transacción: primero comprueba
  que no haya detalles de pedidos y después elimina las recetas y el producto.
  Las imágenes se eliminan mediante la relación en cascada configurada en el
  esquema.
- Los productos con historial generan un conflicto `409` con la indicación de
  retirarlos en vez de eliminarlos. También se manejan los conflictos de clave
  foránea concurrentes y los identificadores o productos inexistentes.

## Verificación

Se agregaron pruebas para confirmar la eliminación transaccional de productos
sin historial, el bloqueo cuando existen pedidos y el rechazo de identificadores
inválidos. `git diff --check` finalizó sin errores. No se pudo ejecutar
`npm test` porque Node.js y npm no están disponibles en este entorno.
