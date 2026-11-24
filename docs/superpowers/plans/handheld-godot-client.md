# Handheld Godot client — implementation plan

Spec: `docs/HANDHELD-CONTROLS.md` (controls, focus rules, feel) and the existing web client in `android/web/`
(layout, screens, user journey, texts). The web client is the reference for WHAT each screen shows and in which
arrangement; the Godot client in `handheld/godot/` re-creates it for a controller on a fixed 1920x1080 stage.

## Global Constraints

- Backend untouched: no changes outside `handheld/` and `docs/` (never edit `android/`, root `*.py`, `data/`,
  `runtime/`). All game logic goes through `Backend`/`Game` (`handheld/godot/scripts/backend.gd`, `game.gd`):
  `await Game.command(action, value)` for the campaign (same actions the web client sends, see
  `android/mobile_backend.py dispatch`), `await Backend.duel(method, args)` / `Backend.duel_get(path)` for the duel
  engine (allowlisted methods in `handheld/host/host.mjs`; add a method to the allowlist only when a task needs it).
- Same layout, user journey, mechanics and texts as the web screen named in the task (read its render function in
  `android/web/mobile.js` or the named module). Same regions in the same places, same information, same English
  strings; controller wording replaces touch wording ("Tap"/"Hold"/"Drag" never appear).
- Fixed stage: every screen is laid out for 1920x1080 (`project.godot` stretch canvas_items/keep). No scrolling
  anywhere: content that does not fit is paged (LT/RT with a "page n/m" indicator) or shrunk to fit.
- Controller only: no mouse, touch or keyboard-only interaction. Input arrives through `Pad` (`pad.gd`):
  `pad_dir(Vector2i)`, `pad_button(name)`, `pad_release(name)` on the active screen. Button roles are fixed
  (docs/HANDHELD-CONTROLS.md §2): A act, B back, X inspect, Y screen action, LB/RB tabs or card actions, LT/RT pages,
  Start primary/next, Select secondary. Focus moves by rule §3 (nearest in a 90° cone, or explicit grid/list order).
  Opening a dialog pushes the focus; B closes it and restores the focus that opened it. `Pad.lock()` after every
  layer open/close.
- Every screen shows the `Legend` bar (`legend.gd`) with exactly the buttons that act on it, in the fixed order
  a, x, y, lb, rb, lt, rt, start, select, b (dpad first when it only browses).
- Look and feel from the UI kit, never ad hoc: `UIKit` colours/fonts/panels/`draw_focus` (gold breathing frame),
  `Spring` for every movement (no instant jumps, no linear tweens), `GameButton` for buttons, `Sfx.play("tick")` on
  every focus move, `"press"`/`"open"`/`"back"` on actions, `Pad.rumble` light on focus moves and stronger on actions.
- Text never overflows, is never cut and never overlaps: draw text with `UIKit.fit_line` / `UIKit.draw_block` (or
  Label with autowrap + a measured size) so it shrinks to its box. Minimum body text 18 px on the 1080p stage.
- Assets are loaded at runtime from the repo through `Backend.texture("assets/...")` / `Backend.asset(...)` (paths
  relative to `android/web`); card images are `assets/cards/<id>.jpg`. Nothing is copied into the Godot project.
- GDScript, tabs, typed where practical; one class per file under `handheld/godot/scripts/`, `class_name` for
  reusable pieces; files stay focused (a screen file over ~400 lines is split into its parts).
- Verification is visual and mandatory. Each task ends with scripted probe runs (`YGO_PROBE`, `probe.gd`; extend the
  probe when a task needs a new step type) on a fresh `YGO_SAVES` directory:
  `cd handheld/godot && YGO_SAVES=<dir> YGO_PROBE="<steps>" godot --path . --windowed --resolution 1280x720`.
  Screenshots are saved under the task's evidence directory given in the dispatch, one per state listed in the task,
  plus one mid-animation frame per transition. The implementer LOOKS at every screenshot (Read tool) and fixes what is
  wrong before reporting: text overflow/cut/overlap, misalignment, missing or wrong content versus the web screen,
  elements outside the stage, focus frame not on the focused item, animation frames with broken layout. The run log
  must have no ERROR, SCRIPT ERROR or WARNING lines other than the known "2D MSAA is not yet supported" one, the
  process must exit 0, and no `host.mjs`/`campaign_host.py` process may remain.
