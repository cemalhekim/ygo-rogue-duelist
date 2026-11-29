# Handheld controls design (ROG Ally; controller, or mouse and keyboard)

Design for the handheld fork, written 2026-11-24 from three studies:

- Balatro's controller system, read from the game's own Lua source.
- Yu-Gi-Oh! GX Tag Force (PSP): the game's text tables and the US manual.
- A survey of Master Duel and other controller card games: Link Evolution, Rush Duel, Slay the Spire, Monster Train, Inscryption, Wildfrost. It also covers the Xbox Accessibility Guidelines 107/112 and Steam Deck Verified rules.

The full study notes, with sources, are kept locally in `~/Workspace/Personal/_ref/cardgames/notes/`. No code or assets from those games are used here.

Target: a 1920×1080 7" screen, Xbox-layout buttons, no touch. Sections 1-7 are the controller design; a mouse and keyboard work too (section 8), on the same screens and focus rules.

## 1. Principles everyone agrees on

1. **No free cursor.**
   - Focus jumps between cards, zones and buttons.
   - Inscryption rebuilt its console controls after a stick cursor "wasn't good enough".
   - Balatro moves its one cursor to the focused node and treats A as a click.
2. **One fixed stage.**
   - The game is laid out on a fixed virtual resolution, scaled to fit and letterboxed, never reflowed.
   - Nothing scrolls. Balatro has no scrolling anywhere: long lists are paged with LB/RB and page dots.
3. **Fixed button roles on every screen** (Tag Force, Slay the Spire, XAG 112):
   - A acts, B goes back.
   - X and Y are the screen's two phase-wide actions.
   - LB/RB switch tabs or pages, LT/RT peek at the deck or scroll text.
   - Start opens Options, Select opens Run info.
   - The legend bar has a fixed position and order; only its contents change.
4. **The prompt is the binding.**
   - A control declares its button once. That single declaration draws the glyph and registers the action, so they cannot drift apart (Balatro `focus_args.button`).
   - A disabled action has no glyph.
5. **Card detail follows focus, instantly.**
   - A permanent side panel shows the focused card (Tag Force, Master Duel). Reviewers of both games complained that field text was unreadable.
   - The right stick scrolls long card text.
6. **Never make the player confirm the obvious.**
   - A single legal target is picked automatically. Rush Duel was criticised for this.
   - Empty phases are skipped (Tag Force).
   - Animations default to fast and cut-ins can be skipped. Every reviewed game was criticised for pace, not for its buttons.
7. **Irreversible actions take one deliberate step.**
   - End turn and Surrender are focused first and confirmed second (Monster Train).
   - Optionally, a short hold-to-confirm with a filling bar (Balatro).

## 2. Button map

| Button | Everywhere | Duel | Hand | Deck editor | Shop |
|---|---|---|---|---|---|
| D-pad / L stick | move focus (90° cone, nearest) | zones, piles, hand | left/right in card order, wraps | grid | items |
| A | act / confirm | card → short menu of legal actions only | card actions; **hold A + D-pad = reorder** | add / remove | select |
| B | back (closes the top layer, restores the focus that opened it) | cancel; with nothing open: phase bar | — | back | back |
| X | screen action 1 | inspect (full card view) | inspect | inspect | info |
| Y | screen action 2 | phase bar (next phase focused) | — | sort / filter menu | reroll |
| LB / RB | tabs / pages | RB: hand ↔ field jump; LB + D-pad: field regions | — | LB/RB: filter tabs | LB: reroll, RB: buy |
| LT / RT | — | hold LT: peek at the graveyards and banished piles | — | LT/RT: previous/next page | — |
| R stick | scroll text | card text | — | card text | — |
| Start | Options | Options | | Next duel | Next duel |
| Select (View) | Run info | chain mode: Auto → Off → On, indicator always visible | | Settings | Edit deck |

**Chain windows** follow Master Duel's always-visible toggle, plus Tag Force's one-off holds:

