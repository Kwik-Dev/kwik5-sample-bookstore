# Grants: the storage, and the same thing as SQL

The service keeps three kinds of key in one KV namespace (`GRANTS`) *per environment*: the local /
staging namespace bound at the top level of `wrangler.toml`, and a separate production namespace bound
by `[[env.production.kv_namespaces]]` — wrangler does not inherit a binding into an environment, so
the production id is declared again there. This note describes the keys, which are the same in both;
nothing here is shared between them. This file is the migration: the
shape is small enough to read in one screen, and small enough that moving to D1 later is a
translation rather than a redesign.

| key | value | written by | why |
| --- | --- | --- | --- |
| `txn:<platform>:<identifier>` | `{ user, productId, platform, identifier, at, storeUser }` | `POST /entitlement` | idempotency (a restore replays the same transaction) and revocation (a refund names the transaction) |
| `user:<uid>` | `["bookOne", …]` | `POST /entitlement` | "does this person own this book" — the question the refresh endpoint asks |
| `notif:<platform>:<id>` | `"1"` | notifications | store notifications are retried; a revoke must not run twice (30-day TTL) |

`<identifier>` is the store's own transaction id: Apple's `transactionId`, Google's `purchaseToken`
(which is exactly what an RTDN names, so the refund path needs no mapping table).

## As SQL, if this grows into D1

```sql
CREATE TABLE grants (
  platform    TEXT NOT NULL,          -- 'apple' | 'google'
  identifier  TEXT NOT NULL,          -- transactionId / purchaseToken
  user_id     TEXT NOT NULL,          -- the subject the app authenticated as
  product_id  TEXT NOT NULL,          -- 'bookOne'
  store_user  TEXT,                   -- Apple appAccountToken / Google obfuscatedExternalAccountId
  granted_at  INTEGER NOT NULL,
  revoked_at  INTEGER,                -- revocation deletes the row; the column exists only if you want history
  PRIMARY KEY (platform, identifier)
);
CREATE UNIQUE INDEX grants_user_product ON grants(user_id, product_id) WHERE revoked_at IS NULL;
```

The unique index is the KV `409 already_entitled` branch: one live grant per (user, product), however
many transactions restore it.

## What KV costs you, honestly

KV is eventually consistent (up to ~60 s between colos). A purchase in Tokyo and a refresh in
Frankfurt can disagree for a minute. That is acceptable for a book download and not acceptable if you
ever gate something that must revoke instantly; the answer then is D1 (or a Durable Object) with the
same keys, not a bigger TTL.
