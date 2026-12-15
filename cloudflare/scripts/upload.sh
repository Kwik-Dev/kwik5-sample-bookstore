#!/usr/bin/env bash
# Upload the packed bookshop into the bookstore bucket.
#
#   scripts/upload.sh --local                  # the wrangler dev simulator (default)
#   scripts/upload.sh --remote                 # the real bucket, bookshop-sandbox
#   scripts/upload.sh --remote --bucket bookshop   # the production bucket
#   scripts/upload.sh --server /path/to/bookshop   # somewhere other than ../BookServer/bookshop
#
# The object key is the path relative to the bookshop root, so bookshop/bookOne/assets.json becomes
# the object `bookshop/bookOne/assets.json` — the same path the store requests.
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET="--local"
BUCKET="bookshop-sandbox"
SERVER="../BookServer/bookshop"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --remote|--local) TARGET="$1"; shift ;;
    --bucket) BUCKET="${2:?--bucket needs a name}"; shift 2 ;;
    --server) SERVER="${2:?--server needs a directory}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -d "$SERVER" ]] || {
  echo "no bookshop at $SERVER — pack it first:" >&2
  echo "  kwik bookserver pack            # writes <project>/BookServer/bookshop/" >&2
  exit 2
}

# `wrangler` if it is on PATH, otherwise the pinned major through npx. WRANGLER overrides both.
if [[ -z "${WRANGLER:-}" ]]; then
  if command -v wrangler >/dev/null 2>&1; then WRANGLER=wrangler; else WRANGLER="npx --yes wrangler@4"; fi
fi
read -r -a W <<< "$WRANGLER"

content_type() {
  case "${1##*.}" in
    json) echo "application/json; charset=utf-8" ;;
    zip)  echo "application/zip" ;;
    png)  echo "image/png" ;;
    jpg|jpeg) echo "image/jpeg" ;;
    mp3)  echo "audio/mpeg" ;;
    txt)  echo "text/plain; charset=utf-8" ;;
    *)    echo "application/octet-stream" ;;
  esac
}

n=0
while IFS= read -r -d '' f; do
  key="${f#"$SERVER"/}"
  # The bookshop root directory name is part of the key, so the URL keeps its /bookshop/ prefix
  # only when the tree itself is named bookshop/ — which `kwik bookserver pack` guarantees.
  key="bookshop/${key}"
  "${W[@]}" r2 object put "$BUCKET/$key" --file "$f" \
    --content-type "$(content_type "$f")" "$TARGET" >/dev/null
  n=$((n+1))
done < <(find "$SERVER" -type f -print0)

echo "uploaded $n objects to $BUCKET ($TARGET)"
echo "verify:  scripts/check-contract.sh"