- Hold A as the opponent acts to force a response window.
- Hold B to skip one.
- In single player the default is **Auto**. The online drawback, that a cancel reveals your timing, doesn't apply.

## 3. Focus rules

These rules come from Balatro `controller.lua`.

- **Direction:** pick the nearest focusable node (|dx|+|dy|) inside a 90° cone in the pressed direction. Wide nodes such as tabs and bars can be entered from the side.
- **Hand:** left/right follows card order and wraps. Card lift and tilt never change which card is "next".
- **Memory:**
  - Each area remembers the position of its last focused item and returns to the nearest surviving one after a change (a played card, a reroll).
  - Opening a layer pushes the current focus onto a stack; B pops it.
- **Animations:** focus is suppressed during animations, then placed explicitly by the screen when they end.
- **Prompts:** only legal choices can be focused (already done: `.selectable`, `gamepad.js move()`).
- **Timing:**
  - D-pad repeat: first after 300 ms, then every 100 ms.
  - Stick: on above 0.5, off below 0.3.
  - 100 ms input lock when a layer opens or closes, so the press that opened it can't act inside it.
  - A followed by a direction within 120 ms counts as "select and move on", not the start of a reorder.

## 4. Feel

- **Movement:** logic sets a target transform; the visible transform eases toward it with damped velocity, and cards lean into horizontal motion (Balatro `moveable.lua`).
- **Focus on a card:** +5% scale, tilt toward the focus direction, a paper "tick" at a random pitch between 0.9 and 1.1, and a light rumble.
- **Action:** a 0.4 s decaying scale-and-rotation "juice", a heavier rumble, and screen shake on big hits.
- **Reduced motion:** turns all of the above off.

## 5. Text and readability

These rules follow Steam Deck Verified, scaled to 1080p.

- Body text at least about 14 px, 18 px preferred. The card detail panel is larger.
- Prompts use the glyphs of the controller in use; Xbox is the fallback.
- Text entry uses the built-in controller keyboard (done: `console-mode.js`), with X = backspace and Start = OK. Card-name declaration autocompletes from the card list.

## 6. Deck editor

This is the hardest screen on a pad. Tag Force and the survey agree on these points:

- Filter first, scroll never:
  - LB/RB filter tabs (Monster / Spell / Trap / Extra / Favourites).
  - LT/RT page the grid, with a "page n/m" counter.
- The deck list stays visible beside the grid. A status line shows the active sort and filter and the number of matching cards.
- Y opens one menu holding sort (one key) and filters (multiple values per key, stacking).
- A adds or removes a card; X inspects it.

## 7. Implementation plan

**Phase 1** (in the web client, `android/web`, console mode). Steps 1 and 2 of it are already done:

| Step | Content | Status |
|---|---|---|
| 1 | Controller-only input, gliding focus frame, selection-driven scroll, aim arrow, legal-target-only navigation, controller wording, on-screen keyboard, launcher install, fullscreen | done |
| 2 | Dialog and screen start focus; B closes | done |
| 3 | Fixed 16:9 stage: scale `#app` to fit 1920×1080 and letterbox it; no reflow | |
| 4 | Paging instead of scrolling: deck editor, collection, shop and roster grids paged with LT/RT and page dots; settings tabs on LB/RB | |
| 5 | Button roles per section 2: hand↔field on RB, Hold-LT pile peek, chain mode on Select, hold A/B chain overrides, hold A + D-pad hand reorder | |
| 6 | Feel per section 4: card tilt and scale on focus, focus tick sound (WebAudio, random pitch), rumble through `Gamepad.vibrationActuator`, juice on action | |
| 7 | Pace: auto-pick single targets, fast animations by default, skippable cut-ins | |
| 8 | 100 ms layer input lock; focus stack on layers | |

**Phase 2** (only if Phase 1 still feels like a web page): move the presentation to a game renderer while keeping the duel engine (ocgcore), the Python campaign and the JS CPU unchanged. The button map, focus rules and feel above carry over as they are.

## 8. Mouse and keyboard

A controller is no longer required: every screen also works with a mouse and keyboard ("desk" mode). The client is the same; only the input and the prompts change.

