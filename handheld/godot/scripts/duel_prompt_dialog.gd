class_name DuelPromptDialog
extends Modal
## The one generic answer window for every engine prompt that is not your Main or Battle Phase command (web
## promptMarkup's .prompt panel), until the dedicated prompt screens replace it: the web's heading and notice, then
## either the engine's labelled choices as buttons (chain windows, yes/no, options, positions, zones, numbers, card
## names; paged with LT/RT when many) or, for card picks (cards, tributes, materials), Types and Attributes, the
## candidates as tiles you mark with A and send with "Confirm selection". Cancel / Finish appear where the engine allows
## them, and B means the same then. `answer` carries the response the web would send.

signal answer(response: Dictionary)

const SIZE := Vector2(1560, 860)
const ROWS := 7
const TILE := Vector2(150, 219)
const TILE_COLS := 8
const RACES := ["Warrior", "Spellcaster", "Fairy", "Fiend", "Zombie", "Machine", "Aqua", "Pyro", "Rock", "Winged Beast", "Plant", "Insect", "Thunder", "Dragon", "Beast", "Beast-Warrior", "Dinosaur", "Fish", "Sea Serpent", "Reptile", "Psychic", "Divine-Beast", "Creator God", "Wyrm", "Cyberse"]
const ATTRIBUTES := ["EARTH", "WATER", "FIRE", "WIND", "LIGHT", "DARK", "DIVINE"]
const NAMES := {15: "Choose card(s)", 20: "Choose tribute(s)", 23: "Choose materials", 26: "Choose materials", 12: "Activate effect?", 19: "Choose position", 14: "Choose effect"}

var m: Dictionary
var info: Dictionary
var kind := 0
## "list" (choices as buttons), "pick" (tiles to mark), "auto" (one button: the engine's legal default).
var mode := "list"
## Buttons: [{label, response}] (list mode) or the confirm/cancel row (pick mode).
var rows: Array = []
## Tiles: [{code, known, label, badge, value}]
var tiles: Array = []
var picked := {}
var page := 0
var sel := 0
var status_line := ""
var valid := false
var _buttons: Array[GameButton] = []
var _textures := {}

func _init(prompt: Dictionary, prompt_info: Dictionary) -> void:
	m = prompt
	info = prompt_info
	kind = int(m.get("type", 0))
	super(SIZE, _heading())
	var choices: Array = info.get("choices", []) if info.get("choices") is Array else []
	if kind in [DuelActions.M_CARD, DuelActions.M_TRIBUTE, DuelActions.M_SUM]:
		mode = "pick"
		var known: Array = info.get("known", [])
		var list: Array = m.get("selects", [])
		for i in list.size():
			var c: Dictionary = list[i]
			var k: bool = i < known.size() and known[i] == true
			var label: String = str(Game.card(int(c.get("code", 0))).get("name", "")) if k else "Face-down card"
			if kind == DuelActions.M_SUM:
				var amount := int(c.get("amount", 0))
				label += "\nValue %d%s" % [amount & 65535, (" / %d" % (amount >> 16)) if amount >> 16 else ""]
			tiles.append({"code": int(c.get("code", 0)) if k else 0, "label": label, "badge": _place(c), "p": int(c.get("controller", 0))})
	elif kind == DuelActions.M_RACE or kind == DuelActions.M_ATTRIB:
		mode = "pick"
		var names: Array = RACES if kind == DuelActions.M_RACE else ATTRIBUTES
		var available := int(m.get("available", 0))
		for b in names.size():
			if available & (1 << b):
				tiles.append({"code": 0, "label": names[b], "badge": "", "value": 1 << b, "text_only": true})
	elif choices.is_empty():
		mode = "auto"
	if info.get("direct", false) and choices.size() >= 2:
		# web: "Attack directly?" with its own two buttons.
		rows = [{"label": "Confirm direct attack", "response": choices[0].response}, {"label": "No — choose monster", "response": choices[1].response}]
	elif mode == "list":
		for c in choices:
			if c is Dictionary:
				rows.append({"label": str(c.get("label", "")), "response": c.get("response", {})})
	elif mode == "auto":
		rows = [{"label": "Confirm counters" if kind == DuelActions.M_COUNTER else "Resolve effect", "auto": true}]
	_check()
	_build()

