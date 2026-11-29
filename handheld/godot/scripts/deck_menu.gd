class_name DeckMenu
extends Modal
## Y in the deck editor (handheld design §6: one menu for sort and filters). It holds the web editor's Sort dropdown
## and the search window (card-search.js openSearch): Monster Type, Attribute, Level, "Any selected / All selected",
## the ★ (Marked Yes) and ? (Randomized only) flags and the 48 effect categories as icon toggles; then the web
## toolbar's reset ("Reset filters") and "Deselect all". Left/right changes a row's value, A toggles an icon or presses
## a button, the D-pad moves by the focus rule; the grid behind follows every change. B closes.
## Desk mode adds the web search window's text field ("Search names / effect text", top right): the physical keyboard
## types into it while it holds the focus (the deck.search hotkey opens the window there; a click, the pointer or Up from
## the first row reach it); every key goes to the field then, Enter closes the window, Down or a click elsewhere
## returns to the rows (hovering them does not, so a resting pointer never takes the keyboard away). Rows
## change on a click (left or right half) or the wheel; icons and buttons work on a click. Pad mode has no field.

signal changed(sort: String, filters: Dictionary)
signal reset
signal deselect

const ANY := "—"
const ROW_H := 60.0
const CELL := 64.0
const CELL_GAP := 8.0
const GRID_Y := 448.0
const PLACEHOLDER := "Search names / effect text"
## web: the search field takes at most this many characters here (the field's width at 18 px).
const MAX_Q := 40

var sort := "Newest"
var filters := {}
var sel := 0
var buttons: Array[GameButton] = []
var read_only := false
## Counts the cards a choice shows (web search window's "n cards"); called when the choice changes, not per frame.
var count_cards: Callable
var _count := 0
var _rows: Array = []
## Icon toggles: [key, name, texture or null, symbol] ("marked", "random" or an effect category id).
var _cells: Array = []
var _items: Array = []
var _nudge := Spring.new(0.0, 380.0, 20.0)
## Desk mode: the search field holds the focus and the keyboard types into it (Pad's text_input).
var typing := false
## The field lost the keyboard to a pad press (and nothing moved since): a printable key re-enters it.
var _left_by_pad := false

func _init(current_sort: String, current: Dictionary, races: Array, counter: Callable, fixed: bool, has_random: bool) -> void:
	super(Vector2(1560, 900), "Sort / filter")
	sort = current_sort
	filters = current.duplicate(true)
	count_cards = counter
	read_only = fixed
	var race_list := races.duplicate()
	if filters.get("race", "") != "" and not race_list.has(filters.race):
		race_list.append(filters.race)
	_rows = [
		["Sort", "sort", DeckRules.SORTS, DeckRules.SORTS],
		["Monster Type", "race", [""] + race_list, [ANY] + race_list],
		["Attribute", "attribute", [""] + DeckRules.ATTRIBUTES, [ANY] + DeckRules.ATTRIBUTES],
		["Level", "level", [""] + DeckRules.LEVELS.map(func(l): return l[0]), [ANY] + DeckRules.LEVELS.map(func(l): return l[1])],
		["Match", "all", ["any", "all"], ["Any selected", "All selected"]],
	]
	_cells.append(["marked", "Marked Yes", null, "star"])
	if has_random or filters.get("random", false):
		_cells.append(["random", "Randomized only", null, "?"])
	for g in DeckGenres.all():
		_cells.append([g.id, g.name, Backend.texture("assets/icons/yugipedia/" + str(g.icon)), ""])
	for i in 2:
		var b := GameButton.make(["Reset filters", "Deselect all"][i], Vector2(card.size.x / 2.0 - 430 + i * 440, 742), Vector2(420, 72))
		b.font_size = 34
		b.disabled = i == 1 and read_only
		buttons.append(b)
		card.add_child(b)
	_build_items()
	_count = int(count_cards.call(sort, filters)) if count_cards.is_valid() else 0
	_legend()

func _build_items() -> void:
	_items.clear()
	for i in _rows.size():
		_items.append(["row", i, _row_rect(i)])
	for i in _cells.size():
		_items.append(["cell", i, _cell_rect(i)])
	for i in buttons.size():
		if not buttons[i].disabled:
			_items.append(["button", i, Rect2(buttons[i].position, buttons[i].size)])

