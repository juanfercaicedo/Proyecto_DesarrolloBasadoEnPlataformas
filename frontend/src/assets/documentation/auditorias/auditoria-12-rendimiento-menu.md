# Auditoría 12 — Rendimiento de carga del menú

**Fecha:** 6 de diciembre de 2026  
**Objetivo:** mostrar el menú en menos de 3 segundos cuando hay una copia reciente
**Alcance:** carga Ember, consulta del catálogo y agregación de inventario.

## Hallazgo

Cada solicitud pública del menú cargaba recetas y cada lote vigente de cada
ingrediente relacionado. El servidor recorría esos lotes para sumar existencias
antes de responder. La tienda, además, esperaba la respuesta de red incluso si
el usuario ya había visitado el menú en esa pestaña.

## Cambios realizados

- La consulta Prisma ahora agrupa el stock vigente por ingrediente y carga solo
  los campos necesarios del producto y de sus recetas, en paralelo.
- Se agregó un índice compuesto por vencimiento e ingrediente para apoyar la
  consulta de inventario agrupada. El despliegue actual ejecuta `prisma db push`
  al iniciar; en local, aplicar el esquema antes de medir.
- Ember guarda el último catálogo validado en `localStorage` durante cinco
  minutos y lo presenta inmediatamente al volver a abrir la tienda mientras
  actualiza los datos desde la API.
- Si falla esa actualización, la tienda conserva el catálogo reciente y avisa
  que no pudo refrescarlo.
- Se añadieron pruebas para la consulta agregada y para conservar los límites
  de disponibilidad de las recetas.

## Medición y límites

No se pudo ejecutar una medición de extremo a extremo en este entorno: no hay
Node.js/npm, dependencias locales ni una base PostgreSQL conectada. Por ello, no
se certifica que la primera visita, sin caché, siempre cumpla 3 segundos. El
tiempo de arranque en frío del servicio gratuito de Render, la base de datos, la
red y las imágenes externas quedan fuera del control de Ember. La copia reciente
reduce el tiempo percibido de visitas repetidas; la API sigue actualizando el
catálogo y el servidor valida inventario y precios al registrar pedidos.

## Verificación pendiente

Con dependencias instaladas y la base de datos configurada, ejecutar:

```powershell
npm run db:generate
npm run db:push
npm test
npm run build --prefix frontend/ember
```

Medir `GET /api/products` en el despliegue, incluyendo una primera petición tras
inactividad y varias solicitudes concurrentes. Si la primera petición excede
tres segundos, revisar los tiempos de arranque de Render y de conexión a
PostgreSQL: una caché de navegador no puede acelerar una primera visita sin
datos guardados.
