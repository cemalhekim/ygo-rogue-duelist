class_name JuiceFx
extends Node2D
## One passing duel effect (web juice.js temp() + play(): an element that animates once and removes itself). It ages on
## its own clock, waits `delay` before it shows, redraws while it lives and frees itself `life` seconds after it showed,
## so nothing it made outlives it (no tween, no timer). Every effect node of DuelJuice extends this.

var age := 0.0
var life := 1.0
var delay := 0.0

func _init(seconds: float = 1.0, wait: float = 0.0) -> void:
	life = maxf(seconds, 0.01)
	delay = wait
	z_as_relative = true

## 0 before the effect starts, then 0..1 through its life.
func k() -> float:
	return clampf((age - delay) / life, 0.0, 1.0)

func started() -> bool:
	return age >= delay

func _process(dt: float) -> void:
	age += dt
	if age >= delay + life:
		queue_free()
		return
	queue_redraw()

## CSS ease-out (cubic-bezier(0, 0, .58, 1)), close enough for an effect's curve.
static func ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.2)

## A CSS cubic-bezier(x1, y1, x2, y2) timing function at progress t (solved for x by bisection).
static func bezier(t: float, x1: float, y1: float, x2: float, y2: float) -> float:
	t = clampf(t, 0.0, 1.0)
	var lo := 0.0
	var hi := 1.0
	var u := t
	for i in 18:
		u = (lo + hi) / 2.0
		var x := 3.0 * x1 * u * (1.0 - u) * (1.0 - u) + 3.0 * x2 * u * u * (1.0 - u) + u * u * u
		if x < t:
			lo = u
		else:
			hi = u
	return 3.0 * y1 * u * (1.0 - u) * (1.0 - u) + 3.0 * y2 * u * u * (1.0 - u) + u * u * u

## Web keyframes: `frames` is [[offset, value], …] with offsets 0..1 (value: float, Vector2 or Color); the value at t,
## linear between the frames around it.
static func keys(t: float, frames: Array) -> Variant:
	if t <= frames[0][0]:
		return frames[0][1]
	for i in range(1, frames.size()):
		if t <= frames[i][0]:
			var a: Array = frames[i - 1]
			var b: Array = frames[i]
			var span: float = b[0] - a[0]
			return lerp(a[1], b[1], (t - a[0]) / span if span > 0.0 else 1.0)
	return frames[-1][1]

## A linear-gradient band over `rect` (web linear-gradient(to top / to bottom, …)): `stops` [[0..1, Color], …] run from
## the bottom edge up when `up`, else from the top edge down; `alpha` scales every stop.
static func band(ci: CanvasItem, rect: Rect2, stops: Array, up: bool, alpha: float) -> void:
	for i in range(1, stops.size()):
		var a: Array = stops[i - 1]
		var b: Array = stops[i]
		var y0: float = rect.end.y - rect.size.y * a[0] if up else rect.position.y + rect.size.y * a[0]
		var y1: float = rect.end.y - rect.size.y * b[0] if up else rect.position.y + rect.size.y * b[0]
		var ca: Color = a[1]
		var cb: Color = b[1]
		ca.a *= alpha
		cb.a *= alpha
		ci.draw_polygon(PackedVector2Array([Vector2(rect.position.x, y0), Vector2(rect.end.x, y0), Vector2(rect.end.x, y1), Vector2(rect.position.x, y1)]), PackedColorArray([ca, ca, cb, cb]))

## A radial glow texture (web radial-gradient(closest-side, inner, mid at `at`, transparent)) as a few flat rings
## (Task 8F: glows are flat steps, not smooth gradients): five constant bands sampled from that gradient.
## Returned as a CanvasTexture with nearest filtering: drawn scaled, its five rings stay flat-edged (no linear blur).
static func glow(inner: Color, mid: Color, at: float = 0.6) -> Texture2D:
	var smooth := Gradient.new()
	smooth.set_color(0, inner)
	smooth.set_color(1, Color(mid, 0.0))
	smooth.add_point(at, mid)
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray([smooth.sample(0.1), smooth.sample(0.3), smooth.sample(0.5), smooth.sample(0.7), smooth.sample(0.9)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var flat := CanvasTexture.new()
	flat.diffuse_texture = tex
	flat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return flat
