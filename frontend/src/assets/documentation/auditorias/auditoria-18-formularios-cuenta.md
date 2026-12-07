# Auditoría 18 — Experiencia y validación de formularios de cuenta

**Alcance:** inicio de sesión y creación de cuentas de clientes en Ember.

## Problemas

- Los formularios de acceso y registro aparecían juntos, alargando la página y
  haciendo más difícil distinguir cada tarea.
- Las restricciones se apoyaban principalmente en atributos HTML; no se
  mostraban errores claros por campo ni se enfocaba el primer campo inválido.
- El registro no pedía confirmar la contraseña y el usuario no podía revisar
  visualmente lo que había escrito en los campos de contraseña.

## Soluciones aplicadas

- Se separaron el inicio de sesión y el registro en una vista conmutada y
  botones accesibles para cambiar de tarea.
- Se añadieron validaciones de cliente alineadas con la API: nombres y
  apellidos de 2 a 100 caracteres, correo válido de hasta 254 caracteres,
  teléfono de 7 a 15 dígitos, contraseña de al menos 12 caracteres y máximo
  72 bytes UTF-8. El inicio de sesión valida el correo y limita la contraseña
  a 72 caracteres.
- Se agregaron confirmación de contraseña, botones para mostrar u ocultar los
  campos de contraseña, mensajes junto a cada campo y foco automático en el
  primer campo inválido.
- Se diferenciaron los campos con contenedores, etiquetas y estados de foco y
  error visibles; en el registro se agruparon los datos personales y los
  campos de seguridad.
- Se añadió una acción «Crear cuenta» inmediatamente después de la introducción
  del formulario, además de conservar la acción al final. Así queda visible al
  abrir el registro, incluso antes de desplazarse por todos los campos; ambas
  acciones envían el mismo formulario y usan la misma validación.
- La acción final se destaca con mayor altura y el texto «Crear Cuenta» para
  identificarla como el botón que completa el registro.
- Los datos de texto se recortan y el correo se normaliza antes de enviarlo.
  Las contraseñas no se recortan ni se cambian. La API sigue validando todo
  nuevamente y no depende de la validación del navegador.

## Verificación

Se añadieron pruebas unitarias para entradas válidas, campos incorrectos,
contraseñas que superan el límite UTF-8 y límites del inicio de sesión. No fue
posible ejecutarlas en este entorno porque `npm` no está disponible. Con
Node.js 20.19 o posterior, ejecutar `npm test --prefix frontend/ember`.
