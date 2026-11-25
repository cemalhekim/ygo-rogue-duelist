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

Waists ("waists" in frames.json, normalised y of the natural waist or belt; the hero panel's waist-up crop ends there):
a figure without one gets a first guess, chin + WAIST_GUESS of the image height (the median of the 36 by-eye values;
the silhouette's width profile was tried and is useless here: arms, coats and capes hide the waist), which --write
stores. Every waist is then checked and corrected by eye on the gridded sheet (--sheet PATH: every figure with its
head rectangle in red, its waist in green and a 5 % grid) and in the hero gallery (probe step `gallery:hero`).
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
WAIST_GUESS = 0.336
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


def check_waist(data: dict, key: str) -> bool:
    """Adds a first-guess waist when missing; reports a waist above the chin. True when the data changed."""
    x, y, w, h = data["heads"][key]
    waist = data.setdefault("waists", {}).get(key)
    if waist is None:
        data["waists"][key] = round(min(1.0, y + h + WAIST_GUESS), 3)
        print(f"{key}: no waist, first guess {data['waists'][key]} (check it by eye)")
        return True
    if waist <= y + h:
        print(f"{key}: waist {waist} is above the chin {round(y + h, 3)}")
    return False


def sheet(data: dict, out: Path, height: int = 640) -> None:
    from PIL import ImageDraw
    tiles = []
    for key in sorted(data["heads"]):
        img = Image.open(ROOT / f"{key}.png").convert("RGBA")
        k = height / img.height
        img = img.resize((round(img.width * k), height))
        tile = Image.new("RGBA", (img.width + 8, height + 16), (60, 60, 80, 255))
        tile.alpha_composite(img)
        d = ImageDraw.Draw(tile)
        for i in range(1, 20):
            d.line([0, i * height / 20, img.width, i * height / 20], fill=(255, 255, 0, 110))
        x, y, w, h = data["heads"][key]
        d.rectangle([x * img.width, y * height, (x + w) * img.width, (y + h) * height], outline=(255, 0, 0, 255), width=2)
        waist = data.get("waists", {}).get(key)
        if waist is not None:
            d.line([0, waist * height, img.width, waist * height], fill=(0, 255, 0, 255), width=3)
        d.text((2, height + 2), key, fill=(255, 255, 255, 255))
        tiles.append(tile)
    per = 9
    rows = [tiles[i:i + per] for i in range(0, len(tiles), per)]
    out_img = Image.new("RGB", (max(sum(t.width for t in r) for r in rows), len(rows) * (height + 16)), (20, 20, 20))
    for n, r in enumerate(rows):
        xx = 0
        for t in r:
            out_img.paste(t, (xx, n * (height + 16)))
            xx += t.width
    out_img.save(out)
    print(f"sheet written: {out}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="write the derived rectangles and waists into frames.json")
    ap.add_argument("--sheet", type=Path, help="write a gridded contact sheet (head rectangles, waists) to this PNG")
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
        if check_waist(data, key):
            changed += 1
    print(f"{changed} of {len(data['heads'])} figures differ (rectangle or missing waist)")
    if args.sheet:
        sheet(data, args.sheet)
    if args.write and changed:
        FRAMES.write_text(json.dumps(data, indent=1) + "\n")
        print("frames.json written")


if __name__ == "__main__":
    main()
