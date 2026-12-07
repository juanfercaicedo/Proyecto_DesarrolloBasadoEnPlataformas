# Proyecto_DesarrolloBasadoEnPlataformas

Sitio de Brasa Viva publicado en [GitHub Pages](https://juanfercaicedo.github.io/Proyecto_DesarrolloBasadoEnPlataformas/).

## Arquitectura

El repositorio separa las aplicaciones por responsabilidad:

- [`frontend/ember/`](./frontend/ember): aplicación Ember para la tienda, cuentas de clientes y administración; se publica en GitHub Pages.
- [`backend/`](./backend): API Node.js/Express y PostgreSQL/Prisma; se despliega como un servicio independiente en Render.

La arquitectura es **cliente-servidor**: el navegador consume la API HTTPS. El backend se mantiene como un **monolito modular** (una sola aplicación desplegable) con capas:

1. **Presentación/API:** rutas y controladores HTTP.
2. **Negocio:** servicios que validan pedidos y aplican reglas.
3. **Acceso a datos:** repositorios Prisma.
4. **Persistencia:** PostgreSQL administrado por Render.

El servidor verifica los productos y calcula los precios; guarda cada pedido y sus detalles y descuenta ingredientes de lotes por fecha de vencimiento dentro de la misma transacción. Si falta una receta o inventario suficiente, el pedido se rechaza sin guardar cambios parciales. Las credenciales de base de datos y de administración permanecen en Render; no se publican en GitHub Pages.

## Desplegar en Render

1. En Render, crea un **Blueprint** y conecta este repositorio. Render detectará [`render.yaml`](./render.yaml) y creará el servicio web `brasa-viva-api` junto con la base de datos PostgreSQL `brasa-viva-db`.
2. Confirma la creación y espera a que el despliegue termine. El primer arranque genera las tablas con Prisma y carga los datos iniciales.
3. Verifica la API en `https://brasa-viva-api.onrender.com/api/health`; debe responder `{"status":"ok"}`.

El Blueprint configura `DATABASE_URL`, permite el origen del frontend actual y genera valores para `ADMIN_API_KEY`, `ADMIN_PASSWORD` y `CUSTOMER_SESSION_SECRET`. Si Render asigna una URL pública distinta, configura la variable de repositorio `BRASA_API_URL` en **GitHub → Settings → Secrets and variables → Actions → Variables** con la URL completa terminada en `/api`. Luego vuelve a ejecutar el workflow de Pages.

Al publicar, abre el sitio Ember y selecciona **Administración** o visita `/#/admin`. Inicia sesión con `ADMIN_EMAIL` y `ADMIN_PASSWORD` configurados en Render (por defecto, el correo es `admin@brasaviva.local`). El usuario debe tener el rol `Administrador`. El panel usa una sesión firmada y temporal; `ADMIN_API_KEY` permanece en el servidor y no debe copiarse al navegador. No compartas ni publiques la contraseña administrativa.

> La configuración usa planes gratuitos para facilitar el primer despliegue. Render puede limitar o expirar sus bases gratuitas; revisa las condiciones vigentes y usa un plan con persistencia adecuada antes de aceptar pedidos reales. La base creada por este Blueprint es nueva: los datos de una instalación MySQL anterior no se migran automáticamente.
>
> El seed incluye recetas y cantidades iniciales **sintéticas para demostración**. Sustitúyelas por recetas y existencias reales antes de aceptar pedidos comerciales; el seed no repone lotes existentes.

## Publicar en GitHub Pages

El workflow [`pages.yml`](./.github/workflows/pages.yml) compila y publica Ember desde `frontend/ember/`. Se ejecuta al actualizar `main` o manualmente desde **GitHub → Actions → Publicar en GitHub Pages → Run workflow**. La URL predeterminada de la API es `https://brasa-viva-api.onrender.com/api`; `BRASA_API_URL` solo es necesaria si Render asigna otra URL.

Si utilizas un dominio personalizado para Pages, agrega su origen (protocolo y dominio, sin ruta) a `FRONTEND_ORIGINS` en la configuración del servicio Render.

## Desarrollo local

Para trabajar con Ember, requiere Node.js 20 o posterior. Desde la raíz:

```powershell
npm ci
npm run start --prefix frontend/ember
```

Abre `http://localhost:4200`. En desarrollo, Vite envía `/api` a Render por defecto para que el navegador no choque con CORS. Para usar otro host público de API, define `VITE_BRASA_API_URL` en `frontend/ember/.env.local`; debe ser una URL pública terminada en `/api`, nunca `DATABASE_URL` ni una credencial. Para usar tu backend local, define `VITE_BRASA_API_PROXY_TARGET=http://localhost:3000` en ese archivo y deja `VITE_BRASA_API_URL` sin configurar; reinicia Vite tras cambiar el archivo.

Para ejecutar el backend local, define `DATABASE_URL` en el `.env` de la raíz del repositorio con la cadena de conexión PostgreSQL proporcionada por tu proveedor, por ejemplo `postgresql://USUARIO:CONTRASENA@HOST:5432/BASE_DE_DATOS?schema=public`. `POSTGRADE_URL`, la URL web del proyecto Supabase y `SUPABASE_ANON_KEY` no reemplazan esa cadena. Después ejecuta `npm run db:push`, `npm run db:seed` (requiere también `ADMIN_PASSWORD`) y `npm run dev`. No publiques el `.env`. Las pruebas automatizadas se ejecutan con `npm test`.

## API principal

- `GET /api/health`: estado del servicio.
- `GET /api/products`: devuelve `{ products, categories }` para el menú del cliente, incluidas las categorías sin productos disponibles. Los productos solo aparecen cuando tienen receta y stock vigente suficiente.
- `POST /api/orders`: registra un pedido; acepta `customer` (`name`, `phone`, `email`), `mode` (`Delivery`, `Para llevar` o `En restaurante`), `address` (obligatoria para Delivery) e `items` (`name`, `quantity`, `extra`).

El total se calcula en el servidor en centavos. Para llamadas administrativas directas a la API, configura y envía `x-admin-key`; el panel obtiene una sesión Bearer individual al iniciar sesión. Mantén `ADMIN_API_KEY` en el servidor y no la copies al frontend.

`POST /api/admin/session` autentica cuentas con rol `Administrador` y devuelve una sesión Bearer firmada que vence en ocho horas; `/api/admin/session` permite comprobarla. El panel Ember (`/#/admin`) gestiona pedidos, productos, categorías, ingredientes, lotes con fechas de vencimiento, proveedores y solicitudes de compra, recetas, usuarios y reportes de ventas. En Recetas, se selecciona un producto como contexto y se administran únicamente sus ingredientes. La cuenta de cliente Ember (`/#/account`) permite registro, inicio de sesión, direcciones frecuentes e historial. Cuando un ingrediente llega al mínimo, el administrador puede registrar una solicitud pendiente al proveedor. El inventario solo aumenta al registrar su recepción, momento en que se crea un lote con fecha de vencimiento. Las listas CRUD administrativas, `/api/sales` y `/api/inventory/lots` aceptan `page` y `limit` (por defecto, página 1 con 50 registros; máximo 100) y responden con `pagination` junto con `data`. `/api/inventory/low-stock` devuelve el resumen completo por ingrediente. El cálculo de stock bajo excluye lotes vencidos.

Los ingredientes usan unidades de masa (`mg`, `g`, `kg`, `oz`, `lb`), volumen (`mL`, `L`, `fl oz`) o conteo (`Unidad`). Cada proveedor guarda la unidad en la que vende; al registrar la recepción se convierte a la unidad del ingrediente y se crea el lote con esa cantidad. Las recetas y el consumo de inventario por pedido usan siempre la unidad del ingrediente. `oz` representa onza de masa y `fl oz` onza líquida; no se convierten unidades entre familias distintas. La tienda refresca el catálogo en las pestañas abiertas cuando el administrador modifica categorías, recetas, ingredientes, lotes o productos.

Los clientes pueden comprar como invitados o crear una cuenta desde `/#/account`. `POST /api/customer/register` registra una cuenta, `POST /api/customer/session` inicia sesión y las rutas `/api/customer/addresses` y `/api/customer/orders` requieren su sesión Bearer. Las direcciones pueden agregarse, editarse y eliminarse. El historial muestra los 50 pedidos más recientes hechos con la cuenta; los pedidos de invitado no se asocian automáticamente para evitar exponerlos al registrar una cuenta con el mismo correo. Al pedir desde una sesión se pueden seleccionar direcciones guardadas o guardar una nueva para futuras compras.

## Flujo, patrones y seguridad

Este proyecto no implementa MVC tradicional ni microservicios. La capa de presentación es Ember; el backend es un monolito modular Express organizado en capas:

1. El navegador envía una solicitud HTTP al cliente-servidor API (método, URL, encabezados y, cuando aplica, cuerpo JSON).
2. `apiRoutes.js` selecciona la ruta y los middlewares validan CORS y la sesión/autorización.
3. El controlador traduce la entrada HTTP y compone la respuesta.
4. Los servicios aplican reglas de negocio y validaciones; los repositorios aíslan consultas Prisma.
5. PostgreSQL persiste los datos. La respuesta incluye código HTTP, encabezados y JSON o cuerpo vacío.

Patrones que se pueden localizar:

- **Monolito modular y capas:** `backend/src/app.js`, `routes/`, `controllers/`, `services/`, `repositories/` y `database/`; se despliega una API, separada por responsabilidades.
- **Cliente-servidor:** `frontend/ember/` consume `backend/` mediante HTTP; el navegador no conecta directamente a PostgreSQL.
- **Repository:** `resourceRepository.js`, `productRepository.js` y `orderRepository.js` encapsulan acceso a datos.
- **Factory:** `resourceControllerFactory.js` crea controladores CRUD consistentes para los recursos.
- **Servicio de dominio:** `orderService.js` calcula y registra pedidos, y `productService.js` adapta productos a la respuesta pública.

### Anatomía HTTP

Ejemplo de autenticación administrativa:

```http
POST /api/admin/session HTTP/1.1
Content-Type: application/json

{"email":"admin@brasaviva.local","password":OA+nJle4qZWLiEYQ1FK3oWuEWAUjgRReiuASP1VD31k=}
```

Éxito (`200`) devuelve `token`, `expiresAt` y `user`; el token es JWT HS256 firmado por el servidor. Las rutas administrativas reciben `Authorization: Bearer <token>`. Un error de validación devuelve, por ejemplo, `400 {"error":"..."}`; credenciales inválidas devuelven `401 {"error":"..."}`. Las respuestas CRUD paginadas tienen forma `{"data":[...],"pagination":{"page":1,"limit":50,"total":0,"totalPages":0}}`. `204` no incluye cuerpo.

Las contraseñas se guardan como hashes bcrypt, nunca en texto plano. `USUARIO_ROL` relaciona usuarios y roles, marca el rol principal y permite asignaciones adicionales; `id_rol` se conserva en `USUARIO` para mantener compatibilidad con el flujo anterior. En el despliegue, `db:push` crea la tabla sin eliminar ese campo y `db:seed` rellena las asociaciones de los usuarios existentes. En Ember, **Usuarios** mantiene el rol principal y **Roles asignados** administra asociaciones adicionales. El acceso administrativo requiere el rol `Administrador`. JWT no cifra su contenido, por lo que no se incluyen secretos en sus claims; se usan tokens temporales y HTTPS.

En **Productos**, la imagen puede definirse con una URL o adjuntarse como JPG, PNG o WebP de hasta 5 MB. Las imágenes adjuntas se guardan en la tabla PostgreSQL `PRODUCTO_IMAGEN`, por lo que persisten en Render junto con los datos del producto.

### Formularios, responsive y accesibilidad

La interfaz del reto está migrada a Ember en `frontend/ember/app/components/`. Los formularios usan etiquetas asociadas por anidación, validación HTML (`required`, `type`, `minlength`, `maxlength`, `pattern`) y vuelven a validar en el servidor; mensajes dinámicos se anuncian con `role="alert"` o `role="status"`. La navegación por teclado, estados accesibles y controles con nombre visible/ARIA se implementan en los componentes; el carrito modal conserva el foco y admite cierre por teclado. Las hojas de estilo incluyen ajustes responsive para móvil/tablet.

Estos mecanismos apoyan criterios WCAG 2.2 A/AA (estructura y etiquetas, teclado, foco visible, mensajes de estado, reflujo y contraste), pero no constituyen certificación WCAG. Antes de declarar conformidad, probar con teclado y lector de pantalla y medir contraste en tamaños/dispositivos reales.

## Informes de auditoría

Los diez informes, con hallazgos, correcciones y límites de validación, están en [`frontend/src/assets/documentation/auditorias/`](./frontend/src/assets/documentation/auditorias/):

1. [Privacidad de clientes](./frontend/src/assets/documentation/auditorias/auditoria-01-privacidad-clientes.md)
2. [Gestión de secretos](./frontend/src/assets/documentation/auditorias/auditoria-02-gestion-secretos.md)
3. [Validación de pedidos](./frontend/src/assets/documentation/auditorias/auditoria-03-validacion-pedidos.md)
4. [Accesibilidad](./frontend/src/assets/documentation/auditorias/auditoria-04-accesibilidad.md)
5. [Stock y vencimientos](./frontend/src/assets/documentation/auditorias/auditoria-05-stock-y-vencimientos.md)
6. [Integridad de datos](./frontend/src/assets/documentation/auditorias/auditoria-06-integridad-de-datos.md)
7. [Respuestas de la API](./frontend/src/assets/documentation/auditorias/auditoria-07-respuestas-api.md)
8. [Categorías del catálogo](./frontend/src/assets/documentation/auditorias/auditoria-08-categorias-catalogo.md)
9. [Paginación administrativa](./frontend/src/assets/documentation/auditorias/auditoria-09-paginacion-administrativa.md)
10. [Integración continua](./frontend/src/assets/documentation/auditorias/auditoria-10-integracion-continua.md)