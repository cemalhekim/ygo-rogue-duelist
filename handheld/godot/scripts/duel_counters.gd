class_name DuelCounters
extends DuelPromptUI
## Counters to remove (web SELECT_COUNTER: "Select a legal response.", one number per card, "Confirm counters", toast
## "Select the required counter total."): a small panel over the other half of the mat lists the cards holding the counters with
## how many to take from each. Up / down pick the card (its zone gets the gold rim, the card panel shows it), left /
## right change its number within what it holds and the total asked for, Start confirms once the total is exact.

const W := 640.0
const ROW := 66.0

var values: Array = []
var sel := 0

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	var cards: Array = prompt.get("cards", [])
	for c in cards:
		values.append(0)
	super(owner, prompt, prompt_info, Vector2(W, 170 + cards.size() * ROW + 50), "Resolve effect")
	# Over the other duelist's half of the mat, so every card holding the counters stays in view.
	var own := cards.all(func(c): return int(c.get("controller", 0)) == 0)
	card.position = Vector2(1190 - W / 2.0, 434.0 - card.size.y - 6.0 if own else 492.0)
	card.position.y = clampf(card.position.y, 70.0, 990.0 - card.size.y)
	_moved()

func _cards() -> Array:
	return m.get("cards", [])

func _total() -> int:
	var n := 0
	for v in values:
		n += int(v)
	return n

func _moved() -> void:
	if sel < _cards().size():
		show_detail(_cards()[sel], true)
	var list: Array = [["dpad", "Change"]]
	if _code() > 0:
		list.append(["x", "Inspect"])
	if _total() == int(m.get("count", 0)):
		list.append(["start", "Confirm counters"])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	if d.y != 0:
		var to := clampi(sel + d.y, 0, values.size() - 1)
		if to != sel:
			sel = to
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			_moved()
		return
	var most := int(_cards()[sel].get("count", 0))
	var v := int(values[sel]) + d.x
	if v < 0 or v > most or (d.x > 0 and _total() >= int(m.get("count", 0))):
		Sfx.play("back")
		return
	values[sel] = v
	Sfx.play("tick")
	Pad.rumble(0.2, 0.05, 0.04)
	_moved()

## The focused card X inspects (cards holding counters lie face up on the field).
func _code() -> int:
	return int(_cards()[sel].get("code", 0)) if sel < _cards().size() else 0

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
	super()
	if sel < _cards().size():
		var r := place_rect(_cards()[sel])
		if r.size != Vector2.ZERO:
			draw_rim(r)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	UIKit.draw_block(card, tf, Rect2(30, 88, W - 60, 34), "Select a legal response.", 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	UIKit.draw_block(card, tf, Rect2(30, 124, W - 60, 34), "Counters: %d / %d" % [_total(), int(m.get("count", 0))], 26, UIKit.GOLD if _total() == int(m.get("count", 0)) else UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	for i in _cards().size():
		var c: Dictionary = _cards()[i]
		var r := Rect2(24, 170 + i * ROW, W - 48, ROW - 10)
		card.draw_style_box(UIKit.panel(UIKit.PANEL_HI if i == sel else UIKit.PANEL, 10, Color(1, 1, 1, 0.12)), r)
		var name := str(Game.card(int(c.get("code", 0))).get("name", "Card"))
		var fs := UIKit.fit_line(tf, name, r.size.x - 220, 24, 18)
		card.draw_string(tf, Vector2(r.position.x + 18, r.get_center().y + fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 220, fs, UIKit.TEXT)
		var num := "◀  %d / %d  ▶" % [int(values[i]), int(c.get("count", 0))]
		var nw := tf.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		card.draw_string(tf, Vector2(r.end.x - 18 - nw, r.get_center().y + 9), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UIKit.GOLD if i == sel else UIKit.TEXT)
		if i == sel and live():
			UIKit.draw_focus(card, r, 10.0, _t)
