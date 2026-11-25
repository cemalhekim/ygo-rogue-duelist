class_name DuelWheel
extends RefCounted
## Time Wizard's coin toss as its roulette (web time-wizard-wheel.js playWheelSpin; the cue carries `wheel: true`):
## a yellow arrow spins 4-5 turns over wheel.webp in 2.6-3.3 s and stops inside the result's half of the wheel —
## towers for heads, skulls for tails; the result's icon under the wheel grows, the other fades. Presentation only:
## the engine already tossed the coin. DuelToss drives it (start, skip, result hold).

const ART := "assets/time-wizard/"
## Degrees clockwise from 12 o'clock (web WHEEL_SEGMENTS): towers fill the top and bottom quarters, skulls the rest.
const SEGMENTS := [[-45, 45, true], [45, 90, false], [90, 135, false], [135, 225, true], [225, 270, false], [270, 315, false]]
const EDGE := 7.0
## The wheel's width on the stage (web --w: min(300px, 58vmin), scaled to the 1080p stage).
const W := 340.0
## web arrowSvg (viewBox -14 -100 28 110): the shaft, its highlight and the red hub, in SVG units.
const SHAFT := [Vector2(-4.2, 9), Vector2(-4.2, -66), Vector2(-12, -66), Vector2(0, -91), Vector2(12, -66), Vector2(4.2, -66), Vector2(4.2, 9)]
const SHINE := [Vector2(-2.6, -69), Vector2(0, -86), Vector2(2.6, -69)]

var heads := true
var start := 0.0
var end := 0.0
var duration := 3.0
var angle := 0.0

func _init(result_heads: bool) -> void:
	heads = result_heads
	start = randf() * 360.0
	angle = start
	var target := landing_angle(heads)
	end = start + 360.0 * (4 + randi() % 2) + fposmod(target - start, 360.0)
	duration = 2.6 + randf() * 0.7

## web landingAngle: a spot inside the result's slices, spread evenly over their combined arc, clear of the dividers.
static func landing_angle(h: bool) -> float:
	var spans: Array = []
	var total := 0.0
	for s in SEGMENTS:
		if s[2] == h:
			spans.append([float(s[0]) + EDGE, float(s[1]) - EDGE])
			total += float(s[1]) - float(s[0]) - 2.0 * EDGE
	var at := randf() * total
	for sp in spans:
		if at <= sp[1] - sp[0]:
			return fposmod(sp[0] + at, 360.0)
		at -= sp[1] - sp[0]
	return fposmod(spans[0][0], 360.0)

## The spin at `t` seconds (web easing cubic-bezier(.15,.55,.18,1): fast start, long settle).
func step(t: float) -> void:
	var k := clampf(t / duration, 0.0, 1.0)
	angle = lerpf(start, end, 1.0 - pow(1.0 - k, 3.6))

func land() -> void:
	angle = end

## The panel's size for the wheel and its legend.
static func panel_size() -> Vector2:
	return Vector2(W + 80.0, W * 618.0 / 600.0 + 200.0)

## Draws the wheel at `top` (centre x), the arrow at `angle`, and the legend; `landed` marks the result.
func draw(ci: CanvasItem, center_x: float, top: float, landed: bool) -> void:
	var tex := Backend.texture(ART + "wheel.webp")
	var h := W * 618.0 / 600.0
	var box := Rect2(center_x - W / 2.0, top, W, h)
	if tex:
		PixelArt.rect(ci, tex, box)
	# web .tw-arrow: pinned at 49.8 % / 47.8 % of the wheel, rotated clockwise from 12 o'clock.
	var pivot := box.position + Vector2(W * 0.498, h * 0.478)
	var s := W * 0.1148 / 28.0
	# The arrow as block polygons (PixelDraw): shadow one block down, the shaft, a 1-block outline, the shine.
	var xf := Transform2D(deg_to_rad(angle), Vector2(s, s), 0.0, pivot)
	var shaft: PackedVector2Array = xf * PackedVector2Array(SHAFT)
	PixelDraw.polygon(ci, Transform2D(0.0, Vector2(0, UIKit.PX)) * shaft, Color(0, 0, 0, 0.35))
	PixelDraw.polygon(ci, shaft, Color("e6eef2"))
	PixelDraw.polyline(ci, shaft + PackedVector2Array([shaft[0]]), Color("3a4650"))
	PixelDraw.polygon(ci, xf * PackedVector2Array(SHINE), Color("ffffff", 0.7))
	# The hub as a stepped pixel disc with a 1-block ring and a highlight block (unrotated, on the PX grid).
	var hub := pivot.snapped(Vector2(UIKit.PX, UIKit.PX))
	PixelDraw.disc(ci, hub, 7.4 * s, Color("c63a20"))
	PixelDraw.circle_ring(ci, hub, 7.4 * s, 1, Color("5e1408"))
	ci.draw_rect(Rect2(hub - Vector2(2, 2) * s - Vector2(UIKit.PX, UIKit.PX), Vector2(2, 2) * UIKit.PX), Color("f19a7a", 0.8))
	# web .tw-legend: tower HEADS, skull TAILS; once landed the result grows, the other fades.
	var f := UIKit.font("display")
	var y := box.end.y + 14.0
	for i in 2:
		var is_heads := i == 0
		var icon := Backend.texture(ART + ("tower.webp" if is_heads else "skull.webp"))
		var won := landed and is_heads == heads
		var k := 1.25 if won else 1.0
		var a := 0.35 if landed and not won else 1.0
		var cx := center_x + (-70.0 if is_heads else 70.0)
		var size := 56.0 * k
		if icon:
			PixelArt.rect(ci, icon, UIKit.contain(icon, Rect2(cx - size / 2.0, y + (56.0 - size) / 2.0, size, size)), Color(1, 1, 1, a))
		var label := "HEADS" if is_heads else "TAILS"
		var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		ci.draw_string(f, Vector2(cx - lw / 2.0, y + 56.0 + 34.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(UIKit.NAME, a))
