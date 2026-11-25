class_name RelicFusion
extends Control
## A relic fusion's reveal (web relic-fusion-fx.js playRelicFusion): the pieces drift in from a ring, spin together and
## collide in a flash, then the fused relic shows with "RELIC FUSION", its name and text. A skips ahead; a second A
## (or "Continue") closes it.

signal finished

var pieces: Array = []
var result := ""
var _age := 0.0
var _revealed := false
var _closing := 0.0
var _tex := {}
var _end := 1.3

func _init(piece_keys: Array, relic: String) -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 45
	result = relic
	for p in piece_keys:
		if Game.content.get("artifacts", {}).has(str(p)):
			pieces.append(str(p))
	for k in pieces + [result]:
		_tex[k] = Backend.texture(DuelLook.relic_art(k))
	_end = 1.1 + pieces.size() * 0.07
	Sfx.play("rare-shimmer")

func legend() -> Array:
	return [["a", "Continue" if _revealed else "Skip"]]

func skip() -> void:
	if not _revealed:
		_reveal()
	elif _closing == 0.0:
		_closing = 0.001
		Sfx.play("press")

func _reveal() -> void:
	_revealed = true
	Sfx.play("assets/sfx/perfect-chime.wav", -6.0)
	Pad.rumble(0.6, 0.5, 0.25)
	var host = get_parent()
	if host and host.has_method("_update_legend"):
		host._update_legend()

func _process(dt: float) -> void:
	_age += dt
	if not _revealed and _age >= _end + 0.18:
		_reveal()
	if _closing > 0.0:
		_closing += dt
		if _closing >= 0.18:
			finished.emit()
			queue_free()
			return
	queue_redraw()

func _draw() -> void:
	var fade := 1.0 - clampf(_closing / 0.18, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.01, 0.06, 0.9 * fade))
	var c := Vector2(960, 470)
	if not _revealed:
		var radius := 324.0
		for i in pieces.size():
			var t := clampf((_age - i * 0.07) / 1.1, 0.0, 1.0)
			var e := t * t * (3.0 - 2.0 * t)
			var ang := deg_to_rad(360.0 / pieces.size() * i - 90.0) + e * TAU
			var dist := radius * (1.0 - e * (0.65 if t < 0.75 else 1.0))
			var s := lerpf(150.0, 60.0, e)
			var tex: Texture2D = _tex.get(pieces[i])
			var p := c + Vector2.from_angle(ang) * dist
			if tex:
				draw_texture_rect_region(tex, Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), UIKit.cover(tex, Vector2(s, s)), Color(1, 1, 1, clampf(t * 4.0, 0.0, 1.0)))
		var ft := clampf((_age - (_end - 0.12)) / 0.52, 0.0, 1.0)
		if ft > 0.0:
			draw_circle(c, 80.0 + ft * 300.0, Color(1, 1, 0.9, (1.0 - ft) * 0.9))
		return
	var d := UIKit.font("display")
	UIKit.draw_outlined(self, d, "RELIC FUSION", 960, 170, 900, 44, Color("d9a6ff"), 24)
	var tex: Texture2D = _tex.get(result)
	if tex:
		draw_texture_rect_region(tex, Rect2(c.x - 150, 200, 300, 300), UIKit.cover(tex, Vector2(300, 300)), Color(1, 1, 1, fade))
	# An opaque band under the name and text: the shop behind never shows through the words.
	draw_rect(Rect2(0, 520, 1920, 340), Color(Color("0b0718"), 0.97 * fade))
	UIKit.draw_outlined(self, d, DuelLook.relic_name(result), 960, 580, 1400, 64, Color(Color("ffe08a"), fade), 28)
	UIKit.draw_block(self, UIKit.font("text"), Rect2(360, 610, 1200, 240), DuelLook.relic_text(result), 32, Color(UIKit.TEXT, fade), HORIZONTAL_ALIGNMENT_CENTER, true, 18)
