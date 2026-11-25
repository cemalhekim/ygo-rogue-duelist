class_name Toast
extends Control
## A short message over the screen (web toast()): a dark pill that fades in, holds and fades out.

var _text := ""
var _t := 0.0
## Messages waiting for the one on screen (web: achievement toasts after a purchase, shown one after another).
var _queue: Array = []

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40

func show_text(text: String) -> void:
	_text = text
	_t = 2.4
	queue_redraw()

## Shows `text` after the messages already showing or waiting.
func queue_text(text: String) -> void:
	if _t > 0.0:
		_queue.append(text)
	else:
		show_text(text)

func _process(dt: float) -> void:
	if _t > 0.0:
		_t -= dt
		queue_redraw()
	elif not _queue.is_empty():
		show_text(_queue.pop_front())

func _draw() -> void:
	if _t <= 0.0:
		return
	var a := clampf(_t / 0.3, 0.0, 1.0) * clampf((2.4 - _t) / 0.15, 0.0, 1.0)
	var f := UIKit.font("text")
	var fs := UIKit.fit_line(f, _text, 1200, 32, 18)
	var w := f.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(960 - w / 2.0 - 36, 560 + (1.0 - a) * 16.0, w + 72, 72)
	draw_style_box(UIKit.panel(Color(Color("0d2029"), 0.96 * a), 20, Color(Color("ffe09b"), 0.6 * a)), r)
	draw_string(f, Vector2(r.position.x + 36, r.position.y + 47), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIKit.TEXT, a))
