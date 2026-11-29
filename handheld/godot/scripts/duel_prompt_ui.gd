class_name DuelPromptUI
extends Modal
## The base of every answer window for an engine prompt you hold (DuelPrompts picks one per prompt type): it keeps the
## prompt, its reading (promptInfo) and the duel screen, emits `answer(response)` with the response the web would send
## (DuelCommands hands it to the duel loop), and never dims the board unless `dim` says so (the generic fallback window
## does). The prompt strip lies across the mat's phase row, where the web puts its field prompts; while a prompt is
## open the phase labels are not needed. Closing hands the panel and the focus frame back to the place you were on.

signal answer(response: Dictionary)

## The strip over the phase row, from the mat's first column to its last (6 px above and below the 44-px row).
static var STRIP := Rect2(DuelBoard.COL0, DuelBoard.ROW_Y[2] - 6.0, DuelBoard.cell(9, 3).end.x - DuelBoard.COL0, DuelBoard.PHASE_ROW_H + 12.0)
## Gold is the focus frame's alone (controller ruling): a legal choice carries a cyan-white rim (the web's .selectable
## glow in another hue), a chosen one a green check and a green inner border.
const RIM := UIKit.LIT
const PICKED := Color("5fe08c")

var screen: DuelScreen
var m: Dictionary
var info: Dictionary
var kind := 0
## The answer sent was a cancel / decline (the screen guards the Battle Phase after it, web guardBattleAfterCancel).
var cancelled := false
## The generic window covers the board; the prompt screens never do.
var dim := false

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary, card_size: Vector2, heading: String) -> void:
	screen = owner
	m = prompt
	info = prompt_info
	kind = int(m.get("type", 0))
	super(card_size, heading)

## Sends the answer once; the window stays (busy) until the loop takes it or hands the prompt back.
func send(response: Dictionary) -> void:
	if response.is_empty() or busy:
		return
	busy = true
	answer.emit(response)

func close() -> void:
	if is_closing():
		return
	super()
	if is_instance_valid(screen):
		screen._apply_focus()

## The generic window dims the board; every other prompt window lays the strip over the phase row (blank unless the
## window writes its request there), so no phase label shows cut beside a panel.
func _draw() -> void:
	if dim:
		super()
	else:
		draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.97), 10, Color(UIKit.CURRENT_EDGE, 0.75)), STRIP)

## True while this window holds the pad and may show its focus.
func live() -> bool:
	return not covered and not busy and not is_closing()

## Where a card of the prompt lies on the screen (your hand, a zone, a pile), an empty rect when it is not shown.
func place_rect(c: Dictionary) -> Rect2:
	var p := int(c.get("controller", c.get("player", 0)))
	var loc := int(c.get("location", 0))
	var seq := int(c.get("sequence", -1))
	if loc == DuelSession.HAND:
		return screen.hand.own_rect(seq) if p == 0 else Rect2()
	if loc == DuelSession.MZONE and seq >= 0 and seq < 5:
		return DuelBoard.zone_rect(p, loc, seq)
	if loc == DuelSession.SZONE and seq >= 0 and seq <= 5:
		return DuelBoard.zone_rect(p, loc, seq)
	var pile: String = {DuelSession.GRAVE: "grave", DuelSession.REMOVED: "banished", DuelSession.DECK: "deck", DuelSession.EXTRA: "extra"}.get(loc, "")
	return DuelBoard.pile_rect(p, pile) if pile != "" else Rect2()

## The focus place (DuelFocus item) of a prompt card on your hand or the field, {} elsewhere.
static func focus_item(c: Dictionary) -> Dictionary:
	var p := int(c.get("controller", c.get("player", 0)))
	var loc := int(c.get("location", 0))
	var seq := int(c.get("sequence", -1))
	if loc == DuelSession.HAND and p == 0:
		return {"key": "h:%d" % seq, "p": 0, "loc": loc, "seq": seq, "pile": ""}
	if loc in [DuelSession.MZONE, DuelSession.SZONE]:
		return {"key": "z:%d:%d:%d" % [p, loc, seq], "p": p, "loc": loc, "seq": seq, "pile": ""}
	return {}

