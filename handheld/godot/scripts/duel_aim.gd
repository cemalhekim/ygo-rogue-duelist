class_name DuelAim
extends DuelPromptUI
## Battle aiming (web pad-aim.js + attack-drag.js, console mode): while you choose what a monster attacks, an arrow in
## the web's attack colours springs from the attacker (outlined in the attack colour) to the focused target and follows
## the D-pad. Only legal targets take the focus; each carries the selectable rim, the focused one the gold frame, and
## the card panel shows it. A declares, B cancels back to the card where the engine allows it. Three cases:
##   "target"  the engine's attack target pick (SELECT_CARD with selection hint 549): its listed monsters.
##   "direct"  the engine's "Attack directly?" (description 31; web prompt "Attack your opponent's LP directly",
##             "Confirm direct attack" / "No — choose monster"): the opponent (yes), or "No — choose monster" in the
##             strip under the mat's column 3, left of where any arrow to the opponent crosses it (no; the engine then asks for the monster, so the arrow never points at one it might refuse).
##   "declare" a direct attack that is the attacker's only option (the opponent has no monster): the arrow points at
##             the opponent before the Battle Phase command is sent, so it takes one confirm; B steps back.
## A single target is focused at once: one A, never a list.

const TRAIL_A := Color("ff8a6a")
const TRAIL_B := Color("ff8a4c")

var mode := ""
## [{kind: "monster"|"direct"|"choose", rect, response, card}]
var targets: Array = []
var sel := 0
var _from := Vector2.ZERO
var _source := Rect2()
var _tip: Spring
## The focus frame glides from target to target (Spring), like the duel screen's own.
var _frame_pos: Spring
var _frame_size: Spring
var _can_cancel := false

## `attack`: the Battle Phase answer to send ("declare"), `attacker`: its Monster Zone sequence (else promptInfo's).
func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary, how: String, attack: Dictionary = {}, attacker: int = -1) -> void:
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	mode = how
	var a = prompt_info.get("attacker")
	var seq := attacker if attacker >= 0 else (int(a.get("sequence", 0)) if a is Dictionary else 0)
	_source = DuelBoard.zone_rect(0, DuelSession.MZONE, seq)
	_from = _source.get_center()
	var direct_rect: Rect2 = owner.lp_bar.enemy_rect()
	match mode:
		"target":
			var list: Array = prompt.get("selects", [])
			for i in list.size():
				var c: Dictionary = list[i]
				if int(c.get("location", 0)) != DuelSession.MZONE:
					continue
				targets.append({"kind": "monster", "rect": DuelBoard.zone_rect(int(c.get("controller", 1)), DuelSession.MZONE, int(c.get("sequence", 0))), "response": {"type": DuelActions.R_CARD, "indicies": [i]}, "card": c})
			_can_cancel = prompt.get("can_cancel", false) == true
		"direct":
			for c in prompt_info.get("choices", []):
				if not c is Dictionary or not c.get("response") is Dictionary:
					continue
				if c.response.get("yes") == true:
					targets.push_front({"kind": "direct", "rect": direct_rect, "response": c.response, "card": {}})
				elif c.response.get("yes") == false:
					targets.append({"kind": "choose", "rect": Rect2(860, STRIP.position.y + 5, 240, STRIP.size.y - 10), "response": c.response, "card": {}})
		"declare":
			targets.append({"kind": "direct", "rect": direct_rect, "response": attack, "card": {}})
			_can_cancel = true
	_tip = Spring.new(_from, 300.0, 24.0)
	sel = 0
	var first: Rect2 = targets[0].rect if not targets.is_empty() else Rect2()
	_frame_pos = Spring.new(first.position, 420.0, 30.0)
	_frame_size = Spring.new(first.size, 420.0, 30.0)
	_moved()

func _focused() -> Dictionary:
	return targets[sel] if sel < targets.size() else {}

