#!/usr/bin/env node
// Mint an HS256 token for the gated bookshop test bed.
//
//   node scripts/mint.mjs                       # valid for bookOne, 1h
//   node scripts/mint.mjs --sub bookOne --ttl 3600
//   node scripts/mint.mjs --expired             # exp in the past  -> expect 403 + one retry
//   node scripts/mint.mjs --bad-signature       # wrong secret     -> expect 401, no retry
//
// The secret is read from $AUTH_SECRET, else .dev.vars. The token *format* comes from
// shared/token.mjs, which the entitlement service uses too: two minters that agree on the bytes
// but not on the claims is exactly the bug this file exists to prevent.
import { createHmac } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { claimsFor, mintToken } from "../../shared/token.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const argv = process.argv.slice(2);
const opt = (name, dflt) => {
  const i = argv.indexOf(`--${name}`);
  return i === -1 ? dflt : argv[i + 1];
};
const flag = (name) => argv.includes(`--${name}`);

function secretFromDevVars() {
  try {
    for (const line of readFileSync(join(here, "..", ".dev.vars"), "utf8").split("\n")) {
      const m = /^\s*AUTH_SECRET\s*=\s*(.+?)\s*$/.exec(line);
      if (m) return m[1];
    }
  } catch {}
  return "";
}

const secret = process.env.AUTH_SECRET || secretFromDevVars();
if (!secret) {
  console.error("no AUTH_SECRET (env or .dev.vars)");
  process.exit(2);
}

const sub = opt("sub", "bookOne");
const ttl = Number(opt("ttl", "3600"));
const claims = claimsFor({ sub, uid: opt("uid", "dev"), ttl });
if (flag("expired")) claims.exp = claims.iat - 60;
const key = flag("bad-signature") ? `${secret}-wrong` : secret;

const token = await mintToken({
  secret: key,
  claims,
  sign: async (k, data) => new Uint8Array(createHmac("sha256", k).update(data).digest()),
});
process.stdout.write(`${token}\n`);
