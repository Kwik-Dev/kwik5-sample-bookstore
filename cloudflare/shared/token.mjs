// The token format, in one place: the gate's test-bed minter (scripts/mint.mjs) and the
// entitlement service must agree on it, or the gate accepts what the service never issued.
//
// Only the *format* lives here. The HMAC itself comes from the caller, because the two callers run
// in different runtimes: node:crypto in mint.mjs, WebCrypto in the Worker. Both hand in
// `sign(data: Uint8Array) -> Uint8Array`, so there is one claim builder and one encoder.

const enc = new TextEncoder();

export function b64url(bytes) {
  let s = "";
  for (const b of new Uint8Array(bytes)) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function b64urlDecode(text) {
  const b = text.replace(/-/g, "+").replace(/_/g, "/");
  const padded = b + "=".repeat((4 - (b.length % 4)) % 4);
  const raw = atob(padded);
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

/**
 * Claims for a book: sub = the book, uid = who may read it, iat/exp in seconds.
 * `exp` is sized to the largest download the store makes, not the smallest: a book's biggest page
 * archive in the reference sample is ~2 MB, and the store may fetch several in a row.
 */
export function claimsFor({ sub, uid, ttl, now = Math.floor(Date.now() / 1000) }) {
  return { sub, uid, iat: now, exp: now + Number(ttl) };
}

/** HS256 JWT from claims and a signer. `sub` must be the string the Worker checks against the path. */
export async function mintToken({ secret, claims, sign }) {
  const header = b64url(enc.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const payload = b64url(enc.encode(JSON.stringify(claims)));
  const body = `${header}.${payload}`;
  const signature = await sign(secret, enc.encode(body));
  return `${body}.${b64url(signature)}`;
}

/** Split a JWT without verifying it: { header, payload, signingInput, signature }. */
export function split(token) {
  const parts = String(token || "").split(".");
  if (parts.length !== 3) return null;
  const [h, p, s] = parts;
  const json = (t) => JSON.parse(new TextDecoder().decode(b64urlDecode(t)));
  try {
    return { header: json(h), payload: json(p), signingInput: `${h}.${p}`, signature: b64urlDecode(s) };
  } catch {
    return null;
  }
}
