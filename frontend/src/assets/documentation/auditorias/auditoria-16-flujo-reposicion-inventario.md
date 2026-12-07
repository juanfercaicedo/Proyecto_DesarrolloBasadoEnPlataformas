# Auditoría 16 — Flujo de reposición de inventario

**Alcance:** lista de ingredientes por solicitar y registro de recepción de
compras a proveedores.

## Cambios

- Los ingredientes bajo el mínimo se ocultan de «Ingredientes por reponer»
  mientras tengan al menos una solicitud pendiente. La solicitud no se cuenta
  como stock; solo la recepción agrega un lote. El endpoint de bajo stock
  también excluye solicitudes pendientes, de modo que el comportamiento se
  mantiene después de recargar o abrir otra sesión administrativa.
- El panel actualiza las solicitudes con la respuesta de creación y recepción,
  sin depender de una consulta adicional para reflejar el cambio. Si la
  recepción no eleva el stock por encima del mínimo, el ingrediente vuelve a
  aparecer para otra reposición cuando la solicitud ya está recibida.
- El indicador de carga de recepción se libera en todos los resultados,
  incluidos errores de validación o API, para permitir corregir datos y volver
  a intentar.
- El formulario de solicitud también restablece su estado de guardado al
  terminar.

## Verificación

Se añadieron pruebas para el filtrado de solicitudes pendientes en el cliente y
en la consulta del endpoint. `git diff --check` finalizó sin errores. No se pudo
ejecutar la suite porque Node.js y npm no están disponibles en este entorno.
