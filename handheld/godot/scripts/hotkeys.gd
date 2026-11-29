class_name Hotkeys
## Keyboard hotkeys in desk mode (web hotkeys.js, verbatim): every action, its group, label, default keys and scopes; the
## reserved and ignored keys; two key slots per action; two actions share a key only when their scopes never meet.
## Overrides are kept in the device settings (handheld-device.json "hotkeys": {action id: [key, key]}).
##
## A key is the web's key name: letters lowercased, " " as "Space", the digit row and number pad as their digit,
## "ArrowLeft", "Enter", "Escape", "Backspace", "F2", … Ctrl / Alt / Meta presses are never hotkeys.
## Scopes: "any" meets every scope; "card" is the open card window, "dialog" any other open window, "menu" every other
## screen; "title", "duel", "shop", "draft", "routes" are those screens. A layer names its scope with hotkey_scope().
##
## Handheld difference from hotkeys.js: the web's title.prev / title.next (arrow keys on the main menu) and card.prev /
## card.next (arrow keys in the card window) are left out. Arrow keys always take the D-pad path here (Pad), which already
## turns the title carousel and steps a card window, so those four actions could never fire. The web's duel.log ("Open
## or close the duel log", L) is left out too: this client has no duel log screen (ruling, Task 4 fix round 1).
##
## Handheld-only action (final fix B3): "pad.y", the controller's Y by position (key Y, every scope): on a screen whose
## Y action has no web hotkey (Spin all, Lock relic, Sort, Skip relic, Next boss) it presses Y, so a keyboard-only
## player reaches it; the legend shows its key there.
##
## docs/HANDHELD-CONTROLS.md section 8 lists this table ("Hotkeys (defaults)") and the fixed keys: it is kept in sync
## by hand, so a change to ACTIONS or to the fixed keys (Pad, SettingsHotkeys.FIXED_KEYS) updates that section too.

const SLOTS := 2
const GROUPS := ["General", "Duel", "Choices", "Shop and deck", "Menus"]
const DEVICE_KEY := "hotkeys"

