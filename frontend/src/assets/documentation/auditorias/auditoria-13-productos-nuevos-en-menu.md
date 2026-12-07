# Auditoría 13 — Productos nuevos visibles en el menú

**Fecha:** 7 de diciembre de 2026  
**Alcance:** creación administrativa, disponibilidad pública y pedidos.

## Causa

Al crear un producto, el formulario lo marcaba como disponible para venta, pero
todavía no tenía receta ni inventario. La API pública excluía los productos sin
receta o con ingredientes insuficientes, así que nunca aparecían en ninguna
categoría del menú.

## Resolución

- La API ahora devuelve todos los productos habilitados y agrega `isOrderable`
  para indicar si la receta y el inventario vigente permiten venderlos.
- La tienda muestra los productos aún no configurados con la etiqueta «No
  disponible», explica si falta la receta o el stock y deshabilita su botón de
  pedido. Al completar ambos, la actualización normal del catálogo habilita el
  pedido.
- La validación del carrito también descarta productos no disponibles.
- El panel administrativo informa que se debe configurar la receta y el stock
  después de crear un producto.

Se mantiene la protección del servidor: un pedido de un producto sin receta o
sin stock suficiente sigue siendo rechazado. No se convierte la creación del
producto en una venta automática sin consumir inventario.

## Verificación

Se añadieron pruebas para productos nuevos sin receta y productos con receta y
stock suficiente. Los diagnósticos del editor y `git diff --check` no reportaron
errores. La suite no se pudo ejecutar en este entorno porque `npm` no está
instalado.
