# The entitlement service (model C)

Verifies a store transaction once, keeps the grant, and mints the short-lived HS256 token the gated
bookshop already knows how to check. The design — sequence diagrams, A1–A6 / E1–E5 / W1–W4 — is the
manual's [Store Purchases, Verified](https://kwiksher.com/cloud-sandbox/reference/advanced/bookstore/paid_iap/);
this README is the operator's half.

```
POST /entitlement            {user, platform, productId, receipt, identifier} -> 200 {token, expiresAt} | 403 | 409
GET  /entitlement?user=…     refresh -> 200 {token, expiresAt} | 403 not_entitled
POST /notifications/apple    ASSN V2 {signedPayload}     -> 204 (revokes)
POST /notifications/google   RTDN {message:{data}}       -> 204 (revokes)
GET  /health                 {ok, verifyMode, tokenTtl, apple, google}
```

## Run it locally, no store credentials

```bash
# staging (and local): the top-level [[kv_namespaces]] in wrangler.toml
npx wrangler kv namespace create GRANTS      # put the id there (a 32-hex placeholder is fine for --local)
cp .dev.vars.example .dev.vars               # AUTH_SECRET must equal the gate's
npx wrangler dev --ip 127.0.0.1 --port 8788 --local

# the gate, in the parent directory
cd .. && npx wrangler dev --ip 127.0.0.1 --port 8787 --local

# the whole chain, one command
node entitlement/scripts/proof.mjs
```

`VERIFY_MODE=debug` accepts the Simulator's synthetic transactions (a receipt that starts with
`DEBUG_RECEIPT_PREFIX`, default `debug`) and **refuses a real-looking receipt**, so a debug server can
never grant a live purchase. `VERIFY_MODE=live` verifies with Apple (`GET /inApps/v1/transactions/{id}`,
JWT signed with the `.p8`) or Google (`purchases.products.get`, service account) and answers **501
`verification_not_configured`** when a credential is missing — fail-closed, never a silent accept.

## Two namespaces, not one — and wrangler will not remind you

`wrangler deploy --env production` **does not inherit the top-level bindings.** The production
namespace is declared separately, as `[[env.production.kv_namespaces]]`:

```bash
npx wrangler kv namespace create GRANTS       # staging / local → the top-level binding
npx wrangler kv namespace create GRANTS_PROD  # production     → [[env.production.kv_namespaces]]
```

Both ids belong in `wrangler.toml`; the production block carries its own comment saying so. Getting
this wrong has two shapes, and the quieter one is worse: no binding at all fails loudly on the first
purchase, while a production Worker still bound to the *staging* namespace writes real grants into a
namespace staging wipes — a customer's restore then finds nothing, and no test would have noticed.

## What is verified here, and what needs credentials

| | debug | live |
| --- | --- | --- |
| purchase → token → gate 200 | **verified** (`scripts/proof.mjs`) | needs Apple/Google credentials |
| idempotent replay, 409 for another subject | **verified** | same code path |
| refund notification → grant gone → refresh 403 | **verified** (both Apple and Google shapes) | Apple needs the `.p8`; ASSN *chain* verification is required and not implemented here (live answers 501 rather than trusting an unsigned notification) |
| the gate refusing a refunded user's *old* token | not possible by design — see below | same |

**A refund takes effect when the token stops being renewed.** The gate is stateless: it checks a
signature and an expiry, so a token issued before the refund keeps working until `exp`. That is why
`TOKEN_TTL` is the revocation latency, and why the proof asserts the surviving token out loud instead
of pretending it fails.

## Identity, and what it bounds

The service keys grants to `user`. This sample has no login, so `App/entitlement.lua` makes a
per-install id at first launch. That is enough to stop a *receipt* being replayed to another install
only when the service also binds the grant to the store's own account — Apple `appAccountToken`,
Google `obfuscatedExternalAccountId` — which it records as `storeUser` whenever the store provides
one. A deployment with real accounts should use the account id as `user` and treat `storeUser` as a
cross-check.