const ACTIONS := [
	{"id": "back", "group": "General", "label": "Back / Close window", "keys": ["Escape", "Backspace"], "fixed": "Escape", "scopes": ["any"]},
	{"id": "inspect", "group": "General", "label": "Inspect the card under the mouse", "keys": ["i"], "scopes": ["any"]},
	{"id": "settings", "group": "General", "label": "Open Settings", "keys": ["p"], "scopes": ["duel", "shop", "draft", "routes", "title", "menu"]},
	{"id": "pad.y", "group": "General", "label": "The screen's Y action (Spin all, Lock relic, Sort, Skip relic, Next boss)", "keys": ["y"], "scopes": ["any"]},
	{"id": "run.restart", "group": "General", "label": "Restart the run (hold 3 seconds, before the first duel ends)", "keys": ["r"], "scopes": ["draft", "routes", "duel"]},
	{"id": "duel.next-phase", "group": "Duel", "label": "Next phase (confirms a waiting selection first)", "keys": ["Space"], "scopes": ["duel"]},
	{"id": "duel.confirm", "group": "Duel", "label": "Confirm selection or activation", "keys": ["Enter"], "scopes": ["duel"]},
	{"id": "duel.cancel", "group": "Duel", "label": "Cancel / Do not chain", "keys": ["x"], "scopes": ["duel"]},
	{"id": "duel.battle", "group": "Duel", "label": "Go to the Battle Phase", "keys": ["b"], "scopes": ["duel"]},
	{"id": "duel.main2", "group": "Duel", "label": "Go to Main Phase 2", "keys": ["m"], "scopes": ["duel"]},
	{"id": "duel.end-turn", "group": "Duel", "label": "End turn", "keys": ["e"], "scopes": ["duel"]},
	{"id": "duel.chain", "group": "Duel", "label": "Change chain mode", "keys": ["c"], "scopes": ["duel"]},
	{"id": "duel.options", "group": "Duel", "label": "Duel options", "keys": ["o"], "scopes": ["duel"]},
	{"id": "choice-1", "group": "Choices", "label": "Choose option 1", "keys": ["1"], "scopes": ["duel", "routes"]},
	{"id": "choice-2", "group": "Choices", "label": "Choose option 2", "keys": ["2"], "scopes": ["duel", "routes"]},
	{"id": "choice-3", "group": "Choices", "label": "Choose option 3", "keys": ["3"], "scopes": ["duel", "routes"]},
	{"id": "choice-4", "group": "Choices", "label": "Choose option 4", "keys": ["4"], "scopes": ["duel", "routes"]},
	{"id": "choice-5", "group": "Choices", "label": "Choose option 5", "keys": ["5"], "scopes": ["duel", "routes"]},
	{"id": "shop.buy", "group": "Shop and deck", "label": "Buy the selected items", "keys": ["b"], "scopes": ["shop"]},
	{"id": "shop.reroll", "group": "Shop and deck", "label": "Reroll the shop", "keys": ["r"], "scopes": ["shop"]},
	{"id": "shop.next", "group": "Shop and deck", "label": "Next duel", "keys": ["n"], "scopes": ["shop", "draft"]},
	{"id": "shop.deck", "group": "Shop and deck", "label": "Edit deck / Back to shop", "keys": ["d"], "scopes": ["shop", "routes", "draft"]},
	{"id": "deck.search", "group": "Shop and deck", "label": "Search cards", "keys": ["f"], "scopes": ["draft", "menu"]},
	{"id": "tab.prev", "group": "Menus", "label": "Previous tab", "keys": ["q"], "scopes": ["draft", "menu", "dialog"]},
	{"id": "tab.next", "group": "Menus", "label": "Next tab", "keys": ["e"], "scopes": ["draft", "menu", "dialog"]},
]
## Hints under a label (web HINTS).
const HINTS := {
	"choice-1": "Card menu, chain or selection choices in a duel; the opponents on the duel select screen.",
	"inspect": "Works on every screen with cards.",
}
## Keys that keep their own jobs (web RESERVED): never bound to an action.
const RESERVED := ["Escape", "Tab", "Delete", "F1", "F3", "F5", "F6", "F7", "F10", "F11", "F12", "ContextMenu", "PrintScreen", "Pause"]
## Key names that are never a key of their own (web IGNORED: lone modifiers, dead keys).
const IGNORED := ["Dead", "Unidentified", "Process", "Shift", "Control", "Alt", "AltGraph", "Meta", "OS", "CapsLock", "NumLock", "ScrollLock", "Fn", "FnLock", "Hyper", "Super", "Symbol", "SymbolLock", "Compose"]

## Godot keycodes with a web key name of their own (everything else: its printable character, or its F-key name).
const NAMED := {
	KEY_ESCAPE: "Escape", KEY_TAB: "Tab", KEY_BACKTAB: "Tab", KEY_BACKSPACE: "Backspace", KEY_ENTER: "Enter",
	KEY_KP_ENTER: "Enter", KEY_SPACE: "Space", KEY_DELETE: "Delete", KEY_INSERT: "Insert", KEY_HOME: "Home",
	KEY_END: "End", KEY_PAGEUP: "PageUp", KEY_PAGEDOWN: "PageDown", KEY_LEFT: "ArrowLeft", KEY_RIGHT: "ArrowRight",
	KEY_UP: "ArrowUp", KEY_DOWN: "ArrowDown", KEY_MENU: "ContextMenu", KEY_PRINT: "PrintScreen", KEY_PAUSE: "Pause",
	KEY_SHIFT: "Shift", KEY_CTRL: "Control", KEY_ALT: "Alt", KEY_META: "Meta", KEY_CAPSLOCK: "CapsLock",
	KEY_NUMLOCK: "NumLock", KEY_SCROLLLOCK: "ScrollLock",
}
const ARROWS := {"ArrowLeft": "←", "ArrowRight": "→", "ArrowUp": "↑", "ArrowDown": "↓"}

static func action(id: String) -> Dictionary:
	for a in ACTIONS:
		if a.id == id:
			return a
	return {}

