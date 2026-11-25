class_name RewardShine
extends Control
## The Ultra Rare celebration over the reward screen (web reward-slots.js screenShine, .reward-ultra-screen): four
## coloured light beams rise from the bottom and sway, a glow and confetti fall, for 3.5 s; it never takes input.

const BEAMS := [[Color(1.0, 0.83, 0.33), -29.0, -15.0], [Color(1.0, 0.41, 0.75), -9.0, -20.0], [Color(0.45, 0.85, 1.0), 9.0, 20.0], [Color(0.6, 1.0, 0.6), 29.0, 15.0]]
const LIFE := 3.5

var _age := 0.0
var _bits: Array = []

func _init() -> void:
	size = Vector2(1920, 1080)
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	for i in 70:
		_bits.append({"x": randf() * 1920.0, "y": -randf() * 600.0, "v": randf_range(260, 480), "c": Color.from_hsv(randf(), 0.6, 1.0), "r": randf() * TAU})

func _process(dt: float) -> void:
	_age += dt
	if _age >= LIFE:
		queue_free()
		return
	# Reduce Motion: the beams stand still and the confetti does not fall (only the glow shows).
	if not GameSettings.reduced_motion():
		for b in _bits:
			b.y += b.v * dt
			b.r += dt * 4.0
	queue_redraw()

func _draw() -> void:
	# Drawn in stage coordinates: its parent is the full-screen reward window.
	var origin := Vector2.ZERO
	draw_set_transform(origin, 0.0, Vector2.ONE)
	var a := clampf(minf(_age / 0.3, (LIFE - _age) / 0.6), 0.0, 1.0)
	var base := Vector2(960, 1120)
	for b in BEAMS:
		var t := 0.0 if GameSettings.reduced_motion() else sin(_age * 2.3)
		var ang := deg_to_rad(lerpf(b[1], b[2], 0.5 + 0.5 * t))
		var tip := base + Vector2.from_angle(-PI / 2.0 + ang) * 1300.0
		var side := Vector2.from_angle(ang) * 300.0
		var c: Color = b[0]
		draw_polygon(PackedVector2Array([base + Vector2(-12, 0), base + Vector2(12, 0), tip + side, tip - side]), PackedColorArray([Color(c, 0.5 * a), Color(c, 0.5 * a), Color(c, 0.0), Color(c, 0.0)]))
	PixelDraw.disc(self, Vector2(960, 540), 380.0, Color(1.0, 0.95, 0.75, 0.12 * a))
	for b in (_bits if not GameSettings.reduced_motion() else []):
		draw_set_transform(origin + Vector2(b.x, b.y), b.r, Vector2.ONE)
		draw_rect(Rect2(-6, -3, 12, 6), Color(b.c, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
