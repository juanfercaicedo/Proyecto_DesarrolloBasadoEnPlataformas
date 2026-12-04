import { AppError } from "../errors/AppError.js";
import { signJwt, verifyJwt } from "./jwt.js";

const sessionDurationMs = 7 * 24 * 60 * 60 * 1000;

export function createCustomerSession(account, secret = process.env.CUSTOMER_SESSION_SECRET, now = Date.now()) {
  if (!secret) {
    throw new AppError(503, "Configura CUSTOMER_SESSION_SECRET para habilitar las cuentas de clientes.");
  }

  const expiresAt = now + sessionDurationMs;
  const token = signJwt({
    sub: account.id_cuenta_cliente,
    name: `${account.nombres} ${account.apellidos}`,
    email: account.correo,
    phone: account.telefono,
    role: "Cliente",
    iat: Math.floor(now / 1000),
    exp: Math.floor(expiresAt / 1000),
  }, secret);

  return { token, expiresAt };
}

export function verifyCustomerSession(token, secret = process.env.CUSTOMER_SESSION_SECRET, now = Date.now()) {
  const session = verifyJwt(token, secret, now);

  if (
    !session ||
    typeof session !== "object" ||
    !Number.isSafeInteger(session.sub) ||
    session.sub < 1 ||
    session.role !== "Cliente" ||
    typeof session.name !== "string" ||
    typeof session.email !== "string" ||
    typeof session.phone !== "string"
  ) {
    return null;
  }

  return session;
}
