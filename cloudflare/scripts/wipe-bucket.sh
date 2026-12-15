#!/usr/bin/env bash
# Delete what upload.sh put in a bucket. There is no lifecycle rule on these buckets, so nothing
# expires a book by accident — which also means nothing removes one by accident.
#
#   scripts/wipe-bucket.sh --local  bookshop-sandbox
#   scripts/wipe-bucket.sh --remote bookshop-sandbox
#   scripts/wipe-bucket.sh --remote bookshop bookshop --i-mean-production
#
# The key list comes from the packed tree, because wrangler has no `r2 object list`.
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET="${1:?first argument must be --local or --remote}"
BUCKET="${2:?second argument must be the bucket name}"
CONFIRM="${3:-}"
SERVER="${SERVER:-../BookServer/bookshop}"

case "$TARGET" in --local|--remote) ;; *) echo "first argument must be --local or --remote" >&2; exit 2 ;; esac
case "$BUCKET" in
  bookshop-sandbox) ;;
  bookshop)
    [[ "$CONFIRM" == "--i-mean-production" ]] || {
      echo "refusing to wipe the production bucket 'bookshop' without --i-mean-production" >&2; exit 2; } ;;
  *) echo "unknown bucket '$BUCKET' (expected bookshop-sandbox or bookshop)" >&2; exit 2 ;;
esac

[[ -d "$SERVER" ]] || { echo "no bookshop at $SERVER" >&2; exit 2; }

if [[ -z "${WRANGLER:-}" ]]; then
  if command -v wrangler >/dev/null 2>&1; then WRANGLER=wrangler; else WRANGLER="npx --yes wrangler@4"; fi
fi
read -r -a W <<< "$WRANGLER"

n=0
while IFS= read -r f; do
  key="bookshop/${f#"$SERVER"/}"
  "${W[@]}" r2 object delete "$BUCKET/$key" "$TARGET" >/dev/null 2>&1 || true
  n=$((n+1))
done < <(find "$SERVER" -type f | sort)

echo "deleted $n objects from $BUCKET ($TARGET)"
