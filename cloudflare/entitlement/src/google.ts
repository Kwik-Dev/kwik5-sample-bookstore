// Google Play: purchases.products.get, and Real-time Developer Notifications.
//
// Same rule as Apple: only credentials are missing. The service-account JWT is signed here (RS256,
// PKCS#8 from GOOGLE_SERVICE_ACCOUNT_JSON), exchanged for an access token, and used to ask Play
// whether the purchase is real. Fail-closed when the account is absent.

export interface GoogleConfig {
  packageName?: string;
  serviceAccount?: string;   // the JSON body, one string
}

export const googleConfigured = (c: GoogleConfig) => Boolean(c.packageName && c.serviceAccount);

const b64urlBytes = (bytes: Uint8Array) => {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const b64urlText = (text: string) => b64urlBytes(new TextEncoder().encode(text));

async function accessToken(c: GoogleConfig): Promise<string> {
  const sa = JSON.parse(c.serviceAccount!);
  const now = Math.floor(Date.now() / 1000);
  const header = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT", kid: sa.private_key_id }));
  const payload = b64urlText(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const der = Uint8Array.from(atob(String(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (ch) => ch.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${payload}`));
  const assertion = `${header}.${payload}.${b64urlBytes(new Uint8Array(sig))}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!res.ok) throw new Error(`google_token_${res.status}`);
  return ((await res.json()) as { access_token: string }).access_token;
}

export type Verified =
  | { ok: true; productId: string; storeUser?: string; state: string }
  | { ok: false; reason: string; status?: number };

/**
 * purchases.products.get. `identifier` is the purchase token, which is also the key this service
 * stores the grant under — RTDN names the same token when it arrives, which is what makes the
 * refund path work without a mapping table.
 */
export async function verifyGooglePurchase(
  c: GoogleConfig, productId: string, purchaseToken: string,
): Promise<Verified> {
  if (!googleConfigured(c)) return { ok: false, reason: "play_not_configured", status: 501 };
  let token: string;
  try {
    token = await accessToken(c);
  } catch (e) {
    return { ok: false, reason: String(e), status: 502 };
  }
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(c.packageName!)}` +
    `/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
  const res = await fetch(url, { headers: { authorization: `Bearer ${token}` } });
  if (res.status === 400 || res.status === 404) return { ok: false, reason: "unknown_purchase", status: 403 };
  if (!res.ok) return { ok: false, reason: `play_${res.status}`, status: 502 };
  const body = (await res.json()) as { purchaseState?: number; acknowledgementState?: number; obfuscatedExternalAccountId?: string };
  // purchaseState 0 = purchased and not cancelled; 1 = cancelled, 2 = pending.
  if (body.purchaseState !== 0) return { ok: false, reason: `purchase_state_${body.purchaseState}`, status: 403 };
  return { ok: true, productId, storeUser: body.obfuscatedExternalAccountId, state: "purchased" };
}

export interface GoogleNotification {
  notificationType: number;
  purchaseToken?: string;
  productId?: string;
  packageName?: string;
  messageId?: string;
}

/** RTDN arrives as a Pub/Sub push: { message: { data: base64, messageId } }. */
export function parseGoogleNotification(body: unknown): GoogleNotification | null {
  const message = (body as { message?: { data?: string; messageId?: string } })?.message;
  if (!message?.data) return null;
  try {
    const decoded = JSON.parse(new TextDecoder().decode(
      Uint8Array.from(atob(message.data), (c) => c.charCodeAt(0))));
    const sub = decoded.subscriptionNotification ?? {};
    const voided = decoded.voidedPurchaseNotification ?? {};
    return {
      notificationType: Number(sub.notificationType ?? (voided.purchaseToken ? 13 : 0)),
      purchaseToken: String(sub.purchaseToken ?? voided.purchaseToken ?? decoded.oneTimeProductNotification?.purchaseToken ?? ""),
      productId: sub.productId ?? voided.productId,
      packageName: decoded.packageName,
      messageId: message.messageId,
    };
  } catch {
    return null;
  }
}