- The report lists every screenshot path with one line on what it shows; the reviewer inspects each image.
- Commits: English messages, end with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`; commit on branch
  `handheld`; do not push (the controller pushes).

## Task 1: Character select, save slots, run start

Web reference: `renderCharacters`, `showRunSlots`, `newRun`, `beginNew` in `android/web/mobile.js`; helpers in
`android/web/difficulty-preference.js` (`alternateUnlocked`, `rememberedLevel`, `hasReliclessClear`).

Build `CharacterSelect` (`scripts/character_select.gd` plus parts as needed, e.g. `portrait_tile.gd`,
`duelist_panel.gd`, `slot_dialog.gd`, and a reusable modal base `modal.gd`), opened from the title's "New Run" card
(`main.gd` routes `open("characters")`; B returns to the title).

- Left: the roster, `Game.content.playable` in order, 6 columns, all rows visible without scrolling. Each tile: the
  character sprite (`assets/<sprite>`), the name on a bar at the bottom, locked duelists greyed (not in
  `profile.unlocked`), a gold "completed" treatment when `profile.character_levels[i] >= 5`, a star when
  `hasReliclessClear`. Moving focus over a tile selects that duelist at once and updates the right panel.
- Right panel, top to bottom, as the web panel: title "Choose a duelist"; hero (background
  `assets/<c.background or character-backgrounds/<index>.jpg>`, sprite, name, "LVL n" badge with the remembered
  challenge level); variant selector when the duelist has `alternate` ("Standard" / alternate name, the alternate
  disabled with the note "Beat Challenge LVL 2 or LVL -1" until unlocked); loadout (the starting pack images fanned,
  `assets/packs/<id>.jpg`, with the web's special cases for copycat / engine_deck / random packs, and the signature
  cards `c.cards` as card images); starting relic (art `assets/relics/<art>` from `content.artifactInfo`, name and
  text from `content.artifacts`, with the web's wording for random / random_archetype / random_pack_archetype /
  none); bottom button "START RUN" (locked duelist: disabled, showing the unlock condition `Game.unlock_text(i)`,
  or "LOCKED").
- Controls: D-pad moves in the roster; A on a tile moves focus to START RUN; A on START RUN or Start opens the save
  slot dialog (unlocked duelists only); RB focuses the variant selector (left/right picks, A confirms), LB returns to
  the roster; B back to title. Legend: a "Choose", rb "Variants" (only when the duelist has one), lb "Roster",
  start "Start run", b "Back".
- Save slot dialog (modal): title "Choose a save slot", the three `Game.state.slots` side by side as in the web
  (slot number and duelist name, portrait, "Loop n · Duel n/9", LP, or "Empty"; action line "Start here" /
  "Replace this run"). A on an occupied slot asks "Replace saved run?" with "Replace this run" (focused) and Cancel.
  Confirming sends `Game.command("new", {character, level, variant, slot, replace})`; while it runs the dialog
  ignores input. On success show a placeholder screen `RunPlaceholder` that states the run's duelist and stage from
  `Game.state.run` and returns to the title on B (the draft screens arrive in Task 2); the title then shows the
  "Continue" card first.
- Evidence screenshots: roster with the first duelist; a locked duelist focused (unlock text shown); a duelist with
  a variant, variant selector focused; the bottom-right duelist focused (last row fully visible); START RUN focused;
  slot dialog on an empty slot; after starting: placeholder; back on title with Continue in front; slot dialog with
  an occupied slot and the replace confirmation; one mid-transition frame for opening the dialog.

## Task 2: Starting packs and the pack opening theatre

Web reference: `openDraftPack`, `showStartingDeck`, pack theatre markup and `pack-opening.js`; campaign state
`run.packs`, `run.pool`.

After `new`, a run with `run.packs` opens the first pack: the theatre shows the pack art, its cards face down,
"Open all (n)" and per-card reveal as in the web, rarity treatments, the "NEW" badge, then "Next pack" until all
packs are opened, then the deck editor (Task 3; until then the placeholder). X inspects a revealed card (full card
view: image, name, type line, stats, text; reusable `card_view.gd` used by later tasks). Legend per web
(`.pack-theatre`: revealed → a "Next pack", x "Inspect", b "Close"; else a "Reveal", b "Close").
Evidence: face-down pack; half revealed; all revealed with Next pack focused; card inspection open; last pack done.

## Task 3: Deck editor

Web reference: `renderDraft` and `deck-editor-view.js`, `deck-paging.js`, `card-search.js`, `deck-counts.js`,
`deck-minimum.js`. Same header (counts "n / 20+ minimum main", type counters, Extra Deck count, "Maximum three
copies."), filter tabs All / Monster / Spell / Trap / Extra Deck on LB/RB, sort and filter controls, card grid with
the "NEW" badge, in-deck highlight and copy counts. The grid is paged with LT/RT ("page n/m"), never scrolled.
A adds/removes, X inspects, Y opens sort/filter, Start "Next duel" (disabled below the minimum, with the web's
message), Select settings. Evidence: first page; a later page; each tab; a card added (count changes); inspection;
sort menu; deck below minimum with Start refused; deck valid.

## Task 4: Run map (routes)

Web reference: `renderRoutes`, `encounter-reveal.js` (`encounterCard`, boss banner, reveal). Same rows: opponent
portrait or "? Reveal · cost", shop boost, guaranteed pack ("View contents"), curses, the Start duel button; the
victories strip; LP and coins in the header. A on Start duel begins the duel (Task 5 screen; until then
placeholder), reveal asks "Confirm Reveal" (primary focused). Evidence: map; reveal dialog; a revealed opponent;
pack contents view; boss round layout.

## Task 5: Duel screen — board, hand, turns

Web reference: the duel render in `mobile.js` (`renderDuel`, zones, hand, `.inspection`, phases bar, LP bars, turn
counter, chain control), `duel-motion.js` for which events animate. Board with both players' monster and
spell/trap zones, field zones, deck/extra/graveyard/banished piles with counts, both hands (opponent face down), LP
bars with names, turn and phase bar, the permanent card detail panel on the left following focus. Idle commands on
A (menu of legal actions only: Summon / Set / Special Summon / Activate / Attack / Inspect), phase bar on Y, RB hand
↔ field, hold LT pile peek, CPU turns played through `Backend.duel("auto")` with the web's pacing, card movement
animated with springs. Evidence: opening hand; action menu; after a summon; phase bar; opponent turn mid-move; pile
peek.

## Task 6: Duel screen — every prompt, battle, duel end

All engine prompts the web client handles (`engine.js choices()` and the prompt rendering in `mobile.js`): select
card(s)/tribute/sum, chain and effect yes/no, option lists, position, place (zone pick), counters, sort, announce
number/attribute/race/card (on-screen keyboard with name autocomplete), battle commands with the attack aim arrow,
direct attack question, chain mode on Select (Auto/Off/On indicator), single legal target auto-picked, duel end →
`finish` command and the result screen. Evidence: one screenshot per prompt type reached in scripted duels, the aim
arrow, the result screen.

## Task 7: Rewards and shop

Web reference: reward overlay, `renderShop`, `shop-gestures.js`, `shop-rewards` flows: reward slots, relic choices,
shop stock with prices, buy (RB), reroll (LB), relic list, Next duel (Start), Edit deck (Select). Evidence per state.

## Task 8: Continue, run end, settings

Continue (slot picker "Resume a saved run"), run end / game over screens, Settings (audio, visuals, gameplay —
the options that apply to this client), title wiring for remaining cards (screens not yet built show a consistent
"Not in the handheld build yet" panel). Evidence per screen.

## Task 9: Windows package for the ROG Ally

Godot Windows export, bundled Node and embeddable Python, the repo data laid out under `game/`, a deploy script to
`C:\Games\YGO Handheld`, fullscreen start, Hydra library entry with artwork. Verified by launching on the Ally.
