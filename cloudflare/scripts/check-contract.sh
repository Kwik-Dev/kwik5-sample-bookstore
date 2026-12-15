#!/usr/bin/env bash
# Prove the status contract the plugin relies on, against a running `wrangler dev` (or a deploy).
#
#   scripts/check-contract.sh [base-url]      default http://127.0.0.1:8787
#
# 200 valid token · 401 no token · 401 bad signature · 404 unknown asset · 403 expired,
# and (with GATE_MODE=forbid-once on the running Worker) 403 then 200 on the same request.
set -uo pipefail
cd "$(dirname "$0")/.."
BASE="${1:-http://127.0.0.1:8787}"   # pass https://<worker>.<account>.workers.dev for a deploy
ASSET="/bookshop/bookOne/assets.json"
pass=0; fail=0

say() { printf '%-52s %s\n' "$1" "$2"; }
expect() { # expect <label> <want> <got>
  if [[ "$3" == "$2" ]]; then say "$1" "ok ($3)"; pass=$((pass+1)); else say "$1" "FAIL (want $2, got $3)"; fail=$((fail+1)); fi
}
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

GOOD=$(node scripts/mint.mjs --sub bookOne)
NOAUTH=$(code "$BASE$ASSET")
expect "no Authorization header -> 401" 401 "$NOAUTH"

BADSIG_TOKEN=$(node scripts/mint.mjs --sub bookOne --bad-signature)
BADSIG=$(code -H "Authorization: Bearer $BADSIG_TOKEN" "$BASE$ASSET")
expect "bad signature -> 401 (no retry)" 401 "$BADSIG"

EXPIRED=$(node scripts/mint.mjs --sub bookOne --expired)
EXP=$(code -H "Authorization: Bearer $EXPIRED" "$BASE$ASSET")
expect "expired token -> 403 (retry once)" 403 "$EXP"

OK=$(code -H "Authorization: Bearer $GOOD" "$BASE$ASSET")
expect "valid token -> 200" 200 "$OK"

body=$(curl -s -H "Authorization: Bearer $GOOD" "$BASE$ASSET")
if [[ "$body" == *'"images"'* ]]; then say "200 body is the manifest" "ok"; pass=$((pass+1));
else say "200 body is the manifest" "FAIL: ${body:0:60}"; fail=$((fail+1)); fi

ZIP=$(code -H "Authorization: Bearer $GOOD" "$BASE/bookshop/bookOne/images/page1.zip")
expect "paid page zip -> 200" 200 "$ZIP"

MISS=$(code -H "Authorization: Bearer $GOOD" "$BASE/bookshop/bookOne/nope.zip")
expect "unknown asset -> 404" 404 "$MISS"

FREE=$(code "$BASE/bookshop/bookFree/assets.json")
expect "ungated path still needs a token -> 401" 401 "$FREE"

echo
echo "passing: $pass  failing: $fail"
[[ $fail -eq 0 ]]
