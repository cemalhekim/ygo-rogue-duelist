# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow==11.3.0"]
# ///
"""Re-derives the head rectangles in ../frames.json from the figures' alpha silhouettes.

    uv run -q handheld/assets/duel-characters/tools/derive_heads.py            # report the differences
    uv run -q handheld/assets/duel-characters/tools/derive_heads.py --write    # write them into frames.json

A head rectangle is (x, y, w, h), normalised to the image: hair or hat top to chin, both eyes inside. The chin line
(the rectangle's bottom) is set by eye and kept as it is; this tool derives the rest the way Task 8F fix round 1 (I9)
did:
  top    the first row whose alpha is opaque (> ALPHA) over the head's middle columns (the middle half of the
         current rectangle's width), searched from the image top down to the current rectangle's middle;
  sides  widened (never narrowed) to the opaque silhouette in the head's upper band (top .. top + BAND of the head's
         height), so big hair is inside; figures listed in KEEP_SIDES keep their sides (a hand or a second figure
         would otherwise widen them).
A new figure needs a hand-set rectangle in frames.json first (its chin and rough place); then run this tool and check
the crops with the probe gallery (probe step `gallery:<kind>`).
"""
import argparse
import json
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FRAMES = ROOT / "frames.json"
ALPHA = 128
BAND = 0.4
KEEP_SIDES = {"strings", "lumis-and-umbra", "paradox-brothers", "espa-roba"}


def derive(img: Image.Image, rect: list, key: str) -> list:
    w, h = img.size
    a = img.getchannel("A").load()
    x0, y0, rw, rh = rect[0] * w, rect[1] * h, rect[2] * w, rect[3] * h
    bottom = y0 + rh
    mid_l, mid_r = int(x0 + rw * 0.25), int(x0 + rw * 0.75)
    top = int(y0)
    for y in range(0, int(y0 + rh / 2)):
        if any(a[x, y] > ALPHA for x in range(mid_l, mid_r)):
            top = y
            break
    left, right = x0, x0 + rw
    if key not in KEEP_SIDES:
        band_end = int(top + (bottom - top) * BAND)
        for y in range(top, band_end):
            xs = [x for x in range(w) if a[x, y] > ALPHA]
            if xs:
                left, right = min(left, xs[0]), max(right, xs[-1] + 1)
    return [round(left / w, 3), round(top / h, 3), round((right - left) / w, 3), round((bottom - top) / h, 3)]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="write the derived rectangles into frames.json")
    args = ap.parse_args()
    data = json.loads(FRAMES.read_text())
    changed = 0
    for key, rect in sorted(data["heads"].items()):
        path = ROOT / f"{key}.png"
        if not path.exists():
            print(f"{key}: no image, kept")
            continue
        new = derive(Image.open(path).convert("RGBA"), rect, key)
        if new != rect:
            changed += 1
            print(f"{key}: {rect} -> {new}")
            data["heads"][key] = new
    print(f"{changed} of {len(data['heads'])} rectangles differ")
    if args.write and changed:
        FRAMES.write_text(json.dumps(data, indent=1) + "\n")
        print("frames.json written")


if __name__ == "__main__":
    main()