## The web key name of a key event ("" for a lone modifier or a key without a name).
static func event_key(e: InputEventKey) -> String:
	var phys := e.physical_keycode
	if phys >= KEY_0 and phys <= KEY_9:
		return str(phys - KEY_0)
	if e.keycode >= KEY_KP_0 and e.keycode <= KEY_KP_9:
		return str(e.keycode - KEY_KP_0)
	var code := e.keycode if e.keycode != KEY_NONE else phys
	if NAMED.has(code):
		var named: String = NAMED[code]
		return "" if named in IGNORED else named
	if code >= KEY_F1 and code <= KEY_F35:
		return "F%d" % (code - KEY_F1 + 1)
	var label := e.key_label if e.key_label != KEY_NONE else code
	if label > 32 and label < 0x110000 and label < KEY_SPECIAL:
		return String.chr(label).to_lower()
	if e.unicode > 32:
		return String.chr(e.unicode).to_lower()
	return ""

## web keyLabel: arrows as arrows, Escape as "Esc", single characters upper case, other names as they are.
static func key_label(key: String) -> String:
	if key == "":
		return "—"
	if ARROWS.has(key):
		return ARROWS[key]
	if key == "Escape":
		return "Esc"
	if key.length() == 1:
		return key.to_upper()
	return key

static func scopes_meet(a: Array, b: Array) -> bool:
	if "any" in a or "any" in b:
		return true
	for s in a:
		if s in b:
			return true
	return false

static func bindable(key: String) -> bool:
	return key != "" and key.length() <= 24 and not key in RESERVED and not key in IGNORED

## Key names Pad keeps for itself (the arrows, WASD by position on QWERTY, Enter, Backspace, Page Up / Down): only an action whose
## web default they are may hold them (Settings > Hotkeys refuses them for any other).
const FIXED_NAMES := ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "w", "a", "s", "d", "Enter", "Backspace", "PageUp", "PageDown"]

## A saved key `k` for action `a`, by the rules Settings > Hotkeys applies when binding (a hand-edited save cannot do
## what the window refuses): a bindable key name as Hotkeys.event_key spells it (one character lower case), a fixed
## key only on its own action.
static func _saved_ok(k: Variant, a: Dictionary) -> bool:
	if not k is String or k == "":
		return false
	if k == a.get("fixed", ""):
		return true
	if not bindable(k) or (k.length() == 1 and k != k.to_lower()):
		return false
	return not k in FIXED_NAMES or k in a.keys

## Saved overrides -> the full keymap {id: [key or "", …]} (always SLOTS long; web resolve). Unknown actions, bad,
## reserved and fixed keys are dropped; a fixed key stays in its first slot; a key an earlier action already holds where
## their scopes meet is dropped (the window refuses such a clash).
static func resolve(saved: Variant) -> Dictionary:
	var out := {}
	for a in ACTIONS:
		var row: Array = saved[a.id] if saved is Dictionary and saved.get(a.id) is Array else a.keys
		var keys: Array = []
		for i in SLOTS:
			var k = row[i] if i < row.size() else ""
			keys.append(k if _saved_ok(k, a) else "")
		if a.has("fixed"):
			keys[0] = a.fixed
			if keys[1] == a.fixed:
				keys[1] = ""
		if keys[1] != "" and keys[1] == keys[0]:
			keys[1] = ""
		out[a.id] = keys
	# A clash (two actions whose scopes meet holding one key): the action that holds it as its web default keeps it,
	# else the earlier one in the table.
	for i in ACTIONS.size():
		for j in range(i + 1, ACTIONS.size()):
			var a: Dictionary = ACTIONS[i]
			var b: Dictionary = ACTIONS[j]
			if not scopes_meet(a.scopes, b.scopes):
				continue
			for k in out[a.id].duplicate():
				if k == "" or not k in out[b.id]:
					continue
				var loser: Dictionary = a if (k in b.keys and not k in a.keys) else b
				# The Back key (fixed) never moves.
				if k == loser.get("fixed", ""):
					loser = a if loser == b else b
				out[loser.id][out[loser.id].find(k)] = ""
	return out

## The full keymap -> overrides to save: only actions that differ from their defaults (web overrides).
static func overrides(map: Dictionary) -> Dictionary:
	var defaults := resolve(null)
	var out := {}
	for a in ACTIONS:
		var keys: Array = map.get(a.id, [])
		if keys != defaults[a.id]:
			out[a.id] = keys.duplicate()
	return out

