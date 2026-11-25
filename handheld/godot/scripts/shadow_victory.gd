class_name ShadowVictory
extends Control
## The first Challenge Level 6 win's celebration over the run's end (web shadow-victory.js showShadowVictory): beams,
## glow, the banner "You Have Conquered the Shadow Realm" and the seal "★ LEVEL 6 COMPLETE ★" for 7 s (3.5 s with
## Reduce Motion), with the reward reels' ultra sound. A skips it (handheld design §1.6: cut-ins can be skipped).

signal finished

var _t := 0.0
var _life := 7.0
var _done := false

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 70
	_life = 3.5 if GameSettings.reduced_motion() else 7.0
	Sfx.play("rare-shimmer")
	Sfx.play("specialsummon")
	Pad.rumble(0.6, 0.5, 0.3)

func skip() -> void:
	_t = maxf(_t, _life - 0.35)

func _process(dt: float) -> void:
	_t += dt
	if _t >= _life and not _done:
		_done = true
		finished.emit()
		queue_free()
	queue_redraw()

func _draw() -> void:
	var a := clampf(_t / 0.4, 0.0, 1.0) * clampf((_life - _t) / 0.35, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.0, 0.06, 0.82 * a))
	var c := Vector2(960, 500)
	if not GameSettings.still():
		# Four slow beams turning behind the banner (web .ultra-beam).
		for i in 4:
			var ang := _t * 0.35 + i * PI / 2.0
			var tip := c + Vector2(cos(ang), sin(ang)) * 1400.0
			var side := Vector2(-sin(ang), cos(ang)) * 160.0
			draw_colored_polygon(PackedVector2Array([c, tip + side, tip - side]), Color(0.62, 0.36, 0.95, 0.16 * a))
	PixelDraw.disc(self, c, 360, Color(0.55, 0.25, 0.85, 0.22 * a))
	var f := UIKit.font("display")
	var pulse := 1.0 + (0.02 * sin(_t * 3.0) if not GameSettings.reduced_motion() else 0.0)
	UIKit.draw_outlined(self, f, "You Have Conquered the Shadow Realm", 960, 500, 1600, int(96 * pulse), Color(0.93, 0.86, 1.0, a), 40)
	UIKit.draw_outlined(self, UIKit.spaced("display", 4), "★ LEVEL 6 COMPLETE ★", 960, 610, 1200, 48, Color(0.8, 0.66, 1.0, a), 24)
