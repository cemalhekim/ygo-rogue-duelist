class_name SearchPicker
extends Modal
## A required pick with a search (web choice-relics-ui.js Card Picker and Name Changer): the instruction line, the
## search field typed on the controller keyboard (DuelKeyboard, left), the matching results (right, paged with LT/RT
## instead of scrolling) and the confirm button that names the pick. Subclasses list and draw the results and send
## the pick.
## Pad: the D-pad moves over the keys and on into the results (and back); A types a key or marks a result; X is
## backspace on the keyboard (controls §5) and inspects a card result; LB/RB switch the filter chips (if any); Start
## confirms the marked pick. It cannot be closed.

const RESULTS := 60

var message := ""
var placeholder := ""
var keyboard: DuelKeyboard
var results: Array = []
## All matches before the cap (for "Showing 60 of N").
var total := 0
var cols := 5
var rows := 3
var cell := Vector2(150, 219)
var page := 0
var sel := 0
var in_results := false
var picked = null
var area := Rect2(900, 240, 892, 690)

func _init(heading: String, text: String, hint: String) -> void:
	super(Vector2(1840, 1010), heading)
	card.position.y = 20
	message = text
	placeholder = hint
	keyboard = DuelKeyboard.new(Vector2(48, 250))

func ready_list() -> void:
	search()
	_update_legend()

## Fills `results` (at most RESULTS) and `total` from the keyboard text (subclasses).
func search() -> void:
	pass

## The confirm button's label ("Add <name>" / "Choose a card").
func confirm_label() -> String:
	return ""

func draw_result(_i: int, _r: Rect2, _t: float) -> void:
	pass

## Sends the pick (subclasses).
func send() -> void:
	pass

func chips() -> Array:
	return []

func chip() -> int:
	return -1

func set_chip(_i: int) -> void:
	pass

func per_page() -> int:
	return cols * rows

func pages() -> int:
	return maxi(1, ceili(results.size() / float(per_page())))

func cell_rect(k: int) -> Rect2:
	var gap := Vector2((area.size.x - cols * cell.x) / maxf(1.0, cols - 1.0), 14.0)
	return Rect2(area.position + Vector2((k % cols) * (cell.x + gap.x), (k / cols) * (cell.y + gap.y)), cell)

func _update_legend() -> void:
	var list: Array = [["a", "Type" if not in_results else "Choose"]]
	if not in_results:
		list.append(["x", "Backspace"])
	elif has_method("inspect_id") and sel < results.size():
		list.append(["x", "Inspect"])
	if not chips().is_empty():
		list.append([["lb", "rb"], "Filter"])
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page"])
	if picked != null:
		list.append(["start", confirm_label()])
	set_legend(list)

func draw_card(t: float) -> void:
	var f := UIKit.font("text")
	UIKit.draw_block(card, f, Rect2(48, 90, card.size.x - 96, 44), message, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	keyboard.draw(card, not in_results and not covered and not busy, t, placeholder)
	var list := chips()
	var x := area.position.x
	for i in list.size():
		var w := UIKit.font("display").get_string_size(list[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 36.0
		var r := Rect2(x, 160, w, 56)
		card.draw_style_box(UIKit.box(UIKit.TAB_ON if i == chip() else UIKit.PANEL, 28, UIKit.TAB_ON_EDGE if i == chip() else Color(1, 1, 1, 0.14)), r)
		card.draw_string(UIKit.font("display"), Vector2(r.position.x + 18, r.position.y + 40), list[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		x += w + 12.0
	if results.is_empty():
		UIKit.draw_block(card, f, area, empty_text(), 30, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var first := page * per_page()
	for i in range(first, mini(results.size(), first + per_page())):
		var r := cell_rect(i - first)
		draw_result(i, r, t)
		if in_results and i == sel and not covered and not busy:
			UIKit.draw_focus(card, r, 10, t)
	var foot := ""
	if total > RESULTS:
		foot = "Showing %d of %d. Type to narrow the list." % [RESULTS, total]
	if pages() > 1:
		foot += ("   " if foot != "" else "") + "Page %d/%d" % [page + 1, pages()]
	if foot != "":
		UIKit.draw_block(card, f, Rect2(area.position.x, area.end.y + 8, area.size.x, 34), foot, 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	var label := confirm_label()
	var d := UIKit.font("display")
	var bw := clampf(d.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 60.0, 320.0, 760.0)
	var b := Rect2(48.0 + (keyboard.width() - bw) / 2.0, card.size.y - 110, bw, 70)
	card.draw_style_box(UIKit.box(UIKit.PRIMARY if picked != null else UIKit.DISABLED, 14, UIKit.PRIMARY_EDGE if picked != null else Color(1, 1, 1, 0.1)), b)
	UIKit.draw_outlined(card, d, label, b.get_center().x, b.position.y + 48, b.size.x - 30, 34, UIKit.TEXT if picked != null else UIKit.MUTED, 18)
	if picked != null:
		UIKit.draw_prompt(card, "start", Rect2(b.position.x - 48, b.get_center().y - 20, 40, 40))  # beside the button, not on its edge

func empty_text() -> String:
	return "No matches."

func _refilter() -> void:
	search()
	page = 0
	sel = 0
	_update_legend()

func pad_dir(dv: Vector2i) -> void:
	if busy or is_closing():
		return
	if not in_results:
		if keyboard.move(dv):
			Sfx.play("tick")
		elif dv.x > 0 and not results.is_empty():
			in_results = true
			sel = page * per_page()
			Sfx.play("tick")
			_update_legend()
		return
	var k := sel - page * per_page()
	if dv.x < 0 and k % cols == 0:
		in_results = false
		Sfx.play("tick")
		_update_legend()
		return
	var to := sel
	if dv.x != 0 and (k % cols + dv.x) >= 0 and (k % cols + dv.x) < cols:
		to = sel + dv.x
	elif dv.y != 0:
		to = sel + dv.y * cols
	if to != sel and to >= page * per_page() and to < mini(results.size(), (page + 1) * per_page()):
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_update_legend()

func pad_button(name: String) -> void:
	# The Card Picker / Name Changer choice must be made: B never closes it (the shop would only open it again).
	if busy or is_closing() or name == "b":
		return
	match name:
		"a":
			if not in_results:
				var did := keyboard.press()
				Sfx.play("press")
				if did == "edit":
					_refilter()
				elif did == "ok" and not results.is_empty():
					in_results = true
					sel = 0
					_update_legend()
			elif sel < results.size():
				picked = results[sel]
				Sfx.play("assets/sfx/shop-select.wav", -6.0)
				Pad.rumble(0.3, 0.15, 0.06)
				_update_legend()
		"x":
			if not in_results:
				if keyboard.backspace() == "edit":
					Sfx.play("press")
					_refilter()
			elif has_method("inspect_id") and sel < results.size():
				call("inspect_id", sel)
		"lb", "rb":
			if not chips().is_empty():
				set_chip(posmod(chip() + (1 if name == "rb" else -1), chips().size()))
				Sfx.play("tick")
				_refilter()
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				sel = page * per_page()
				Sfx.play("tick")
				_update_legend()
		"start":
			if picked != null:
				Sfx.play("press")
				Pad.rumble(0.5, 0.4, 0.15)
				busy = true
				await send()
				busy = false
				if not Game.last_ok:
					status = Game.last_error
					return
				close()
