class_name DeckTile
extends Control
## One card of the deck editor (web .cardbtn in .draft-scroll): the picture, ATK / DEF over its foot on monsters
## (.deck-card-stats), "NEW" on cards from the last packs (.new-card-marker), the Golden Sleeve star, and the in-deck
## highlight (gold border and glow, .cardbtn.selected). Its place springs to wherever the layout puts it, so a card
## that moves between the Deck and the Collection glides across.

const RATIO := 420.0 / 288.0

var index := 0
var card_id := 0
var in_deck := false
var fresh := false
var golden := false
var stats := ""
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
var pos: Spring
var appear := Spring.new(0.0, 210.0, 18.0)
var scl := Spring.new(1.0, 320.0, 18.0)
## Set when the tile leaves the page: it fades out and frees itself.
var leaving := false
var _tex: Texture2D
var _t := 0.0

func setup(pool_index: int, id: int, at: Vector2, w: float) -> DeckTile:
	index = pool_index
	card_id = id
	size = Vector2(w, w * RATIO)
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pos = Spring.new(at, 230.0, 22.0)
	position = at
	scale = Vector2.ONE * 0.7
	modulate.a = 0.0
	appear.target = 1.0
	_tex = Backend.texture("assets/cards/%d.jpg" % id)
	if _tex == null:
		_tex = Backend.texture("assets/card-back.jpg")
	return self

func leave() -> void:
	leaving = true
	focused = false
	appear.target = 0.0
	get_tree().create_timer(0.3).timeout.connect(queue_free)

## A press: the 0.4 s squash-and-spring "juice".
func punch() -> void:
	scl.kick(-3.0)

func _process(dt: float) -> void:
	_t += dt
	pos.step(dt)
	appear.step(dt)
	scl.target = 1.06 if focused else 1.0
	scl.step(dt)
	position = pos.value
	var a := clampf(appear.value, 0.0, 1.0)
	modulate.a = a
	scale = Vector2.ONE * float(scl.value) * lerpf(0.7, 1.0, a)
	# Leans into horizontal motion (handheld design §4).
	rotation = clampf(float(pos.velocity.x) * 0.00012, -0.12, 0.12)
	z_index = 5 if focused else (2 if pos.velocity.length() > 40.0 else 0)
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if in_deck:
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(0, 0, 0, 0)
		glow.shadow_color = Color("e8c36590")
		glow.shadow_size = 12
		glow.set_corner_radius_all(6)
		draw_style_box(glow, r)
	draw_rect(r.grow(2), Color(0, 0, 0, 0.55))
	if _tex:
		draw_texture_rect(_tex, r, false)
	if in_deck:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(4)
		sb.border_color = Color("ffe09b")
		draw_style_box(sb, r.grow(1))
	if stats != "":
		var f := UIKit.font("display")
		var fs := UIKit.fit_line(f, stats, size.x - 8, 24, 14)
		var w := f.get_string_size(stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		UIKit.draw_fade(self, Rect2(0, size.y - fs - 16, size.x, fs + 16), Color(0, 0, 0, 0.75))
		var at := Vector2((size.x - w) / 2.0, size.y - 7)
		draw_string_outline(f, at, stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color("061014"))
		draw_string(f, at, stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	if fresh:
		# At the foot of the picture, over the card's text box (never on its printed name), above ATK / DEF.
		var f := UIKit.font("display")
		var at := Vector2(6, size.y - (36.0 if stats != "" else 8.0))
		draw_string_outline(f, at, "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color("061014"))
		draw_string(f, at, "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe46b"))
	if golden:
		var f := UIKit.font("text")
		var at := Vector2(size.x - 26, size.y - (36.0 if stats != "" else 8.0))
		draw_string_outline(f, at, "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color("061014"))
		draw_string(f, at, "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.GOLD)
	if focused:
		UIKit.draw_focus(self, r, 6, _t)
