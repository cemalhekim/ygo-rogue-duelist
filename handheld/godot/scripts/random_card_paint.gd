class_name RandomCardPaint
extends Control
## The drawn part of a randomized card's picture (web drawRandomizedCard after the scan work, RandomCardFace._base):
## the rainbow frame round the art, the faint rainbow over the text box, the name (squeezed if long), the monster's
## type line, the text (shrunk until it fits its box), ATK/DEF, the "?" marker and the rainbow frame round the card.
## Drawn once into RandomCardFace's SubViewport at the scan's size (RandomCardFace.W x H) and read back.

const W := RandomCardFace.W
const H := RandomCardFace.H
const INK := Color("16110c")
const ART_RAINBOW := ["#ff3b3b", "#ff9f1c", "#ffe03a", "#4ade50", "#2ec4f0", "#5b6cff", "#c04bff"]
const MARK_RAINBOW := ["#ff5a7a", "#ffd25a", "#5affb4", "#5ab4ff", "#c45aff"]
const FRAME_RAINBOW := ["#ff4d6d", "#ff9f43", "#ffe14d", "#4dff88", "#4dc3ff", "#7a5cff", "#e04dff", "#ff4d6d"]

var card: Dictionary = {}
var base: Texture2D

static var _italic: FontVariation
static var _bold_text: FontVariation

func _draw() -> void:
	draw_texture_rect(base, Rect2(0, 0, W, H), false)
	var r: Dictionary = card.get("randomized", {})
	var mon := int(card.data.type) & 1 != 0
	var name_font := UIKit.font("name")
	var text_font := UIKit.font("text")
	var art := _rect(RandomCardFace.ART)
	# Rainbow frame round the art (user, 2026-11-17), so randomized cards stand out in a deck at a glance.
	var lw := W * 0.014
	_stroke(art.grow(-lw / 2.0), lw, func(p: Vector2) -> Color: return _linear(ART_RAINBOW, art.position, art.end, p))
	# Name: the box is already cleared; write the new one (squeezed if long). Spells/Traps: light with a soft shadow.
	var ns := roundi(H * 0.046)
	var nx := RandomCardFace.NAME[0] * W + W * 0.012
	var room := (RandomCardFace.NAME[2] - RandomCardFace.NAME[0]) * W - W * 0.03
	var title := str(card.get("name", ""))
	if not mon:
		_squeezed(name_font, title, Vector2(nx, H * 0.0915), room, ns, Color(0, 0, 0, 0.55), maxi(2, roundi(W / 144.0)))
	_squeezed(name_font, title, Vector2(nx, H * 0.0915), room, ns, INK if mon else Color("fdfbf4"))
	# Text box: a faint rainbow over it (user, 2026-11-18: the effect is randomized), the type line, then the text.
	var box := _rect(RandomCardFace.TEXT if mon else RandomCardFace.TEXT_ST)
	_tint(box, 0.16)
	var top := box.position.y + H * 0.004
	if mon:
		var ts := roundi(H * 0.0215)
		_squeezed(name_font, str(r.get("type_line", "")), Vector2(box.position.x + W * 0.006, top + H * 0.019), box.size.x - W * 0.012, ts, INK)
		top += H * 0.026
	var flavor := bool(r.get("flavor", false))
	_text_block(_italic_font() if flavor else text_font, str(card.get("desc", "")),
		Rect2(box.position.x + W * 0.007, top, box.size.x - W * 0.014, box.end.y - top - H * 0.004))
	if mon:
		# The text font: its digits line up (the small-caps name font draws old-style zeros).
		var atk := "?" if int(card.get("atk", 0)) < 0 else str(int(card.get("atk", 0)))
		var def := "?" if int(card.get("defense", 0)) < 0 else str(int(card.get("defense", 0)))
		var line := "ATK/%s  DEF/%s" % [atk.lpad(5), def.lpad(5)]
		var stats := _rect(RandomCardFace.STATS)
		var ss := roundi(H * 0.025)
		var right := stats.end.x - W * 0.008
		var room_s := right - stats.position.x
		var tw := _bold().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
		var k := minf(1.0, room_s / tw)
		draw_set_transform(Vector2(right - tw * k, stats.end.y - H * 0.007), 0.0, Vector2(k, 1.0))
		draw_string(_bold(), Vector2.ZERO, line, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, INK)
		draw_set_transform(Vector2.ZERO)
	_marker(art)
	# One thin rainbow frame round the whole card (user, 2026-11-15), over the scan's own outer border.
	var fw := maxf(3.0, roundf(W * 0.03))
	var c := Vector2(W, H) / 2.0
	_stroke(Rect2(Vector2.ZERO, Vector2(W, H)).grow(-fw / 2.0), fw, func(p: Vector2) -> Color:
		return _sample(FRAME_RAINBOW, fposmod((p - c).angle() + PI / 2.0, TAU) / TAU))
	var hw := maxf(1.0, fw * 0.18)
	draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)).grow(-fw - hw / 2.0), Color(20 / 255.0, 12 / 255.0, 30 / 255.0, 0.55), false, hw)