## The card panel shows a card of the prompt: its place's own view when it is on your hand or the field (hidden cards
## keep their secret), else the card itself when you know it.
func show_detail(c: Dictionary, known: bool) -> void:
	var it := focus_item(c)
	if not it.is_empty():
		screen.detail.show_card(screen.places.describe(it))
	elif known and int(c.get("code", 0)) > 0:
		screen.detail.show_card({"code": int(c.get("code", 0)), "live": {}})
	else:
		screen.detail.show_card({"hidden": true, "title": "Hidden card", "back": DuelLook.back_for(int(c.get("controller", 0)))})

## The card panel shows the card whose effect asks (a zone, a declaration or a name: prompts that name no card).
func show_effect() -> void:
	if int(info.get("effect", 0)) > 0:
		screen.detail.show_card({"code": int(info.effect), "live": {}})

## The prompt strip: what the engine asks (line one, highlight-coloured (gold on the web)) and how far you are (line two).
func draw_strip(text: String, status: String = "") -> void:
	draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.97), 10, Color(UIKit.CURRENT_EDGE, 0.75)), STRIP)
	var tf := UIKit.font("text")
	if status == "":
		UIKit.draw_block(self, tf, STRIP.grow(-8), text, 28, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		return
	# Two lines (20 and 18 px), their glyphs as far from the strip's top as from its bottom.
	var fs := UIKit.fit_line(tf, text, STRIP.size.x - 24, 20, 18)
	var fs2 := UIKit.fit_line(tf, status, STRIP.size.x - 24, 18, 18)
	var w := tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(tf, Vector2(STRIP.get_center().x - w / 2.0, STRIP.position.y + 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME)
	var w2 := tf.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	draw_string(tf, Vector2(STRIP.get_center().x - w2 / 2.0, STRIP.position.y + 43), status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UIKit.TEXT)

## The web's .selectable rim around a legal choice on the board.
func draw_rim(r: Rect2) -> void:
	rim_on(self, r, _t)

## The rim on any canvas item (the drags' legal zones and targets, DuelDrag).
static func rim_on(ci: CanvasItem, r: Rect2, t: float) -> void:
	# Drawn over the card, so the glow is rings outside it (a StyleBox shadow would fill the card).
	var glow := 0.6 + 0.25 * sin(t * 4.0)
	for i in 3:
		var sb := PixelBox.new()
		sb.draw_center = false
		sb.set_corner_radius_all(6 + i * 3)
		sb.set_border_width_all(2)
		sb.border_color = Color(RIM, glow * (0.55 - i * 0.17))
		sb.anti_aliasing = true
		ci.draw_style_box(sb, r.grow(5.0 + i * 3.0))
	var rim := PixelBox.new()
	rim.draw_center = false
	rim.set_corner_radius_all(6)
	rim.set_border_width_all(3)
	rim.border_color = RIM
	ci.draw_style_box(rim, r.grow(2.0))

## The picked mark: a green veil, a green border inside the card and a green check (or number) in its corner, so it
## reads at a glance under the gold focus frame outside the card.
func draw_picked(r: Rect2, number: int = 0) -> void:
	draw_rect(r, Color(PICKED, 0.22))
	var sb := PixelBox.new()
	sb.draw_center = false
	sb.set_corner_radius_all(4)
	sb.set_border_width_all(5)
	sb.border_color = PICKED
	draw_style_box(sb, r)
	draw_badge(self, r, number)

## The green check badge (a number for an ordered pick) in a rect's top right corner.
static func draw_badge(ci: CanvasItem, r: Rect2, number: int = 0) -> void:
	var c := r.position + Vector2(r.size.x - 20, 20)
	PixelDraw.disc(ci, c, 18, Color(0.02, 0.1, 0.06))
	PixelDraw.disc(ci, c, 15, PICKED)
	if number > 0:
		var f := UIKit.font("display")
		var t := str(number)
		var w := UIKit.font("text").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
		ci.draw_string(UIKit.font("text"), c + Vector2(-w / 2.0, 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.INK)
	else:
		PixelDraw.polyline(ci, PackedVector2Array([c + Vector2(-8, 0), c + Vector2(-2, 7), c + Vector2(9, -7)]), UIKit.INK, 1)

## Prompt windows that keep the board in view draw no card panel of their own unless they lay one out.
func _draw_card_frame() -> void:
	if card.size.x > 20.0:
		super()

# --- Desk mode (keyboard and mouse plan) -----------------------------------------------------------------------------
# Every answer window is part of the board (web: the field prompt, not a dialog): its keys are the duel's (scope
# "duel": X cancels / declines, 1-5 choose the window's n-th choice, Space confirms a selection, O opens Options).
# Its pointer targets come from desk_targets() (hover focuses as the D-pad would, a click is A, a right click on a
# card inspects it); a Confirm that has no button of its own (Start) is clickable in the legend. A window that keeps the
# board in view has no panel: a left click on empty space does nothing there.

## The legend with the desk prompts: X = right click (inspect), Start = Space (or a click on it), LT / RT = the wheel.
func set_legend(list: Array) -> void:
	super(desk_legend(list))

static func desk_legend(list: Array) -> Array:
	var out: Array = []
	for e in list:
		if e.size() > 2:
			out.append(e)
		elif e[0] is Array:
			out.append([e[0], e[1], "mouse:wheel"])
		elif str(e[0]) == "x":
			out.append([e[0], e[1], "mouse:right"])
		elif str(e[0]) == "start":
			out.append([e[0], e[1], "hk:duel.next-phase"])
		elif str(e[0]) in ["lt", "rt"]:
			out.append([e[0], e[1], "mouse:wheel"])
		else:
			out.append(e)
	return out

func hotkey_scope() -> String:
	return "duel"

func hotkey(action: String) -> bool:
	if not live():
		return false
	if action == "duel.cancel" and _offers("b"):
		pad_button("b")
		return true
	if action == "duel.next-phase" and _offers("start"):
		pad_button("start")
		return true
	if action.begins_with("choice-"):
		return choose_nth(int(action.substr(7)))
	if action == "duel.options" and screen.commands.options_ok():
		screen.commands.options()
		return true
	return false

func _offers(button: String) -> bool:
	for e in legend_entries:
		if str(e[0]) == button:
			return true
	return false

## The window's n-th choice (1-based) by its number key; false when it has no such choice.
func choose_nth(_n: int) -> bool:
	return false

## The window's own targets (subclasses): [{id, rect (stage), inspect?, hot?}].
func desk_targets() -> Array:
	return []

func pointer_targets() -> Array:
	if not live():
		return []
	var out := desk_targets()
	var confirm: Rect2 = screen.legend.entry_rect("start")
	if confirm.size != Vector2.ZERO:
		out.append({"id": "lg:start", "rect": confirm, "hot": true})
	return out + pager_targets()

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if super(id, button):
		return true
	if str(id) == "lg:start":
		# Start's own path: the window's Confirm, or Options where the window does not use Start.
		if button == MOUSE_BUTTON_LEFT:
			Pad.press("start")
		return true
	return false

func pointer_pages() -> bool:
	return _offers("lt") or _offers("rt") or legend_entries.any(func(e): return e[0] is Array)

func panel_rect() -> Rect2:
	return super() if card.size.x > 20.0 else Rect2(0, 0, 1920, 1080)

## A right click on empty space never answers a prompt (B would decline a yes/no, pass a chain window or cancel a
## pick); Escape and the X key keep the deliberate decline.
func pointer_right_back() -> bool:
	return false

static func _id_index(id: Variant) -> int:
	var t := str(id)
	return int(t.substr(t.find(":") + 1)) if t.find(":") >= 0 else -1

## Desk mode: clickable page arrows (Modal.page_arrow) left of a window's small "Page n/m" whose text ends at `right`
## on the baseline `y`, only toward a page that exists. Pad mode: nothing.
func desk_pager(text: String, right: float, y: float, current: int, count: int) -> void:
	if not Pad.desk():
		return
	var left := right - UIKit.font("text").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	if current > 0:
		page_arrow(-1, Rect2(left - 92, y - 28, 36, 36), false)
	if current < count - 1:
		page_arrow(1, Rect2(left - 48, y - 28, 36, 36), false)
