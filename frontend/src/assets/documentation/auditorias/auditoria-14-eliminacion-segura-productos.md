# Auditoría 14 — Eliminación permanente de productos

**Alcance:** eliminación desde el panel administrativo sin perder los detalles
de pedidos ni sus totales históricos.

## Cambios

- Se agregó **Eliminar** junto a Editar y Retirar en cada fila de productos.
  La confirmación advierte que los detalles históricos se conservarán.
- El panel llama a `DELETE /products/manage/:id`. Tras una respuesta exitosa,
  quita el producto de la lista y de las opciones de productos usadas por el
  administrador, e invalida el catálogo público.
- La eliminación en la API se ejecuta en una transacción: copia el nombre del
  producto a cada detalle de pedido, desvincula esos detalles y elimina recetas
  y producto. El esquema permite que `id_producto` sea nulo y usa `SetNull`
  como protección de la relación; las imágenes se eliminan en cascada.
- Los pedidos nuevos guardan el nombre del producto al momento de la compra.
  Las vistas administrativas y el historial de cuenta muestran ese nombre
  guardado después de eliminar el producto, seguido de «(este producto fue
  eliminado por el administrador)».
- El despliegue de Render aplica el cambio de esquema mediante `prisma db push`
  al iniciar el servicio.
- En desarrollo local, ejecuta `npm run db:generate` y `npm run db:push` antes
  de probar la eliminación.

## Verificación

Se añadieron pruebas para confirmar que el borrado conserva el nombre en los
detalles de pedido y que se rechazan identificadores inválidos. `git diff --check`
finalizó sin errores. No se pudo ejecutar `npm test` porque Node.js y npm no
están disponibles en este entorno.
