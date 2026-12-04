import { createHmac, timingSafeEqual } from "node:crypto";

const header = Buffer.from(JSON.stringify({ alg: "HS256", typ: "JWT" })).toString("base64url");

export function signJwt(claims, secret) {
  const payload = Buffer.from(JSON.stringify(claims)).toString("base64url");
  const content = `${header}.${payload}`;
  const signature = createHmac("sha256", secret).update(content).digest("base64url");
  return `${content}.${signature}`;
}

export function verifyJwt(token, secret, now = Date.now()) {
  if (!secret || typeof token !== "string") return null;

  const parts = token.split(".");
  if (
    parts.length !== 3 ||
    parts.some((part) => !/^[A-Za-z0-9_-]+$/.test(part))
  ) {
    return null;
  }

  const [encodedHeader, payload, signature] = parts;
  const content = `${encodedHeader}.${payload}`;
  const expected = Buffer.from(createHmac("sha256", secret).update(content).digest("base64url"));
  const provided = Buffer.from(signature);
  if (expected.length !== provided.length || !timingSafeEqual(expected, provided)) return null;

  try {
    const parsedHeader = JSON.parse(Buffer.from(encodedHeader, "base64url").toString("utf8"));
    const claims = JSON.parse(Buffer.from(payload, "base64url").toString("utf8"));
    if (
      parsedHeader?.alg !== "HS256" ||
      parsedHeader?.typ !== "JWT" ||
      !claims ||
      typeof claims !== "object" ||
      !Number.isSafeInteger(claims.exp) ||
      claims.exp <= Math.floor(now / 1000)
    ) {
      return null;
    }
    return claims;
  } catch {
    return null;
  }
}
