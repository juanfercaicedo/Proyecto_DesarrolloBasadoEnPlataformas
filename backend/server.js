import "dotenv/config";
import { createApp } from "./src/app.js";
import { prisma } from "./src/database/prisma.js";

const port = Number(process.env.PORT ?? 3000);
const app = createApp();

if (!process.env.DATABASE_URL) {
  console.error("No se pudo iniciar PostgreSQL: define DATABASE_URL en el archivo .env de la raíz del proyecto.");
  process.exit(1);
}

try {
  await prisma.$connect();
  await prisma.$executeRaw`
    UPDATE "PROVEEDOR" AS proveedor
    SET "unidad_medida" = ingrediente."unidad_medida"
    FROM "INGREDIENTE" AS ingrediente
    WHERE proveedor."id_ingrediente" = ingrediente."id_ingrediente"
      AND proveedor."unidad_medida" IS NULL
  `;
  await prisma.$executeRaw`
    UPDATE "SOLICITUD_PROVEEDOR" AS solicitud
    SET "unidad_medida" = proveedor."unidad_medida"
    FROM "PROVEEDOR" AS proveedor
    WHERE solicitud."id_proveedor" = proveedor."id_proveedor"
      AND solicitud."unidad_medida" IS NULL
  `;
  app.listen(port, () => {
    console.log(`Brasa Viva disponible en http://localhost:${port}`);
  });
} catch (error) {
  console.error("No fue posible iniciar la conexión con PostgreSQL.", error.message);
  process.exitCode = 1;
}

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.once(signal, async () => {
    await prisma.$disconnect();
    process.exit(0);
  });
}