## Every pair of actions whose scopes meet and that share a key: [{key, a, b}] (web conflicts).
static func conflicts(map: Dictionary) -> Array:
	var out: Array = []
	for i in ACTIONS.size():
		for j in range(i + 1, ACTIONS.size()):
			var a: Dictionary = ACTIONS[i]
			var b: Dictionary = ACTIONS[j]
			if not scopes_meet(a.scopes, b.scopes):
				continue
			for k in map.get(a.id, []):
				if k != "" and k in map.get(b.id, []):
					out.append({"key": k, "a": a.id, "b": b.id})
	return out

## Puts `key` in action `id`'s slot (web bind): a key another action already uses where their scopes meet moves over;
## that action takes this slot's old key unless it would clash again. {map, swapped: [{id, slot}], error}.
static func bind(map: Dictionary, id: String, slot: int, key: String) -> Dictionary:
	var a := action(id)
	if a.is_empty() or slot < 0 or slot >= SLOTS:
		return {"map": map, "swapped": [], "error": "unknown"}
	if a.has("fixed") and slot == 0:
		return {"map": map, "swapped": [], "error": "fixed"}
	var next := map.duplicate(true)
	if key == "":
		next[id][slot] = ""
		return {"map": next, "swapped": [], "error": ""}
	if not bindable(key):
		return {"map": map, "swapped": [], "error": "reserved"}
	var old: String = next[id][slot]
	if old == key:
		return {"map": next, "swapped": [], "error": ""}
	var other: int = next[id].find(key)
	if other >= 0:
		next[id][other] = old
		next[id][slot] = key
		return {"map": next, "swapped": [], "error": ""}
	var swapped: Array = []
	for b in ACTIONS:
		if b.id == id or not scopes_meet(a.scopes, b.scopes):
			continue
		var at: int = next[b.id].find(key)
		if at < 0:
			continue
		var free: bool = old != "" and not old in next[b.id]
		if free:
			for c in ACTIONS:
				if c.id != id and c.id != b.id and scopes_meet(b.scopes, c.scopes) and old in next[c.id]:
					free = false
		next[b.id][at] = old if free else ""
		swapped.append({"id": b.id, "slot": at})
	next[id][slot] = key
	return {"map": next, "swapped": swapped, "error": ""}

static func reset(map: Dictionary, id: String) -> Dictionary:
	var next := map.duplicate(true)
	next[id] = resolve(null)[id]
	return next

## The live keymap from the device settings, resolved once and again only after the saved overrides change
## (GameSettings.set_device of DEVICE_KEY calls invalidate()).
static var _cached := {}
static var _dirty := true
## Bumped whenever the keymap may have changed (Legend rebuilds its key caps then).
static var version := 0

static func current() -> Dictionary:
	if _dirty:
		_dirty = false
		_cached = resolve(GameSettings.device(DEVICE_KEY, null))
	return _cached

static func invalidate() -> void:
	_dirty = true
	version += 1

## Saves a full keymap as overrides in the device settings.
static func save(map: Dictionary) -> void:
	GameSettings.set_device(DEVICE_KEY, overrides(map))

static func keys_for(id: String) -> Array:
	return current().get(id, [])

## The first bound key of an action ("" when it has none).
static func first_key(id: String) -> String:
	for k in keys_for(id):
		if k != "":
			return k
	return ""

## web labelFor: the action's keys as "Q / E", "—" without any.
static func label_for(id: String) -> String:
	var labels: Array = keys_for(id).filter(func(k): return k != "").map(func(k): return key_label(k))
	return " / ".join(labels) if not labels.is_empty() else "—"

## The action a key press stands for in `scope` ("" for none; never with Ctrl / Alt / Meta held, unless
## `any_modifier`: a key's release resolves whatever modifier is down by then, so a held hotkey always learns it was let go).
static func action_for(e: InputEventKey, scope: String, any_modifier: bool = false) -> String:
	if not any_modifier and (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
		return ""
	var key := event_key(e)
	if key == "":
		return ""
	var map := current()
	for a in ACTIONS:
		if key in map[a.id] and ("any" in a.scopes or scope in a.scopes):
			return a.id
	return ""
