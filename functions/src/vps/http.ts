import {area, inArea} from "../domain";
import {createServer, IncomingMessage, ServerResponse} from "node:http";
import {getAuth, DecodedIdToken} from "firebase-admin/auth";
import {HttpsError} from "firebase-functions/v2/https";
import type {Request} from "../callables/access";
import type {SmsLogin} from "./sms";
import type {AdminApi} from "./admin";

export type Route = {run: (request: Request) => unknown};
export type Routes = ReadonlyMap<string, Route>;

export function webOrigins(value = "") {
  const allowed = new Set<string>();
  for (const item of value.split(",").map(origin => origin.trim()).filter(Boolean)) {
    const url = new URL(item);
    if (url.protocol !== "https:" || item !== url.origin) throw new Error("Expected a bare HTTPS Web origin.");
    allowed.add(item);
  }
  return allowed;
}

async function verifiedUser(req: IncomingMessage, sms?: SmsLogin) {
  const rawToken = req.headers.authorization?.match(/^Bearer ([^\s]+)$/i)?.[1];
  if (!rawToken) throw new HttpsError("unauthenticated", "Sign in first.");
  let token: DecodedIdToken;
  try {
    token = await getAuth().verifyIdToken(rawToken, true);
  } catch (error) {
    const code = (error as {code?: string}).code;
    if (["auth/argument-error", "auth/id-token-expired", "auth/id-token-revoked",
      "auth/invalid-id-token", "auth/user-disabled", "auth/user-not-found"].includes(code ?? "")) {
      throw new HttpsError("unauthenticated", "Sign in again.");
    }
    throw error;
  }
  if (!token.phone_number || (token.firebase?.sign_in_provider !== "phone" && !sms?.accepts(token))) {
    throw new HttpsError("permission-denied", "Phone authentication required.");
  }
  return {uid: token.uid, token, rawToken};
}

async function parseData(req: IncomingMessage) {
  if (req.headers["content-type"]?.split(";")[0].trim().toLowerCase() !== "application/json") {
    throw new HttpsError("invalid-argument", "Expected JSON.");
  }
  const chunks: Buffer[] = [];
  let length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > 32768) throw new HttpsError("invalid-argument", "Request too large.");
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (body?.data && typeof body.data === "object" && !Array.isArray(body.data) && Object.keys(body).length === 1) {
      return body.data as Record<string, unknown>;
    }
  } catch { /* Return the same error for malformed requests. */ }
  throw new HttpsError("invalid-argument", "Expected a data object.");
}

function reply(res: ServerResponse, status: number, body: unknown) {
  res.writeHead(status, {"Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store"});
  res.end(JSON.stringify(body));
}

export function apiServer(routes: Routes, origins: Set<string>, sms?: SmsLogin, admin?: AdminApi) {
  const server = createServer({requestTimeout: 20000, headersTimeout: 10000}, async (req, res) => {
    try {
      if (req.url === "/healthz" && req.method === "GET") return reply(res, 200, {ok: true});
      if (req.url === "/dashboard/api" && admin && req.method === "POST") {
        const result = await admin(req, res, await parseData(req));
        return reply(res, 200, {result});
      }
      const name = req.url?.match(/^\/v1\/([a-zA-Z]+)$/)?.[1];
      const route = name && routes.get(name);
      const login = name === "requestSms" ? sms?.request : name === "verifySms" ? sms?.verify : undefined;
      if (!route && !login) throw new HttpsError("not-found", "Unknown operation.");
      const origin = req.headers.origin;
      if (origin) {
        if (!origins.has(origin)) throw new HttpsError("permission-denied", "Web origin not allowed.");
        res.setHeader("Vary", "Origin");
        res.setHeader("Access-Control-Allow-Origin", origin);
        res.setHeader("Access-Control-Allow-Methods", "POST");
        res.setHeader("Access-Control-Allow-Headers", "Authorization, Content-Type");
        if (req.method === "OPTIONS") {
          res.writeHead(204).end();
          return;
        }
      }
      if (req.method !== "POST") throw new HttpsError("invalid-argument", "Use POST.");
      if (login) {
        if (req.headers.authorization) throw new HttpsError("invalid-argument", "Unexpected credentials.");
        const result = await login(await parseData(req), () => res.destroyed);
        return reply(res, 200, {result});
      }
      if (!route) throw new HttpsError("not-found", "Unknown operation.");
      const auth = await verifiedUser(req, sms);
      const data = await parseData(req);
      const result = await inArea(auth.token.posyandu_id ?? area, () =>
        route.run({auth, data, acceptsStreaming: false, rawRequest: req as Request["rawRequest"]}));
      reply(res, 200, {result});
    } catch (err) {
      if (!(err instanceof HttpsError)) console.error("API operation failed", (err as {code?: string})?.code ?? "unknown");
      const error = err instanceof HttpsError ? err : new HttpsError("internal", "Service unavailable. Retry later.");
      reply(res, error.httpErrorCode.status, {error: error.toJSON()});
    }
  });
  server.maxConnections = 64;
  return server;
}
