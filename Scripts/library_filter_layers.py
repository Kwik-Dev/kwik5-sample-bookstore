#!/usr/bin/env python3
"""Cut `Photoshop/bookTOC/libraryFilter.psd`'s png/ output into the library page.

`Scripts/create_layered_psd.py` writes one PNG per layer at PSD pixel size (1920x1280
space, i.e. @4x of the 480x320 content). The Solar2D side wants the same three sizes
the other library layers have — `<layer>.png` (@1x, content px), `<layer>@2x.png`,
`<layer>@4x.png` — plus one `layers/<layer>.lua` per layer, with `layerProps` in PSD
pixels. This script does both, so the PHP/Python track and the Simulator track cannot
drift.

    python3 Scripts/library_filter_layers.py

It rewrites the `-- $weight=N` comment in every library layer file from the page
model's own order (weight = len - 1 - index, 0 = front), which is the invariant
`layers2lua.py` maintains upstream.
"""

from __future__ import annotations

import os
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PNG_DIR = os.path.join(ROOT, "Photoshop/bookTOC/png")
PAGE = os.path.join(ROOT, "Solar2D/App/bookTOC")
IMG_DIR = os.path.join(PAGE, "assets/images/library")
LAYER_DIR = os.path.join(PAGE, "components/library/layers")
MODEL = os.path.join(PAGE, "library.lua")

# name -> (width, height, x, y) in PSD pixels; x/y are the layer centre, exactly as
# the YAML declares them
LAYERS = {
    "filterBar": (720, 88, 720, 66),
    "filterOn": (120, 8, 435, 102),
    "filterAll": (130, 48, 435, 62),
    "filterDownloaded": (220, 48, 605, 62),
    "filterNotPurchased": (320, 48, 875, 62),
}
KIND = {"filterBar": "pixel", "filterOn": "pixel"}
# the order they take after `bg` in the page model
ORDER = ["filterBar", "filterOn", "filterAll", "filterDownloaded", "filterNotPurchased"]

TEMPLATE = """-- $weight={weight}
--
local M = require("components.kwik.layer_image").new()

local layerProps = {{
  blendMode = "normal",
  height    =  {height},
  width     = {width},
  kind      = {kind},
  name      = "{name}",
  type      = "png",
  x         = {x},
  y         = {y},
  alpha     = 100/100,
}}

M.align       = ""
M.randXStart  = nil
M.randXEnd    = nil
M.randYStart  = nil
M.randYEnd    = nil
--
M.xScale     = nil
M.yScale     = nil
M.rotation   = nil
--
M.layerAsBg     = nil
M.isSharedAsset = nil
--
M:setProps(layerProps)
--
function M:init(UI)
  --local sceneGroup = UI.sceneGroup
\tif not self.isSharedAsset then
    self.imagePath = UI.page ..self.imageName
  end
end
--
function M:create(UI)
\tif not self.isSharedAsset then
    self.imagePath = UI.page ..self.imageName
  end
  local imageObj = self:createImage(UI)
  UI.layers[#UI.layers+1] = imageObj
end
--
function M:didShow(UI)
end
--
function M:didHide(UI)
end
--
function  M:destroy(UI)
end
--
return M
"""


def cut_images() -> None:
    os.makedirs(IMG_DIR, exist_ok=True)
    for name, (w, h, _x, _y) in LAYERS.items():
        src = os.path.join(PNG_DIR, f"{name}.png")
        img = Image.open(src).convert("RGBA")
        if img.size != (w, h):
            sys.exit(f"{src}: {img.size} != declared {w}x{h}")
        for suffix, div in (("", 4), ("@2x", 2), ("@4x", 1)):
            out = os.path.join(IMG_DIR, f"{name}{suffix}.png")
            if div == 1:
                img.save(out)
            else:
                img.resize((max(1, w // div), max(1, h // div)), Image.LANCZOS).save(out)
            print(f"  {os.path.relpath(out, ROOT)}  {max(1, w // div)}x{max(1, h // div)}")


def write_layers() -> None:
    os.makedirs(LAYER_DIR, exist_ok=True)
    for name, (w, h, x, y) in LAYERS.items():
        path = os.path.join(LAYER_DIR, f"{name}.lua")
        with open(path, "w") as fh:
            fh.write(
                TEMPLATE.format(
                    weight=0,
                    height=h,
                    width=w,
                    kind=KIND.get(name, "text"),
                    name=name,
                    x=x,
                    y=y,
                )
            )
        print(f"  {os.path.relpath(path, ROOT)}")


def reweight() -> None:
    """Rewrite `-- $weight=N` in every library layer file from the model's order."""
    layers = re.findall(r"\{\s*(\w+)\s*=\s*\{", open(MODEL).read())
    n = len(layers)
    for index, name in enumerate(layers):
        path = os.path.join(LAYER_DIR, f"{name}.lua")
        if not os.path.exists(path):
            continue
        weight = n - 1 - index
        text = open(path).read()
        text = re.sub(r"^-- \$weight=\d+", f"-- $weight={weight}", text, count=1, flags=re.M)
        open(path, "w").write(text)
    print(f"  reweighted {n} library layers")


def main() -> None:
    print("images:")
    cut_images()
    print("layers:")
    write_layers()


if __name__ == "__main__":
    main()
    print("weights:")
    reweight()
