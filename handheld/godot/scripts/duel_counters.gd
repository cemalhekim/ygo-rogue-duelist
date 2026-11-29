class_name DuelCounters
extends DuelPromptUI
## Counters to remove (web SELECT_COUNTER: "Select a legal response.", one number per card, "Confirm counters", toast
## "Select the required counter total."), adjusted in place on the board: the focus moves between the cards holding
## the counters only (each carries the selectable rim), left / right change the focused card's number within what it
## holds and the total asked for, shown as a badge on the card ("1 / 2"); the strip holds the request and the running
## total. Start confirms once the total is exact, X inspects the focused card. Nothing on the field is covered.

var values: Array = []
var sel := 0

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	for c in prompt.get("cards", []):
		values.append(0)
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	_moved()

func _cards() -> Array:
	return m.get("cards", [])

func _total() -> int:
	var n := 0
	for v in values:
		n += int(v)
	return n

func _rects() -> Array:
	return _cards().map(func(c): return place_rect(c))

## The focused card X inspects (cards holding counters lie face up on the field).
func _code() -> int:
	return int(_cards()[sel].get("code", 0)) if sel < _cards().size() else 0

func _moved() -> void:
	if sel < _cards().size():
		show_detail(_cards()[sel], true)
	var list: Array = [["dpad", "Change", ["mouse:left", "mouse:wheel"]]]
	if _code() > 0:
		list.append(["x", "Inspect"])
	if _total() == int(m.get("count", 0)):
		list.append(["start", "Confirm counters"])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	if d.x == 0:
		# Up / down: the nearest other card holding counters that way.
		var to := FocusNav.nearest(_rects(), sel, d)
		if to >= 0:
			sel = to
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			_moved()
		return
	var most := int(_cards()[sel].get("count", 0))
	var v := int(values[sel]) + d.x
	if v < 0 or v > most or (d.x > 0 and _total() >= int(m.get("count", 0))):
		# At the card's edge: left / right move on to the next card that way instead.
		var to := FocusNav.nearest(_rects(), sel, d)
		if to >= 0 and (v < 0 or v > most):
			sel = to
			Sfx.play("tick")
			_moved()
		else:
			Sfx.play("back")
		return
	values[sel] = v
	Sfx.play("tick")
	Pad.rumble(0.2, 0.05, 0.04)
	_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	if name == "x" and _code() > 0:
		Sfx.play("open")
		screen.push(CardDialog.new(_code()))
		return
	if name != "start":
		return
	if _total() != int(m.get("count", 0)):
		Sfx.play("back")
		screen.toast("Select the required counter total.")
		return
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send({"type": DuelActions.R_COUNTER, "counters": values.duplicate()})

func _draw() -> void:
	var total := _total()
	var need := int(m.get("count", 0))
	draw_strip("Select a legal response.", "Counters: %d / %d" % [total, need])
	var rects := _rects()
	var f := UIKit.font("display")
	for i in rects.size():
		var r: Rect2 = rects[i]
		if r.size == Vector2.ZERO:
			continue
		draw_rim(r)
		# The badge: this card's number over what it holds, green once it gives any.
		var text := "%d / %d" % [int(values[i]), int(_cards()[i].get("count", 0))]
		var w := UIKit.font("text").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x + 16.0
		var badge := Rect2(r.get_center().x - w / 2.0, r.position.y + 4, w, 32)
		draw_style_box(UIKit.box(Color(0.02, 0.1, 0.06, 0.92) if int(values[i]) > 0 else Color(0.03, 0.08, 0.11, 0.92), 8, PICKED if int(values[i]) > 0 else RIM), badge)
		draw_string(UIKit.font("text"), Vector2(badge.position.x + 8, badge.position.y + 25), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, PICKED if int(values[i]) > 0 else UIKit.TEXT)
	if live() and sel < rects.size() and (rects[sel] as Rect2).size != Vector2.ZERO:
		UIKit.draw_focus(self, (rects[sel] as Rect2).grow(4), 8.0, _t)

# Desk mode: the cards holding counters ("k:<i>"); hover focuses, a click adds one to the focused card's number (back
# to 0 past what it may give), the wheel adds or removes one, a right click inspects.
func desk_targets() -> Array:
	var out: Array = []
	var rects := _rects()
	for i in rects.size():
		if (rects[i] as Rect2).size != Vector2.ZERO:
			out.append({"id": "k:%d" % i, "rect": rects[i], "inspect": int(_cards()[i].get("code", 0)) > 0})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= _cards().size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_moved()

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if super(id, button):
		return true
	var i := _id_index(id)
	if not str(id).begins_with("k:") or i < 0 or button == MOUSE_BUTTON_RIGHT:
		return false
	pointer_focus(id)
	var most := int(_cards()[sel].get("count", 0))
	var room := int(values[sel]) < most and _total() < int(m.get("count", 0))
	var v := int(values[sel])
	if button == MOUSE_BUTTON_LEFT:
		v = v + 1 if room else 0
	elif button == MOUSE_BUTTON_WHEEL_UP:
		v = v + 1 if room else v
	else:
		v = maxi(0, v - 1)
	if v == int(values[sel]):
		Sfx.play("back")
		return true
	values[sel] = v
	Sfx.play("tick")
	_moved()
	return true
