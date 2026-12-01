import { AppError } from "../errors/AppError.js";

const defaultOrigins = [
  "https://juanfercaicedo.github.io",
  "http://localhost:5500",
  "http://127.0.0.1:5500",
  "http://localhost:4200",
  "http://127.0.0.1:4200",
];
const allowedOrigins = new Set(
  [...defaultOrigins, ...(process.env.FRONTEND_ORIGINS || "").split(",")]
    .map((origin) => origin.trim())
    .filter(Boolean),
);

export function corsMiddleware(request, response, next) {
  const origin = request.get("origin");
  if (!origin) {
    next();
    return;
  }
  if (!allowedOrigins.has(origin)) {
    next(new AppError(403, "Este origen no está autorizado."));
    return;
  }

  response.set("Access-Control-Allow-Origin", origin);
  response.set("Access-Control-Allow-Methods", "GET, POST, PATCH, DELETE, OPTIONS");
  response.set("Access-Control-Allow-Headers", "Content-Type, x-admin-key, Authorization");
  response.set("Vary", "Origin");
  if (request.method === "OPTIONS") {
    response.sendStatus(204);
    return;
  }
  next();
}