class_name PackChrome
extends Control
## The pack theatre's frame (web .pack-theatre with its header and footer): the violet radial backdrop, the small
## letter-spaced line ("BOOSTER 1 / 4", "ALL 3 PACKS") over the heading (the pack name, "All your pulls"), and the
## footer's progress line, gold once every card is shown.

var small := ""
var heading := ""
var progress := ""
var gold := false
var _bg: GradientTexture2D

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = GradientTexture2D.new()
	_bg.gradient = Gradient.new()
	_bg.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	_bg.gradient.colors = PackedColorArray([Color("533957"), Color("171a32"), Color("060e18")])
	_bg.fill = GradientTexture2D.FILL_RADIAL
	_bg.fill_from = Vector2(0.5, 0.4)
	_bg.fill_to = Vector2(1.28, 0.4)

func _draw() -> void:
	draw_texture_rect(_bg, Rect2(Vector2.ZERO, size), false)
	draw_string(UIKit.spaced("display", 4), Vector2(60, 62), small, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("bfcbe0"))
	var f := UIKit.font("display")
	var fs := UIKit.fit_line(f, heading, 1560, 64, 30)
	draw_string(f, Vector2(60, 122), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe3a2"))
	var tf := UIKit.font("text")
	var ls := UIKit.fit_line(tf, progress, 1400, 28, 18)
	draw_string(tf, Vector2(60, 964), progress, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, Color("ffdf8a") if gold else Color("d2c6af"))
