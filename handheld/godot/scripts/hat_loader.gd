class_name HatLoader
extends Control
## The Random Pack's hat (web random-cards.js hatLoading): while a Random Pack's cards are drawn, a shaking magician's
## hat in a beam of light over turning rays, for at least `minimum` seconds; it fades out and frees itself.

var _age := 0.0
var _done := false
var _out := 0.0
var _hat: Texture2D

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 48
	_hat = Backend.texture("assets/random-hat.png")

## Shows the hat for `minimum` seconds (the cards are drawn by the campaign before the theatre opens), then fades.
func run(minimum: float) -> void:
	await get_tree().create_timer(minimum).timeout
	_done = true
	await get_tree().create_timer(0.22).timeout
	queue_free()

func _process(dt: float) -> void:
	_age += dt
	if _done:
		_out += dt
	queue_redraw()

func _draw() -> void:
	var a := clampf(minf(_age / 0.18, 1.0 - _out / 0.2), 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Color("100a2e"), 0.96 * a))
	var c := Vector2(960, 497)
	# Performance Mode drops the turning rays; Reduce Motion stills them and the hat's shake.
	var spin := 0.0 if GameSettings.reduced_motion() else _age * TAU / 6.0
	for i in (0 if GameSettings.lite() else 30):
		var ang := spin + i * TAU / 30.0
		var col := Color(1.0, 0.91, 0.66, 0.15 * a) if i % 2 == 0 else Color(0.79, 0.65, 1.0, 0.15 * a)
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(ang) * 1100.0, c + Vector2.from_angle(ang + 0.1) * 1100.0]), col)
	var pulse := 1.0 if GameSettings.still() else 0.92 + 0.14 * (0.5 + 0.5 * sin(_age * TAU / 1.8))
	for k in 6:
		PixelDraw.disc(self, c, 210.0 * pulse * (1.0 - k * 0.15), Color(1.0, 0.95, 0.8, 0.08 * a))
	if _hat:
		var w := 280.0
		var h := w * _hat.get_height() / _hat.get_width()
		var shake := 0.0 if GameSettings.reduced_motion() else sin(_age * TAU * 2.0)
		var lift := 0.0 if GameSettings.reduced_motion() else cos(_age * TAU * 2.0) * 4.0
		draw_set_transform(c + Vector2(shake * 6.0, lift), deg_to_rad(shake * 5.0), Vector2.ONE)
		PixelArt.rect(self, _hat, Rect2(-w / 2.0, -h / 2.0, w, h), Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
