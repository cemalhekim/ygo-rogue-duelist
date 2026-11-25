# Duel characters

Full-body Duel Links character art from Yugipedia, fetched for a private personal build.

- Source: https://yugipedia.com/wiki/Category:Yu-Gi-Oh!_Duel_Links_character_images (default standing image, `<Name>-DULI.png`, transparent PNG, not resized)
- Keys: same slugs as `../duel-portraits/manifest.json` (slug of `characters[].name` in `android/web/content.json`); `sprite_to_key` is copied from it.
- `manifest.json`: `duelists` maps slug to `file`, `source_title`, `source_url`, `width`, `height`; `unmatched` lists keys with no full-body image (use the portrait or a fallback).
- `gozaburo-kaiba.png` is on disk but not in the manifest (the category image is his monster form, not a standing human).
