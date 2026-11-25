# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow"]
# ///
"""Builds the handheld's high-resolution card scans (handheld/assets/cards-hd/<id>.jpg) from the full-size scans
cached outside the repo (813x1185, ~/Workspace/Personal/_ref/cardgames/cards-full/<id>.jpg, fetched from the
images.ygoprodeck.com URLs in android/web/content.json).

Every card whose `image` points at images.ygoprodeck.com is resized to 600 px wide (Lanczos, height by its aspect)
and saved as JPEG quality 88. Custom cards and tokens (local assets/cards/ images) keep the game's own scan.
- Up to date outputs are skipped: a manifest next to the cache (<cache>/../cards-hd-manifest.json, this machine's tool
  state, not in the repo) records each output's source size and mtime and the build settings; a card is rebuilt when
  its cached scan or the settings changed.
- Cards whose cached scan is missing, listed in _failed.json or unreadable (corrupt) are skipped and reported.
- Outputs for ids no longer in content.json are moved (not deleted) to <cache>/../cards-hd-stale/.

usage: uv run handheld/tools/build_hd_cards.py [--cache DIR]
"""
import argparse
import json
import shutil
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]
WIDTH = 600
QUALITY = 88
SETTINGS = f"w{WIDTH}-q{QUALITY}-lanczos"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", type=Path, default=Path.home() / "Workspace/Personal/_ref/cardgames/cards-full")
    a = ap.parse_args()
    content = json.loads((REPO / "android/web/content.json").read_text(encoding="utf-8"))
    failed_file = a.cache / "_failed.json"
    failed = {str(x) for x in json.loads(failed_file.read_text())} if failed_file.exists() else set()
    out_dir = REPO / "handheld/assets/cards-hd"
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest_file = a.cache.parent / "cards-hd-manifest.json"
    manifest = json.loads(manifest_file.read_text()) if manifest_file.exists() else {}
    built = kept = 0
    missing: list[str] = []
    corrupt: list[str] = []
    wanted: set[str] = set()
    for card in content["cards"]:
        url = str(card.get("image", ""))
        if "images.ygoprodeck.com" not in url:
            continue
        name = url.rsplit("/", 1)[1]
        out_name = f"{int(card['id'])}.jpg"
        wanted.add(out_name)
        src = a.cache / name
        if name.split(".")[0] in failed or not src.exists():
            missing.append(name)
            continue
        stat = src.stat()
        stamp = {"size": stat.st_size, "mtime": int(stat.st_mtime), "settings": SETTINGS}
        dest = out_dir / out_name
        if dest.exists() and manifest.get(out_name) == stamp:
            kept += 1
            continue
        try:
            with Image.open(src) as img:
                img = img.convert("RGB")
                h = round(img.height * WIDTH / img.width)
                img.resize((WIDTH, h), Image.LANCZOS).save(dest, "JPEG", quality=QUALITY, optimize=True)
        except (OSError, ValueError) as e:
            corrupt.append(f"{name} ({e})")
            continue
        manifest[out_name] = stamp
        built += 1
    stale_dir = a.cache.parent / "cards-hd-stale"
    stale = sorted(p for p in out_dir.glob("*.jpg") if p.name not in wanted)
    for p in stale:
        stale_dir.mkdir(parents=True, exist_ok=True)
        shutil.move(str(p), stale_dir / p.name)
        manifest.pop(p.name, None)
    manifest_file.write_text(json.dumps(manifest, indent=0, sort_keys=True) + "\n")
    total = sum(p.stat().st_size for p in out_dir.glob("*.jpg"))
    print(f"built {built}, up to date {kept}, missing {len(missing)}, corrupt {len(corrupt)}, "
          f"stale moved {len(stale)} (to {stale_dir}); total {total / 1e6:.1f} MB in {out_dir.relative_to(REPO)}")
    for line in corrupt[:20] + missing[:20]:
        print("  skipped:", line)


if __name__ == "__main__":
    main()
