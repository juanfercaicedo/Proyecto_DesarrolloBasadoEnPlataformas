import { AppError } from "../errors/AppError.js";
import { signJwt, verifyJwt } from "./jwt.js";

const sessionDurationMs = 8 * 60 * 60 * 1000;

export function createAdminSession(user, secret = process.env.ADMIN_API_KEY, now = Date.now()) {
  if (!secret) {
    throw new AppError(503, "Configura ADMIN_API_KEY para habilitar la administración.");
  }

  const expiresAt = now + sessionDurationMs;
  const token = signJwt({
    sub: user.id_usuario,
    name: `${user.nombres} ${user.apellidos}`,
    email: user.correo,
    role: "Administrador",
    iat: Math.floor(now / 1000),
    exp: Math.floor(expiresAt / 1000),
  }, secret);

  return { token, expiresAt };
}

export function verifyAdminSession(token, secret = process.env.ADMIN_API_KEY, now = Date.now()) {
  const session = verifyJwt(token, secret, now);

  if (
    !session ||
    typeof session !== "object" ||
    !Number.isSafeInteger(session.sub) ||
    session.sub < 1 ||
    session.role !== "Administrador" ||
    typeof session.name !== "string" ||
    typeof session.email !== "string"
  ) {
    return null;
  }

  return session;
}
