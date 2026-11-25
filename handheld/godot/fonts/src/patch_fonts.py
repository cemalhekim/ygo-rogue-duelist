# /// script
# requires-python = ">=3.10"
# dependencies = ["fonttools==4.69.1"]
# ///
"""Builds the game's two pixel faces from the vendored originals (SIL OFL 1.1, modified versions under new names).

    uv run -q handheld/godot/fonts/src/patch_fonts.py

The build is deterministic: fontTools is pinned above, head.created / head.modified are fixed (BUILD_TIME) and never
recalculated on save, so the same sources give byte-identical TTFs. After a rebuild run `godot --headless --path .
--import` once so Godot re-imports them.

Pixel grids (one font pixel in units): Pixelify Sans 1000 / 11 units on a 1000-unit em, so 11 font pixels per em and
sizes 22 / 33 / 44 are exact (2 / 3 / 4 px per font pixel). Jersey 10 draws on a 75-unit grid; its original em of 1400
units is 18.67 font pixels, so no integer size was exact except 56. Its unitsPerEm is set to 1500 (20 font pixels per
em, outlines unchanged): sizes 40 / 60 / 80 / 100 are exactly 2 / 3 / 4 / 5 px per font pixel and look as the old
37.3 / 56 / 74.7 / 93.3 did. Pixelify is instanced to a static font, so its STAT table and nameID 25 (variations
PostScript name prefix) are dropped.

Pixelify Sans (variable) is pinned to its default instance (wght 400) and saved as "Pixelify Sans HH"; Jersey 10 is
saved as "Jersey 10 HH". Both get the symbols the game draws as text (stars, heart, arrow, counters, chain, keys,
bullet …) drawn on the face's own pixel grid, so nothing needs a fallback font. Glyphs are bitmaps, rows top to
bottom, "#" = one font pixel. This folder has a .gdignore: Godot never imports the originals.
"""
from pathlib import Path

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

# Fixed head.created / head.modified (seconds since 1904-01-01): 2026-11-25 00:00 UTC.
BUILD_TIME = 3878409600

HERE = Path(__file__).resolve().parent
OUT = HERE.parent

