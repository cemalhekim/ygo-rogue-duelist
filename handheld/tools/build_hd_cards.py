# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow"]
# ///
"""Builds the handheld's high-resolution card scans (handheld/assets/cards-hd/<id>.jpg) from the full-size scans
cached outside the repo (813x1185, ~/Workspace/Personal/_ref/cardgames/cards-full/<id>.jpg, fetched from the
images.ygoprodeck.com URLs in android/web/content.json).

Every card whose `image` points at images.ygoprodeck.com is resized to 600 px wide (Lanczos, height by its aspect)
and saved as JPEG quality 88. Cards whose cached scan is missing (or listed in _failed.json) are skipped; custom cards
and tokens (local assets/cards/ images) keep the game's own scan. Existing outputs are rebuilt.

usage: uv run handheld/tools/build_hd_cards.py [--cache DIR]
"""
import argparse
import json
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]
WIDTH = 600
QUALITY = 88


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", type=Path, default=Path.home() / "Workspace/Personal/_ref/cardgames/cards-full")
    a = ap.parse_args()
    content = json.loads((REPO / "android/web/content.json").read_text(encoding="utf-8"))
    failed_file = a.cache / "_failed.json"
    failed = {str(x) for x in json.loads(failed_file.read_text())} if failed_file.exists() else set()
    out_dir = REPO / "handheld/assets/cards-hd"
    out_dir.mkdir(parents=True, exist_ok=True)
    built = skipped = 0
    total = 0
    for card in content["cards"]:
        url = str(card.get("image", ""))
        if "images.ygoprodeck.com" not in url:
            continue
        name = url.rsplit("/", 1)[1]
        src = a.cache / name
        if name.split(".")[0] in failed or not src.exists():
            skipped += 1
            continue
        with Image.open(src) as img:
            img = img.convert("RGB")
            h = round(img.height * WIDTH / img.width)
            dest = out_dir / f"{int(card['id'])}.jpg"
            img.resize((WIDTH, h), Image.LANCZOS).save(dest, "JPEG", quality=QUALITY, optimize=True)
        total += dest.stat().st_size
        built += 1
    print(f"built {built}, skipped {skipped} (no cached scan), total {total / 1e6:.1f} MB in {out_dir.relative_to(REPO)}")


if __name__ == "__main__":
    main()
