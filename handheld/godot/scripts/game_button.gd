class_name GameButton
extends Control
## A game button (handheld design §4): chunky rounded panel with a lip, the gold focus frame, a press squash and a
## spring back. Focus and presses come from the screen's pad handling, never from a mouse.

var text := ""
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
## A disabled button is greyed (screens never focus it); an active one is the chosen option of a group (variant picker).
var disabled := false
var active := false
## A coloured face (the web's primary buttons); transparent keeps the panel colour.
var tint := Color(0, 0, 0, 0)
## Largest font size; the text shrinks below it until it fits the button.
var font_size := 0
var scl := Spring.new(1.0, 320.0, 18.0)
var _t := 0.0

static func make(label: String, at: Vector2, sz: Vector2) -> GameButton:
	var b := GameButton.new()
	b.text = label
	b.position = at
	b.size = sz
	b.pivot_offset = sz / 2
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func punch() -> void:
	scl.kick(-3.0)

func _process(dt: float) -> void:
	_t += dt
	scl.target = 1.06 if focused else 1.0
	scl.step(dt)
	scale = Vector2.ONE * scl.value
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# Lip under the face, then the face: reads as a physical button.
	draw_style_box(UIKit.panel(UIKit.INK.darkened(0.3), 16, Color(0, 0, 0, 0)), Rect2(r.position + Vector2(0, 5), r.size))
	var face := UIKit.PANEL_HI if focused else UIKit.PANEL
	if active:
		face = Color("1d6f5f")
	var edge := Color("72deb1") if active else Color(1, 1, 1, 0.14)
	if tint.a > 0.0:
		face = tint.lightened(0.12) if focused else tint
		edge = tint.lightened(0.35)
	if disabled:
		face = Color("2a3338")
	draw_style_box(UIKit.panel(face, 16, edge), r)
	var f := UIKit.font("display")
	var fs := UIKit.fit_line(f, text, size.x - 28, font_size if font_size > 0 else int(size.y * 0.55), 18)
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - tw) / 2, size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED if disabled else UIKit.TEXT)
	if focused:
		UIKit.draw_focus(self, r, 16, _t)
