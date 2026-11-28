class_name SlotDialog
extends Modal
## "Choose a save slot" (web showRunSlots(true)): the three save slots side by side, each with the slot number and
## duelist, the portrait, the run's progress and the action. Left/right moves, A picks.
## With `resume` it is "Resume a saved run" (web showRunSlots() from Continue): empty slots are disabled and skipped.
## Desk mode: the pointer on a slot focuses it, a click picks it; a disabled slot is no target.

signal chosen(slot: int, occupied: bool)

const SLOT_W := 330.0
const GAP := 34.0

var slots: Array = []
var sel := 0
var resume := false
var _pop: Array[Spring] = []

## `heading`: another title for the new-run slots (web showRunSlots(true, title): "Start a new run on Level n?").
func _init(resume_run: bool = false, heading: String = "") -> void:
	super(Vector2(3 * SLOT_W + 2 * GAP + 120, 640), heading if heading != "" else ("Resume a saved run" if resume_run else "Choose a save slot"))
	resume = resume_run
	slots = Game.state.get("slots", [])
	if resume:
		sel = -1
		for i in slots.size():
			if _usable(i) and (sel < 0 or int(slots[i].get("slot", 0)) == int(Game.state.get("activeSlot", -1))):
				sel = i
		sel = maxi(sel, 0)
	for i in slots.size():
		_pop.append(Spring.new(1.0, 320.0, 18.0))
	legend_entries = [["a", "Choose"], ["b", "Back"]]

func _process(dt: float) -> void:
	super(dt)
	for i in _pop.size():
		_pop[i].step(dt)

## Slot `i` at rest; _slot_rect is it as drawn now (popping on focus).
func _base_rect(i: int) -> Rect2:
	return Rect2(60 + i * (SLOT_W + GAP), 110, SLOT_W, 470)

func _slot_rect(i: int) -> Rect2:
	var r := _base_rect(i)
	var k: float = _pop[i].value if i < _pop.size() else 1.0
	return Rect2(r.get_center() - r.size * k / 2.0, r.size * k)

func draw_card(t: float) -> void:
	var name_font := UIKit.font("display")
	var text_font := UIKit.font("text")
	for i in slots.size():
		var s: Dictionary = slots[i]
		var r := _slot_rect(i)
		var run = s.get("run")
		var c: Dictionary = Game.character(num(run.get("character"), -1)) if run is Dictionary else {}
		card.draw_style_box(UIKit.box(UIKit.PANEL_HI if i == sel else UIKit.PANEL, 18, Color(1, 1, 1, 0.08)), r)
		var head := "Slot %d" % int(s.get("slot", i + 1))
		if not c.is_empty():
			head += " · " + DisplayNames.of(str(c.get("name", "")))
		var hs := UIKit.fit_line(name_font, head, r.size.x - 28, 34, 18)
		var hw := name_font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
		card.draw_string(name_font, Vector2(r.get_center().x - hw / 2.0, r.position.y + 48), head, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, UIKit.TEXT)
		# Portrait (web .slot-portrait): rounded square, gold border when focused.
		var p := Rect2(r.get_center().x - 100, r.position.y + 66, 200, 200)
		card.draw_style_box(UIKit.box(Color("163845"), 20, UIKit.CURRENT_EDGE if i == sel else Color("86a9b6")), p)
		if not c.is_empty():
			var tex := Backend.texture("assets/" + str(c.get("sprite", "")))
			var inner := p.grow(-6)
			if not DuelistArt.draw(card, c, inner, "head") and tex:
				PixelArt.region(card, tex, inner, UIKit.cover(tex, inner.size))
		var detail := "Empty"
		if run is Dictionary:
			detail = "Loop %d · Duel %d/9\n%s LP\nLast played: %s" % [num(run.get("loop")) + 1, mini(9, num(run.get("round")) + 1), _thousands(num(run.get("lp"))), _last_played(run.get("last_played_at"))]
		UIKit.draw_block(card, text_font, Rect2(r.position.x + 14, p.end.y + 12, r.size.x - 28, 112), detail, 24, UIKit.TEXT if run is Dictionary else UIKit.MUTED)
		var action := "Replace this run" if run is Dictionary else "Start here"
		if resume:
			action = "Resume" if run is Dictionary else "Empty"
		var action_size := UIKit.fit_line(name_font, action, r.size.x - 28, 34, 18)
		var aw := name_font.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1, action_size).x
		card.draw_string(name_font, Vector2(r.get_center().x - aw / 2.0, r.end.y - 26), action, HORIZONTAL_ALIGNMENT_LEFT, -1, action_size, UIKit.NAME if i == sel else UIKit.TEXT)
		if not _usable(i):
			# A disabled slot (web button:disabled) is greyed over.
			var dim := UIKit.panel(Color(0.02, 0.05, 0.07, 0.5), 18, Color(0, 0, 0, 0))
			dim.shadow_size = 0
			card.draw_style_box(dim, r)
		if i == sel and not busy and not covered:
			UIKit.draw_focus(card, r, 18, t)

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing() or d.x == 0 or slots.is_empty():
		return
	var next := sel + d.x
	while next >= 0 and next < slots.size() and not _usable(next):
		next += d.x
	if next >= 0 and next < slots.size() and next != sel:
		sel = next
		_pop[sel].kick(1.2)
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "a" and not slots.is_empty() and _usable(sel):
		_pop[sel].kick(-2.5)
		Sfx.play("press")
		Pad.rumble(0.3, 0.2, 0.08)
		var s: Dictionary = slots[sel]
		chosen.emit(int(s.get("slot", sel + 1)), bool(s.get("occupied", false)))
		return
	super(name)

## Desk mode (Pointer contract): the usable slots (id = index, as `sel`), at their resting size.
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var list: Array = []
	for i in slots.size():
		if _usable(i):
			list.append({"id": i, "rect": to_stage(_base_rect(i))})
	return list

func pointer_focus(id: Variant) -> void:
	if busy or is_closing() or not id is int or id == sel or not _usable(id):
		return
	sel = id
	_pop[sel].kick(1.2)
	Sfx.play("tick")

## A slot the dialog lets you pick: any slot for a new run, only a saved run when resuming.
func _usable(i: int) -> bool:
	return not resume or slots[i].get("run") is Dictionary

## JSON numbers arrive as floats and missing ones as null (web: r.loop||0).
static func num(v, fallback: int = 0) -> int:
	return int(v) if v is float or v is int else fallback

static func _thousands(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out

## Web lastPlayed(): local month, day and time, or "Not recorded".
static func _last_played(value) -> String:
	if not (value is float or value is int) or float(value) <= 0.0:
		return "Not recorded"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(int(float(value)) + bias)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d, %02d:%02d" % [months[int(d.month) - 1], int(d.day), int(d.hour), int(d.minute)]
