class_name DuelPhaseBar
extends Modal
## The phase bar taken in hand (Y, or B with nothing open; web .phases buttons and phaseAction): the focus walks the
## board's DP SP MP1 BP MP2 EP buttons, only the phases the engine offers now can be focused, and it starts on the
## next one. A caption over the bar names the focused step with the engine's wording ("Enter battle phase",
## "Main phase 2", "End turn"). End turn takes one deliberate step (handheld design §1.7): the first A arms it, the
## second ends the turn. Left/right move, B closes.

signal chosen(response: Dictionary)

## [phase, response or null] in bar order.
var phases: Array = []
var labels: Array = []
var sel := -1
var armed := false
## The bar index of the phase the duel is in (drawn in the "current" style).
var current_index := -1

func _init(actions: DuelActions, current: int) -> void:
	super(Vector2(10, 10), "")
	card.visible = false
	var here := 0
	for i in DuelBoard.PHASES.size():
		var n: int = DuelBoard.PHASES[i][0]
		phases.append([n, actions.phase_action(n)])
		labels.append(actions.phase_label(n))
		if (n == 8 and current >= 8 and current < 256) or n == current:
			here = i
	# The next phase the engine offers after the current one is focused; failing that, the first one offered.
	for i in range(here + 1, phases.size()):
		if phases[i][1] != null:
			sel = i
			break
	if sel < 0:
		for i in phases.size():
			if phases[i][1] != null:
				sel = i
				break
	current_index = DuelBoard.phase_index(current)
	_update_legend()

func any() -> bool:
	return sel >= 0

func _update_legend() -> void:
	var a := "End turn" if armed else ("Confirm" if sel >= 0 and int(phases[sel][0]) == 512 else "Enter")
	set_legend([["a", a], ["b", "Back"]])

func pad_dir(d: Vector2i) -> void:
	if is_closing() or d.x == 0 or sel < 0:
		return
	var i := sel + d.x
	while i >= 0 and i < phases.size() and phases[i][1] == null:
		i += d.x
	if i < 0 or i >= phases.size():
		return
	sel = i
	armed = false
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_update_legend()

## Part of the board: the duel's keys reach it (a rebound duel.confirm confirms like Enter).
func hotkey_scope() -> String:
	return "duel"

func pad_button(name: String) -> void:
	if is_closing():
		return
	if name == "a" and sel >= 0:
		if int(phases[sel][0]) == 512 and not armed:
			armed = true
			Sfx.play("open")
			Pad.rumble(0.3, 0.2, 0.08)
			_update_legend()
			return
		Sfx.play("press")
		Pad.rumble(0.4, 0.3, 0.12)
		chosen.emit(phases[sel][1])
		return
	super(name)

func _draw() -> void:
	var bar := Rect2(DuelBoard.phase_rect(0).position, DuelBoard.phase_rect(5).end - DuelBoard.phase_rect(0).position)
	draw_style_box(UIKit.box(Color(0, 0, 0, 0), 8, Color(UIKit.CURRENT_EDGE, 0.55)), bar.grow(6.0))
	# The pills redrawn over the modal's dim: the current phase, the ones offered now, the rest disabled.
	for i in phases.size():
		var state := DuelBoard.PILL_SELECTABLE if phases[i][1] != null else DuelBoard.PILL_DISABLED
		if i == current_index:
			state = DuelBoard.PILL_CURRENT
		DuelBoard.draw_phase_pill(self, i, state)
	if sel < 0:
		return
	var r := DuelBoard.phase_rect(sel)
	UIKit.draw_focus(self, r, 8.0, _t)
	# The caption sits in the bar's own row, beside it (right, else left), so it covers no zone or stat label.
	var text: String = "End turn?" if armed else str(labels[sel])
	var f := UIKit.font("display")
	var room := DuelPromptUI.STRIP.end.x - bar.end.x - 16.0
	var fs := UIKit.fit_line(f, text, room - 44.0, 34, 20)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var box := Rect2(bar.end.x + 16.0, bar.get_center().y - 26.0, w + 44, 52)
	if box.end.x > DuelPromptUI.STRIP.end.x:
		box.position.x = bar.position.x - 16.0 - box.size.x
	draw_style_box(UIKit.box(Color("6b1020") if armed else Color(0.03, 0.08, 0.11, 0.95), 12, Color("ff8f8f") if armed else Color(UIKit.CURRENT_EDGE, 0.8)), box)
	draw_string(f, Vector2(box.get_center().x - w / 2.0, box.get_center().y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

## Desk mode: the offered pills ("ph:<i>"); hover focuses one as left / right would (End turn disarms when the focus
## leaves it), a click is A (End turn: the first click arms, the second ends the turn). A click off the bar closes it.
func pointer_targets() -> Array:
	if is_closing():
		return []
	var out: Array = []
	for i in phases.size():
		if phases[i][1] != null:
			out.append({"id": "ph:%d" % i, "rect": DuelBoard.phase_rect(i)})
	return out

func pointer_focus(id: Variant) -> void:
	var i := int(str(id).substr(3))
	if is_closing() or i == sel or i < 0 or i >= phases.size() or phases[i][1] == null:
		return
	sel = i
	armed = false
	Sfx.play("tick")
	_update_legend()

## The board under the bar: its pills are the panel (a click elsewhere is B).
func panel_rect() -> Rect2:
	return Rect2(DuelBoard.phase_rect(0).position, DuelBoard.phase_rect(5).end - DuelBoard.phase_rect(0).position)
