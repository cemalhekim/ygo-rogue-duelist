class_name DeckTile
extends Control
## One card of the deck editor (web .cardbtn in .draft-scroll): the picture, ATK / DEF over its foot on monsters
## (.deck-card-stats), "NEW" on cards from the last packs (.new-card-marker), the Golden Sleeve star, the card's mark
## top left (card-marks.js markTile: ☆ none, ★ Yes, ✕ No; a No card is greyed and dimmed) and the in-deck highlight
## (web-gold (a non-gold role here, Task 8F) border and glow, .cardbtn.selected). Its place springs to wherever the layout puts it.

const RATIO := 420.0 / 288.0
## web .card-mark / .card-mark.yes / .card-mark.no: [fill, border and symbol].
const MARK_COLORS := {0: [Color("07171acc"), Color("9fb4ba")], 1: [Color("2a0d26ee"), UIKit.BOOST], -1: [Color("3a0b0bee"), Color("ff8a8a")]}

var index := 0
var card_id := 0
var in_deck := false
var fresh := false
var golden := false
var stats := ""
var _stats_h := 30.0
## Stack Duplicate Cards: the copies this tile stands for (1: no stack).
var copies := 1
## The card's mark: 1 Yes, -1 No, 0 none.
var mark := 0:
	set(v):
		mark = v
		if _art:
			PixelArt.attach(_art, v == -1)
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
	_art.texture = Game.card_texture(id)
	if _art.texture == null:
		_art.texture = Backend.texture("assets/card-back.jpg")
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.size = size
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PixelArt.attach(_art, mark == -1)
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
	scl.target = 1.0  # rest at 1.0 (Task 8F: on the PX grid); the focus kick still bounces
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
	PixelDraw.card_under(self, r, 1.0 if focused else 0.0)
	if in_deck:
		# In the Deck: a teal glow ring of flat blocks behind the card (never gold).
		PixelDraw.ring(self, r.grow(3 * UIKit.PX), UIKit.PX, 2, Color(UIKit.IN_DECK, 0.35))
		PixelDraw.ring(self, r.grow(2 * UIKit.PX), UIKit.PX, 2, Color(UIKit.IN_DECK, 0.6))

## Over the picture: border, stats, NEW, golden star, mark and the focus frame.
func _draw_over() -> void:
	var r := Rect2(Vector2.ZERO, size)
	PixelDraw.card_over(_over, r, UIKit.IN_DECK if in_deck else UIKit.KEYLINE)
	var f := UIKit.font("display")
	if stats != "":
		f = UIKit.font("text")
		var fs := UIKit.T_S
		# ATK / DEF on one line when it fits the tile, else ATK over DEF (pixel text never shrinks below 22).
		var lines: Array = [stats]
		if f.get_string_size(stats, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8:
			lines = Array(stats.split(" / "))
		var band := 30.0 + 22.0 * (lines.size() - 1)
		UIKit.draw_fade(_over, Rect2(0, size.y - band - 6, size.x, band + 6), Color(0, 0, 0, 0.85))
		for i in lines.size():
			var w := f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			UIKit.outline_string(_over, f, Vector2((size.x - w) / 2.0, size.y - 9 - 22.0 * (lines.size() - 1 - i)), lines[i], fs, Color.WHITE)
		_stats_h = band
		f = UIKit.font("display")
	var foot := size.y - (_stats_h + 8.0 if stats != "" else 8.0)
	if fresh:
		# At the foot of the picture, over the card's text box (never on its printed name), above ATK / DEF.
		UIKit.outline_string(_over, UIKit.font("text"), Vector2(6, foot), "NEW", UIKit.T_S, UIKit.BOOST)
	if golden:
		draw_mark_symbol(_over, Vector2(size.x - 16, foot - 8), 9.0, 1, UIKit.BOOST)
	_draw_mark()
	if copies > 1:
		_draw_pips(r)
	if focused:
		UIKit.draw_focus(_over, r, 6, _t)

## web .stack-pips: one pip per copy (lit in the Deck: teal, never gold), up to ten, "+n" past them; the count of the
## stack at the top right.
func _draw_pips(r: Rect2) -> void:
	# The count on a dark pill, top right (clear of the mark, top left).
	var label := "×%d" % copies
	var lw := UIKit.font("text").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
	var pill := Rect2(r.end.x - lw - 18, 4, lw + 14, 28)
	var sb := UIKit.panel(Color(0.02, 0.07, 0.1, 0.92), 14, UIKit.IN_DECK if in_deck else Color("cfe0e6"))
	sb.shadow_size = 0
	_over.draw_style_box(sb, pill)
	_over.draw_string(UIKit.font("text"), Vector2(pill.position.x + 7, pill.position.y + 23), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color.WHITE)
	# One pip per copy (up to ten) on a dark band above the stats (web .stack-pips), "+n" past ten; the pips shrink so
	# the row (and its +n) stays inside the tile.
	var n := mini(copies, 10)
	var more := "+%d" % (copies - 10) if copies > 10 else ""
	var mw := UIKit.font("text").get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x + 4.0 if more != "" else 0.0
	var gap := 3.0
	var d := minf(10.0, (r.size.x - 16.0 - mw - (n - 1) * gap) / n)
	var w := n * d + (n - 1) * gap + mw
	var y := r.end.y - (_stats_h + 42.0 if stats != "" else 44.0)
	var x := r.get_center().x - w / 2.0
	_over.draw_rect(Rect2(x - 5, y - 9, w + 10, 18), Color(0, 0, 0, 0.7))
	for k in n:
		PixelDraw.disc(_over, Vector2(x + k * (d + gap) + d / 2.0, y), d / 2.0, UIKit.IN_DECK if in_deck else Color("cfe0e6"))
	if more != "":
		_over.draw_string(UIKit.font("text"), Vector2(x + n * (d + gap) + 1.0, y + 7), more, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color.WHITE)

## The round mark button top left (web .card-mark): ☆ outline star, ★ web-gold (a non-gold role here, Task 8F) star, ✕ red cross.
func _draw_mark() -> void:
	var c := Vector2(17, 17)
	var colors: Array = MARK_COLORS[mark]
	PixelDraw.disc(_over, c, 14.0, Color(0, 0, 0, 0.45))
	PixelDraw.disc(_over, c, 13.0, colors[0])
	PixelDraw.circle_ring(_over, c, 13.0, 1, colors[1])
	draw_mark_symbol(_over, c, 8.5, mark, colors[1])

## ☆ / ★ / ✕ drawn as shapes (the fonts carry no such glyphs). Shared with the inspection's mark line.
static func draw_mark_symbol(ci: CanvasItem, c: Vector2, r: float, m: int, color: Color) -> void:
	# Pixel icons: ✕ cross, ★ filled star, ☆ outline star (cells of one block; two for a big mark).
	var b := UIKit.PX * maxf(1.0, floorf(r / 9.0))
	PixelGlyphs.icon(ci, "cross" if m == -1 else ("star" if m == 1 else "star_outline"), c, color, b)
