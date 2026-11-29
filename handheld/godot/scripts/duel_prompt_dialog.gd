class_name DuelPromptDialog
extends DuelPromptUI
## The generic answer window (web promptMarkup's .prompt panel), kept as the fallback behind the dedicated prompt
## screens (DuelPrompts): a prompt type they do not know, "Attack directly?", and any prompt after two refused answers.
## It covers the board: the web's heading and notice, then
## either the engine's labelled choices as buttons (chain windows, yes/no, options, positions, zones, numbers, card
## names; paged with LT/RT when many) or, for card picks (cards, tributes, materials), Types and Attributes, the
## candidates as tiles you mark with A and send with "Confirm selection". Cancel / Finish appear where the engine allows
## them, and B means the same then. `answer` carries the response the web would send.

const SIZE := Vector2(1560, 860)
const ROWS := 7
const TILE := Vector2(150, 219)
const TILE_COLS := 8
const NAMES := {15: "Choose card(s)", 20: "Choose tribute(s)", 23: "Choose materials", 26: "Choose materials", 12: "Activate effect?", 19: "Choose position", 14: "Choose effect"}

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
## web placeSet: the zones a several-zone place prompt still needs (0: an ordinary list).
var place_count := 0
var _sum_asked := 0

## `refused`: how many answers the engine refused for this same prompt; from two on, a last row offers the engine's
## own legal answer, so no prompt can dead-end.
func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary, refused: int = 0) -> void:
	super(owner, prompt, prompt_info, SIZE, "")
	title = _heading()
	dim = true
	var choices: Array = info.get("choices", []) if info.get("choices") is Array else []
	if kind in [DuelActions.M_CARD, DuelActions.M_TRIBUTE, DuelActions.M_SUM, DuelActions.M_RACE, DuelActions.M_ATTRIB]:
		mode = "pick"
		tiles = DuelPromptParts.tiles_for(kind, m, info)
	elif choices.is_empty():
		mode = "auto"
	if info.get("direct", false) and choices.size() >= 2:
		# web: "Attack directly?" with its own two buttons.
		rows = [{"label": "Confirm direct attack", "response": choices[0].response}, {"label": "No — choose monster", "response": choices[1].response}]
	elif mode == "list":
		rows = DuelPromptParts.rows_for(kind, m, info, choices)
		# web placeSet: a prompt for several zones collects them, then "Confirm placement" answers with all of them.
		if kind in [DuelActions.M_PLACE, DuelActions.M_DISFIELD] and int(m.get("count", 1)) > 1:
			place_count = int(m.get("count", 1))
			rows.append({"label": "Confirm placement", "confirm_places": true})
	elif mode == "auto":
		rows = [{"label": "Confirm counters" if kind == DuelActions.M_COUNTER else "Resolve effect", "auto": true}]
	if refused >= 2 and mode != "auto":
		rows.append({"label": "Use the engine’s choice", "auto": true})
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
	if kind == DuelActions.M_PLACE or kind == DuelActions.M_DISFIELD:
		# web placePromptMarkup.
		var count := int(m.get("count", 1))
		var kinds := {}
		for c in info.get("choices", []) if info.get("choices") is Array else []:
			var places = c.get("response", {}).get("places", []) if c is Dictionary and c.get("response") is Dictionary else []
			if places is Array and not places.is_empty():
				kinds[int(places[0].get("location", 0))] = true
		if count > 1:
			return "Choose %d zones." % count
		if kind == DuelActions.M_PLACE and kinds.size() == 1 and kinds.has(DuelSession.MZONE):
			return "Choose a Monster Zone."
		if kind == DuelActions.M_PLACE and kinds.size() == 1 and kinds.has(DuelSession.SZONE):
			return "Choose a Spell & Trap Zone."
		return "Choose a zone."
	if kind == DuelActions.M_RACE or kind == DuelActions.M_ATTRIB:
		var n := int(m.get("count", 1))
		return "Choose %d %s%s" % [n, "Type" if kind == DuelActions.M_RACE else "Attribute", "s" if n > 1 else ""]
	return NAMES.get(kind, "Resolve effect")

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
		for i in _pick_labels().size():
			var labels := _pick_labels()
			var w := 400.0 if labels.size() < 3 else 360.0
			var b := GameButton.make(labels[i], Vector2(SIZE.x / 2.0 - labels.size() * (w + 20.0) / 2.0 + i * (w + 20.0) + 10.0, SIZE.y - 104), Vector2(w, 72))
			b.font_size = 34
			b.tint = UIKit.PRIMARY if i == 0 else Color(0, 0, 0, 0)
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
			b.active = picked.has(page * ROWS + i)
			b.disabled = shown[i].get("confirm_places", false) and picked.size() != place_count
			_buttons.append(b)
			card.add_child(b)
	sel = clampi(sel, 0, maxi(0, _items().size() - 1))
	_update_legend()

