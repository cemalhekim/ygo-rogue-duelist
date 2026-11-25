class_name Backdrop
extends Control
## Title backdrop: the web menu's dark teal hex field, drawn once, with a slow light drift.

var _t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(dt: float) -> void:
	# Reduce Motion stills the drifting light.
	# Reduce Motion and Performance Mode (web .performance-mode .particle) still the drifting light.
	if not GameSettings.still():
		_t += dt
		queue_redraw()

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), Color("0b2230"))
	var r := 58.0
	var w := r * sqrt(3.0)
	var light := Vector2(vp.x * (0.5 + 0.25 * sin(_t * 0.15)), vp.y * 0.45)
	var row := 0
	var y := -r
	while y < vp.y + r:
		var x := -w + (w / 2.0 if row % 2 else 0.0)
		while x < vp.x + w:
			var c := Vector2(x, y)
			var k := clampf(1.0 - c.distance_to(light) / (vp.x * 0.7), 0.0, 1.0)
			var pts := PackedVector2Array()
			for i in 7:
				var a := PI / 6.0 + i * PI / 3.0
				pts.append(c + Vector2(cos(a), sin(a)) * (r - 3))
			draw_colored_polygon(pts.slice(0, 6), Color(0.09, 0.2, 0.26, 0.35 + 0.35 * k))
			draw_polyline(pts, Color(0.3, 0.5, 0.6, 0.10 + 0.12 * k), 2.0, true)
			x += w
		y += r * 1.5
		row += 1
