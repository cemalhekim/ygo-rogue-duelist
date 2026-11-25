class_name DeckTile
extends Control
## One card of the deck editor (web .cardbtn in .draft-scroll): the picture, ATK / DEF over its foot on monsters
## (.deck-card-stats), "NEW" on cards from the last packs (.new-card-marker), the Golden Sleeve star, the card's mark
## top left (card-marks.js markTile: ☆ none, ★ Yes, ✕ No; a No card is greyed and dimmed) and the in-deck highlight
## (gold border and glow, .cardbtn.selected). Its place springs to wherever the layout puts it.

const RATIO := 420.0 / 288.0
## web .card-mark / .card-mark.yes / .card-mark.no: [fill, border and symbol].
const MARK_COLORS := {0: [Color("07171acc"), Color("9fb4ba")], 1: [Color("3a2a07ee"), Color("ffd76a")], -1: [Color("3a0b0bee"), Color("ff8a8a")]}

var index := 0
var card_id := 0
var in_deck := false
var fresh := false
var golden := false
var stats := ""
## Stack Duplicate Cards: the copies this tile stands for (1: no stack).
var copies := 1
## The card's mark: 1 Yes, -1 No, 0 none.
var mark := 0:
	set(v):
		mark = v
		if _art:
			_art.material = UIKit.grey_material() if v == -1 else null
			_art.modulate = Color(0.55, 0.55, 0.55) if v == -1 else Color.WHITE
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
var pos: Spring
var appear := Spring.new(0.0, 210.0, 18.0)
var scl := Spring.new(1.0, 320.0, 18.0)
## Seconds before the tile starts to appear (a card flying in from the other pane lands first).
var hold := 0.0
## Set when the tile leaves the page: it fades out and frees itself.
var leaving := false
var _art: TextureRect
var _over: Control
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
	_art = TextureRect.new()
	_art.texture = Backend.texture(Game.card_image(id))
	if _art.texture == null:
		_art.texture = Backend.texture("assets/card-back.jpg")
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.size = size
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_over = Control.new()
	_over.size = size
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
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
	if hold > 0.0:
		hold -= dt
	else:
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
	_over.queue_redraw()

## Under the picture (drawn behind the children): the in-deck glow and the dark edge.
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

## Over the picture: border, stats, NEW, golden star, mark and the focus frame.
func _draw_over() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if in_deck:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(4)
		sb.border_color = Color("ffe09b")
		_over.draw_style_box(sb, r.grow(1))
	var f := UIKit.font("display")
	if stats != "":
		var fs := UIKit.fit_line(f, stats, size.x - 8, 24, 14)
		var w := f.get_string_size(stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		UIKit.draw_fade(_over, Rect2(0, size.y - fs - 16, size.x, fs + 16), Color(0, 0, 0, 0.75))
		var at := Vector2((size.x - w) / 2.0, size.y - 7)
		_over.draw_string_outline(f, at, stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color("061014"))
		_over.draw_string(f, at, stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var foot := size.y - (36.0 if stats != "" else 8.0)
	if fresh:
		# At the foot of the picture, over the card's text box (never on its printed name), above ATK / DEF.
		_over.draw_string_outline(f, Vector2(6, foot), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color("061014"))
		_over.draw_string(f, Vector2(6, foot), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe46b"))
	if golden:
		draw_mark_symbol(_over, Vector2(size.x - 16, foot - 8), 9.0, 1, UIKit.GOLD)
	_draw_mark()
	if copies > 1:
		_draw_pips(r)
	if focused:
		UIKit.draw_focus(_over, r, 6, _t)

## web .stack-pips: one pip per copy (lit in the Deck: teal, never gold), up to ten, "+n" past them; the count of the
## stack at the top right.
func _draw_pips(r: Rect2) -> void:
	# The count on a dark pill, top right (clear of the mark, top left).
	var f := UIKit.font("display")
	var label := "×%d" % copies
	var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var pill := Rect2(r.end.x - lw - 18, 4, lw + 14, 28)
	var sb := UIKit.panel(Color(0.02, 0.07, 0.1, 0.92), 14, Color("72deb1") if in_deck else Color("cfe0e6"))
	sb.shadow_size = 0
	_over.draw_style_box(sb, pill)
	_over.draw_string(f, Vector2(pill.position.x + 7, pill.position.y + 23), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	# One pip per copy (up to ten) on a dark band above the stats (web .stack-pips), "+n" past ten; the pips shrink so
	# the row (and its +n) stays inside the tile.
	var n := mini(copies, 10)
	var more := "+%d" % (copies - 10) if copies > 10 else ""
	var mw := f.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 4.0 if more != "" else 0.0
	var gap := 3.0
	var d := minf(10.0, (r.size.x - 16.0 - mw - (n - 1) * gap) / n)
	var w := n * d + (n - 1) * gap + mw
	var y := r.end.y - (72.0 if stats != "" else 44.0)
	var x := r.get_center().x - w / 2.0
	_over.draw_rect(Rect2(x - 5, y - 9, w + 10, 18), Color(0, 0, 0, 0.7))
	for k in n:
		_over.draw_circle(Vector2(x + k * (d + gap) + d / 2.0, y), d / 2.0, Color("72deb1") if in_deck else Color("cfe0e6"))
	if more != "":
		_over.draw_string(f, Vector2(x + n * (d + gap) + 1.0, y + 7), more, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)

## The round mark button top left (web .card-mark): ☆ outline star, ★ gold star, ✕ red cross.
func _draw_mark() -> void:
	var c := Vector2(17, 17)
	var colors: Array = MARK_COLORS[mark]
	_over.draw_circle(c, 14.0, Color(0, 0, 0, 0.45))
	_over.draw_circle(c, 13.0, colors[0])
	_over.draw_arc(c, 13.0, 0.0, TAU, 32, colors[1], 2.0, true)
	draw_mark_symbol(_over, c, 8.5, mark, colors[1])

## ☆ / ★ / ✕ drawn as shapes (the fonts carry no such glyphs). Shared with the inspection's mark line.
static func draw_mark_symbol(ci: CanvasItem, c: Vector2, r: float, m: int, color: Color) -> void:
	if m == -1:
		var d := r * 0.75
		ci.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), color, 3.0, true)
		ci.draw_line(c + Vector2(-d, d), c + Vector2(d, -d), color, 3.0, true)
		return
	var pts := PackedVector2Array()
	for j in 10:
		pts.append(c + Vector2.from_angle(j * PI / 5.0 - PI / 2.0) * (r if j % 2 == 0 else r * 0.45))
	if m == 1:
		ci.draw_colored_polygon(pts, color)
	else:
		pts.append(pts[0])
		ci.draw_polyline(pts, color, 1.6, true)