## A small "?" marker so nobody mistakes a randomized "Dark Magician" for the real card.
func _marker(art: Rect2) -> void:
	var m := Vector2(art.end.x - W * 0.05, art.position.y + W * 0.05)
	var mr := W * 0.032
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 40:
		var p := m + Vector2.from_angle(TAU * i / 40.0) * mr
		pts.append(p)
		cols.append(_linear(MARK_RAINBOW, m - Vector2(mr, mr), m + Vector2(mr, mr), p))
	draw_polygon(pts, cols)
	pts.append(pts[0])
	draw_polyline(pts, Color("1b1020"), W * 0.005, true)
	var f := UIKit.font("name")
	var s := roundi(mr * 1.35)
	var w := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	draw_string(f, Vector2(m.x - w / 2.0, m.y + mr * 0.48), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color("1b1020"))

## One line at `size`, squeezed sideways to `room` when longer (web fitText); `outline` > 0 draws a soft shadow.
func _squeezed(f: Font, text: String, at: Vector2, room: float, size: int, color: Color, outline: int = 0) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_set_transform(at, 0.0, Vector2(minf(1.0, room / maxf(w, 1.0)), 1.0))
	if outline > 0:
		draw_string_outline(f, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, color)
	else:
		draw_string(f, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	draw_set_transform(Vector2.ZERO)

## The text, shrunk until every wrapped line fits the box (web: from H*0.0215 down by 6% steps). A size between whole
## pixels is the next whole font size scaled down, so the steps stay as fine as the web's.
func _text_block(f: Font, text: String, box: Rect2) -> void:
	var size := H * 0.0215
	var lines: PackedStringArray = []
	var px := 1
	var k := 1.0
	while true:
		px = ceili(size)
		k = size / px
		lines = _wrap(f, text, box.size.x / k, px)
		if lines.size() * size * 1.12 <= box.size.y or size <= H * 0.008:
			break
		size *= 0.94
	# Still too long at the smallest size: squeeze it to the box rather than spill.
	var lh := size * 1.12
	var fit := minf(1.0, box.size.y / maxf(lines.size() * lh, 1.0))
	for i in lines.size():
		draw_set_transform(Vector2(box.position.x, box.position.y + (size + i * lh) * fit), 0.0, Vector2(k, k * fit))
		draw_string(f, Vector2.ZERO, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)
	draw_set_transform(Vector2.ZERO)

static func _wrap(f: Font, text: String, width: float, px: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" "):
			var next := line + " " + word if line != "" else word
			if line != "" and f.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
				out.append(line)
				line = word
			else:
				line = next
		out.append(line)
	return out

## A rectangle outline `width` wide along `r` (the line's centre), each corner of a fine strip coloured by `color_at`
## (canvas gradients as strokes).
func _stroke(r: Rect2, width: float, color_at: Callable) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var steps := 24
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var normal := (b - a).normalized().orthogonal() * (width / 2.0)
		for i in steps:
			# Strips overlap the corner squares so the outline has no notches.
			var p0 := a.lerp(b, float(i) / steps) - (b - a).normalized() * (width / 2.0 if i == 0 else 0.0)
			var p1 := a.lerp(b, float(i + 1) / steps) + (b - a).normalized() * (width / 2.0 if i == steps - 1 else 0.0)
			var pts := PackedVector2Array([p0 - normal, p1 - normal, p1 + normal, p0 + normal])
			var cols := PackedColorArray()
			for p in pts:
				cols.append(color_at.call(p))
			draw_polygon(pts, cols)

## The faint rainbow over the text box, along its diagonal.
func _tint(box: Rect2, alpha: float) -> void:
	var cols_n := 24
	for i in cols_n:
		for j in 2:
			var p0 := box.position + box.size * Vector2(float(i) / cols_n, j / 2.0)
			var p1 := box.position + box.size * Vector2(float(i + 1) / cols_n, (j + 1) / 2.0)
			var pts := PackedVector2Array([p0, Vector2(p1.x, p0.y), p1, Vector2(p0.x, p1.y)])
			var cols := PackedColorArray()
			for p in pts:
				var c := _linear(ART_RAINBOW, box.position, box.end, p)
				c.a = alpha
				cols.append(c)
			draw_polygon(pts, cols)

## A canvas linear gradient from `from` to `to`, at point p.
static func _linear(stops: Array, from: Vector2, to: Vector2, p: Vector2) -> Color:
	var d := to - from
	return _sample(stops, clampf((p - from).dot(d) / d.length_squared(), 0.0, 1.0))

static func _sample(stops: Array, t: float) -> Color:
	var x := t * (stops.size() - 1)
	var i := mini(int(x), stops.size() - 2)
	return Color(stops[i]).lerp(Color(stops[i + 1]), x - i)

func _rect(box: Array) -> Rect2:
	return Rect2(box[0] * W, box[1] * H, (box[2] - box[0]) * W, (box[3] - box[1]) * H)

## web: italic text for a Normal monster's flavour text (slanted; the game ships no italic Spectral).
static func _italic_font() -> Font:
	if _italic == null:
		_italic = FontVariation.new()
		_italic.base_font = UIKit.font("text")
		_italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	return _italic

## web: weight 600 of the text font for ATK/DEF (the game ships Spectral Medium; emboldened).
static func _bold() -> Font:
	if _bold_text == null:
		_bold_text = FontVariation.new()
		_bold_text.base_font = UIKit.font("text")
		_bold_text.variation_embolden = 0.5
	return _bold_text
