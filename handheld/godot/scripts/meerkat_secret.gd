class_name MeerkatSecret
extends Control
## The shopkeeper's secret opening (web meerkatSecretAnimation): a meerkat pops up from the bottom three times (left,
## right, middle), 2 s each, then the secret duel starts. A skips the rest (legend "Skip").

signal finished

const SPOTS := [0.0, 0.5, 0.25]

var _age := 0.0
var _tex: Texture2D

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 46
	_tex = Backend.texture("assets/Meerkat.png")

func legend() -> Array:
	return [["a", "Skip"]]

func skip() -> void:
	if is_processing():
		_age = SPOTS.size() * 2.0

func _process(dt: float) -> void:
	_age += dt
	if _age >= SPOTS.size() * 2.0:
		finished.emit()
		set_process(false)
		return
	queue_redraw()

func _draw() -> void:
	if _tex == null:
		return
	var i := mini(int(_age / 2.0), SPOTS.size() - 1)
	var t := fmod(_age, 2.0) / 2.0
	# ease-in-out up by 15 %, held until 85 %, down again.
	var up := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.85, 1.0, t))
	# web: 50vw x 100vh, object-fit cover, sliding up from 105 % below.
	var box := Vector2(960, 1080)
	var x: float = 1920.0 * SPOTS[i]
	draw_texture_rect_region(_tex, Rect2(x, 1080.0 * 1.05 * (1.0 - up), box.x, box.y), UIKit.cover(_tex, box))
