# Duel portraits

Duel Links character art from Yugipedia, fetched for a private personal build.

- Portraits: https://yugipedia.com/wiki/Category:Yu-Gi-Oh!_Duel_Links_character_portrait_images (118x141 px)
- Fallback: https://yugipedia.com/wiki/Category:Yu-Gi-Oh!_Duel_Links_character_images (full-size art, `*-DULI.png`)

`manifest.json`: `duelists` is keyed by the slug of `characters[].name` in `android/web/content.json` (lowercase, hyphens); each entry has `file`, `source_title`, `source_url`, `category` (`portrait` or `character`), `width`, `height`. `sprite_to_key` maps a character's `sprite` (e.g. `dm03.png`) to a key, for custom duelists that reuse a base sprite. `unmatched` lists duelists with no image; `unmatched_but_sprite_covered` lists custom names whose sprite is in `sprite_to_key`.
