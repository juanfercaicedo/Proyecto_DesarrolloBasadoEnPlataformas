# Auditoría 11 — Interfaz Ember, filtros y autenticación

**Fecha:** 6 de diciembre de 2026  
**Severidad:** Mejora de experiencia de usuario  
**Estado:** Interfaz Ember existente; filtros del catálogo mejorados  
**Alcance:** tienda, estilos Ember y autenticación API existente.

## Resumen

La tienda, las cuentas de clientes y la administración ya se ejecutan como una
aplicación Ember en `frontend/ember/`; la hoja de estilos del sitio se importa
desde la aplicación y GitHub Pages compila ese proyecto. No se duplicó ni se
reemplazó esa migración. Se mejoró el filtrado del catálogo de la tienda.

## Cambios realizados

- Se agregó la opción «Todo el menú» sin eliminar la selección por categoría.
- Se agregó búsqueda por nombre y descripción, insensible a mayúsculas y
  tildes.
- Se agregó orden por recomendación (orden original), nombre y precio ascendente
  o descendente.
- Se agregó un botón para reiniciar búsqueda, orden y categoría.
- Se muestran resultados y un mensaje específico cuando la búsqueda no coincide
  con productos.
- Se añadieron estilos adaptables a móvil, etiquetas visibles y foco de teclado.
- Se conserva la selección «Todo el menú» cuando se actualiza el catálogo.
- Se añadieron pruebas unitarias para filtros combinados, búsqueda con tildes,
  orden por precio/nombre y conservación del orden recomendado.

## Autenticación y verificación

La autenticación ya estaba implementada en la API: las contraseñas se comparan
con hashes bcrypt y las sesiones administrativas y de cliente usan JWT HS256
con expiración y verificación de firma. La administración requiere rol
Administrador; el sitio Ember recibe sesiones temporales y no contiene la clave
administrativa ni secretos de firma. No se modificó ese flujo para evitar
duplicar mecanismos existentes.

## Verificación y límites

Se revisaron las rutas Ember, los componentes de tienda, cuenta y administración,
el flujo de publicación y los servicios/middlewares de autenticación. No fue
posible ejecutar la compilación ni las pruebas de Ember en este entorno porque
no hay ejecutables `node`/`npm` ni dependencias locales de Ember disponibles.
Ejecutar `npm run build --prefix frontend/ember` y `npm test --prefix
frontend/ember` en un entorno con Node.js 20.19 o posterior antes de publicar.

La experiencia y validación de los formularios de inicio de sesión y registro
se mejoraron después de esta auditoría, incluyendo la diferenciación visual
entre campos; el detalle está en la
[Auditoría 18](./auditoria-18-formularios-cuenta.md).