func _legend() -> void:
	if typing:
		set_legend([["a", "Done", "key:Enter"], ["b", "Close"]])
		return
	match _items[sel][0]:
		"row":
			set_legend([["dpad", "Change"], ["b", "Close"]])
		"cell":
			set_legend([["a", "Toggle"], ["b", "Close"]])
		_:
			set_legend([["a", "Choose"], ["b", "Close"]])

func _process(dt: float) -> void:
	super(dt)
	_nudge.step(dt)
	# A pad press leaves the field (pad mode shows none); the next printable key in desk mode types into it again.
	if typing and not Pad.desk():
		typing = false
		_left_by_pad = true
		_legend()
	for i in buttons.size():
		buttons[i].focused = not typing and _items[sel][0] == "button" and _items[sel][1] == i and not covered

func _row_rect(i: int) -> Rect2:
	return Rect2(60, 100 + i * (ROW_H + 8), card.size.x - 120, ROW_H)

func _cell_rect(i: int) -> Rect2:
	var per_row := int((card.size.x - 120 + CELL_GAP) / (CELL + CELL_GAP))
	var used := per_row * (CELL + CELL_GAP) - CELL_GAP
	var x0 := (card.size.x - used) / 2.0
	return Rect2(x0 + (i % per_row) * (CELL + CELL_GAP), GRID_Y + (i / per_row) * (CELL + CELL_GAP), CELL, CELL)

func _value_index(row: Array) -> int:
	var v
	match row[1]:
		"sort":
			v = sort
		"all":
			v = "all" if filters.get("all", false) else "any"
		_:
			v = str(filters.get(row[1], ""))
	return maxi(0, (row[2] as Array).find(v))

func _cell_on(cell: Array) -> bool:
	if cell[0] in ["marked", "random"]:
		return bool(filters.get(cell[0], false))
	return cell[0] in filters.get("effects", [])