func _heading() -> String:
	if info.get("direct", false):
		return "Attack directly?"
	if kind == DuelActions.M_CHAIN:
		return "Chain a response?" if int(info.get("chainDepth", 0)) > 0 else "Activate a card?"
	if kind == DuelActions.M_YESNO:
		return "Reroll?" if int(m.get("description", 0)) == 0x7f34a1 else "Confirm effect"
	if kind == DuelActions.M_OPTION and info.get("timeWizard", false):
		return "Call heads or tails"
	if kind == DuelActions.M_RACE or kind == DuelActions.M_ATTRIB:
		var n := int(m.get("count", 1))
		return "Choose %d %s%s" % [n, "Type" if kind == DuelActions.M_RACE else "Attribute", "s" if n > 1 else ""]
	return NAMES.get(kind, "Resolve effect")

## web placeBadge (selection-feedback.js cardPlace): "Hand", "Your GY", "Opp Field"…
static func _place(c: Dictionary) -> String:
	var loc := int(c.get("location", 0))
	var own := int(c.get("controller", c.get("player", 0))) == 0
	var private: String = {DuelSession.DECK: "Deck", DuelSession.HAND: "Hand", DuelSession.EXTRA: "Extra"}.get(loc, "")
	var shared: String = "Material" if loc & 0x80 else {DuelSession.MZONE: "Field", DuelSession.SZONE: "Field", DuelSession.GRAVE: "GY", DuelSession.REMOVED: "Banished"}.get(loc, "")
	var name := private if private != "" else shared
	if name == "":
		return ""
	return ("Opp " + name) if not own else (name if private != "" else "Your " + name)

func cancellable() -> bool:
	if mode == "pick":
		return m.get("can_cancel", false) == true
	for r in rows:
		if _is_decline(r):
			return true
	return false

## The choice B stands for: a chain pass, "No · decline", Cancel / Finish of a selection.
func _is_decline(r: Dictionary) -> bool:
	var resp = r.get("response")
	if not resp is Dictionary:
		return false
	if kind == DuelActions.M_CHAIN:
		return resp.has("index") and resp.index == null
	if kind == DuelActions.M_UNSELECT:
		return resp.has("index") and resp.index == null
	if kind in [DuelActions.M_YESNO, DuelActions.M_EFFECTYN]:
		return resp.get("yes") == false
	return false

func per_page() -> int:
	return TILE_COLS * 2 if mode == "pick" else ROWS

func pages() -> int:
	var n := tiles.size() if mode == "pick" else rows.size()
	return maxi(1, ceili(n / float(per_page())))

## The focusable places of the page: tiles then buttons, [{tile|button, index, rect}].
func _items() -> Array:
	var out: Array = []
	if mode == "pick":
		var first := page * per_page()
		for i in range(first, mini(tiles.size(), first + per_page())):
			out.append({"tile": i, "rect": _tile_rect(i - first)})
	for i in _buttons.size():
		out.append({"button": i, "rect": Rect2(_buttons[i].position, _buttons[i].size)})
	return out

func _tile_rect(slot: int) -> Rect2:
	var col := slot % TILE_COLS
	var row := slot / TILE_COLS
	var w := TILE_COLS * TILE.x + (TILE_COLS - 1) * 26.0
	var size_y := TILE.y + 56.0
	return Rect2((SIZE.x - w) / 2.0 + col * (TILE.x + 26.0), 186 + row * (size_y + 14.0), TILE.x, size_y)

func _build() -> void:
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	if mode == "pick":
		var labels := ["Confirm selection"]
		if m.get("can_cancel", false) == true:
			labels.append("Cancel")
		for i in labels.size():
			var b := GameButton.make(labels[i], Vector2(SIZE.x / 2.0 - labels.size() * 210.0 + i * 420.0 + 10.0, SIZE.y - 104), Vector2(400, 72))
			b.font_size = 34
			b.tint = Color("1f6f5a") if i == 0 else Color(0, 0, 0, 0)
			b.disabled = i == 0 and not valid
			_buttons.append(b)
			card.add_child(b)
	else:
		var shown := rows.slice(page * ROWS, (page + 1) * ROWS)
		for i in shown.size():
			var b := GameButton.make(str(shown[i].label), Vector2(130, 190 + i * 82.0), Vector2(SIZE.x - 260, 70))
			b.font_size = 30
			if _is_decline(shown[i]):
				b.tint = Color("4a2630")
			_buttons.append(b)
			card.add_child(b)
	sel = clampi(sel, 0, maxi(0, _items().size() - 1))
	_update_legend()

