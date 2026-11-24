# Handheld controls design (ROG Ally, controller only)

Design for the handheld fork, written 2026-11-24 from three studies:

- Balatro's controller system, read from the game's own Lua source.
- Yu-Gi-Oh! GX Tag Force (PSP): the game's text tables and the US manual.
- A survey of Master Duel and other controller card games: Link Evolution, Rush Duel, Slay the Spire, Monster Train, Inscryption, Wildfrost. It also covers the Xbox Accessibility Guidelines 107/112 and Steam Deck Verified rules.

The full study notes, with sources, are kept locally in `~/Workspace/Personal/_ref/cardgames/notes/`. No code or assets from those games are used here.

Target: a 1920×1080 7" screen, Xbox-layout buttons, no mouse, no touch, no keyboard.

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
