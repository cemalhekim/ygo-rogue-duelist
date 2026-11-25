class_name JuiceParticles
extends Control
## Floating Particles (web .duel-particles, Settings › Effects › Floating Particles): quiet warm motes drift up behind
## the duel. The web lays out 14 and shows every other one (7), each on its own 10-15 s loop from a fixed spot, moving
## 26 px right and 100 px up while it fades in and out; they step every 50 ms on a shared clock. Off under Reduce
## Motion and Performance Mode (mobile.css). Drawn under the mat.

const FIELD := Rect2(460, 0, 1460, 1080)
## web @keyframes duel-mote: [offset, translate, opacity].
const PATH := [[0.0, Vector2(-8, 35), 0.0], [0.1, Vector2(-5.4, 25), 0.225], [0.2, Vector2(-2.8, 15), 0.45], [0.7, Vector2(10.2, -35), 0.45], [0.8, Vector2(12.8, -45), 0.3], [0.9, Vector2(15.4, -55), 0.15], [1.0, Vector2(18, -65), 0.0]]

var _t := 0.0
var _tick := -1
var _shown := false

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

static func active() -> bool:
	return GameSettings.effect_on("particles") and not GameSettings.still()

func _process(dt: float) -> void:
	_t += dt
	var on := active()
	# One redraw per 50 ms step (the web's ambient clock), none while off.
	var tick := int(_t / 0.05)
	if (on and tick != _tick) or on != _shown:
		_tick = tick
		_shown = on
		queue_redraw()

func _draw() -> void:
	if not _shown:
		return
	var t := _tick * 0.05
	for i in range(0, 14, 2):
		var duration := 10.0 + i % 6
		var phase := fmod(t + i * 1.7, duration) / duration
		var at := Vector2(FIELD.position.x + FIELD.size.x * ((i * 37 + 7) % 100) / 100.0, FIELD.size.y * ((i * 19 + 3) % 100) / 100.0)
		var move := Vector2.ZERO
		var a := 0.0
		for j in range(1, PATH.size()):
			if phase <= PATH[j][0]:
				var f: float = (phase - PATH[j - 1][0]) / (PATH[j][0] - PATH[j - 1][0])
				move = (PATH[j - 1][1] as Vector2).lerp(PATH[j][1], f)
				a = lerpf(PATH[j - 1][2], PATH[j][2], f)
				break
		PixelDraw.disc(self, at + move, 6.0, Color(1.0, 212 / 255.0, 119 / 255.0, 0.25 * a))
		PixelDraw.disc(self, at + move, 2.5, Color(1.0, 228 / 255.0, 163 / 255.0, a))
