class_name JuiceRing
extends JuiceFx
## An expanding ring: the hit shockwave (web .fx-shockwave, 800 px, 8 px rim), a finisher's rings (.fx-finish-ring,
## 6 px, coloured by the word) and a heavy summon's dust rings (.fx-dust, 3 px). The ring and its rim scale together
## from `from` to `to` while it fades from `alpha` to 0, on the web's easing.

var center := Vector2.ZERO
var diameter := 800.0
var rim := 8.0
var color := Color(1.0, 200 / 255.0, 170 / 255.0, 0.9)
var from := 0.03
var to := 0.9
var alpha := 0.95
## cubic-bezier control points.
var curve := Vector4(0.1, 0.6, 0.3, 1.0)

func _init(at: Vector2, size_px: float, rim_px: float, tint: Color, scales: Vector2, start_alpha: float, seconds: float, wait: float = 0.0, easing: Vector4 = Vector4(0.1, 0.6, 0.3, 1.0)) -> void:
	super(seconds, wait)
	center = at
	diameter = size_px
	rim = rim_px
	color = tint
	from = scales.x
	to = scales.y
	alpha = start_alpha
	curve = easing

func _draw() -> void:
	if not started():
		return
	var e := JuiceFx.bezier(k(), curve.x, curve.y, curve.z, curve.w)
	var s := lerpf(from, to, e)
	var a := alpha * (1.0 - e)
	if a <= 0.01:
		return
	var w := maxf(rim * s, 1.0)
	PixelDraw.circle_ring(self, center, diameter * s / 2.0, maxi(1, roundi(w / PixelDraw.P)), Color(color, color.a * a))
