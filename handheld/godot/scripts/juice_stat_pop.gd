class_name JuiceStatPop
extends JuiceFx
## A stat change pop-up (web juice.js statPop, .fx-stat-pop; Settings › Effects › Stat Change Pop-ups): "▲ +500 ATK"
## (yellow) or "▼ 500 ATK" (red) springs up over the top of the monster's card, sized by the change, rises and fades in
## 1.1 s. Under Reduce Motion it only fades in and out where it appears.

var text := ""
var color := Color("ffe04a")
var size_px := 18
var at := Vector2.ZERO
var still := false
var up := true

func _init(zone_top: Vector2, delta: int, reduced: bool) -> void:
	super(1.1)
	# The ▲ / ▼ is drawn as a triangle at the text's cap height (the display font has no such glyph).
	up = delta > 0
	text = ("+" if up else "") + str(absi(delta)) + " ATK"
	color = Color("ffe04a") if delta > 0 else Color("ff5b64")
	# web: 13 + |change| / 120 px, 14 to 34; never under the stage's 18 px minimum.
	size_px = int(clampf(13.0 + absi(delta) / 120.0, 18.0, 34.0) * 1.25)
	at = zone_top
	still = reduced

func _draw() -> void:
	var t := JuiceFx.ease_out(k())
	var f := UIKit.font("display")
	var a: float
	var lift := 0.0
	var s := 1.0
	if still:
		a = JuiceFx.keys(t, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
	else:
		a = JuiceFx.keys(t, [[0.0, 0.0], [0.18, 1.0], [0.7, 1.0], [1.0, 0.0]])
		lift = JuiceFx.keys(t, [[0.0, 0.0], [0.18, 0.6], [0.7, 0.9], [1.0, 1.3]])
		s = JuiceFx.keys(t, [[0.0, 0.5], [0.18, 1.15], [0.7, 1.0], [1.0, 1.0]])
	if a <= 0.01:
		return
	var fs := maxi(8, int(size_px * s))
	var cap := fs * 0.58
	var tri := cap * 1.05
	var gap := fs * 0.25
	var w := tri + gap + f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# web translate(-50%, -50%) and then up by 60-130 % of its own height.
	var base := Vector2(at.x - w / 2.0, at.y + fs * 0.35 - lift * size_px)
	var top := base.y - cap
	var pts := PackedVector2Array([Vector2(base.x, base.y), Vector2(base.x + tri, base.y), Vector2(base.x + tri / 2.0, top)]) if up else PackedVector2Array([Vector2(base.x, top), Vector2(base.x + tri, top), Vector2(base.x + tri / 2.0, base.y)])
	var ring := pts.duplicate()
	ring.append(pts[0])
	draw_polyline(ring, Color(0, 0, 0, 0.8 * a), 4.0, true)
	draw_colored_polygon(pts, Color(color, a))
	base.x += tri + gap
	draw_string(f, base + Vector2(2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, a))
	draw_string_outline(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8 * a))
	draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(color, a))