func draw_card(t: float) -> void:
	var d := UIKit.font("display")
	var tf := UIKit.font("text")
	var focus_kind: String = "search" if typing else _items[sel][0]
	# Pad mode: a query typed in desk mode stays visible (read only; Reset filters clears it).
	if Pad.desk() or str(filters.get("q", "")) != "":
		_draw_search(t)
	for i in _rows.size():
		var row: Array = _rows[i]
		var r := _row_rect(i)
		var on: bool = focus_kind == "row" and _items[sel][1] == i
		card.draw_style_box(UIKit.box(UIKit.PANEL_HI if on else UIKit.PANEL, 14, Color(1, 1, 1, 0.1)), r)
		card.draw_string(d, Vector2(r.position.x + 24, r.position.y + 42), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		var label: String = row[3][_value_index(row)]
		var box := _value_box(r)
		var shift: float = _nudge.value * 10.0 if on else 0.0
		var fs := UIKit.fit_line(tf, label, box.size.x - 110, 28, 18)
		var w := tf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(tf, Vector2(box.get_center().x - w / 2.0 + shift, box.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME if label != ANY else UIKit.MUTED)
		var arrow := Color(UIKit.TEXT, 1.0 if on else 0.4)
		var cy := box.get_center().y
		PixelDraw.polygon(card, PackedVector2Array([Vector2(box.position.x + 10, cy), Vector2(box.position.x + 30, cy - 13), Vector2(box.position.x + 30, cy + 13)]), arrow)
		PixelDraw.polygon(card, PackedVector2Array([Vector2(box.end.x - 10, cy), Vector2(box.end.x - 30, cy - 13), Vector2(box.end.x - 30, cy + 13)]), arrow)
		if on and not covered:
			UIKit.draw_focus(card, r, 14, t)
	for i in _cells.size():
		var cell: Array = _cells[i]
		var r := _cell_rect(i)
		var on: bool = _cell_on(cell)
		# On (web aria-pressed): a "current" (teal) tile with its light edge; off: the dark tile.
		var sb := UIKit.panel(UIKit.CURRENT if on else Color("183642"), 10, UIKit.CURRENT_EDGE if on else Color("456371"))
		if on:
			sb.set_border_width_all(3)
		card.draw_style_box(sb, r)
		var inner := r.grow(-14)
		if cell[2]:
			PixelArt.rect(card, cell[2], UIKit.contain(cell[2], inner))
		elif cell[3] == "star":
			DeckTile.draw_mark_symbol(card, r.get_center(), 16.0, 1, UIKit.BOOST)
		else:
			var qw := d.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
			card.draw_string(d, Vector2(r.get_center().x - qw / 2.0, r.get_center().y + 14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.BOOST)
		if focus_kind == "cell" and _items[sel][1] == i and not covered:
			UIKit.draw_focus(card, r, 10, t)
	# The focused icon's name (web title), the only text the icons have.
	var name_line := ""
	if focus_kind == "cell":
		var cell: Array = _cells[_items[sel][1]]
		name_line = "%s · %s" % [cell[1], "On" if _cell_on(cell) else "Off"]
	UIKit.draw_block(card, tf, Rect2(60, 686, card.size.x - 120, 40), name_line, 26, Color("cfe0e6"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	UIKit.draw_block(card, tf, Rect2(60, card.size.y - 60, card.size.x - 120, 40), "%d cards" % _count, 28, Color("cfe0e6"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)

## A row's value box (the value between its two arrows): drawn by draw_card, its halves are the desk click targets.
func _value_box(r: Rect2) -> Rect2:
	return Rect2(r.position.x + 360, r.position.y + 4, r.size.x - 380, r.size.y - 8)

func _search_rect() -> Rect2:
	return Rect2(card.size.x - 580, 20, 520, 60)

## The web's search field: the query (or the placeholder) and, while typing, a blinking caret and the focus frame.
func _draw_search(t: float) -> void:
	var r := _search_rect()
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if typing else Color("183642"), 12, UIKit.CURRENT_EDGE if typing else Color("456371")), r)
	var tf := UIKit.font("text")
	var q := str(filters.get("q", ""))
	var shown := q if q != "" else PLACEHOLDER
	var fs := UIKit.fit_line(tf, shown + "_", r.size.x - 40, 26, 18)
	var base := r.get_center().y + fs * 0.36
	card.draw_string(tf, Vector2(r.position.x + 20, base), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT if q != "" else UIKit.MUTED)
	if typing and fmod(t, 1.0) < 0.6:
		var x := r.position.x + 20 + (tf.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if q != "" else 0.0)
		card.draw_rect(PixelDraw.snap_rect(Rect2(x + 2, r.get_center().y - fs * 0.5, 3, fs)), UIKit.TEXT)
	if typing and not covered:
		UIKit.draw_focus(card, r, 12, t)

## The deck.search hotkey: the window opens with the field focused.
func start_typing() -> void:
	typing = true
	_left_by_pad = false
	_legend()

func _rects() -> Array:
	return _items.map(func(it): return it[2])

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing():
		return
	# A pad move (in or after leaving the field) keeps the way back by typing; an arrow key in desk mode ends it.
	_left_by_pad = not Pad.desk() and (typing or _left_by_pad)
	if typing:
		if d.y > 0:
			typing = false
			sel = 0
			_legend()
			Sfx.play("tick")
		return
	var kind: String = _items[sel][0]
	if kind == "row" and d.x != 0:
		_change_row(_items[sel][1], d.x)
		return
	var next := FocusNav.nearest(_rects(), sel, d)
	# Up from the icon grid's first line reaches the last row, which is too wide to sit in the cone of a side icon.
	if next < 0 and kind == "cell" and d.y < 0:
		next = _rows.size() - 1
	# Desk mode: Up from the first row reaches the search field.
	if next < 0 and d.y < 0 and Pad.desk() and kind == "row" and _items[sel][1] == 0:
		start_typing()
		Sfx.play("tick")
		return
	if next >= 0 and next != sel:
		sel = next
		_legend()
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func _change_row(i: int, dx: int) -> void:
	var row: Array = _rows[i]
	var values: Array = row[2]
	var v: String = values[(_value_index(row) + dx + values.size()) % values.size()]
	match row[1]:
		"sort":
			sort = v
		"all":
			filters["all"] = v == "all"
		_:
			if v == "":
				filters.erase(row[1])
			else:
				filters[row[1]] = v
	_nudge.value = dx
	_nudge.velocity = 0.0
	_nudge.target = 0.0
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_emit()

func _emit() -> void:
	_count = int(count_cards.call(sort, filters)) if count_cards.is_valid() else 0
	changed.emit(sort, filters.duplicate(true))

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if typing and name == "a":
		# web: Enter in the search field applies and closes (every change already applied).
		Sfx.play("press")
		close()
		return
	if name == "a":
		match _items[sel][0]:
			"cell":
				var cell: Array = _cells[_items[sel][1]]
				if cell[0] in ["marked", "random"]:
					filters[cell[0]] = not filters.get(cell[0], false)
				else:
					var effects: Array = filters.get("effects", []).duplicate()
					if cell[0] in effects:
						effects.erase(cell[0])
					else:
						effects.append(cell[0])
					filters["effects"] = effects
				Sfx.play("press")
				Pad.rumble(0.3, 0.2, 0.08)
				_emit()
			"button":
				var i: int = _items[sel][1]
				buttons[i].punch()
				Sfx.play("press")
				Pad.rumble(0.35, 0.25, 0.1)
				if i == 0:
					sort = "Newest"
					filters = {}
					reset.emit()
					_count = int(count_cards.call(sort, filters)) if count_cards.is_valid() else 0
				else:
					deselect.emit()
		return
	super(name)

## The keyboard while the search field holds the focus (Pad: before the hotkeys): characters and Backspace edit the
## query; the grid behind follows at once.
func text_input(e: InputEventKey) -> bool:
	if busy or is_closing():
		return false
	if not typing:
		# The deck.search key inside the open window focuses its field (the window's "dialog" scope has no such hotkey).
		var key := Hotkeys.event_key(e)
		if not e.echo and key != "" and key in Hotkeys.keys_for("deck.search") and Pad.desk():
			start_typing()
			Sfx.play("tick")
			return true
		# The field lost the keyboard to a pad press: a printable key typed afterwards goes back into it (B5).
		if not (_left_by_pad and Pad.desk() and e.unicode > 32 and e.unicode != 127):
			return false
		start_typing()
	var q := str(filters.get("q", ""))
	if e.keycode == KEY_BACKSPACE:
		q = q.left(q.length() - 1)
	elif e.unicode >= 32 and e.unicode != 127:
		if q.length() >= MAX_Q:
			return true
		q += String.chr(e.unicode)
	else:
		return false
	if q == "":
		filters.erase("q")
	else:
		filters["q"] = q
	_emit()
	return true

## Desk mode (Pointer contract): the search field ("search") and every item (id = index in _items, as `sel`).
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var list: Array = [{"id": "search", "rect": to_stage(_search_rect())}]
	for i in _items.size():
		list.append({"id": i, "rect": to_stage(_items[i][2])})
	return list

func pointer_focus(id: Variant) -> void:
	if busy or is_closing():
		return
	if id is String:
		if not typing:
			start_typing()
			Sfx.play("tick")
	elif not typing and id != sel:
		# While typing, a passing (or resting) pointer leaves the field its focus; a click moves it.
		sel = id
		_legend()
		Sfx.play("tick")

## A row changes on a click (left half back, right half on) or the wheel (up back, down on).
func pointer_click(id: Variant, button: MouseButton) -> bool:
	if typing and id is int and button != MOUSE_BUTTON_RIGHT:
		typing = false
		_legend()
	if id is String:
		if button != MOUSE_BUTTON_LEFT:
			return false
		pointer_focus(id)
		return true
	if busy or is_closing() or _items[id][0] != "row":
		return false
	var dx := 0
	match button:
		MOUSE_BUTTON_LEFT:
			dx = -1 if pointer_on_card().x < _value_box(_items[id][2]).get_center().x else 1
		MOUSE_BUTTON_WHEEL_UP:
			dx = -1
		MOUSE_BUTTON_WHEEL_DOWN:
			dx = 1
		_:
			return false
	pointer_focus(id)
	_change_row(_items[id][1], dx)
	return true
