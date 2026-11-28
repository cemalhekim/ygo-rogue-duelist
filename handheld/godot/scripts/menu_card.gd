class_name MenuCard
extends Control
## One card of the title carousel, drawn like the web menu's card (frame colour by card type, name bar, art,
## description box). Position, scale and tilt follow springs, so the carousel glides; at rest every card is at scale
## 1.0, unrotated.

var label := ""
var card_id := 0
var kind := "spell"
var description := ""
var action := ""
var art: Texture2D
var pos := Spring.new(Vector2.ZERO, 180.0, 19.0)
var scl := Spring.new(1.0, 260.0, 18.0)
var tilt := Spring.new(0.0, 200.0, 16.0)
var fade := Spring.new(1.0, 120.0, 16.0)
var front := false
## Desk mode: the pointer rests on this (side) card; it lifts a little and shows fully (no information of its own).
var hover := false
var lift := Spring.new(0.0, 260.0, 20.0)
var _t := 0.0

const SIZE := Vector2(340, 500)

func setup(entry: Array) -> MenuCard:
	label = entry[0]; card_id = entry[1]; kind = entry[2]; description = entry[3]; action = entry[4]
	# The web menu's own artwork crops (assets/menu/<id>.jpg); not every menu card has a full card image.
	# The Gallery card shows its own picture (web: assets/Meerkat.png).
	art = Backend.texture(entry[5] if entry.size() > 5 else "assets/menu/%d.jpg" % card_id)
	size = SIZE
	pivot_offset = SIZE / 2
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

func _process(dt: float) -> void:
	_t += dt
	lift.target = 1.0 if hover and not front else 0.0
	for s in [pos, scl, tilt, fade, lift]:
		s.step(dt)
	position = pos.value - SIZE / 2 - Vector2(0, roundf(lift.value * 6.0) * UIKit.PX)
	# No breathing scale (Task 8F: the card rests on the PX grid; the focus frame breathes instead).
	scale = Vector2.ONE * scl.value
	rotation = tilt.value
	modulate.a = clampf(maxf(fade.value, lift.value * 0.95), 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, SIZE)
	var frame: Color = UIKit.FRAME.get(kind, UIKit.FRAME.spell)
	# Card body: frame colour, darker inside edge, drop shadow.
	draw_style_box(UIKit.box(frame.darkened(0.15), 14, frame.lightened(0.35)), r)
	# Name bar.
	var bar := Rect2(18, 16, SIZE.x - 36, 58)
	draw_style_box(UIKit.box(frame.darkened(0.45), 8, Color(1, 1, 1, 0.12)), bar)
	var name_font := UIKit.font("text")
	var name_size := UIKit.fit_line(name_font, label.to_upper(), bar.size.x - 28, 30, 16)
	draw_string(name_font, Vector2(bar.position.x + 14, bar.position.y + bar.size.y / 2.0 + name_font.get_ascent(name_size) / 2.0 - 3), label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, UIKit.TEXT)
	# Art: the menu artwork, cropped to the square window.
	var art_rect := Rect2(28, 88, SIZE.x - 56, SIZE.x - 56)
	draw_rect(art_rect.grow(4), Color(0, 0, 0, 0.5))
	if art:
		PixelArt.region(self, art, art_rect, UIKit.cover(art, art_rect.size))
	# Description box.
	var box := Rect2(28, art_rect.end.y + 16, SIZE.x - 56, SIZE.y - art_rect.end.y - 34)
	draw_style_box(UIKit.box(Color("efe6cf"), 6, Color(0, 0, 0, 0.25)), box)
	UIKit.draw_block(self, UIKit.font("text"), box.grow_individual(-12, -8, -12, -8), description, 22, Color("2a1d12"))
	if front:
		UIKit.draw_focus(self, r, 14, _t)

## Juice: a quick squash on press (handheld design §4).
func punch() -> void:
	scl.kick(-2.2)
	tilt.kick(0.6 if randf() < 0.5 else -0.6)
