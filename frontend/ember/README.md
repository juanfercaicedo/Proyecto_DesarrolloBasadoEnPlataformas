# Brasa Viva Ember

La tienda, las cuentas de clientes y el panel administrativo se sirven desde esta aplicación Ember.

## Prerequisites

You will need the following things properly installed on your computer.

- [Git](https://git-scm.com/)
- [Node.js](https://nodejs.org/) (with npm)
- [Google Chrome](https://google.com/chrome/)

## Installation

Instala las dependencias desde la raíz con `npm ci`; para cambiar a esta carpeta y usar `npm install`, el lockfile local también está disponible.

## Running / Development

- `npm run start`
- Abre [http://localhost:4200](http://localhost:4200).
- La tienda, el panel y la cuenta están en `/#/`, `/#/admin` y `/#/account`.
- En desarrollo, Vite proxya `/api` a Render y evita CORS. Para otro host, crea `.env.local` con `VITE_BRASA_API_URL=https://tu-api.example/api`.
- `VITE_BRASA_API_URL` es una URL pública. No pongas `DATABASE_URL`, contraseñas ni claves administrativas en variables `VITE_*`.

### Running Tests

- Desde la raíz: `npm test`.

### Linting

- `npm run lint`
- `npm run lint:fix`

### Building

- `npm exec vite build --mode development` (development)
- `npm run build` (production)

### Deploying

GitHub Actions ejecuta `npm run build --prefix frontend/ember` y publica `dist/` en GitHub Pages.

## Further Reading / Useful Links

- [ember.js](https://emberjs.com/)
- [Vite](https://vite.dev)
- Development Browser Extensions
  - [ember inspector for chrome](https://chrome.google.com/webstore/detail/ember-inspector/bmdblncegkenkacieihfhpjfppoconhi)
  - [ember inspector for firefox](https://addons.mozilla.org/en-US/firefox/addon/ember-inspector/)
