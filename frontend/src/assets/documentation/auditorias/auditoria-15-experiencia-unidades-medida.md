# Auditoría 15 — Experiencia de unidades de medida

**Alcance:** selección y lectura de unidades en ingredientes, inventario, recetas
y proveedores.

## Cambios

- Se agruparon las opciones en Masa, Volumen y Conteo sin cambiar los valores
  almacenados ni las reglas de conversión de la API.
- Los campos de cantidades ahora muestran la unidad del ingrediente seleccionado
  en lotes y recetas; las cantidades de compra muestran la unidad elegida para
  el proveedor.
- La tabla de ingredientes muestra la unidad junto al stock mínimo y la tabla
  de lotes junto a las existencias disponibles.
- Se agregaron ayudas sobre la unidad base, las alertas de stock y la
  compatibilidad de unidades de proveedor. El mínimo de stock acepta cero y no
  cantidades negativas.

## Verificación

`git diff --check` finalizó sin errores. No se pudo ejecutar la suite de Ember
porque Node.js y npm no están disponibles en este entorno.