### How the mode switches

- The mode follows the device used last. Any controller button or stick movement selects controller mode; a mouse movement of more than 4 stage px (within one movement), a mouse button, the wheel or a key selects desk mode.
- In desk mode the legend shows key caps and mouse glyphs instead of pad glyphs, in the same order with the same labels. An entry with no desk equivalent is hidden. Texts that name a button ("Press X to inspect a card") name the key or mouse button instead, and follow rebinding.
- A pixel-art cursor shows in desk mode while the mouse is in use: it appears on the first real mouse movement (over 4 stage px) or click and hides again on a key press (not a lone Shift / Ctrl / Alt / Meta, not the inspect key) or controller input. Only while it shows does the pointer move the focus, so a keyboard-only player's focus never jumps to where the mouse happens to rest. The gold focus frame stays the one selection marker in both modes.
- After a window opens or closes (a click dropped meanwhile gives the soft refusal sound), mouse clicks wait until the pointer moves (over 4 stage px) or 350 ms pass; on a cancel-first confirm (Surrender, Quit game) they wait for both, and the resting pointer never moves its focus off the safe button, so a fast double click cannot confirm it.
- On a ROG Ally in Armoury Crate's Desktop mode the pad sends keyboard and mouse input. A banner says so until a real mouse click (a click on the banner itself does nothing else), its own button, Esc, the first arrow key or hotkey, or gamepad input; the keys still work meanwhile. Mouse movement shows it only past the same 4 px threshold as the mode switch.

### What the mouse does

| Mouse | Does |
|---|---|
| Hover | Moves the focus to what is under the pointer, as the D-pad would. Click-only controls (BUY, page arrows, Confirm) get a teal hover outline instead. Hovering never shows anything focus does not. |
| Left click | Focuses the item, then acts on it as A does. Outside a window's panel it closes the window (B). |
| Right click | On a card or relic: inspect it (X). On empty space: back (B), except where a slip would lose your place (deck editor, the duel board, duel prompts) and on the engine-stopped notice (its Restart and Quit buttons are clicked). |
| Wheel | Turns the page (LT / RT) wherever a screen or window pages; steps a slider in Settings. |
| Drag | Sliders in Settings; in a duel, a hand card onto a zone (summon / set) or a monster onto a target (attack). |

### Keyboard alone

Every action is reachable without a mouse. While the keyboard is the desk input in use, the legend shows Enter for A and the inspect key for inspecting, and on-screen texts name keys ("Press Enter on a card to tick it. Press I to read it."). Two controls that the mouse clicks are reached with the arrow keys: Up from the first row of cards in a booster's contents window focuses the favourite toggle, and Up from the shadow relics focuses the top bar's Relics button (Enter acts, Down goes back); the legend shows ↑ beside Favourite and Relics.

### Fixed keys

These keys are not hotkeys and cannot be rebound (Settings > Hotkeys shows them as "Fixed keys" and refuses them for other actions):

| Key | Does |
|---|---|
| Arrow keys, W A S D (by key position, so Z Q S D on AZERTY; Settings > Hotkeys refuses exactly the keys that move) | Move the focus (the D-pad) |
| Enter | A (choose / confirm) |
| Esc, Backspace | B (back / close the window); Esc also cancels a rebinding |
| Page Up, Page Down | LT / RT, handheld only: the previous / next page wherever a screen or window pages (the wheel's keyboard counterpart); held, a held Page Up peeks in a duel as a held LT (the duel board's legend shows it beside Peek). Settings > Hotkeys lists them under fixed keys and refuses them for actions |
| F11, Alt+Enter | Full screen on / off, like the Settings > Display switch "Fullscreen (F11)" (which a controller reaches too); the choice is remembered on this device and applied at start (a run started with `--windowed`, and a probe run, keep their window) |
| Delete | Clears a key while Settings > Hotkeys waits for one |

