import express from "express";
import { apiRouter } from "./routes/apiRoutes.js";
import { corsMiddleware } from "./middlewares/cors.js";
import { errorHandler } from "./middlewares/errorHandler.js";
import { AppError } from "./errors/AppError.js";

export function createApp() {
  const app = express();

  app.disable("x-powered-by");
  app.use(corsMiddleware);
  app.use(express.json({ limit: "20kb" }));
  app.use("/api", apiRouter);
  app.use((_request, _response, next) => {
    next(new AppError(404, "La ruta solicitada no existe."));
  });
  app.use(errorHandler);

  return app;
}