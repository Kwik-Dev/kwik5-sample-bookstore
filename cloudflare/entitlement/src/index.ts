// The entitlement service: verify a store transaction once, keep the grant, mint short-lived tokens
// the gate already knows how to check (model C, docs/bookstore/paid_iap E1–E5).
//
//   POST /entitlement            { user, platform, productId, receipt, identifier } -> 200 {token, expiresAt}
//                                                                                  | 403 not_entitled
//                                                                                  | 409 already_entitled
//   GET  /entitlement?user=u_1    refresh: 200 {token, expiresAt} | 403 not_entitled
//   POST /notifications/apple     ASSN V2  { signedPayload }        -> 204 (revokes)
//   POST /notifications/google    RTDN     { message: { data } }    -> 204 (revokes)
//   GET  /health                  { ok, verifyMode, tokenTtl, apple, google, grants }
//
// Nothing here logs a receipt or a token: the transaction id is the only identifier that survives a
// request (E5). Fail-closed everywhere: a mode or a store credential that is missing produces a
// refusal with a named reason, never an accept.

import { claimsFor, mintToken } from "../../shared/token.mjs";
import { appleConfigured, parseAppleNotification, verifyAppleTransaction, type AppleConfig } from "./apple";
import { googleConfigured, parseGoogleNotification, verifyGooglePurchase, type GoogleConfig } from "./google";
import { booksFor, getGrant, grantBook, recordTransaction, revoke } from "./grants";

export interface Env {
  GRANTS: KVNamespace;
  AUTH_SECRET: string;
  VERIFY_MODE?: string;          // "debug" (default) | "live"
  TOKEN_TTL?: string;            // seconds; sized to the largest download
  DEBUG_RECEIPT_PREFIX?: string; // default "debug"
  APPLE_BUNDLE_ID?: string;
  APPLE_ISSUER_ID?: string;
  APPLE_KEY_ID?: string;
  APPLE_PRIVATE_KEY?: string;    // PKCS#8 PEM, newlines escaped
  APPLE_ENV?: string;            // "production" | "sandbox"
  GOOGLE_PACKAGE_NAME?: string;
  GOOGLE_SERVICE_ACCOUNT_JSON?: string;
  PRODUCTS?: string;             // comma-separated allow-list of product ids
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

const appleConfig = (env: Env): AppleConfig => ({
  bundleId: env.APPLE_BUNDLE_ID,
  issuerId: env.APPLE_ISSUER_ID,
  keyId: env.APPLE_KEY_ID,
  privateKeyPem: env.APPLE_PRIVATE_KEY,
  environment: (env.APPLE_ENV as "production" | "sandbox") || "production",
});

const googleConfig = (env: Env): GoogleConfig => ({
  packageName: env.GOOGLE_PACKAGE_NAME,
  serviceAccount: env.GOOGLE_SERVICE_ACCOUNT_JSON,
});

const debugMode = (env: Env) => (env.VERIFY_MODE || "debug") !== "live";

/** HS256 with WebCrypto — the signer half of shared/token.mjs. */
async function hmac(secret: string, data: Uint8Array): Promise<Uint8Array> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, data));
}

const TTL_MIN = 60;
const TTL_MAX = 60 * 60 * 24 * 30;

/** The token lifetime, or the reason it cannot be used. Never a silent default: TTL is revocation latency. */
function tokenTtl(env: Env): { ttl: number } | { problem: string } {
  if (!env.TOKEN_TTL) return { problem: "TOKEN_TTL is not set: the token lifetime is the revocation latency and must be stated" };
  const ttl = Number(env.TOKEN_TTL);
  if (!Number.isFinite(ttl) || !Number.isInteger(ttl) || ttl < TTL_MIN || ttl > TTL_MAX) {
    return { problem: `TOKEN_TTL=${env.TOKEN_TTL} is out of range (${TTL_MIN}..${TTL_MAX} seconds)` };
  }
  return { ttl };
}

