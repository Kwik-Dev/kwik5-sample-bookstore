#!/usr/bin/env node
// The two configuration refusals, black-box against a running service:
//
//   npx wrangler dev --ip 127.0.0.1 --port 8788 --local --var 'PRODUCTS: '
//   node scripts/test-config.mjs --expect products_not_configured
//
//   npx wrangler dev --ip 127.0.0.1 --port 8788 --local
//   node scripts/test-config.mjs --expect granted
//
// An empty PRODUCTS is a configuration error, not a wildcard: a live deployment that loses the
// allow-list must refuse to grant, not grant whatever a store happens to verify. And the refusal
// has to be visible in /health, because that is where an operator looks before blaming the store.

const arg = (name, dflt) => {
  const i = process.argv.indexOf(`--${name}`);
  return i === -1 ? dflt : process.argv[i + 1];
};
const ENT = arg("ent", "http://127.0.0.1:8788");
const expect = arg("expect", "granted");
const PRODUCT = arg("product", "bookOne");

let failures = 0;
const step = (ok, label, detail) => {
  if (!ok) failures++;
  console.log(`${ok ? "PASS" : "FAIL"}  ${label}${detail ? "  — " + detail : ""}`);
};

const call = async (url, init) => {
  const res = await fetch(url, init);
  const text = await res.text();
  let body;
  try { body = JSON.parse(text); } catch { body = text; }
  return { status: res.status, body };
};
const buy = (productId) => call(`${ENT}/entitlement`, {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({
    user: `u_cfg_${Date.now().toString(36)}`,
    platform: "apple",
    productId,
    receipt: `debug:cfg-${productId}`,
    identifier: `cfg-${productId}-${Date.now()}`,
  }),
});

const health = await call(`${ENT}/health`);
console.log("health:", JSON.stringify(health.body));
step(expect === "products_not_configured" ? health.status === 503 : health.status === 200,
  `/health is ${expect === "products_not_configured" ? "503 with reasons" : "200"}`,
  `status ${health.status}`);

if (expect === "products_not_configured") {
  step(Array.isArray(health.body.problems) &&
    health.body.problems.some((p) => String(p).includes("PRODUCTS is empty")),
    "/health names the empty allow-list", JSON.stringify(health.body.problems));
  const refused = await buy(PRODUCT);
  step(refused.status === 503 && refused.body?.error === "products_not_configured",
    "an empty PRODUCTS refuses the purchase -> 503 products_not_configured",
    `status ${refused.status}, ${JSON.stringify(refused.body)}`);
} else {
  const listed = await buy(PRODUCT);
  step(listed.status === 200 && typeof listed.body?.token === "string",
    `the listed product (${PRODUCT}) is granted -> 200`,
    `status ${listed.status}${listed.body?.error ? ", " + listed.body.error : ""}`);
  const other = await buy("bookFree");
  step(other.status === 404 && other.body?.error === "unknown_product",
    "a product outside the list -> 404 unknown_product",
    `status ${other.status}, ${JSON.stringify(other.body)}`);
  step(Array.isArray(health.body.problems) && health.body.problems.length === 0,
    "/health reports no problems", JSON.stringify(health.body.problems));
  const ttl = health.body.tokenTtl;
  step(ttl && typeof ttl.ttl === "number" && ttl.ttl >= 60,
    "the token lifetime is stated, not defaulted", JSON.stringify(ttl));
}

console.log(`\n${failures ? failures + " failed" : "config checks passed"} (expect=${expect})`);
process.exit(failures ? 1 : 0);
