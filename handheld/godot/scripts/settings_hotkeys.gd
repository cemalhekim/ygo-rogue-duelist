class_name SettingsHotkeys
extends RefCounted
## Settings > Hotkeys (web hotkeys-ui.js hotkeysPane / hotkeyAction): every action of the keymap (Hotkeys.ACTIONS) under
## its group, with its two keys and a reset; "Reset All Hotkeys"; the fixed keys (focus moves, A, B, full screen) as a
## read-only group. Paged with the window's pager, never scrolled. Rebinding: A or a click on a key, then the new key on
## the keyboard. Escape cancels, Delete clears the slot, B (pad) or a click anywhere cancels too. A reserved or fixed key,
## and a key another action already uses where their scopes meet, is refused with the web's wording ("That key can't be
## used: …", "Same key as: …"). While a key is awaited nothing else acts (SettingsWindow routes everything here and Pad
## hands every key press to key_capture first).
## Focus: one cell, `cur_id` (an action id, or "all" for Reset All) and `cur_col` (0 / 1 the key slots, 2 the reset).

const TOP := 280.0
const BOTTOM := 886.0
const X0 := 60.0
const W := 1380.0
const HEAD_H := 36.0
const ROW_H := 60.0
const GAP := 7.0
const SLOT_W := 150.0
const KEY_H := 44.0
const RESET_W := 56.0
const ALL_RECT := Rect2(1140, 204, 300, 56)
## Keys the client keeps for itself (Pad: focus moves, A, B): never bound to an action, except where they are that
## action's own default (Backspace for Back, Enter for Confirm, D for Edit deck stay as the web has them).
const FIXED_KEYS := ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "w", "a", "s", "d", "Enter", "Backspace"]
## The read-only "Fixed keys" group: [keys, what they do].
const FIXED_ROWS := [
	[["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "w", "a", "s", "d"], "Move the focus (W A S D by key position)"],
	[["Enter"], "Choose / Confirm"],
	[["Escape", "Backspace"], "Back / Close window"],
	[["F11"], "Full screen on / off (also Alt + Enter)"],
]
const INTRO := "{press_on a} a key, then press the new one on the keyboard. {name b} cancels and Delete clears it. A key that another action already uses is refused."
## web hotkeyAction's toast, with the keys this client keeps added.
const REFUSED := "That key can't be used: Esc, Tab, Delete, the F keys, the arrows, WASD, Enter and Backspace keep their own jobs."
const CLASH := "That key can't be used. Same key as: %s"

var w: SettingsWindow
var cur_id := ""
var cur_col := 0
## The slot waiting for a key: {"id", "slot"}; empty when none.
var listen := {}
static var _pages: Array = []

func _init(window: SettingsWindow) -> void:
	w = window

func listening() -> bool:
	return not listen.is_empty()

## The pages: each a list of {line, y}; a line is {kind: "head"|"action"|"fixed", …}. A group's heading is repeated
## at the top of a page it continues on, and never ends a page.
static func pages_list() -> Array:
	if not _pages.is_empty():
		return _pages
	var lines: Array = []
	for g in Hotkeys.GROUPS:
		lines.append({"kind": "head", "text": g})
		for a in Hotkeys.ACTIONS:
			if a.group == g:
				lines.append({"kind": "action", "id": a.id})
	lines.append({"kind": "head", "text": "Fixed keys"})
	for f in FIXED_ROWS:
		lines.append({"kind": "fixed", "keys": f[0], "label": f[1]})
	var page: Array = []
	var y := TOP
	var head := {}
	for line in lines:
		var h := HEAD_H if line.kind == "head" else ROW_H
		var need := h + (ROW_H + GAP if line.kind == "head" else 0.0)
		if y + need > BOTTOM:
			_pages.append(page)
			page = []
			y = TOP
			if line.kind != "head":
				page.append({"line": head, "y": y})
				y += HEAD_H + GAP
		if line.kind == "head":
			head = line
		page.append({"line": line, "y": y})
		y += h + GAP
	_pages.append(page)
	return _pages

func pages() -> int:
	return pages_list().size()

func _page() -> Array:
	return pages_list()[clampi(w.page, 0, pages() - 1)]

func page_ids() -> Array:
	var out: Array = []
	for e in _page():
		if e.line.kind == "action":
			out.append(e.line.id)
	return out

## The focus on the page's first key (after a page or tab change).
func reset_focus() -> void:
	var ids := page_ids()
	cur_id = ids[0] if not ids.is_empty() else "all"
	cur_col = 0 if _enabled(cur_id, 0) else 1

static func _enabled(id: String, col: int) -> bool:
	return not (col == 0 and Hotkeys.action(id).has("fixed"))

static func _is_default(id: String) -> bool:
	return Hotkeys.current()[id] == Hotkeys.resolve(null)[id]

static func _changed() -> bool:
	for a in Hotkeys.ACTIONS:
		if not _is_default(a.id):
			return true
	return false

## The legend's first entry for the focused cell; while a key is awaited the whole legend.
func legend() -> Array:
	if listening():
		return [["", "Clear", "key:Delete"], ["b", "Cancel"]]
	if cur_id == "all":
		return [["a", "Reset all"]] if _changed() else []
	if cur_col == 2:
		return [["a", "Reset"]] if not _is_default(cur_id) else []
	return [["a", "Change key"]]

func pad_dir(d: Vector2i) -> void:
	if listening():
		return
	if d.y != 0:
		var ids: Array = ["all"] + page_ids()
		var i := clampi(ids.find(cur_id) + d.y, 0, ids.size() - 1)
		if ids[i] == cur_id:
			return
		cur_id = ids[i]
		if cur_id != "all" and not _enabled(cur_id, cur_col):
			cur_col = 1
	elif d.x != 0 and cur_id != "all":
		var c := cur_col + d.x
		if c >= 0 and c <= 2 and not _enabled(cur_id, c):
			c += d.x
		if c < 0 or c > 2:
			return
		cur_col = c
	else:
		return
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	w.refresh_legend()

## A on the focused cell: a key slot starts listening, a reset resets the action, Reset All every action.
func activate() -> void:
	if cur_id == "all":
		if _changed():
			Hotkeys.save(Hotkeys.resolve(null))
			w.status = "Hotkeys reset to default"
			Sfx.play("press")
	elif cur_col == 2:
		if not _is_default(cur_id):
			Hotkeys.save(Hotkeys.reset(Hotkeys.current(), cur_id))
			w.status = ""
			Sfx.play("press")
	elif _enabled(cur_id, cur_col):
		listen = {"id": cur_id, "slot": cur_col}
		w.status = ""
		Sfx.play("press")
		Pad.rumble(0.15, 0.0, 0.04)
	w.refresh_legend()

func cancel() -> void:
	if not listening():
		return
	listen = {}
	Sfx.play("back")
	w.refresh_legend()

## Pad hands every key press here first while a key is awaited (true = taken). A lone modifier or a Ctrl / Alt / Meta
## combination waits for the real key (combinations are never hotkeys).
func key_capture(e: InputEventKey) -> bool:
	if not listening():
		return false
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
		return true
	var key := Hotkeys.event_key(e)
	if key == "":
		return true
	if key == "Escape":
		cancel()
	else:
		_apply("" if key == "Delete" else key, Pad.WASD.has(e.physical_keycode))
	return true

func _apply(key: String, wasd: bool) -> void:
	var id: String = listen.id
	var slot: int = listen.slot
	listen = {}
	var map := Hotkeys.current()
	w.refresh_legend()
	if key != "":
		var own: bool = key in Hotkeys.action(id).keys
		if not Hotkeys.bindable(key) or ((key in FIXED_KEYS or wasd) and not own):
			_refuse(REFUSED)
			return
		var a := Hotkeys.action(id)
		for b in Hotkeys.ACTIONS:
			if b.id != id and Hotkeys.scopes_meet(a.scopes, b.scopes) and key in map[b.id]:
				_refuse(CLASH % b.label)
				return
	var r := Hotkeys.bind(map, id, slot, key)
	if r.error != "":
		_refuse(REFUSED)
		return
	Hotkeys.save(r.map)
	w.status = ""
	Sfx.play("press")
	print("settings: hotkey %s slot %d = '%s'" % [id, slot, key])

func _refuse(text: String) -> void:
	w.status = text
	Sfx.play("back")
	print("settings: hotkey refused: ", text)

# --- Layout (card coordinates) ---

func _line_rect(e: Dictionary) -> Rect2:
	return Rect2(X0, e.y, W, HEAD_H if e.line.kind == "head" else ROW_H)

## The cells of an action row: [slot 0, slot 1, reset].
static func cells(r: Rect2) -> Array:
	var cy := r.get_center().y - KEY_H / 2.0
	var reset := Rect2(r.end.x - 16 - RESET_W, cy, RESET_W, KEY_H)
	var s1 := Rect2(reset.position.x - 12 - SLOT_W, cy, SLOT_W, KEY_H)
	var s0 := Rect2(s1.position.x - 12 - SLOT_W, cy, SLOT_W, KEY_H)
	return [s0, s1, reset]

func _cell_rect(id: String, col: int) -> Rect2:
	if id == "all":
		return ALL_RECT
	for e in _page():
		if e.line.kind == "action" and e.line.id == id:
			return cells(_line_rect(e))[col]
	return Rect2()

# --- Mouse (Pointer contract, through SettingsWindow) ---

## Targets: "all", "k:<id>:<slot>" the key slots, "r:<id>" the resets.
func targets() -> Array:
	var list: Array = [{"id": "all", "rect": w.to_stage(ALL_RECT)}]
	for e in _page():
		if e.line.kind != "action":
			continue
		var c := cells(_line_rect(e))
		for i in 2:
			if _enabled(e.line.id, i):
				list.append({"id": "k:%s:%d" % [e.line.id, i], "rect": w.to_stage(c[i])})
		list.append({"id": "r:" + e.line.id, "rect": w.to_stage(c[2])})
	return list

func pointer_focus(id: Variant) -> void:
	if listening():
		return
	var key := str(id)
	var to_id := cur_id
	var to_col := cur_col
	if key == "all":
		to_id = "all"
	elif key.begins_with("k:"):
		var parts := key.split(":")
		to_id = parts[1]
		to_col = int(parts[2])
	elif key.begins_with("r:"):
		to_id = key.substr(2)
		to_col = 2
	else:
		return
	if to_id == cur_id and (to_col == cur_col or to_id == "all"):
		return
	cur_id = to_id
	cur_col = to_col
	Sfx.play("tick")
	w.refresh_legend()

## A left click on a cell focuses and presses it; any click while a key is awaited cancels (web: clicking anywhere
## else cancels, like Esc; a second click on the listening key stops listening).
func pointer_click(id: Variant, button: MouseButton) -> bool:
	if listening():
		if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
			cancel()
		return true
	if button != MOUSE_BUTTON_LEFT:
		return button == MOUSE_BUTTON_RIGHT
	pointer_focus(id)
	activate()
	return true

# --- Drawing ---

func draw(card: Control, t: float, live: bool) -> void:
	var text := UIKit.font("text")
	var display := UIKit.font("display")
	UIKit.draw_block(card, text, Rect2(X0, 196, 1050, 76), Wording.fill(INTRO), 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	var changed := _changed()
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if changed else UIKit.DISABLED, 12, Color(1, 1, 1, 0.14) if changed else UIKit.DISABLED_EDGE), ALL_RECT)
	_centred(card, display, "Reset All Hotkeys", ALL_RECT, 30, UIKit.TEXT if changed else UIKit.MUTED)
	var map := Hotkeys.current()
	var clashes := Hotkeys.conflicts(map)
	for e in _page():
		var r := _line_rect(e)
		match e.line.kind:
			"head":
				card.draw_string(display, Vector2(r.position.x + 4, r.position.y + 29), e.line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UIKit.NAME)
			"fixed":
				_draw_fixed(card, e.line, r)
			_:
				_draw_action(card, e.line.id, r, map, clashes)
	if live and not cur_id.is_empty():
		UIKit.draw_focus(card, _cell_rect(cur_id, cur_col), 10, t)

func _draw_action(card: Control, id: String, r: Rect2, map: Dictionary, clashes: Array) -> void:
	var a := Hotkeys.action(id)
	var others: Array = []
	for c in clashes:
		if c.a == id or c.b == id:
			others.append(Hotkeys.action(c.b if c.a == id else c.a).label)
	var note := ("Same key as: " + ", ".join(others)) if not others.is_empty() else str(Hotkeys.HINTS.get(id, ""))
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if id == cur_id else UIKit.PANEL, 12, UIKit.BAD if not others.is_empty() else Color(1, 1, 1, 0.08)), r)
	var c := cells(r)
	var display := UIKit.font("display")
	var text_w: float = c[0].position.x - r.position.x - 28
	if note == "":
		var fs := UIKit.fit_line(display, a.label, text_w, 28, 18)
		card.draw_string(display, Vector2(r.position.x + 24, r.get_center().y + fs * 0.36), a.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
	else:
		var fs := UIKit.fit_line(display, a.label, text_w, 26, 18)
		card.draw_string(display, Vector2(r.position.x + 24, r.position.y + 26), a.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		var tf := UIKit.font("text")
		var ns := UIKit.fit_line(tf, note, text_w, 20, 18)
		card.draw_string(tf, Vector2(r.position.x + 24, r.position.y + 51), note, HORIZONTAL_ALIGNMENT_LEFT, text_w, ns, UIKit.BAD if not others.is_empty() else UIKit.MUTED)
	var keys: Array = map[id]
	for i in 2:
		var waiting: bool = listen.get("id", "") == id and listen.get("slot", -1) == i
		var on := _enabled(id, i)
		var fill := UIKit.CURRENT if waiting else (UIKit.PANEL_LO if on else UIKit.DISABLED)
		card.draw_style_box(UIKit.box(fill, 10, UIKit.CURRENT_EDGE if waiting else (UIKit.EDGE if on else UIKit.DISABLED_EDGE)), c[i])
		if waiting:
			_centred(card, UIKit.font("text"), "Press a key…", c[i], 24, UIKit.TEXT)
		elif str(keys[i]) != "":
			var token := "key:" + str(keys[i])
			var kw := DeskGlyphs.width(token, 40)
			DeskGlyphs.draw(card, token, Rect2(c[i].get_center().x - kw / 2.0, c[i].get_center().y - 20, kw, 40))
		else:
			_centred(card, UIKit.font("text"), "—", c[i], 26, UIKit.MUTED)
	var plain := _is_default(id)
	card.draw_style_box(UIKit.box(UIKit.PANEL_LO if not plain else UIKit.DISABLED, 10, UIKit.EDGE if not plain else UIKit.DISABLED_EDGE), c[2])
	PixelGlyphs.icon(card, "reset", c[2].get_center(), UIKit.TEXT if not plain else Color(UIKit.MUTED, 0.45))

func _draw_fixed(card: Control, line: Dictionary, r: Rect2) -> void:
	card.draw_style_box(UIKit.box(UIKit.PANEL_LO, 12, Color(1, 1, 1, 0.06)), r)
	var display := UIKit.font("display")
	var c := cells(r)
	var fs := UIKit.fit_line(display, line.label, c[0].position.x - r.position.x - 48, 28, 18)
	card.draw_string(display, Vector2(r.position.x + 24, r.get_center().y + fs * 0.36), line.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
	# The caps right-aligned where an action's key slots sit (not buttons: nothing to click).
	var x: float = c[2].end.x
	var keys: Array = line.keys
	for i in range(keys.size() - 1, -1, -1):
		var token := "key:" + str(keys[i])
		var kw := DeskGlyphs.width(token, 40)
		x -= kw
		DeskGlyphs.draw(card, token, Rect2(x, r.get_center().y - 20, kw, 40))
		x -= 12

static func _centred(card: Control, f: Font, s: String, r: Rect2, size: int, color: Color) -> void:
	var fs := UIKit.fit_line(f, s, r.size.x - 16, size, 18)
	var sw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	card.draw_string(f, Vector2(r.get_center().x - sw / 2.0, r.get_center().y + fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
