#!/usr/bin/env node
// The whole model-C chain, against services you are already running — nothing but node:
//
//   # terminal 1: the gate (cloudflare/)
//   npx wrangler dev --ip 127.0.0.1 --port 8787
//   # terminal 2: the entitlement service (cloudflare/entitlement/)
//   npx wrangler dev --ip 127.0.0.1 --port 8788 --local
//   # then
//   node entitlement/scripts/proof.mjs
//
// Purchase (debug) -> token -> the gate answers 200 -> replay is idempotent, a second subject is
// refused -> a refund notification revokes the grant -> refresh answers 403 -> the gate answers 401
// when the app has no token. It also says out loud what a stateless gate cannot do: a token already
// issued stays valid until it expires, which is why TOKEN_TTL is the revocation latency.

const arg = (name, dflt) => {
  const i = process.argv.indexOf(`--${name}`);
  return i === -1 ? dflt : process.argv[i + 1];
};

const ENT = arg("ent", "http://127.0.0.1:8788");
const GATE = arg("gate", "http://127.0.0.1:8787");
const PRODUCT = arg("product", "bookOne");
const USER = arg("user", `u_proof_${Date.now().toString(36)}`);
const OTHER = `${USER}_other`;
const TXN = `debug-${Date.now()}`;

let failures = 0;
const step = (ok, label, detail) => {
  if (!ok) failures++;
  console.log(`${ok ? "PASS" : "FAIL"}  ${label}${detail ? "  — " + detail : ""}`);
  return ok;
};

const call = async (url, init) => {
  const res = await fetch(url, init);
  const text = await res.text();
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    body = text;
  }
  return { status: res.status, body };
};

const post = (url, body) =>
  call(url, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

const gate = (token) =>
  call(`${GATE}/bookshop/${PRODUCT}/assets.json`, token ? { headers: { authorization: `Bearer ${token}` } } : {});

// 1. health, so a refusal later cannot be blamed on the wrong mode
const health = await call(`${ENT}/health`);
step(health.status === 200 && health.body.verifyMode === "debug",
  "entitlement service is up in debug mode", `status ${health.status}, mode ${health.body?.verifyMode}`);

// 2. a debug purchase becomes a token
const purchase = await post(`${ENT}/entitlement`, {
  user: USER, platform: "apple", productId: PRODUCT, receipt: `debug:${TXN}`, identifier: TXN,
});
step(purchase.status === 200 && typeof purchase.body.token === "string",
  "purchase -> 200 with a token", `status ${purchase.status}${purchase.body?.error ? ", " + purchase.body.error : ""}`);
const token = purchase.body.token;
step(token && JSON.parse(Buffer.from(token.split(".")[1], "base64url")).sub === PRODUCT,
  "the token is scoped to the book", token ? "sub=" + JSON.parse(Buffer.from(token.split(".")[1], "base64url")).sub : "no token");

// 3. the gate accepts that token and refuses anonymity
const ok = await gate(token);
step(ok.status === 200, "gate + token -> 200", `status ${ok.status}`);
const anon = await gate(null);
step(anon.status === 401, "gate without a token -> 401", `status ${anon.status}`);

// 4. idempotency and replay
const again = await post(`${ENT}/entitlement`, {
  user: USER, platform: "apple", productId: PRODUCT, receipt: `debug:${TXN}`, identifier: TXN,
});
step(again.status === 200, "the same transaction again -> 200 (idempotent)", `status ${again.status}`);
const replay = await post(`${ENT}/entitlement`, {
  user: OTHER, platform: "apple", productId: PRODUCT, receipt: `debug:${TXN}`, identifier: TXN,
});
step(replay.status === 409, "the same transaction for another subject -> 409", `status ${replay.status}`);

// 5. a refund notification revokes the grant — the platform that sold it answers for it.
// The JWS is unsigned on purpose: in debug the service accepts a notification it can parse, and in
// live it answers 501 rather than trusting one it cannot verify.
const b64url = (obj) => Buffer.from(JSON.stringify(obj)).toString("base64url");
const jws = (payload) => `${b64url({ alg: "ES256" })}.${b64url(payload)}.proof`;
const refund = await post(`${ENT}/notifications/apple`, {
  signedPayload: jws({
    notificationType: "REFUND",
    notificationUUID: `proof-${TXN}`,
    data: { transactionId: TXN, originalTransactionId: TXN, bundleId: "com.kwiksher.bookshop" },
  }),
});
step(refund.status === 204, "refund notification (apple) -> 204", `status ${refund.status}`);

// 5b. the same for a Google purchase, so both notification paths are exercised
const GTXN = `gdebug-${Date.now()}`;
const bought = await post(`${ENT}/entitlement`, {
  user: `${USER}_g`, platform: "google", productId: PRODUCT, receipt: `debug:${GTXN}`, identifier: GTXN,
});
const revoked = await post(`${ENT}/notifications/google`, {
  message: {
    messageId: `proof-g-${GTXN}`,
    data: Buffer.from(JSON.stringify({
      packageName: "com.kwiksher.bookshop",
      eventTimeMillis: String(Date.now()),
      voidedPurchaseNotification: { purchaseToken: GTXN, productId: PRODUCT, orderId: GTXN },
    })).toString("base64"),
  },
});
const grefresh = await call(`${ENT}/entitlement?user=${encodeURIComponent(USER + "_g")}&book=${PRODUCT}`);
step(bought.status === 200 && revoked.status === 204 && grefresh.status === 403,
  "google purchase -> refund (RTDN) -> refresh 403",
  `purchase ${bought.status}, notification ${revoked.status}, refresh ${grefresh.status}`);

// 6. refresh now answers 403, and the app is back to no token -> 401
const refresh = await call(`${ENT}/entitlement?user=${encodeURIComponent(USER)}&book=${PRODUCT}`);
step(refresh.status === 403 && refresh.body?.error === "not_entitled",
  "refresh after the refund -> 403 not_entitled", `status ${refresh.status}, ${JSON.stringify(refresh.body)}`);
const anon2 = await gate(null);
step(anon2.status === 401, "no token after the refund -> gate 401", `status ${anon2.status}`);

// 7. the honest limit of a stateless gate: an already-issued token stays valid until it expires
const stillValid = await gate(token);
step(stillValid.status === 200,
  "the token issued before the refund still works (by design until exp)",
  `status ${stillValid.status} — revocation latency equals TOKEN_TTL`);

console.log(`\n${failures ? failures + " failed" : "all " + "steps passed"} · user ${USER} · txn ${TXN}`);
process.exit(failures ? 1 : 0);
