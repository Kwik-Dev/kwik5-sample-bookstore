#!/usr/bin/env python3
"""Cut the PNGs a PSD build wrote into the Solar2D app at @1x / @2x / @4x.

`kwik script run create_layered_psd <page.layers.yaml> <page.psd>` writes one PNG per
layer at PSD pixel size (`Photoshop/<book>/png/<layer>.png`, 1920x1280 space, i.e. @4x
of the 480x320 content). The runtime wants three sizes per layer, because `imageSuffix`
in `config.lua` picks @2x on a 2x window and @4x on a 4x one:

    <assets>/<layer>.png     @1x — PSD px / 4 — the 480x320 content size
    <assets>/<layer>@2x.png  @2x — PSD px / 2
    <assets>/<layer>@4x.png  @4x — PSD px, exactly what the PSD build wrote

    # every layer of the file
    python3 Scripts/cut_plates.py Photoshop/bookTOC/png \\
                                  Solar2D/App/bookTOC/assets/images/textLabels

    # only some of them (repeat for a second destination)
    python3 Scripts/cut_plates.py Photoshop/bookTOC/png \\
                                  Solar2D/App/bookTOC/assets/images/table \\
                                  nameBookFree nameBookOne

Layers not named on the command line are all cut. A name that is not in the source
directory is an error, so a typo cannot silently ship a missing plate.
"""

from __future__ import annotations

import os
import sys

from PIL import Image


def cut(src_dir: str, out_dir: str, names: list[str]) -> int:
    os.makedirs(out_dir, exist_ok=True)
    if not names:
        names = sorted(
            f[: -len(".png")] for f in os.listdir(src_dir) if f.endswith(".png")
        )
    missing = [n for n in names if not os.path.exists(os.path.join(src_dir, n + ".png"))]
    if missing:
        sys.exit(f"{src_dir}: no such layer png: {', '.join(missing)}")

    for name in names:
        img = Image.open(os.path.join(src_dir, name + ".png")).convert("RGBA")
        w, h = img.size
        for suffix, div in (("", 4), ("@2x", 2), ("@4x", 1)):
            out = os.path.join(out_dir, f"{name}{suffix}.png")
            if div == 1:
                img.save(out)
            else:
                img.resize((max(1, w // div), max(1, h // div)), Image.LANCZOS).save(out)
            print(f"  {out}  {max(1, w // div)}x{max(1, h // div)}")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__.strip().splitlines()[-6], file=sys.stderr)
        return 2
    return cut(argv[0], argv[1], argv[2:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