## The arrow's head goes to the focused target (none for "Attack a monster"); the panel and the legend follow.
func _moved() -> void:
	var t := _focused()
	if t.is_empty():
		return
	_frame_pos.target = (t.rect as Rect2).position
	_frame_size.target = (t.rect as Rect2).size
	if t.kind != "choose":
		var r: Rect2 = t.rect
		var d := r.get_center() - _from
		_tip.target = _from + d.normalized() * maxf(0.0, d.length() - minf(r.size.x, r.size.y) * 0.35)
		if t.kind == "direct":
			# A direct attack stops at the face's frame (its focus frame's reach outside), never over the face.
			var half := r.size / 2.0 + Vector2.ONE * UIKit.FOCUS_REACH
			var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
			_tip.target = r.get_center() - d * minf(k, 1.0)
	if t.kind == "monster":
		show_detail(t.card, DuelSession.face_up(screen.session.at(int(t.card.get("controller", 1)), DuelSession.MZONE, int(t.card.get("sequence", 0)))))
	else:
		screen.detail.show_card({"hidden": true, "title": "Direct attack" if t.kind == "direct" else "No — choose monster", "note": "%s · %s LP" % [DisplayNames.of(DuelLook.opponent_name()), DuelLook.lp_text(screen.session.snap.get("lp", [0, 0])[1])] if t.kind == "direct" else "Choose which of the opponent's monsters to attack.", "back": ""})
	var list: Array = [["a", ("Confirm direct attack" if mode == "direct" else "Attack directly") if t.kind == "direct" else "No — choose monster" if t.kind == "choose" else "Attack"]]
	if _code() > 0:
		list.append(["x", "Inspect"])
	if _can_cancel:
		list.append(["b", "Cancel"])
	set_legend(list)

## The focused monster's code when you can see it.
func _code() -> int:
	var t := _focused()
	if t.is_empty() or t.kind != "monster":
		return 0
	var c := screen.session.at(int(t.card.get("controller", 1)), DuelSession.MZONE, int(t.card.get("sequence", 0)))
	return int(c.get("code", 0)) if DuelSession.face_up(c) else 0

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	var to := FocusNav.nearest(targets.map(func(t): return t.rect), sel, d)
	if to < 0:
		return
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	var t := _focused()
	match name:
		"a":
			if t.is_empty():
				return
			Sfx.play("press")
			Pad.rumble(0.45, 0.35, 0.12)
			send(t.response)
		"x":
			if _code() > 0:
				Sfx.play("open")
				screen.push(CardDialog.new(_code()))
		"b":
			if not _can_cancel:
				return
			Sfx.play("back")
			cancelled = true
			if mode == "declare":
				close()
			else:
				send({"type": DuelActions.R_CARD, "indicies": null})

func _process(dt: float) -> void:
	super(dt)
	_tip.step(dt)
	_frame_pos.step(dt)
	_frame_size.step(dt)
	queue_redraw()

