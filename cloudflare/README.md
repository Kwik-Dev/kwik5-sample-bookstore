# A paid bookshop on Cloudflare

The Bookstore module can sell books instead of only downloading them, and that needs one thing the
samples' `python3 -m http.server` cannot give: a shop that is **not** world-readable, with a
credential per book. This directory is that shop, end to end — a Worker in front of private R2
buckets, plus the scripts that load books into them and the assertions for the contract the store
depends on.

The manual covers the same ground in
[Book Server → A private bookshop](https://kwiksher.com/guides/advanced/bookstore/server/) and
[Steps → step 8](https://kwiksher.com/guides/advanced/bookstore/steps/); this is the code.

## Why not just serve the folder

With `model.URL` alone the store sends **no request headers at all**, so every bookshop has to be
world-readable, and `productNames` is cosmetic: whoever reads the URL out of `assets.json` fetches
the zip. A book gets its own origin and its own credential —

```lua
-- Solar2D/App/bookstore.lua
model.books.bookOne = {
  url  = "https://<worker>.<account>.workers.dev/bookshop/",   -- PREFIX: <book><version>/ is appended
  auth = function(book) return { Authorization = "Bearer " .. mint(book) } end,
}
```

— and this Worker is what checks that header.

## What it costs, and what it is not

Two buckets, `Standard`, both inside R2's free tier at this size (the sample bookshop is 18 objects /
14 MB against 10 GB):

| bucket | for | expiry |
| --- | --- | --- |
| `bookshop` | production | **none** |
| `bookshop-sandbox` | this test bed | **none**; wipe with `scripts/wipe-bucket.sh` |

Books are **inventory, not artifacts**. Nothing from a book belongs in `art/`-style buckets whose
objects expire in 30 days, and neither bookshop bucket should ever carry a lifecycle rule: a book
that expires is one a customer can no longer download. The only lifecycle rule either bucket shows is
R2's automatic "abort incomplete multipart uploads after 7 days", which expires no objects.

## Prerequisites

```bash
node --version          # 20+, for npx and scripts/mint.mjs
npx wrangler@4 --version   # or a global `wrangler`; WRANGLER=/path/to/wrangler overrides both
```

Authentication comes in two kinds, and they are not interchangeable:

| credential | how | can it |
| --- | --- | --- |
| OAuth session | `npx wrangler login` | create buckets, upload objects, `secret put`, deploy — account-level |
| `CLOUDFLARE_API_TOKEN` | `export CLOUDFLARE_API_TOKEN=…` | deploy and `secret put`; needs `Workers R2 Storage: Edit` for buckets and uploads |

`npx wrangler whoami` says which is in force. The env var **wins** over the OAuth session when both
are set, so `unset CLOUDFLARE_API_TOKEN` before using `login`.

## 1. The buckets

```bash
npx wrangler r2 bucket create bookshop-sandbox
npx wrangler r2 bucket create bookshop                 # production, when you ship
```

Dashboard equivalent: **R2 → Create bucket → Standard**. `r2 bucket create` needs
`Workers R2 Storage: Edit`; a deploy-only token cannot do it.

Verify, and confirm nothing will expire a book:

```bash
npx wrangler r2 bucket list
npx wrangler r2 bucket lifecycle list bookshop-sandbox   # the automatic multipart rule only
```

## 2. The secret

The value the Worker will verify against: one 64-character hex string, kept in a git-ignored file.

```bash
openssl rand -hex 32 > .deploy-secret && chmod 600 .deploy-secret
```

**Already have a secret?** Write it there instead — the file holds the *bare value*, with no key name in
front of it:

```bash
printf '%s' 'YOUR-EXISTING-64-HEX-VALUE' > .deploy-secret
```

What the file contains (a fake value, one line, nothing else):

```console
$ cat .deploy-secret
4f3a9c1e77b2d0a5c8e61f04d9b73a2c5e08f1d6b4a97c3e2f5d81b0a6c4e93f
```

That string **is** `AUTH_SECRET`. The filename means nothing to Cloudflare — it is only where this
checkout keeps the value, so it can be pushed to the Worker (§4) and signed with again later. No `=`,
no `AUTH_SECRET=`, just the value; adding a key name here is the usual first mistake.

| file | contents | read by |
| --- | --- | --- |
| `.deploy-secret` | the bare 64-hex value | `wrangler secret put AUTH_SECRET` (§4), and `mint.mjs` for the deployed Worker |
| `.dev.vars` | `AUTH_SECRET=<value>` — name **and** value | `wrangler dev` only |

The **local** `.dev.vars` secret is a different value on purpose — a token minted from one answers
401 at the other, which is the first thing to suspect when `wrangler dev` rejects what the deployed
Worker accepts. For local work:

```bash
cp .dev.vars.example .dev.vars      # git-ignored; wrangler dev reports "Using secrets defined in .dev.vars"
```

### What `secret put` is actually asking for

`wrangler secret put` takes the **name**, and asks for the value separately — its own help says so:

```console
$ npx wrangler secret put --help
wrangler secret put <key>

POSITIONALS
  key  The variable name to be accessible in the Worker  [string] [required]
```

So the `AUTH_SECRET` in the command is the *key*, not the secret: it is the name the Worker reads as
`env.AUTH_SECRET`. The value is supplied afterwards, one of two ways, and both set exactly the same
thing:

```bash
npx wrangler secret put AUTH_SECRET                                        # paste it at the hidden prompt
printf '%s' "$(cat .deploy-secret)" | npx wrangler secret put AUTH_SECRET   # or feed the file in
```

```
? Enter a secret value: ********          ← hidden; this is where the 64 characters go
✨ Success! Uploaded secret AUTH_SECRET
```

Nothing needs to exist beforehand for the name to work — no shell variable, no `AUTH_SECRET=` line
anywhere. The name is only the argument; the value is only what you paste or pipe.

Neither file is read by the Worker at runtime: Cloudflare holds its own copy and injects
`env.AUTH_SECRET`. Delete `.deploy-secret` and the deployed shop keeps working — you simply lose the
ability to mint a token it accepts.

## 3. Upload the packed bookshop

```bash
cd ..                                    # the project root, so ../BookServer/bookshop resolves
kwik bookserver pack                     # writes BookServer/bookshop/<book>/…
cd cloudflare
./scripts/upload.sh --remote             # -> bookshop-sandbox
./scripts/upload.sh --remote --bucket bookshop     # production
```

The object key is the request path minus its leading slash, so the store's URLs and the bucket layout
are the same thing:

```
GET /bookshop/bookOne/assets.json       -> bookshop/bookOne/assets.json
GET /bookshop/bookOne/images/page1.zip  -> bookshop/bookOne/images/page1.zip
GET /bookshop/bookOne/bg.png            -> bookshop/bookOne/bg.png
```

## 4. Deploy the Worker

```bash
npx wrangler deploy                                    # -> kwik-bookshop.<account>.workers.dev
npx wrangler secret put AUTH_SECRET                    # paste the .deploy-secret value
npx wrangler secret list                               # names only, never values

# production
npx wrangler secret put AUTH_SECRET --env production
npx wrangler deploy --env production                   # -> kwik-bookshop, bound to `bookshop`
```

Then point the book at it with the **prefix** (`…/bookshop/`) and a credential that can expire.

## The contract, and how to prove it

| request | Worker answers | what the store does |
| --- | --- | --- |
| no `Authorization` header | **401** | no retry; the book reads as *unreachable*, never as "not purchased", and the dialog shows the message |
| token rejected or expired | **403** | calls `auth(book)` again and retries **exactly once** |
| object really is missing | **404** | fails that book only, never confused with 403 |
| valid token | **200** | the bytes, `content-type` from the extension |

```bash
node scripts/mint.mjs --sub bookOne --ttl 86400                          # local: .dev.vars secret
AUTH_SECRET=$(cat .deploy-secret) node scripts/mint.mjs --sub bookOne --ttl 86400   # the deployed Worker
node scripts/mint.mjs --sub bookOne --expired                            # expect 403, then one retry
node scripts/mint.mjs --sub bookOne --bad-signature                      # expect 401, no retry

npx wrangler dev --ip 127.0.0.1 --port 8787            # local Worker + local bucket
./scripts/upload.sh --local                            # into the dev simulator
./scripts/check-contract.sh                            # 8 assertions, all should pass
./scripts/check-contract.sh https://kwik-bookshop.<account>.workers.dev   # the deploy (AUTH_SECRET=… in env)
```

`GATE_MODE` makes the two interesting legs reachable without waiting for a real expiry:

```bash
npx wrangler dev --port 8787 --var GATE_MODE:forbid-once   # 403 then 200 on the same request
npx wrangler dev --port 8787 --var GATE_MODE:reject-all    # always 401, no retry
```

## Solar2D cannot mint the token

Solar2D has no HMAC-SHA256, so `auth(book)` cannot sign an HS256 token inside the app. Two shapes
work: `auth()` fetches a short-lived token from your own endpoint (one HTTP call per store fetch), or
`headers` carries a **static** token that does not expire — acceptable only when it is not a secret,
i.e. when the bucket it unlocks holds nothing worth paying for. The `mint.mjs` here is for testing
and for server-side minting, not for shipping inside an app.

## The entitlement service (model C)

`entitlement/` is a second Worker: it verifies a store transaction, keeps the grant in KV, and mints
the short-lived HS256 token this Worker already checks. Run the whole chain locally with nothing but
node:

```bash
node entitlement/scripts/proof.mjs      # purchase → token → gate 200 → refund → refresh 403 → 401
```

Its README states what debug mode proves and what needs Apple/Google credentials. The design is the
manual's *Store Purchases, Verified* (advanced/bookstore/paid_iap).
