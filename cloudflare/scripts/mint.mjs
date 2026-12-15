#!/usr/bin/env node
// Mint an HS256 token for the gated bookshop test bed.
//
//   node scripts/mint.mjs                       # valid for bookOne, 1h
//   node scripts/mint.mjs --sub bookOne --ttl 3600
//   node scripts/mint.mjs --expired             # exp in the past  -> expect 403 + one retry
//   node scripts/mint.mjs --bad-signature       # wrong secret     -> expect 401, no retry
//
// The secret is read from $AUTH_SECRET, else .dev.vars.
import { createHmac } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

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
const now = Math.floor(Date.now() / 1000);

const b64url = (buf) => Buffer.from(buf).toString("base64url");
const header = b64url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
const payload = b64url(
  JSON.stringify({
    sub,
    iat: now,
    exp: flag("expired") ? now - 60 : now + ttl,
  }),
);
const signingInput = `${header}.${payload}`;
const key = flag("bad-signature") ? `${secret}-wrong` : secret;
const sig = b64url(createHmac("sha256", key).update(signingInput).digest());

process.stdout.write(`${signingInput}.${sig}\n`);