/** The product allow-list. Empty is a configuration error, not a wildcard. */
function products(env: Env): string[] {
  return (env.PRODUCTS || "").split(",").map((s) => s.trim()).filter(Boolean);
}

/** Every configuration problem /health reports, and every one that refuses a purchase. */
function problems(env: Env): string[] {
  const out: string[] = [];
  if (!env.AUTH_SECRET) out.push("AUTH_SECRET is not set: no token can be minted");
  const ttl = tokenTtl(env);
  if ("problem" in ttl) out.push(ttl.problem);
  if (!products(env).length) out.push("PRODUCTS is empty: refusing to grant anything");
  if (!debugMode(env)) {
    if (!env.APPLE_BUNDLE_ID) out.push("APPLE_BUNDLE_ID is not set: Apple verification answers 501");
    if (!env.GOOGLE_PACKAGE_NAME) out.push("GOOGLE_PACKAGE_NAME is not set: Play verification answers 501");
  }
  return out;
}

async function issue(env: Env, uid: string, books: string[]): Promise<{ token: string; expiresAt: number }> {
  if (!env.AUTH_SECRET) throw new Error("AUTH_SECRET is not set: refusing to mint an unverifiable token");
  const ttl = tokenTtl(env);
  if ("problem" in ttl) throw new Error(ttl.problem);
  const claims = claimsFor({ sub: books[0], uid, ttl: ttl.ttl });
  const token = await mintToken({ secret: env.AUTH_SECRET, claims, sign: hmac });
  return { token, expiresAt: claims.exp };
}

type Verdict = { ok: true; productId: string; storeUser?: string; state: string } | { ok: false; reason: string; status?: number };

async function verify(env: Env, body: any): Promise<Verdict> {
  const receipt = String(body.receipt ?? "");
  const identifier = String(body.identifier ?? "");
  const productId = String(body.productId ?? "");
  if (debugMode(env)) {
    const prefix = env.DEBUG_RECEIPT_PREFIX || "debug";
    // The Simulator has no real receipt: iap_badger in debug mode invents one. Anything that looks
    // like a real store receipt is refused here rather than granted by a debug server.
    if (!receipt.startsWith(prefix) && !identifier.startsWith(prefix)) {
      return { ok: false, reason: "real_receipt_in_debug", status: 403 };
    }
    return { ok: true, productId, state: "debug" };
  }
  if (body.platform === "apple") return verifyAppleTransaction(appleConfig(env), identifier, productId);
  if (body.platform === "google") return verifyGooglePurchase(googleConfig(env), productId, identifier);
  return { ok: false, reason: "unknown_platform", status: 400 };
}

async function postEntitlement(req: Request, env: Env): Promise<Response> {
  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request", detail: "body must be JSON" }, 400);
  }
  const user = String(body.user ?? "").trim();
  const productId = String(body.productId ?? "").trim();
  const platform = String(body.platform ?? "");
  const identifier = String(body.identifier ?? "").trim();
  // E1 identity: a verified transaction with no subject is a bearer blob anyone can replay.
  if (!user || !productId || !identifier || !["apple", "google"].includes(platform)) {
    return json({ error: "bad_request", detail: "user, platform (apple|google), productId and identifier are required" }, 400);
  }
  const allow = products(env);
  if (!allow.length) {
    return json({ error: "products_not_configured", detail: "PRODUCTS must list the product ids this service may grant" }, 503);
  }
  if (!allow.includes(productId)) return json({ error: "unknown_product" }, 404);
  const ttl = tokenTtl(env);
  if ("problem" in ttl) return json({ error: "token_ttl_not_configured", detail: ttl.problem }, 503);

  // Replay: the same transaction belongs to one subject. A grant for it under another name is a
  // 409, not a second entitlement (E2).
  const existing = await getGrant(env.GRANTS, platform, identifier);
  if (existing) {
    if (existing.user !== user) return json({ error: "already_entitled" }, 409);
    return json(await issue(env, user, [existing.productId]));
  }

  const verdict = await verify(env, { ...body, user, productId, identifier });
  if (!verdict.ok) {
    const status = verdict.status ?? 403;
    return json({ error: status === 501 ? "verification_not_configured" : "not_entitled", reason: verdict.reason }, status);
  }
  if (verdict.productId !== productId) return json({ error: "not_entitled", reason: "product_mismatch" }, 403);

  // A user who already owns the book through another transaction keeps their grant; a second
  // receipt is friendly UI, not a second entitlement.
  const owned = await booksFor(env.GRANTS, user);
  if (owned.includes(productId)) return json({ error: "already_entitled" }, 409);

  await recordTransaction(env.GRANTS, {
    user, productId, platform: platform as "apple" | "google", identifier, at: Date.now(),
    storeUser: verdict.storeUser,
  });
  await grantBook(env.GRANTS, user, productId);
  return json(await issue(env, user, [productId]));
}