func _update_legend() -> void:
	var list: Array = [["a", "Select" if _focused_tile() >= 0 else "Choose"]]
	if pages() > 1:
		list.append([["lt", "rt"], "Page"])
	if cancellable():
		list.append(["b", "Cancel"])
	set_legend(list)

func _focused_tile() -> int:
	var items := _items()
	return int(items[sel].get("tile", -1)) if sel < items.size() else -1

func _process(dt: float) -> void:
	super(dt)
	var items := _items()
	for i in _buttons.size():
		_buttons[i].focused = not covered and not is_closing() and sel < items.size() and items[sel].get("button", -1) == i

## web materialStatus: whether the marked cards answer the prompt, and its status line.
func _check() -> void:
	if mode != "pick":
		valid = true
		return
	var indices := picked.keys()
	if kind == DuelActions.M_RACE or kind == DuelActions.M_ATTRIB:
		valid = indices.size() == int(m.get("count", 1))
		status_line = "%d selected" % indices.size()
		return
	if kind == DuelActions.M_SUM:
		valid = false
		_refresh_confirm()
		_check_sum.call_deferred(indices)
		return
	var units := 0
	for i in indices:
		units += int(m.selects[i].get("release_param", 1)) if kind == DuelActions.M_TRIBUTE and int(m.selects[i].get("release_param", 0)) > 0 else 1
	valid = units >= int(m.get("min", 1)) and indices.size() <= int(m.get("max", 1))
	status_line = "Selection is valid." if valid else "Selected %d; choose %d–%d%s." % [units, int(m.get("min", 1)), int(m.get("max", 1)), " tribute value" if kind == DuelActions.M_TRIBUTE else " cards"]
	_refresh_confirm()

## A Sum prompt asks the engine whether the marked cards make the total (MobileDuel.sumValid).
func _check_sum(indices: Array) -> void:
	var low := 0
	var high := 0
	for i in indices:
		var a := int(m.selects[i].get("amount", 0))
		var x := a & 65535
		var y := (a >> 16) if a >> 16 else x
		low += mini(x, y)
		high += maxi(x, y)
	var ok = await Backend.duel("sumValid", [indices])
	valid = ok == true
	status_line = "Selected Levels: %s / %d%s. %s" % [str(low) if low == high else "%d–%d" % [low, high], int(m.get("amount", 0)), " or more" if m.get("select_max", false) else "", "Valid materials." if valid else "Choose a valid combination; extra unnecessary materials cannot be used."]
	_refresh_confirm()

func _refresh_confirm() -> void:
	if mode == "pick" and not _buttons.is_empty():
		_buttons[0].disabled = not valid

func _response_for_pick() -> Dictionary:
	var indices: Array = picked.keys()
	indices.sort()
	if kind == DuelActions.M_RACE:
		var races: Array = []
		for i in indices:
			races.append("%dn" % int(tiles[i].value))
		return {"type": DuelActions.R_RACE, "races": races}
	if kind == DuelActions.M_ATTRIB:
		var attributes: Array = []
		for i in indices:
			attributes.append(int(tiles[i].value))
		return {"type": DuelActions.R_ATTRIB, "attributes": attributes}
	var t := DuelActions.R_TRIBUTE if kind == DuelActions.M_TRIBUTE else DuelActions.R_SUM if kind == DuelActions.M_SUM else DuelActions.R_CARD
	return {"type": t, "indicies": indices}