Ctrl, Alt and Meta combinations are never hotkeys (a held hotkey still learns its release with a modifier down). A key bound to an action that the screen or window has a job for does nothing more when that action cannot act now (D in a busy shop does not move the focus); where it has no such job at all, a W A S D key still moves (D in the relic picker or in the first deck editor of a run). Enter keeps its fixed A. Three web defaults use a fixed key and keep it: Backspace (Back), Enter (Confirm in a duel) and D (Edit deck, which wins over WASD where it works). Only their own action can take them back, by reset or by binding. Moved off their action, Backspace and Enter still do their fixed job, and the action's row in Settings > Hotkeys says so.

### Hotkeys (defaults)

The table of the web client (`android/web/hotkeys.js`) plus one handheld action (the controller's Y, for the screens whose Y action has no web hotkey) without five actions that have no job here: `title.prev` / `title.next` and `card.prev` / `card.next` (the arrow keys already turn the title carousel and step a card window) and `duel.log` (no duel log screen). Two actions share a key only where they never meet (B is Battle Phase in a duel and Buy in the shop). Generated from `handheld/godot/scripts/hotkeys.gd` and kept in sync by hand.

| Group | Action | Default | Where |
|---|---|---|---|
| General | Back / Close window | Esc / Backspace | everywhere (Esc is fixed) |
| General | Inspect the card under the mouse | I | everywhere: with the mouse in use the card or relic under the pointer (as a right click; on empty space nothing, and the key leaves the cursor shown); with the keyboard in use (no mouse yet, or a key pressed since) the focused card or relic, as X on a controller, wherever the legend offers Inspect / Info / View Deck (and the focused relic on the shadow relic screen). The desk legend shows I beside every such entry |
| General | Open Settings | P | title, deck editor, route map, shop, duel, run end |
| General | The screen's Y action (Spin all, Lock relic, Sort, Skip relic, Next boss) | Y | everywhere (handheld only): presses the controller's Y, and the desk legend shows Y on every entry it acts on (Spin all, Lock relic, Sort, Skip relic, Next boss, Phases on the duel board, Mark in a deck card window, Sell in Run relics). Selling a relic by Y asks first ("Sell <relic> for N coins?", Keep focused); the controller's Y and a click on Sell do not |
| General | Restart the run (hold 3 seconds, before the first duel ends) | R | deck editor, route map, duel |
| Duel | Next phase (confirms a waiting selection first) | Space | duel |
| Duel | Confirm selection or activation | Enter | duel |
| Duel | Cancel / Do not chain | X | duel |
| Duel | Go to the Battle Phase | B | duel |
| Duel | Go to Main Phase 2 | M | duel |
| Duel | End turn | E | duel |
| Duel | Change chain mode | C | duel |
| Duel | Duel options | O | duel |
| Choices | Choose option 1 … 5 | 1 … 5 | duel, route map (the opponents) |
| Shop and deck | Buy the selected items | B | shop |
| Shop and deck | Reroll the shop | R | shop (also the reward slots' Reroll and the relic pickers' Reroll) |
| Shop and deck | Next duel | N | shop, deck editor (on the reward screen: Confirm) |
| Shop and deck | Edit deck / Back to shop | D | shop, route map, deck editor, reward screen |
| Shop and deck | Search cards | F | deck editor and its Sort / filter window |
| Menus | Previous tab | Q | deck editor, other screens, windows |
| Menus | Next tab | E | deck editor, other screens, windows |

### Settings > Hotkeys

Every action above with its two key slots and a reset, "Reset All Hotkeys", and the fixed keys, paged (no scrolling). Click a slot (or focus it and press A), then press the new key: Esc, B on a controller, or a click anywhere cancels; Delete clears the slot. A reserved key (Esc, Tab, Delete, F1, F3, F5, F6, F7, F10, F11, F12; F2, F4, F8 and F9 can be bound), a fixed key, or a key another action already uses where the two meet is refused with a message. The keys are saved on this device (`handheld-device.json`, `"hotkeys"`; a hand-edited file is held to the same rules when it is read: reserved, fixed, upper-case and clashing keys are dropped), and the legend and on-screen prompts show the new keys at once.
