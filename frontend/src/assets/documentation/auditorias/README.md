# Resumen de problemas y soluciones de Brasa Viva

Este documento resume los principales problemas detectados en la tienda y en
el panel administrativo, junto con las correcciones aplicadas. Las auditorías
enlazadas contienen el análisis técnico, la evidencia y las limitaciones de
cada cambio.

## Tienda y experiencia de compra

- **Filtros y navegación del catálogo:** algunas categorías podían mostrar
  productos equivocados o un estado vacío confuso. Se normalizaron las
  categorías recibidas desde la API y se mejoraron la búsqueda, el orden, los
  filtros y sus estados vacíos. La interfaz principal usa Ember.
- **Productos recién creados que no aparecían:** la API excluía productos sin
  receta o inventario. Ahora se muestran como no disponibles para pedidos, con
  una explicación; el servidor sigue impidiendo venderlos hasta que estén
  configurados. [Auditoría 8](./auditoria-08-categorias-catalogo.md) ·
  [Auditoría 11](./auditoria-11-migracion-ember-y-filtros.md) ·
  [Auditoría 13](./auditoria-13-productos-nuevos-en-menu.md)
- **Carga lenta del menú:** se redujo el trabajo de consulta del inventario
  agrupando existencias y se añadió una copia reciente del catálogo para visitas
  repetidas. Esto mejora el tiempo percibido, pero no certifica que una primera
  visita tras la inactividad de Render siempre tarde menos de tres segundos.
  [Auditoría 12](./auditoria-12-rendimiento-menu.md)
- **Carrito y validación de pedidos:** se alinearon los límites de cantidad,
  nombre y dirección entre la interfaz y el backend; los pedidos se validan en
  el servidor antes de guardarse. También se corrigieron el foco del diálogo,
  el contraste y los mensajes accesibles.
  [Auditoría 3](./auditoria-03-validacion-pedidos.md) ·
  [Auditoría 4](./auditoria-04-accesibilidad.md)
- **Errores de respuesta de la API:** respuestas vacías o que no contienen JSON
  válido ahora se identifican como errores explícitos, en lugar de mostrar un
  fallo técnico de parseo.
  [Auditoría 7](./auditoria-07-respuestas-api.md)
- **Acceso y creación de cuenta:** se separaron los formularios, se agregaron
  mensajes de validación por campo y confirmación de contraseña, y se puede
  mostrar u ocultar la contraseña. Los campos se distinguen visualmente y los
  datos personales se separan de los de seguridad. La acción para crear la
  cuenta está visible al inicio y al final del formulario, y el botón final
  dice «Crear Cuenta». Las reglas coinciden con las que aplica la API.
  [Auditoría 18](./auditoria-18-formularios-cuenta.md)

## Inventario y compras a proveedores

- **Stock vencido o no descontado al vender:** el stock utilizable excluye
  lotes vencidos y los pedidos consumen ingredientes por vencimiento, dentro
  de una transacción. Si no alcanza el inventario, el pedido se rechaza sin
  dejar consumos parciales. [Auditoría 5](./auditoria-05-stock-y-vencimientos.md)
- **Ingredientes que seguían en «Por reponer»:** los ingredientes con una
  solicitud pendiente se excluyen tanto en la interfaz como en el endpoint.
  Después de recibir la compra, vuelven a aparecer si el stock continúa bajo
  el mínimo. Los indicadores de envío y recepción también se liberan al terminar
  una solicitud. [Auditoría 16](./auditoria-16-flujo-reposicion-inventario.md)
- **Error al confirmar una recepción:** el backend devolvía una variable de
  lote sin definir, lo que provocaba un `ReferenceError` y revertía la
  transacción. Se corrigió el mapeo de la respuesta (`lote: lot`); el despliegue
  se verificó en Render y la recepción ya funciona.
  [Auditoría 17](./auditoria-17-error-recepcion-proveedor.md)
- **Unidades de medida difíciles de interpretar:** las opciones se agruparon
  por masa, volumen y conteo, y las cantidades ahora muestran la unidad
  correspondiente en ingredientes, recetas, lotes y proveedores.
  [Auditoría 15](./auditoria-15-experiencia-unidades-medida.md)

## Administración, datos y seguridad

- **Eliminación permanente de productos sin perder ventas históricas:** el
  panel permite eliminar productos; los pedidos conservan el nombre guardado
  al momento de la compra y muestran que el producto fue eliminado por el
  administrador. [Auditoría 14](./auditoria-14-eliminacion-segura-productos.md)
- **Tablas administrativas grandes:** se agregó paginación con límites,
  validación y orden estable para reducir respuestas excesivas y navegación
  inconsistente. [Auditoría 9](./auditoria-09-paginacion-administrativa.md)
- **Datos inválidos o inconsistentes:** las entradas numéricas, identificadores
  y cantidades se validan antes de escribir en la base de datos, con errores
  de validación explícitos. [Auditoría 6](./auditoria-06-integridad-de-datos.md)
- **Privacidad de clientes:** crear un pedido ya no permite sobrescribir el
  nombre o teléfono de una cuenta existente. La verificación de que quien
  compra es titular del correo sigue siendo una mejora pendiente.
  [Auditoría 1](./auditoria-01-privacidad-clientes.md)
- **Credenciales y contraseñas:** se eliminó la contraseña por defecto del
  seed, se exige configurar una credencial segura y se excluyen archivos de
  entorno del control de versiones. Las contraseñas se almacenan con bcrypt;
  la autenticación existente usa sesiones JWT verificadas. No se deben poner
  claves administrativas ni secretos en el frontend.
  [Auditoría 2](./auditoria-02-gestion-secretos.md) ·
  [Auditoría 11](./auditoria-11-migracion-ember-y-filtros.md)
- **Publicaciones sin validar:** el flujo de GitHub Pages ahora ejecuta las
  pruebas antes de publicar y detiene el despliegue si fallan.
  [Auditoría 10](./auditoria-10-integracion-continua.md)

## Auditorías del prototipo inicial

Los primeros informes revisaron la funcionalidad del carrito, los destinos de
navegación, los filtros, el contraste y el comportamiento responsive del
prototipo original:
[auditoría inicial](./auditoria.md) ·
[auditoría del prototipo](./auditoria2.md) ·
[auditoría del sitio](./auditoria3.md).
