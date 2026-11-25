class_name PackBurst
extends Control
## Bursts of light dots over the pack theatre (web pack-opening.js burst()): 42 white-gold dots when a pack opens, 28
## gold ones when an Ultra Rare turns. Each dot flies out on a golden-angle spiral and slows to a stop as it fades.

const LIFE := 1.4

var _bursts: Array = []

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20

func burst(at: Vector2, rare: bool = false) -> void:
	# Decorative only: none in Performance Mode or with Reduce Motion.
	if GameSettings.still():
		return
	_bursts.append({"at": at, "t": 0.0, "rare": rare})

func clear() -> void:
	_bursts.clear()

func _process(dt: float) -> void:
	for b in _bursts:
		b.t += dt
	_bursts = _bursts.filter(func(b): return b.t < LIFE)
	queue_redraw()

func _draw() -> void:
	for b in _bursts:
		var count := 28 if b.rare else 42
		for i in count:
			var t: float = b.t - (i % 5) * 0.025
			if t <= 0.0:
				continue
			var angle := i * 2.39996
			var distance := (70.0 + (i % 7) * 22.0) * (2.2 if b.rare else 1.6)
			# Decelerating flight (critically damped approach to the end point).
			var p := 1.0 - (1.0 + 7.0 * t) * exp(-7.0 * t)
			var pos: Vector2 = b.at + Vector2.from_angle(angle) * distance * p
			var a := clampf(1.0 - t / (LIFE - 0.2), 0.0, 1.0)
			var col := UIKit.TIER.rare if b.rare else Color("e8f4ff")
			PixelDraw.disc(self, pos, 9.0 * a, Color(col, 0.25 * a))
			PixelDraw.disc(self, pos, 4.0 + 2.0 * a, Color(col, a))
