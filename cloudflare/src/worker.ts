// Gated bookshop — paid books served from Cloudflare R2 buckets (`bookshop` production,
// `bookshop-sandbox` test bed). This is the reference implementation for the manual's
// "A private bookshop" section (kwik5-document, advanced/bookstore/server.md).
//
// Storage model: the object key is the request path without its leading slash, so
//   GET /bookshop/bookOne/assets.json  ->  bucket object `bookshop/bookOne/assets.json`
// The bucket is never public and has no lifecycle rule; this Worker is the only way in.
//
// The status contract is the one the plugin implements, and nothing here may blur it:
//
//   200  the object
//   401  no credentials / credentials refused  -> plugin does NOT retry, dialog shows
//        "authorization failed, HTTP 401"; the book stays unreachable and must never
//        fall through to the buy flow
//   403  token rejected but a fresh one may work -> plugin calls book.auth(book) again and
//        retries EXACTLY once
//   404  no such object (must not be confused with 403)
//
// GATE_MODE makes the two interesting legs reachable without waiting for a real expiry:
//   strict      (default) validate the token, nothing else
//   forbid-once the first sighting of a token+path answers 403, the second answers normally,
//               so the retry-once path is observable end to end
//   reject-all  answer 401 always, so the no-retry path is observable end to end

type BucketObject = {
  body: ReadableStream;
  size: number;
  httpEtag: string;
};

type Env = {
  BOOKS: {
    get(key: string): Promise<BucketObject | null>;
  };
  AUTH_SECRET: string;
  GATE_MODE?: string;
};

const seenOnce = new Set<string>();

const CONTENT_TYPES: Record<string, string> = {
  json: "application/json; charset=utf-8",
  zip: "application/zip",
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  mp3: "audio/mpeg",
  m4a: "audio/mp4",
  wav: "audio/wav",
  txt: "text/plain; charset=utf-8",
};

function b64urlToBytes(s: string): Uint8Array {
  const pad = s.length % 4 === 0 ? "" : "=".repeat(4 - (s.length % 4));
  const bin = atob(s.replace(/-/g, "+").replace(/_/g, "/") + pad);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

type Verdict = { ok: true } | { ok: false; status: 401 | 403; why: string };

async function verify(token: string, secret: string, path: string): Promise<Verdict> {
  const parts = token.split(".");
  if (parts.length !== 3) return { ok: false, status: 401, why: "not a three-part token" };
  let payload: any;
  try {
    payload = JSON.parse(new TextDecoder().decode(b64urlToBytes(parts[1])));
  } catch {
    return { ok: false, status: 401, why: "payload is not JSON" };
  }

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  const good = await crypto.subtle.verify(
    "HMAC",
    key,
    b64urlToBytes(parts[2]),
    new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
  );
  // A bad signature is a token the client should NOT be able to fix by asking for another
  // one — that is a 401, not a 403. Expiry and the forbid-once mode are the 403 legs.
  if (!good) return { ok: false, status: 401, why: "signature does not verify" };

  if (typeof payload.exp === "number" && payload.exp * 1000 <= Date.now()) {
    return { ok: false, status: 403, why: `expired at ${new Date(payload.exp * 1000).toISOString()}` };
  }
  // A token is scoped to one book by `sub`, unless it says `bookshop`, which covers the whole
  // shop (the path /bookshop/<book>/… contains it). Scoping is why a bookOne token cannot read
  // bookFree: the test bed should fail loudly if a per-book token is ever reused.
  if (payload.sub && typeof payload.sub === "string" && !path.includes(payload.sub)) {
    return { ok: false, status: 403, why: `token is for ${payload.sub}, not this book` };
  }
  return { ok: true };
}

function deny(status: number, why: string): Response {
  return new Response(`${status} ${why}\n`, {
    status,
    headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" },
  });
}

function contentTypeFor(key: string): string {
  const ext = key.slice(key.lastIndexOf(".") + 1).toLowerCase();
  return CONTENT_TYPES[ext] || "application/octet-stream";
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const mode = (env.GATE_MODE || "strict").trim();

    if (!url.pathname.startsWith("/bookshop/")) {
      return deny(404, `no such object: ${url.pathname}`);
    }

    if (mode === "reject-all") {
      console.log(`401 ${url.pathname} (reject-all)`);
      return deny(401, "authorization refused");
    }

    const header = request.headers.get("Authorization") || "";
    const m = /^Bearer\s+(.+)$/i.exec(header);
    if (!m) {
      console.log(`401 ${url.pathname} (no bearer token)`);
      return deny(401, "authorization required");
    }

    const verdict = await verify(m[1].trim(), env.AUTH_SECRET, url.pathname);
    if (!verdict.ok) {
      console.log(`${verdict.status} ${url.pathname} (${verdict.why})`);
      return deny(verdict.status, verdict.why);
    }

    // Key = path without the leading slash. Only /bookshop/ reaches here, so a request can
    // never address `art/…` or any other prefix that happens to live in another bucket.
    const key = url.pathname.replace(/^\/+/, "");

    // 404 is settled BEFORE the forbid-once trick, so a missing book is never reported as a
    // 403 in that mode — the plugin treats 403 as "retry with a fresh token" and a 404 as
    // "this book is not here", and the two must not blur.
    const object = await env.BOOKS.get(key);
    if (!object) {
      console.log(`404 ${url.pathname}`);
      return deny(404, `no such object: ${key}`);
    }

    if (mode === "forbid-once") {
      const seenKey = `${url.pathname}|${m[1].slice(-12)}`;
      if (!seenOnce.has(seenKey)) {
        seenOnce.add(seenKey);
        console.log(`403 ${url.pathname} (forbid-once: first sighting)`);
        return deny(403, "token not yet valid (forbid-once)");
      }
      console.log(`200 ${url.pathname} (forbid-once: retry accepted)`);
    } else {
      console.log(`200 ${url.pathname}`);
    }

    return new Response(object.body, {
      status: 200,
      headers: {
        "content-type": contentTypeFor(key),
        "content-length": String(object.size),
        etag: object.httpEtag,
        // Gated responses: cache them only in the client that holds the token, never in a
        // shared proxy that could then hand them to someone without one.
        "cache-control": "private, max-age=0, must-revalidate",
      },
    });
  },
};
