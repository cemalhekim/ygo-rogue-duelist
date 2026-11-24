class_name DeckMenu
extends Modal
## Y in the deck editor (handheld design §6: one menu for sort and filters). The rows hold the web editor's Sort
## dropdown and the search window's Monster Type, Attribute and Level filters; left/right changes a row's value at
## once and the grid behind follows. The last rows are the web toolbar's reset (×, "Reset filters") and "Deselect all".
## Up/down moves, A acts on a button row, B closes.

signal changed(sort: String, filters: Dictionary)
signal reset
signal deselect

const ROW_H := 76.0
const ANY := "—"

var sort := "Newest"
var filters := {}
var sel := 0
var buttons: Array[GameButton] = []
## Counts the cards the current choice shows (web search window's "n cards").
var count_cards: Callable
var read_only := false
var _races: Array = []
var _rows: Array = []
var _nudge := Spring.new(0.0, 380.0, 20.0)

func _init(current_sort: String, current: Dictionary, races: Array, counter: Callable, fixed: bool) -> void:
	super(Vector2(980, 640), "Sort / filter")
	sort = current_sort
	filters = current.duplicate()
	_races = races
	count_cards = counter
	read_only = fixed
	_rows = [
		["Sort", "sort", DeckRules.SORTS, DeckRules.SORTS],
		["Monster Type", "race", [""] + races, [ANY] + races],
		["Attribute", "attribute", [""] + DeckRules.ATTRIBUTES, [ANY] + DeckRules.ATTRIBUTES],
		["Level", "level", [""] + DeckRules.LEVELS.map(func(l): return l[0]), [ANY] + DeckRules.LEVELS.map(func(l): return l[1])],
	]
	for i in 2:
		var b := GameButton.make(["Reset filters", "Deselect all"][i], Vector2(70 + i * 440, 4 * ROW_H + 160), Vector2(400, 76))
		b.font_size = 36
		b.disabled = i == 1 and read_only
		buttons.append(b)
		card.add_child(b)
	_legend()

func _legend() -> void:
	legend_entries = [["dpad", "Change"], ["b", "Close"]] if sel < _rows.size() else [["a", "Choose"], ["b", "Close"]]

func _process(dt: float) -> void:
	super(dt)
	_nudge.step(dt)
	for i in buttons.size():
		buttons[i].focused = sel == _rows.size() + i

func _value_index(row: Array) -> int:
	var v: String = sort if row[1] == "sort" else str(filters.get(row[1], ""))
	return maxi(0, (row[2] as Array).find(v))

func _row_rect(i: int) -> Rect2:
	return Rect2(60, 110 + i * ROW_H, card.size.x - 120, ROW_H - 12)

func draw_card(t: float) -> void:
	var d := UIKit.font("display")
	var tf := UIKit.font("text")
	for i in _rows.size():
		var row: Array = _rows[i]
		var r := _row_rect(i)
		card.draw_style_box(UIKit.panel(UIKit.PANEL_HI if i == sel else UIKit.PANEL, 14, Color(1, 1, 1, 0.1)), r)
		card.draw_string(d, Vector2(r.position.x + 24, r.position.y + 46), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UIKit.TEXT)
		var label: String = row[3][_value_index(row)]
		var box := Rect2(r.position.x + 330, r.position.y + 6, r.size.x - 350, r.size.y - 12)
		var shift: float = _nudge.value * 10.0 if i == sel else 0.0
		var fs := UIKit.fit_line(tf, label, box.size.x - 110, 30, 18)
		var w := tf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(tf, Vector2(box.get_center().x - w / 2.0 + shift, box.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.GOLD if label != ANY else UIKit.MUTED)
		var arrow := Color(UIKit.TEXT, 1.0 if i == sel else 0.4)
		var cy := box.get_center().y
		card.draw_colored_polygon(PackedVector2Array([Vector2(box.position.x + 10, cy), Vector2(box.position.x + 30, cy - 14), Vector2(box.position.x + 30, cy + 14)]), arrow)
		card.draw_colored_polygon(PackedVector2Array([Vector2(box.end.x - 10, cy), Vector2(box.end.x - 30, cy - 14), Vector2(box.end.x - 30, cy + 14)]), arrow)
		if i == sel:
			UIKit.draw_focus(card, r, 14, t)
	var n := "%d cards" % int(count_cards.call(sort, filters)) if count_cards.is_valid() else ""
	UIKit.draw_block(card, tf, Rect2(60, card.size.y - 70, card.size.x - 120, 40), n, 28, Color("cfe0e6"))

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing():
		return
	var last := _rows.size() + buttons.size() - 1
	if d.y != 0:
		var next := sel
		if sel >= _rows.size() and d.y > 0:
			return
		next = clampi(sel + d.y, 0, last)
		if next >= _rows.size() and d.y > 0:
			next = _rows.size()
		while next > _rows.size() - 1 and buttons[next - _rows.size()].disabled:
			next -= 1
		if next != sel:
			sel = next
			_legend()
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
		return
	if sel >= _rows.size():
		var next := clampi(sel + d.x, _rows.size(), last)
		if next != sel and not buttons[next - _rows.size()].disabled:
			sel = next
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
		return
	var row: Array = _rows[sel]
	var values: Array = row[2]
	var v: String = values[(_value_index(row) + d.x + values.size()) % values.size()]
	if row[1] == "sort":
		sort = v
	elif v == "":
		filters.erase(row[1])
	else:
		filters[row[1]] = v
	_nudge.value = d.x
	_nudge.velocity = 0.0
	_nudge.target = 0.0
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	changed.emit(sort, filters.duplicate())

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "a" and sel >= _rows.size():
		var b := buttons[sel - _rows.size()]
		b.punch()
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		if sel == _rows.size():
			sort = "Newest"
			filters = {}
			reset.emit()
		else:
			deselect.emit()
		return
	super(name)