STAR = ["...#...", "...#...", "..###..", "#######", ".#####.", "..###..", ".##.##.", "##...##"]
STAR_OUTLINE = ["...#...", "...#...", "..#.#..", "###.###", ".#...#.", "..#.#..", ".##.##.", "##...##"]
SYMBOLS = {
    0x2605: STAR,  # ★
    0x2606: STAR_OUTLINE,  # ☆
    0x2665: [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."],  # ♥
    0x2192: ["...#..", "...##.", "######", "...##.", "...#.."],  # →
    0x25F7: [".#####.", "#..#..#", "#..#..#", "#..##.#", "#.....#", "#.....#", ".#####."],  # ◷
    0x2726: ["...#...", "...#...", "..###..", "#######", "..###..", "...#...", "...#..."],  # ✦
    0x26D3: ["###....", "#.#....", "#####..", "..#.#..", "..#####", "....#.#", "....###"],  # ⛓
    0x232B: ["...######", "..#.....#", ".#..#.#.#", "#....#..#", ".#..#.#.#", "..#.....#", "...######"],  # ⌫
    0x21BB: [".###.#.", "#...##.", "#..###.", "#......", "#.....#", ".#...#.", "..###.."],  # ↻
    0x2715: ["##...##", ".##.##.", "..###..", "...#...", "..###..", ".##.##.", "##...##"],  # ✕
    0x25CF: [".###.", "#####", "#####", "#####", ".###."],  # ●
    0x221E: [".##...##.", "#..#.#..#", "#...#...#", "#..#.#..#", ".##...##."],  # ∞
    0x03B1: [".##..#", "#..#.#", "#...#.", "#...#.", "#..#.#", ".##..#"],  # α
    0x2265: ["#....", ".##..", "...##", ".##..", "#....", ".....", "#####"],  # ≥
    0x03A9: [".#####.", "#.....#", "#.....#", "#.....#", ".#...#.", "..#.#..", "###.###"],  # Ω
}
# Body-face digits redrawn (Task 8F I7): Pixelify's own 5 read as S, 2 as a reversed S, 7 and 0 / O were
# ambiguous at 22 px. These are 5x7 on the cap height with the face's own advance: a slashed 0, a flagged 1 with a
# foot, flat-topped 5 and 7, a round-topped 2, an open 4; S, Z and B redrawn too (Pixelify's Z read as 2, its B as 8).
DIGITS = {
    "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
    "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    "6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
    "7": ["#####", "....#", "...#.", "..#..", "..#..", "..#..", "..#.."],
    "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
    "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
}
# Placement: "cap" centres the bitmap on the cap height; "x" centres it on the x-height; "base" sits it on the baseline.
PLACE = {0x25CF: "x", 0x03B1: "base", 0x2265: "base", 0x03A9: "base", 0x221E: "x"}
# The text caret ▏: one pixel wide, from the descender to the cap top (handled apart).
CARET = 0x258F

FACES = [
    # source, output, family, ps name, units per font pixel, grid origin (x, y), cap / x-height in pixels, advance pad
    ("PixelifySans.ttf", "PixelifySansHH.ttf", "Pixelify Sans HH", "PixelifySansHH", 1000 / 11, (60, -12), 7, 5, 71),
    ("Jersey10-Regular.ttf", "Jersey10HH.ttf", "Jersey 10 HH", "Jersey10HH", 75.0, (0, 0), 10, 7, 75),
]
# A face's em in font pixels after the build (unitsPerEm = this x units per font pixel); None keeps the original.
EM_PIXELS = {"Jersey10HH.ttf": 20}
NOTE = "Modified by the YGO Rogue Duelist handheld client: added pixel symbols; renamed (SIL OFL 1.1)."


def glyph(rows, u, ox, oy, bottom):
    """A TrueType glyph from bitmap `rows`; `bottom` is the bitmap's lowest row in pixels above the grid origin."""
    pen = TTGlyphPen(None)
    h = len(rows)
    for r, row in enumerate(rows):
        y0 = oy + (bottom + h - 1 - r) * u
        k = 0
        while k < len(row):
            if row[k] != "#":
                k += 1
                continue
            s = k
            while k < len(row) and row[k] == "#":
                k += 1
            x0, x1, y1 = ox + s * u, ox + k * u, y0 + u
            # Clockwise outer contour (TrueType).
            pen.moveTo((round(x0), round(y0)))
            pen.lineTo((round(x0), round(y1)))
            pen.lineTo((round(x1), round(y1)))
            pen.lineTo((round(x1), round(y0)))
            pen.closePath()
    return pen.glyph()


def patch(src, out, family, ps, u, origin, cap, xh, pad):
    f = TTFont(HERE / src, recalcTimestamp=False)
    if "fvar" in f:
        f = instancer.instantiateVariableFont(f, {"wght": 400})
        f.recalcTimestamp = False
    if "STAT" in f:
        del f["STAT"]
    f["name"].removeNames(nameID=25)
    if out in EM_PIXELS:
        f["head"].unitsPerEm = round(EM_PIXELS[out] * u)
    f["head"].created = BUILD_TIME
    f["head"].modified = BUILD_TIME
    ox, oy = origin
    cmap_tables = [t for t in f["cmap"].tables if t.isUnicode()]
    order = f.getGlyphOrder()
    glyf, hmtx = f["glyf"], f["hmtx"]
    items = dict(SYMBOLS)
    items[CARET] = ["#"] * (cap + 2)
    for cp, rows in items.items():
        if any(cp in t.cmap for t in cmap_tables) and cp not in (0x2192, 0x2715):
            continue
        name = "uni%04X" % cp
        h, w = len(rows), max(len(r) for r in rows)
        if cp == CARET:
            bottom = -2
        elif PLACE.get(cp) == "base":
            bottom = 0
        elif PLACE.get(cp) == "x":
            bottom = (xh - h) // 2
        else:
            bottom = (cap - h) // 2 if h <= cap else cap - h
        if name not in order:
            order.append(name)
        glyf[name] = glyph(rows, u, ox, oy, bottom)
        glyf[name].recalcBounds(glyf)
        adv = round(ox + w * u + pad)
        hmtx[name] = (adv, glyf[name].xMin if hasattr(glyf[name], "xMin") else 0)
        for t in cmap_tables:
            t.cmap[cp] = name
    if src.startswith("Pixelify"):
        cmap = f.getBestCmap()
        for ch, rows in DIGITS.items():
            name = cmap[ord(ch)]
            glyf[name] = glyph(rows, u, ox, oy, 0)
            glyf[name].recalcBounds(glyf)
            hmtx[name] = (hmtx[name][0], glyf[name].xMin)
    f.setGlyphOrder(order)
    if "post" in f and f["post"].formatType == 2.0:
        f["post"].extraNames = []
        f["post"].mapping = {}
    for rec in f["name"].names:
        if rec.nameID in (1, 16):
            rec.string = family
        elif rec.nameID == 4:
            rec.string = family + " Regular"
        elif rec.nameID == 6:
            rec.string = ps + "-Regular"
        elif rec.nameID == 3:
            rec.string = "1.000;HH;" + ps + "-Regular"
    f["name"].setName(NOTE, 10, 3, 1, 0x409)
    f.save(OUT / out)
    print(out, len(order), "glyphs")


if __name__ == "__main__":
    for spec in FACES:
        patch(*spec)