async function getEntitlement(url: URL, env: Env): Promise<Response> {
  const user = (url.searchParams.get("user") || "").trim();
  if (!user) return json({ error: "bad_request", detail: "user is required" }, 400);
  const books = await booksFor(env.GRANTS, user);
  if (!books.length) return json({ error: "not_entitled" }, 403);
  const wanted = url.searchParams.get("book");
  if (wanted && !books.includes(wanted)) return json({ error: "not_entitled" }, 403);
  return json(await issue(env, user, wanted ? [wanted] : books));
}

async function notifications(req: Request, env: Env, platform: "apple" | "google"): Promise<Response> {
  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  if (platform === "apple") {
    const note = parseAppleNotification(String(body.signedPayload ?? ""));
    if (!note) return json({ error: "bad_request", detail: "signedPayload is not a JWS" }, 400);
    // In live mode the ASSN payload must be the one Apple signed. Verifying it needs Apple's root
    // certificate; without that configured, a live deployment refuses rather than trusting the body.
    if (!debugMode(env)) {
      return json({ error: "notifications_not_configured", detail: "ASSN chain verification is required in live mode" }, 501);
    }
    const id = note.transactionId || note.originalTransactionId || "";
    if (!id) return json({ error: "bad_request", detail: "notification names no transaction" }, 400);
    const refunded = ["REFUND", "REVOKE", "REFUND_REVERSED", "CONSUMPTION_REQUEST"].includes(note.notificationType)
      ? note.notificationType !== "CONSUMPTION_REQUEST" : false;
    if (!refunded) return new Response(null, { status: 204 });
    await revoke(env.GRANTS, "apple", id, note.notificationUUID);
    return new Response(null, { status: 204 });
  }
  const note = parseGoogleNotification(body);
  if (!note) return json({ error: "bad_request", detail: "message.data is not a purchase notification" }, 400);
  const revoked = note.notificationType === 13 /* voided */ || note.notificationType === 12 /* revoked */;
  if (!revoked || !note.purchaseToken) return new Response(null, { status: 204 });
  await revoke(env.GRANTS, "google", note.purchaseToken, note.messageId);
  return new Response(null, { status: 204 });
}

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/health") {
      const found = problems(env);
      return json({
        ok: found.length === 0,
        verifyMode: debugMode(env) ? "debug" : "live",
        tokenTtl: tokenTtl(env),
        products: products(env),
        apple: appleConfigured(appleConfig(env)),
        google: googleConfigured(googleConfig(env)),
        problems: found,
      }, found.length === 0 ? 200 : 503);
    }
    if (url.pathname === "/entitlement" && req.method === "POST") return postEntitlement(req, env);
    if (url.pathname === "/entitlement" && req.method === "GET") return getEntitlement(url, env);
    if (url.pathname === "/notifications/apple" && req.method === "POST") return notifications(req, env, "apple");
    if (url.pathname === "/notifications/google" && req.method === "POST") return notifications(req, env, "google");
    return json({ error: "not_found" }, 404);
  },
};
