class_name DuelKeyboard
extends RefCounted
## The on-screen controller keyboard (web console-mode.js keyboard(): rows 1-0, Q-P, A-L and "-", Z-M and "'.,", then
## Space, backspace, Clear and OK; controls §5: X is backspace, Start is OK). The D-pad moves between keys (nearest in
## a 90° cone), A types the focused key. It edits `text` and draws itself on the canvas item it is given; the owner
## routes the pad. Card names are searched without regard to case, so there is no Shift key.

const ROWS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM'.,"]
const KEY := Vector2(72, 66)
const GAP := 8.0
const MAX := 40

var text := ""
## [{label, act ("" for a character), rect}]
var keys: Array = []
var sel := 0
var origin := Vector2.ZERO

func _init(at: Vector2) -> void:
	origin = at
	for r in ROWS.size():
		var row: String = ROWS[r]
		for k in row.length():
			keys.append({"label": row[k], "act": "", "rect": Rect2(at + Vector2(k * (KEY.x + GAP), 96 + r * (KEY.y + GAP)), KEY)})
	var x := 0
	var y: float = at.y + 96 + ROWS.size() * (KEY.y + GAP)
	for e in [["Space", "space", 3], ["⌫", "back", 2], ["Clear", "clear", 2], ["OK", "ok", 3]]:
		var w: float = e[2] * (KEY.x + GAP) - GAP
		keys.append({"label": e[0], "act": e[1], "rect": Rect2(Vector2(at.x + x * (KEY.x + GAP), y), Vector2(w, KEY.y))})
		x += int(e[2])
	sel = ROWS[0].length()

func width() -> float:
	return 10 * (KEY.x + GAP) - GAP

func height() -> float:
	return 96 + (ROWS.size() + 1) * (KEY.y + GAP) - GAP

## Moves the key focus; false when no key lies that way (the owner may move on to its other parts).
func move(d: Vector2i) -> bool:
	var to := FocusNav.nearest(keys.map(func(k): return k.rect), sel, d)
	if to < 0:
		return false
	sel = to
	return true

## A on the focused key. Returns "ok" for OK, "edit" when the text changed, "" otherwise.
func press() -> String:
	var k: Dictionary = keys[sel]
	match str(k.act):
		"":
			return put(str(k.label).to_lower())
		"space":
			return put(" ")
		"back":
			return backspace()
		"clear":
			if text == "":
				return ""
			text = ""
			return "edit"
		"ok":
			return "ok"
	return ""

func backspace() -> String:
	if text == "":
		return ""
	text = text.substr(0, text.length() - 1)
	return "edit"

## Types `ch` at the end (at most MAX characters): "edit" when the text changed. Also the physical keyboard's path
## (SearchPickerDesk).
func put(ch: String) -> String:
	if text.length() >= MAX:
		return ""
	text += ch
	return "edit"

## The text field above the keys.
func field_rect() -> Rect2:
	return Rect2(origin, Vector2(width(), 70))

## The text field: the text with a blinking caret, or the placeholder; `edge` is its border (desk mode: the field the
## physical keyboard types into).
## `typed`: the field is typed into from a real keyboard (desk mode): the caret also blinks while it is empty, before
## the placeholder. The pad's on-screen keyboard keeps its empty field without a caret.
func draw_field(ci: CanvasItem, t: float, placeholder: String, edge: Color = Color(1, 1, 1, 0.2), typed: bool = false) -> void:
	var tf := UIKit.font("text")
	var field := field_rect()
	ci.draw_style_box(UIKit.box(Color("071a22"), 10, edge), field)
	var caret := "▏" if fmod(t, 1.0) < 0.6 else ""
	var shown := text + caret
	if text == "" and typed:
		# The caret first, the placeholder after it (never drawn over its first letter).
		var cw := tf.get_string_size("▏", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x + 6
		ci.draw_string(tf, field.position + Vector2(20, 46), caret, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UIKit.TEXT)
		ci.draw_string(tf, field.position + Vector2(20 + cw, 46), placeholder, HORIZONTAL_ALIGNMENT_LEFT, field.size.x - 40 - cw, 33, UIKit.MUTED)
	elif text == "":
		ci.draw_string(tf, field.position + Vector2(20, 46), placeholder, HORIZONTAL_ALIGNMENT_LEFT, field.size.x - 40, 33, UIKit.MUTED)
	else:
		var fs := UIKit.fit_line(tf, shown, field.size.x - 40, 32, 18)
		ci.draw_string(tf, field.position + Vector2(20, 46), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

func draw(ci: CanvasItem, focused: bool, t: float, placeholder: String) -> void:
	draw_field(ci, t, placeholder)
	var f := UIKit.font("display")
	for i in keys.size():
		var k: Dictionary = keys[i]
		var r: Rect2 = k.rect
		ci.draw_style_box(UIKit.box(UIKit.PRIMARY if k.act == "ok" else UIKit.PANEL_HI, 10, Color(1, 1, 1, 0.14)), r)
		var label := str(k.label)
		var fs := UIKit.fit_line(f, label, r.size.x - 12, 34, 18)
		var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(f, Vector2(r.get_center().x - w / 2.0, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		if focused and i == sel:
			UIKit.draw_focus(ci, r, 10.0, t)