## The request in the strip, the rims, the attacker's outline, the arrow and the focus frame.
func _draw() -> void:
	var t := _focused()
	var title := str(info.get("notice", ""))
	if mode != "target" or title == "":
		title = "Attack directly?" if mode != "target" else "Choose the attack target"
	for i in targets.size():
		if targets[i].kind != "choose":
			draw_rim(targets[i].rect)
	var src := PixelBox.new()
	src.draw_center = false
	src.set_corner_radius_all(6)
	src.set_border_width_all(4)
	src.border_color = TRAIL_B
	src.shadow_color = Color(TRAIL_B, 0.6)
	src.shadow_size = 14
	draw_style_box(src, _source.grow(3))
	if not t.is_empty() and t.kind != "choose":
		draw_arrow(self, _from, _tip.value, t.kind == "direct", _t)
	# The strip and its words lie over the arrow (a direct attack from column 7 crosses columns 8-9), the words at its
	# two ends: the request left (under columns 1-2), the target (or the web's subtitle) right (under columns 8-9).
	draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.97), 10, Color(UIKit.CURRENT_EDGE, 0.75)), STRIP)
	var tf := UIKit.font("text")
	UIKit.draw_block(self, tf, Rect2(STRIP.position.x + 10, STRIP.position.y + 3, 256, STRIP.size.y - 6), title, 22, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	# The status under columns 8-9 only (the arrow crosses columns 3-7), two lines of 22 in the strip's full height.
	var sx := DuelBoard.cell(8, 3).position.x
	UIKit.draw_block(self, tf, Rect2(sx, STRIP.position.y, STRIP.end.x - 6 - sx, STRIP.size.y), _status(t), 22, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	# An opponent's pile name the arrow crosses on its way to their LP is drawn again over it.
	if not t.is_empty() and t.kind == "direct":
		redraw_crossed(self, _from, _tip.value, [1])
	for i in targets.size():
		if targets[i].kind == "choose":
			var b: Rect2 = targets[i].rect
			draw_style_box(UIKit.box(UIKit.PANEL_HI, 8, Color(1, 1, 1, 0.2)), b)
			UIKit.draw_block(self, UIKit.font("display"), b.grow(-6), "No — choose monster", 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if live() and not t.is_empty():
		UIKit.draw_focus(self, Rect2(_frame_pos.value, _frame_size.value).grow(4 if t.kind != "choose" else 0), 8.0, _t)

func _status(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	if mode == "direct":
		return "Attack your opponent's LP directly"
	if t.kind == "direct":
		return "Direct attack on %s" % DisplayNames.of(DuelLook.opponent_name())
	var c := screen.session.at(int(t.card.get("controller", 1)), DuelSession.MZONE, int(t.card.get("sequence", 0)))
	if not DuelSession.face_up(c):
		return "Target: a Set monster"
	var name := str(Game.card(int(c.get("code", 0))).get("name", "a monster"))
	return "Target: %s\n%s %d" % [name, "DEF" if DuelSession.defense(c) else "ATK", int(c.get("defense" if DuelSession.defense(c) else "attack", 0))]

## web .pad-aim: a flowing dashed trail (yellow and orange, faded in from the attacker) with a glow, and the head.
## Also the attack drag's arrow (DuelDrag), on its own canvas item.
static func draw_arrow(ci: CanvasItem, from: Vector2, tip: Vector2, enemy: bool, t: float) -> void:
	var d := tip - from
	var length := d.length()
	if length < 6.0:
		return
	var u := d / length
	var n := Vector2(-u.y, u.x)
	var body := maxf(0.0, length - 16.0)
	PixelDraw.line(ci, from + u * body * 0.22, from + u * body, Color(TRAIL_B, 0.35), 9)
	var flow := fmod(t * 57.0, 24.0)
	var s := -24.0 + flow
	while s < body:
		for part in [[0.0, 14.0, TRAIL_A], [14.0, 24.0, TRAIL_B]]:
			var a0 := clampf(s + part[0], 0.0, body)
			var a1 := clampf(s + part[1], 0.0, body)
			if a1 > a0:
				var fade := clampf((a0 + a1) / 2.0 / maxf(1.0, body * 0.22), 0.0, 1.0)
				PixelDraw.line(ci, from + u * a0, from + u * a1, Color(part[2], 0.95 * fade), 4)
		s += 24.0
	var pulse := 0.75 + 0.25 * sin(t * 10.5) if enemy else 1.0
	var head := PackedVector2Array([tip + u * 26.0, tip - u * 8.0 + n * 18.0, tip - u * 8.0 - n * 18.0])
	PixelDraw.polygon(ci, PackedVector2Array([tip + u * 32.0, tip - u * 12.0 + n * 24.0, tip - u * 12.0 - n * 24.0]), Color(TRAIL_B, 0.45 * pulse))
	PixelDraw.polygon(ci, head, Color("ffd0c4") if enemy else TRAIL_A)

# Desk mode: the targets ("t:<i>"); hover aims the arrow at one (as the D-pad would), a click declares it.
func desk_targets() -> Array:
	var out: Array = []
	for i in targets.size():
		out.append({"id": "t:%d" % i, "rect": targets[i].rect, "inspect": targets[i].kind == "monster"})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= targets.size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_moved()

## The pile names of `sides` (and, with `board`, the phase pills) that the arrow from `from` to `tip` crosses, drawn
## again over it so no label is hidden (the aim, the attack drag).
static func redraw_crossed(ci: CanvasItem, from: Vector2, tip: Vector2, sides: Array, board: DuelBoard = null) -> void:
	for p in sides:
		for kind in DuelBoard.PILE_NAMES:
			if _crosses(DuelBoard.pile_label_rect(p, kind).grow(6.0), from, tip):
				DuelBoard.draw_pile_label(ci, p, kind)
	if board == null:
		return
	var here := DuelBoard.phase_index(board.shown_phase)
	for i in DuelBoard.PHASES.size():
		if _crosses(DuelBoard.phase_rect(i).grow(4.0), from, tip):
			DuelBoard.draw_phase_pill(ci, i, DuelBoard.PILL_CURRENT if i == here else DuelBoard.PILL_IDLE)

static func _crosses(r: Rect2, from: Vector2, tip: Vector2) -> bool:
	for k in 33:
		if r.has_point(from.lerp(tip, k / 32.0)):
			return true
	return false