func _cancel_response() -> Dictionary:
	if mode == "pick":
		var t := DuelActions.R_TRIBUTE if kind == DuelActions.M_TRIBUTE else DuelActions.R_SUM if kind == DuelActions.M_SUM else DuelActions.R_CARD
		return {"type": t, "indicies": null}
	for r in rows:
		if _is_decline(r):
			return r.response
	return {}

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing():
		return
	var items := _items()
	var rects: Array = items.map(func(x): return x.rect)
	var to := FocusNav.nearest(rects, sel, d)
	if to >= 0:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_update_legend()

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	match name:
		"a":
			_press()
		"lt", "rt":
			var next := clampi(page + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != page:
				page = next
				sel = 0
				Sfx.play("tick")
				_build()
		"b":
			if cancellable():
				Sfx.play("back")
				_send(_cancel_response())

func _press() -> void:
	var items := _items()
	if sel >= items.size():
		return
	var it: Dictionary = items[sel]
	if it.has("tile"):
		var i: int = it.tile
		if picked.has(i):
			picked.erase(i)
		else:
			picked[i] = true
		Sfx.play("tick")
		Pad.rumble(0.25, 0.1, 0.05)
		_check()
		_update_legend()
		return
	var b: int = it.button
	_buttons[b].punch()
	if mode == "pick":
		if b == 0:
			if not valid:
				Sfx.play("back")
				return
			Sfx.play("press")
			_send(_response_for_pick())
		else:
			Sfx.play("back")
			_send(_cancel_response())
		return
	var row: Dictionary = rows[page * ROWS + b]
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	_send({"auto": true} if row.get("auto", false) else row.response)

func _send(response: Dictionary) -> void:
	if response.is_empty():
		return
	busy = true
	answer.emit(response)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	var y := 92.0
	var context := str(info.get("context", ""))
	if context != "":
		UIKit.draw_block(card, tf, Rect2(60, y, SIZE.x - 120, 34), context, 24, UIKit.MUTED)
		y += 36.0
	var notice := str(info.get("notice", ""))
	if mode == "pick" and notice == "" and tiles.size() > 0 and kind != DuelActions.M_RACE and kind != DuelActions.M_ATTRIB:
		notice = "Choose materials from your hand or field. Required total: %d%s." % [int(m.get("amount", 0)), " or more" if m.get("select_max", false) else ""] if kind == DuelActions.M_SUM else "Choose %d–%d cards." % [int(m.get("min", 1)), int(m.get("max", 1))]
	if notice != "":
		UIKit.draw_block(card, tf, Rect2(60, y, SIZE.x - 120, 44), notice, 28, UIKit.GOLD)
	if mode == "pick":
		_draw_tiles()
		UIKit.draw_block(card, tf, Rect2(60, SIZE.y - 150, SIZE.x - 120, 36), status_line, 24, UIKit.TEXT if valid else UIKit.MUTED)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(SIZE.x - 60 - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x, SIZE.y - 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UIKit.MUTED)

func _draw_tiles() -> void:
	var items := _items()
	var first := page * per_page()
	var tf := UIKit.font("text")
	for slot in range(0, mini(per_page(), tiles.size() - first)):
		var i := first + slot
		var t: Dictionary = tiles[i]
		var r := _tile_rect(slot)
		var pic := Rect2(r.position, TILE)
		if t.get("text_only", false):
			card.draw_style_box(UIKit.panel(UIKit.PANEL_HI if picked.has(i) else UIKit.PANEL, 10, Color(1, 1, 1, 0.16)), pic)
			UIKit.draw_block(card, UIKit.font("display"), pic.grow(-12), str(t.label), 30, UIKit.TEXT)
		else:
			var path: String = Game.card_image(int(t.code)) if int(t.code) > 0 else DuelLook.back_for(int(t.p))
			if not _textures.has(path):
				_textures[path] = Backend.texture(path)
			if _textures[path]:
				card.draw_texture_rect(_textures[path], pic, false, Color(1, 1, 1, 1) if picked.has(i) or picked.is_empty() else Color(0.8, 0.8, 0.8))
			if str(t.badge) != "":
				var bw := tf.get_string_size(str(t.badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 12
				card.draw_style_box(UIKit.panel(Color("172330eb"), 5, Color("9ac2b4")), Rect2(pic.position + Vector2(4, 4), Vector2(bw, 26)))
				card.draw_string(tf, pic.position + Vector2(10, 23), str(t.badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UIKit.TEXT)
			UIKit.draw_block(card, tf, Rect2(r.position.x - 6, pic.end.y + 4, r.size.x + 12, 50), str(t.label), 20, UIKit.TEXT)
		if picked.has(i):
			card.draw_style_box(UIKit.panel(Color(0, 0, 0, 0), 8, UIKit.GOLD), pic.grow(3))
			card.draw_circle(pic.position + Vector2(pic.size.x - 20, 20), 16, UIKit.GOLD)
			card.draw_polyline(PackedVector2Array([pic.position + Vector2(pic.size.x - 29, 20), pic.position + Vector2(pic.size.x - 22, 28), pic.position + Vector2(pic.size.x - 10, 12)]), UIKit.INK, 4.0, true)
	if sel < items.size() and items[sel].has("tile") and not covered and not busy:
		UIKit.draw_focus(card, (items[sel].rect as Rect2).grow(6), 10, _t)
