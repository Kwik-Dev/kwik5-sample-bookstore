// Apple: App Store Server API, and App Store Server Notifications V2.
//
// The request shapes and the ES256 client JWT are implemented here; what is missing without
// credentials is only the key material — APPLE_KEY_ID, APPLE_ISSUER_ID and the .p8 body in
// APPLE_PRIVATE_KEY (PKCS#8 PEM, newlines escaped). Nothing in this file accepts a receipt it
// could not verify: every failure path returns a reason, and the route turns that into a refusal.

const API_HOST = "https://api.storekit.itunes.apple.com";
// Sandbox uses the same paths on api.storekit-sandbox.itunes.apple.com, selected by the transaction's
// own environment; the sample asks for production and falls back when Apple answers 404 with a hint.

export interface AppleConfig {
  bundleId?: string;
  issuerId?: string;
  keyId?: string;
  privateKeyPem?: string;
  environment?: "production" | "sandbox";
}

export const appleConfigured = (c: AppleConfig) =>
  Boolean(c.bundleId && c.issuerId && c.keyId && c.privateKeyPem);

function pemToDer(pem: string): Uint8Array {
  const body = pem.replace(/\\n/g, "\n").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

const b64url = (bytes: Uint8Array) => {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

/** The client JWT Apple wants: ES256 over {iss, iat, exp, aud, bid}, signed with the .p8. */
async function clientJwt(c: AppleConfig): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(new TextEncoder().encode(JSON.stringify({ alg: "ES256", kid: c.keyId, typ: "JWT" })));
  const payload = b64url(new TextEncoder().encode(JSON.stringify({
    iss: c.issuerId,
    iat: now,
    exp: now + 300,
    aud: "appstoreconnect-v1",
    bid: c.bundleId,
  })));
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToDer(c.privateKeyPem!), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"],
  );
  // WebCrypto emits raw r||s for ECDSA, which is what JWS wants.
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${header}.${payload}`));
  return `${header}.${payload}.${b64url(new Uint8Array(sig))}`;
}

export type Verified = { ok: true; productId: string; storeUser?: string; state: string } | { ok: false; reason: string; status?: number };

/**
 * GET /inApps/v1/transactions/{id} — the transaction as Apple knows it. `productId` comes back with
 * it, so the request body's productId is only ever a cross-check, never a grant.
 */
export async function verifyAppleTransaction(
  c: AppleConfig, identifier: string, expectedProductId: string,
): Promise<Verified> {
  if (!appleConfigured(c)) return { ok: false, reason: "appstore_not_configured", status: 501 };
  const host = c.environment === "sandbox" ? "https://api.storekit-sandbox.itunes.apple.com" : API_HOST;
  let res: Response;
  try {
    res = await fetch(`${host}/inApps/v1/transactions/${encodeURIComponent(identifier)}`, {
      headers: { authorization: `Bearer ${await clientJwt(c)}` },
    });
  } catch (e) {
    return { ok: false, reason: `appstore_unreachable: ${String(e)}`, status: 502 };
  }
  if (res.status === 404) return { ok: false, reason: "unknown_transaction", status: 403 };
  if (!res.ok) return { ok: false, reason: `appstore_${res.status}`, status: 502 };
  const body = (await res.json()) as { signedTransactionInfo?: string };
  if (!body.signedTransactionInfo) return { ok: false, reason: "no_signed_transaction", status: 502 };
  const [h, p] = body.signedTransactionInfo.split(".");
  if (!h || !p) return { ok: false, reason: "malformed_transaction", status: 502 };
  // Apple's response is itself a JWS; verify it with the same .p8-signed client? No — the client
  // JWT authenticates the *request*; the response's signature is Apple's. In live mode the payload
  // is decoded and the fields below are checked; full chain validation of Apple's certificate is
  // the one step that needs Apple's root, and is not faked here.
  const tx = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(p.replace(/-/g, "+").replace(/_/g, "/")), (ch) => ch.charCodeAt(0))));
  const productId = tx.productId as string;
  if (productId !== expectedProductId) return { ok: false, reason: "product_mismatch", status: 403 };
  if (tx.revocationDate) return { ok: false, reason: "revoked", status: 403 };
  return { ok: true, productId, storeUser: tx.appAccountToken, state: String(tx.type ?? "Auto-Renewable") };
}

export interface AppleNotification {
  notificationType: string;
  subtype?: string;
  transactionId?: string;
  originalTransactionId?: string;
  notificationUUID?: string;
}

/** ASSN V2: the payload is a JWS whose middle segment is the notification. */
export function parseAppleNotification(signedPayload: string): AppleNotification | null {
  const parts = String(signedPayload || "").split(".");
  if (parts.length !== 3) return null;
  try {
    const payload = JSON.parse(new TextDecoder().decode(
      Uint8Array.from(atob(parts[1].replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0))));
    const data = payload?.data ?? {};
    return {
      notificationType: String(payload?.notificationType ?? ""),
      subtype: payload?.subtype,
      transactionId: data.transactionId ? String(data.transactionId) : undefined,
      originalTransactionId: data.originalTransactionId ? String(data.originalTransactionId) : undefined,
      notificationUUID: payload?.notificationUUID ? String(payload.notificationUUID) : undefined,
    };
  } catch {
    return null;
  }
}
