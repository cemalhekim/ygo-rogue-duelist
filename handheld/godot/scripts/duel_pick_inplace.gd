class_name DuelPickInPlace
extends DuelPromptUI
## A card pick answered on the board (web promptMarkup's field selection, user 2026-11-15: field and own-hand cards are
## picked where they are): choose card(s), tributes, sum materials, select / unselect materials. Every legal card
## carries the web's selectable rim and only those take the focus (controls §3 "Prompts"); a marked card is veiled gold
## with a check. The strip over the phase row states the request in the web's words with the count and the web's
## status line. A marks / unmarks (a one-card pick answers at once, a select/unselect card answers at once as on the
## web), Start confirms once the marks are valid (Confirm only then in the legend), B cancels where the engine allows
## it, X inspects a known card. The card panel follows the focused card.

var pick: DuelPick
## [{e (DuelPick entry)}] in the prompt's order; rects are read live (the hand fans as the focus lifts a card).
var items: Array = []
var sel := 0

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	pick = DuelPick.new(prompt, prompt_info)
	pick.changed.connect(_refresh)
	items = pick.entries
	# The focus starts on the candidate nearest to where you were; a select/unselect prompt asked again after a pick
	# starts where that pick was.
	var here := owner.focus.current()
	if kind == DuelActions.M_UNSELECT and owner.has_meta("pick_at"):
		sel = maxi(0, FocusNav.closest(_rects(), owner.get_meta("pick_at")))
	elif not here.is_empty():
		sel = maxi(0, FocusNav.closest(_rects(), (here.rect as Rect2).get_center()))
	pick.check()
	_moved()

func _rects() -> Array:
	return items.map(func(e): return place_rect(e.c))

func _focused() -> Dictionary:
	return items[sel] if sel < items.size() else {}

## The focused card lifts when it is in your hand; the card panel shows it.
func _moved() -> void:
	var e := _focused()
	var c: Dictionary = e.get("c", {})
	var in_hand := int(c.get("location", 0)) == DuelSession.HAND
	screen.hand.focus = int(c.get("sequence", -1)) if in_hand else -1
	screen.hand.layout()
	if not e.is_empty():
		show_detail(c, e.known)
		screen.set_meta("pick_at", place_rect(c).get_center())
	_refresh()

func _refresh() -> void:
	var list: Array = [["a", ("Remove" if pick.picked.has(sel) else "Select") if kind == DuelActions.M_UNSELECT else ("Unmark" if pick.picked.has(sel) else "Choose" if pick.single() else "Mark")]]
	if int(_focused().get("code", 0)) > 0:
		list.append(["x", "Inspect"])
	if _confirmable():
		list.append(["start", "Confirm materials" if kind == DuelActions.M_UNSELECT else ("Confirm selection · none" if pick.picked.is_empty() else "Confirm selection")])
	if pick.can_cancel():
		list.append(["b", "Cancel"])
	set_legend(list)

func _confirmable() -> bool:
	if kind == DuelActions.M_UNSELECT:
		return pick.can_finish()
	# A one-card pick answers on A; Start still sends the empty answer where the engine allows none (min 0, web
	# "Confirm selection" with nothing selected).
	return pick.valid and (not pick.single() or pick.picked.is_empty())

## web promptMarkup's field selection: the status line shows only for a pick that includes your hand (a sum always,
## its running total being the point), never for select/unselect materials or a one-card pick.
func _status() -> String:
	if kind == DuelActions.M_UNSELECT or (kind == DuelActions.M_CARD and pick.single()):
		return ""
	var from_hand := items.any(func(e): return int(e.c.get("location", 0)) == DuelSession.HAND)
	return pick.status if from_hand or kind == DuelActions.M_SUM else ""

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	var to := FocusNav.nearest(_rects(), sel, d)
	if to < 0:
		return
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	var e := _focused()
	match name:
		"a":
			if e.is_empty():
				return
			if kind == DuelActions.M_UNSELECT:
				_go(pick.unselect_response(e.i))
				return
			var r := pick.toggle(e.i)
			if r == "full":
				Sfx.play("back")
				screen.toast("Maximum selected — deselect a card first.")
				return
			Sfx.play("tick")
			Pad.rumble(0.25, 0.1, 0.05)
			if pick.single() and r == "picked" and pick.valid:
				_go(pick.response())
		"start":
			if _confirmable():
				_go(pick.response())
		"x":
			if int(e.get("code", 0)) > 0:
				Sfx.play("open")
				screen.push(CardDialog.new(int(e.code)))
		"b":
			if pick.can_cancel():
				Sfx.play("back")
				cancelled = true
				send(pick.cancel_response())

## A number key (choice-n): toggles the n-th selectable card in on-board order (the mat row by row, left to right,
## then your hand), as A marks it, but never answers (a one-card pick waits for Enter / Start). A select/unselect
## material only takes the focus: picking one answers at once.
func choose_nth(n: int) -> bool:
	if not live():
		return false
	var rects := _rects()
	var order: Array = range(items.size()).filter(func(i): return (rects[i] as Rect2).size != Vector2.ZERO)
	order.sort_custom(func(a, b):
		var ra: Rect2 = rects[a]
		var rb: Rect2 = rects[b]
		var ya := roundi(ra.get_center().y / 40.0)
		var yb := roundi(rb.get_center().y / 40.0)
		return ya < yb or (ya == yb and ra.position.x < rb.position.x))
	if n < 1 or n > order.size():
		return false
	var i: int = order[n - 1]
	if i != sel:
		sel = i
		_moved()
	if kind == DuelActions.M_UNSELECT:
		Sfx.play("tick")
		return true
	var r := pick.toggle(items[i].i)
	if r == "full":
		Sfx.play("back")
		screen.toast("Maximum selected — deselect a card first.")
		return true
	Sfx.play("tick")
	_refresh()
	return true

func _go(response: Dictionary) -> void:
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send(response)

func _draw() -> void:
	var title := pick.label(str(info.get("notice", "")))
	var count := pick.count_text()
	draw_strip(title + (" · " + count if count != "" else ""), _status())
	var rects := _rects()
	for i in items.size():
		var r: Rect2 = rects[i]
		if r.size == Vector2.ZERO:
			continue
		if pick.picked.has(i):
			draw_picked(r)
		else:
			draw_rim(r)
	if live() and sel < rects.size() and (rects[sel] as Rect2).size != Vector2.ZERO:
		UIKit.draw_focus(self, (rects[sel] as Rect2).grow(4), 8.0, _t)

# Desk mode: the candidates where they lie ("c:<i>"); hover focuses, a click marks / answers, a right click inspects.
func desk_targets() -> Array:
	var out: Array = []
	var rects := _rects()
	for i in items.size():
		if (rects[i] as Rect2).size != Vector2.ZERO:
			out.append({"id": "c:%d" % i, "rect": rects[i], "inspect": int(items[i].get("code", 0)) > 0})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= items.size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_moved()