## The pick window's buttons: Confirm selection, Cancel when the engine allows it, the engine's own answer after two
## refusals.
func _pick_labels() -> Array:
	var labels := ["Confirm selection"]
	if m.get("can_cancel", false) == true:
		labels.append("Cancel")
	for r in rows:
		labels.append(str(r.label))
	return labels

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
		_sum_asked += 1
		_check_sum.call_deferred(indices, _sum_asked)
		return
	var units := 0
	for i in indices:
		units += int(m.selects[i].get("release_param", 1)) if kind == DuelActions.M_TRIBUTE and int(m.selects[i].get("release_param", 0)) > 0 else 1
	valid = units >= int(m.get("min", 1)) and indices.size() <= int(m.get("max", 1))
	status_line = "Selection is valid." if valid else "Selected %d; choose %d–%d%s." % [units, int(m.get("min", 1)), int(m.get("max", 1)), " tribute value" if kind == DuelActions.M_TRIBUTE else " cards"]
	_refresh_confirm()

## A Sum prompt asks the engine whether the marked cards make the total (MobileDuel.sumValid).
## A reply to an older pick (the marks changed while it was on its way) is dropped.
func _check_sum(indices: Array, asked: int) -> void:
	var low := 0
	var high := 0
	for i in indices:
		var a := int(m.selects[i].get("amount", 0))
		var x := a & 65535
		var y := (a >> 16) if a >> 16 else x
		low += mini(x, y)
		high += maxi(x, y)
	var ok = await Backend.duel("sumValid", [indices])
	if asked != _sum_asked:
		return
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
				cancelled = true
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
		var label: String = _pick_labels()[b]
		if b == 0:
			if not valid:
				Sfx.play("back")
				return
			Sfx.play("press")
			_send(_response_for_pick())
		elif label == "Cancel":
			Sfx.play("back")
			cancelled = true
			_send(_cancel_response())
		else:
			Sfx.play("press")
			_send({"auto": true})
		return
	var index := page * ROWS + b
	var row: Dictionary = rows[index]
	if row.get("confirm_places", false):
		if picked.size() != place_count:
			Sfx.play("back")
			return
		Sfx.play("press")
		_send(_places_response())
		return
	if place_count > 0 and not row.get("auto", false):
		# A zone of a several-zone prompt is marked (again: unmarked) until the count is reached.
		if picked.has(index):
			picked.erase(index)
		elif picked.size() < place_count:
			picked[index] = true
		Sfx.play("tick")
		_build()
		return
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	cancelled = _is_decline(row)
	_send({"auto": true} if row.get("auto", false) else row.response)

## web confirm-places: every marked zone in one answer (each listed choice carries one place).
func _places_response() -> Dictionary:
	var indices: Array = picked.keys()
	indices.sort()
	var places: Array = []
	var first: Dictionary = rows[indices[0]].response
	for i in indices:
		places.append(rows[i].response.places[0])
	return {"type": first.get("type"), "places": places}

func _send(response: Dictionary) -> void:
	send(response)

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
		UIKit.draw_block(card, tf, Rect2(60, y, SIZE.x - 120, 44), notice, 28, UIKit.NAME)
	if mode == "pick":
		_draw_tiles()
		UIKit.draw_block(card, tf, Rect2(60, SIZE.y - 150, SIZE.x - 120, 36), status_line, 24, UIKit.TEXT if valid else UIKit.MUTED)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(SIZE.x - 60 - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, SIZE.y - 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
		desk_pager(text, SIZE.x - 60, SIZE.y - 24, page, pages())

func _draw_tiles() -> void:
	var items := _items()
	var focus := Rect2()
	if sel < items.size() and items[sel].has("tile") and not covered and not busy:
		focus = items[sel].rect
	DuelPromptParts.draw_tiles(card, tiles, picked, page * per_page(), per_page(), _tile_rect, TILE, _textures, focus, _t)

# Desk mode (DuelPromptDialogDesk).
func desk_targets() -> Array: return DuelPromptDialogDesk.targets(self)
func pointer_focus(id: Variant) -> void: DuelPromptDialogDesk.focus(self, id)
func choose_nth(n: int) -> bool: return DuelPromptDialogDesk.choose_nth(self, n)
func pointer_click(id: Variant, button: MouseButton) -> bool:
	return super(id, button) or (button == MOUSE_BUTTON_RIGHT and DuelPromptDialogDesk.inspect(self, id))
