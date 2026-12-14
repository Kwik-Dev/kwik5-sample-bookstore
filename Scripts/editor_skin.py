#!/usr/bin/env python3
"""Install the 960x640 editor skin the bookstore samples want, and select it.

The pages are 480x320 (3:2). The stock Kwik editor skins are 960x590, and Solar2D
fills that with `scale = "adaptive"`, so 25 px are cropped off the top and the bottom
of every page — which is where the library's status line and the Restore plate sit.

This writes ``~/Library/Application Support/Corona/Simulator/Skins/kwikEditorBookstore.lua``
and points the Simulator's remembered skin at it. Solar2D applies `build.settings`'
landscape orientation as a 90 degree rotation to the declared skin, so the skin
declares 640x960 and opens as 960x640 — exactly 480x320 at scale 2, no crop.

    kwik script run --script Scripts/editor_skin.py editor_skin
    kwik run                 # or: kwik run --skin kwikEditorBookstore

The script is macOS-only and idempotent; pass ``--uninstall`` to remove the skin file
(the Simulator's preference is left alone — switch it in the Simulator's own menu).
"""

from __future__ import annotations

import os
import subprocess
import sys

SKIN_NAME = "kwikEditorBookstore"
SKIN = """-- 960x640 editor window for the bookstore samples (installed by Scripts/editor_skin.py).
--
-- Solar2D applies build.settings' landscape orientation as a 90 degree rotation to
-- whatever the skin declares, so a skin that declares 640x960 opens as a 960x640
-- window. 960x640 is exactly 3:2, which is the pages' 480x320 content at scale 2, so
-- `scale = "adaptive"` fills it instead of cropping 25 px off the top and the bottom
-- (the stock Kwik skins are 960x590: the status line and the Restore plate sit on the
-- clipped edge).
simulator =
{
\tscreenWidth = 640,
\tscreenHeight = 960,
\tiosPointWidth = 640,
\tiosPointHeight = 960,
\tdisplayManufacturer = "Kwiksher",
\tdisplayName = "Kwik Bookstore 960x640",
\tdeviceImage = nil,
\twindowTitleBarName = "Kwik Editor Bookstore 960x640",
}
"""


def skin_dir() -> str:
    return os.path.expanduser("~/Library/Application Support/Corona/Simulator/Skins")


def main(argv: list[str]) -> int:
    uninstall = "--uninstall" in argv
    path = os.path.join(skin_dir(), SKIN_NAME + ".lua")

    if uninstall:
        if os.path.exists(path):
            os.remove(path)
            print(f" removed {path}")
        return 0

    if sys.platform != "darwin":
        print("editor_skin: the Solar2D Simulator skins are macOS-only", file=sys.stderr)
        return 2

    os.makedirs(skin_dir(), exist_ok=True)
    with open(path, "w") as fh:
        fh.write(SKIN)
    print(f" wrote {path}")

    # The Simulator remembers the skin in its preferences and ignores `-skin` once it
    # has one, so select it here too.
    subprocess.run(
        ["defaults", "write", "com.coronalabs.Corona_Simulator", "skin", "-string", SKIN_NAME],
        check=False,
    )
    print(f" selected {SKIN_NAME} (defaults read com.coronalabs.Corona_Simulator skin)")
    print(" restart the Simulator to apply it: kwik run")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
