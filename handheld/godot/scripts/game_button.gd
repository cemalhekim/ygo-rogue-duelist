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
## Price labels (web "Reveal · [coin] 15", "↻ REROLL [coin] 30"): an icon drawn after the text, then `suffix`;
## `refresh` draws the ↻ mark before the text (the game fonts have no such glyph).
var icon: Texture2D
var suffix := ""
var refresh := false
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
	var ink := UIKit.MUTED if disabled else UIKit.TEXT
	var fs := font_size if font_size > 0 else int(size.y * 0.55)
	while fs > 18 and _label_w(f, fs) > size.x - 28:
		fs -= 1
	var x := (size.x - _label_w(f, fs)) / 2.0
	var base := size.y * 0.5 + fs * 0.36
	if refresh:
		_draw_refresh(Vector2(x + fs * 0.35, size.y * 0.5), fs * 0.3, ink)
		x += fs * 0.7 + 8.0
	draw_string(f, Vector2(x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	x += f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if icon:
		var s := fs * 0.8
		draw_texture_rect(icon, Rect2(x + 6.0, size.y * 0.5 - s / 2.0, s, s), false, Color(1, 1, 1, 0.6) if disabled else Color.WHITE)
		x += s + 12.0
	draw_string(f, Vector2(x, base), suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	if focused:
		UIKit.draw_focus(self, r, 16, _t)

func _label_w(f: Font, fs: int) -> float:
	var w := f.get_string_size(text + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if icon:
		w += fs * 0.8 + 12.0
	if refresh:
		w += fs * 0.7 + 8.0
	return w

## ↻: an open circle with an arrow head.
func _draw_refresh(c: Vector2, r: float, ink: Color) -> void:
	draw_arc(c, r, -PI * 0.35, PI * 1.45, 24, ink, maxf(2.0, r * 0.28), true)
	var tip := c + Vector2.from_angle(-PI * 0.35) * r
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.55, -r * 0.2), tip + Vector2(r * 0.45, -r * 0.45), tip + Vector2(r * 0.1, r * 0.55)]), ink)
