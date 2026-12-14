#!/usr/bin/env python3
"""Pack a book's assets into BookServer/bookshop/<book>/ the way
``compress_assets/main.lua`` does, without needing the Solar2D Simulator.

``compress_assets`` is a Solar2D app: it shell-outs to a generated
``compress_assets_<book>.command`` which zips each page folder. That only runs on
a machine with the Simulator and a shell, so this script writes the same two
things the store fetches:

    bookshop/<book>/assets.json        { "<assetDir>": [ { "<page>": {date,size} }, … ] }
    bookshop/<book>/<assetDir>/<page>.zip
    bookshop/<book>/bg.png             the online thumbnail (page1 bg@4x)

assets.json is exactly the shape ``downloadManager.saveDownloadablesAsJson()``
decodes, and ``date``/``size`` are the zip's mtime and byte size, so the store's
"is this update available" test works.

    python3 BookServer/pack_assets.py bookFree bookOne
    python3 -m http.server 8080 --directory BookServer
"""

from __future__ import annotations

import json
import os
import sys
import zipfile

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APPS = os.path.join(PROJECT, "Solar2D", "App")
SERVER = os.path.join(PROJECT, "BookServer", "bookshop")
ASSET_DIRS = ["audios", "sprites", "videos", "thumbnails", "particles", "PNGs", "WWW", "images"]


def pack(book: str) -> int:
    src_assets = os.path.join(APPS, book, "assets")
    out = os.path.join(SERVER, book)
    if not os.path.isdir(src_assets):
        print(f"{book}: no assets folder at {src_assets}")
        return 1
    os.makedirs(out, exist_ok=True)
    manifest: dict[str, list[dict[str, dict[str, int]]]] = {}
    packed = 0
    for asset in ASSET_DIRS:
        asset_dir = os.path.join(src_assets, asset)
        if not os.path.isdir(asset_dir):
            continue
        pages = sorted(
            d for d in os.listdir(asset_dir)
            if len(d) > 2 and os.path.isdir(os.path.join(asset_dir, d))
        )
        if not pages:
            continue
        os.makedirs(os.path.join(out, asset), exist_ok=True)
        entries = []
        for page in pages:
            zip_path = os.path.join(out, asset, f"{page}.zip")
            with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
                page_dir = os.path.join(asset_dir, page)
                for root, _dirs, files in os.walk(page_dir):
                    for name in files:
                        full = os.path.join(root, name)
                        # the archive is rooted at <page>/: the store extracts it into
                        # Application Support and then moves <page> to <book>/<asset>/
                        zf.write(full, os.path.join(page, os.path.relpath(full, page_dir)))
            st = os.stat(zip_path)
            entries.append({page: {"date": int(st.st_mtime), "size": st.st_size}})
            packed += 1
        manifest[asset] = entries

    with open(os.path.join(out, "assets.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh)

    bg = os.path.join(src_assets, "images", "page1", "bg@4x.png")
    if not os.path.exists(bg):
        bg = os.path.join(src_assets, "images", "page1", "bg.png")
    if os.path.exists(bg):
        with open(bg, "rb") as s, open(os.path.join(out, "bg.png"), "wb") as d:
            d.write(s.read())
    print(f"{book}: {packed} page archive(s), {len(manifest)} asset folder(s) -> {out}")
    return 0


if __name__ == "__main__":
    books = sys.argv[1:] or ["bookFree", "bookOne"]
    raise SystemExit(max(pack(b) for b in books))
