# Handheld Godot client — keyboard and mouse mode: implementation plan

Spec: the web client's mouse and keyboard behaviour (`android/web/`: `hotkeys.js`, `hotkeys-ui.js`,
`mouse-details.js`, `hand-drag.js`, `attack-drag.js`, `shop-gestures.js`, and the click / contextmenu / wheel handlers
in `mobile.js`) is the reference for WHAT the mouse and each key do. The Godot client in `handheld/godot/` keeps its
own look, layout and controller behaviour (`docs/HANDHELD-CONTROLS.md`); this plan adds a second way to drive the same
screens. Nothing a controller player sees or does may change.

## Global Constraints

- Backend untouched: no changes outside `handheld/` and `docs/` (never edit `android/`, root `*.py`, `data/`,
  `runtime/`).
- One client, two input modes. `Pad` gains an input mode: `"pad"` (controller) or `"desk"` (mouse and keyboard). The
  mode follows the device last used: any joypad button or stick movement selects `pad`; a mouse movement of more than
  4 stage px, a mouse button, the wheel, or a key selects `desk`. A signal announces the change. On an exported Windows
  build the keyboard is no longer ignored; the ROG Ally Desktop-mode banner keeps working (it is shown only while no
  real mouse or keyboard intent can be told apart from the Ally's emulated one: see Task 1).
- Controller behaviour is frozen: in `pad` mode every screen behaves, looks and sounds exactly as before this plan
  (same focus rules, legend, rumble). Existing probe runs must pass unchanged.
- Mouse through one contract, not ad hoc per screen. A screen or modal that can be pointed at implements
  `pointer_targets() -> Array` (each `{ "id": Variant, "rect": Rect2 }` in stage coordinates, front-most last, only
  what is live on the top layer) and `pointer_focus(id) -> void` (moves that layer's focus to the item exactly as a
  D-pad move would: same state change, `Sfx.play("tick")`, no rumble). The new `Pointer` autoload hit-tests the top
  layer only (the same layer `Pad` routes buttons to), calls `pointer_focus` on hover changes, and turns clicks into
  the layer's existing actions: left click = focus the item, then the same code path as `pad_button("a")`; right click
  on a card or relic = the same path as `pad_button("x")` (inspect) and on empty space = `pad_button("b")`; wheel
  up/down = the same path as `lt` / `rt` (pages) where the layer pages. A layer may also implement
  `pointer_click(id, button) -> bool` and `pointer_drag(...)` for behaviour the generic mapping cannot express (tabs,
  sliders, drag). Clicks outside a modal's panel do what `b` does on it. `Pad.locked()` blocks the mouse too.
- No hover-only information: everything a hover shows (card detail, tooltips) is the same thing focus already shows.
- Keyboard through one table. `Hotkeys` (`hotkeys.gd`) holds the web's actions, default keys, labels, groups and
  scopes verbatim from `android/web/hotkeys.js` (plus the handheld-only ones each task names) and resolves a key press
  in the current scope to an action; screens map actions to their existing pad paths. Arrow keys and WASD are not
  hotkeys in the web and move the focus here (the D-pad path); Enter = `a` and Escape / Backspace = `b` everywhere.
  Ctrl / Alt / Meta combinations are never hotkeys. Overrides are saved in the device settings as
  `{action id: [key, key]}`.
- The `Legend` bar follows the mode: in `desk` mode each entry shows the key cap (or a mouse-button glyph) bound to
  the same action instead of the pad glyph, drawn with the pixel kit (`pixel_glyphs.gd`), same order, same labels. An
  entry with no desk equivalent is not shown. Texts that name a pad button (e.g. "Press X to inspect a card") name the
  key or mouse button in `desk` mode.
- Cursor: hidden in `pad` mode; in `desk` mode a pixel-art cursor from the kit (no system arrow), hidden again after
  the first pad input. The gold focus frame stays the single selection marker in both modes.
- Look and feel from the UI kit, never ad hoc (`UIKit`, `PixelDraw`, `PixelBox`, `Spring`, `GameButton`, `Sfx`); text
  through `UIKit.fit_line` / `draw_block`; minimum body text 18 px on the 1080p stage; no scrolling anywhere.
- GDScript, tabs, typed where practical; one class per file; a file over ~400 lines is split.
- Verification is visual and mandatory, by scripted probe runs on a fresh `YGO_SAVES` directory with
  `--audio-driver Dummy`. Task 1 adds the probe steps (`mouse:x,y`, `click:x,y`, `rclick:x,y`, `wheel:up|down`,
  `key:<name>`, `drag:x1,y1>x2,y2`, `mode:pad|desk`); later tasks use them. Screenshots go to the task's evidence
  directory, one per state in the task's Evidence line; the implementer looks at each one. The run log has no ERROR /
  SCRIPT ERROR / WARNING other than "2D MSAA is not yet supported", exit code 0, no process left behind. Every task
  also re-runs one existing pad probe of each screen it touched and reports that nothing changed.
- Commits: English, ending with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`; branch `handheld`; do not
  push.

## Task 1: Input foundation — mode, pointer, hotkeys, legend, cursor, title and dialogs

Build the shared machinery and prove it on the simplest screens.

- `Pad`: the input mode and its signal as in the constraints; keyboard always read (remove the exported-build keyboard
  ban). The Desktop-mode banner (`desktop_mode_banner.gd`) must not appear for a real keyboard and mouse player: show it
  only when the machine has a joypad connected that is silent while keyboard-style pad emulation arrives (keep the
  existing detection, add the "a joypad is connected" condition) and let any real mouse click or the banner's own
  "Play with mouse and keyboard" action dismiss it for the session.
- `Pointer` autoload (`pointer.gd`) implementing the contract; pixel-art cursor node; hover → `pointer_focus`; click,
  right click, wheel mapping; modal outside-click; respects `Pad.lock`.
- `Hotkeys` (`hotkeys.gd`): the action table from `android/web/hotkeys.js` (ids, groups, labels, default keys, scopes,
  the reserved and ignored key sets, two slots per action, the rule that two actions share a key only when their scopes
  never meet), `Hotkeys.action_for(event, scope)`, overrides loaded from and saved to the device settings.
- `Legend`: desk-mode rendering (key caps and mouse glyphs from `pixel_glyphs.gd`; add the glyphs needed).
- Probe: the new step types.
- Screens converted in this task: title (`title.gd` or its parts: click a card to select, click the selected one to
  open; `title.prev` / `title.next` keys; `settings` key), the modal base (`modal.gd`), `confirm_dialog.gd`,
  `game_button.gd`, the quit confirmation, the "not in the handheld build" panel, and the Settings screen with its
  existing tabs (click tabs, click rows, drag or click sliders, wheel on a slider, `tab.prev` / `tab.next` keys).
- Evidence: title in pad mode (unchanged) and in desk mode (cursor, key-cap legend); hover on a different title card;
  quit dialog opened by Escape with a hovered button; outside click closing a dialog; settings tab changed by click;
  a slider being dragged; the mode switching back to pad on a pad press (cursor gone, pad legend); one mid-animation
  frame of a hover focus move.

## Task 2: Run setup screens — character select, slots, packs, deck editor, card window

Web reference for behaviour: the click handlers of `renderCharacters`, `showRunSlots`, the pack theatre, `renderDraft`
/ `deck-editor-view.js`, `card-search.js`, the card window; hotkeys `inspect`, `deck.search`, `tab.prev/next`,
`shop.next`, `shop.deck`, `card.prev/next`, `settings`, `run.restart`.

Character select (click a tile selects it, click the selected tile or START RUN starts, click a variant button),
slot dialogs, continue picker, pack theatre (click a face-down card reveals it, click "Open all" / "Next pack", right
click or the inspect key on a revealed card), deck editor (click adds/removes, right click or inspect key inspects the
card under the mouse, wheel changes page, click tabs, click sort/filter and its rows, `deck.search` opens the search and
the physical keyboard types into it directly: the on-screen keyboard is not shown in desk mode), card window (click
outside closes, `card.prev/next`, wheel).
Evidence: one desk-mode shot per screen with a hovered item, deck editor page changed by wheel, card inspected by right
click, search typed with the keyboard, tabs clicked, slot dialog clicked; one pad-mode shot per screen proving no change.

## Task 3: Run map, rewards, shop, run end

Web reference: `renderRoutes` click handlers and `choice-1..5` on the duel select screen, the reward overlay,
`renderShop` + `shop-gestures.js` (click selects items for the basket, buy, reroll), hotkeys `shop.buy`, `shop.reroll`,
`shop.next`, `shop.deck`, `settings`, `inspect`.

Run map (click a route card's Start duel, Reveal, View contents; `choice-n` starts opponent n), reveal confirm, pack
contents view, versus cut-in (click or Enter skips where A does), reward slots and relic choices, shop (click a product
toggles it in the basket as the web does, BUY, REROLL, Relics, Coin scorecard, Edit deck, Next duel, the shop info
window, relic ledger), victory receipt, run end pages (wheel / click the page arrows), game over.
Evidence: one desk-mode shot per screen with a hovered item, a basket filled by clicks, reroll by key, route started by
`choice-2`; one pad-mode shot per screen proving no change.

## Task 4: Duel

Web reference: the duel click handling in `mobile.js`, `hand-drag.js` (drag a hand card onto your field to play it,
drag along the hand to reorder, a card with nothing to do flies back), `attack-drag.js` (drag an attacker onto a target
or the opponent's side for a direct attack; the drop replays the same answers as the menu), the duel hotkeys
(`duel.next-phase`, `duel.confirm`, `duel.cancel`, `duel.battle`, `duel.main2`, `duel.end-turn`, `duel.chain`,
`duel.log`, `duel.options`, `choice-1..5`, `inspect`, `back`).

Hovering a hand card, a zone, a pile or a portrait focuses it (the detail panel follows as it does for the D-pad);
left click opens the action menu on it (or picks it in a prompt); clicking a menu row runs it; right click inspects;
the phase bar is clickable; piles open their viewer on click; every prompt (card grids, yes/no, options, position,
zone pick, counters, sort, number / attribute / race / card announce with physical typing) is answerable by click and
by its keys; the attack aim follows the mouse while aiming and a click confirms the target; hand drag and attack drag
as in the web, drawn with the existing aim arrow and springs; pause options by key.
Evidence: hovered hand card with detail panel; action menu opened by click; a card played by drag (mid-drag frame and
result); attack by drag (mid-drag frame and result); attack by click-aim; one shot per prompt type answered by mouse
that the scripted duels reach; phase changed by key and by click; pad-mode shots of board, menu and aim proving no
change; one complete duel played through with mouse and keyboard probe steps only.

## Task 5: Settings > Hotkeys, wording, docs, Windows build

- Settings gains the "Hotkeys" tab as in `android/web/hotkeys-ui.js`: the groups, each action with its two key buttons
  and a reset, "Reset all", rebinding (press a key; Escape cancels, Delete clears; a reserved key or a clash in a
  meeting scope is refused with the web's message), usable by mouse, keyboard and controller, paged, never scrolled.
- Every text that names a pad button is mode-aware (audit all screens); the desk legend shows rebound keys.
- `docs/HANDHELD-CONTROLS.md` gets a "Mouse and keyboard" section (the table of actions and what the mouse does);
  `README.md` and `handheld/README.md` say a controller is no longer required.
- Windows build: nothing ignores the keyboard; the window can be toggled between full screen and windowed with F11 and
  Alt+Enter (not rebindable), and the choice is remembered in the device settings.
- Evidence: Hotkeys tab pages; rebinding in progress; a refused clash; a legend showing a rebound key; controls doc.
