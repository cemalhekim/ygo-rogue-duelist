class_name Toast
extends Control
## A short message over the screen (web toast()): a dark pill that fades in, holds and fades out.

var _text := ""
var _t := 0.0
## Messages waiting for the one on screen (web: achievement toasts after a purchase, shown one after another).
var _queue: Array = []
## Where the pill sits (its centre) and how wide its text may run; a screen moves it to a free band so it never
## covers what the player is reading.
var center := Vector2(960, 596)
var max_width := 1200.0
## A legend bar on the same band: the pill keeps a clear gap to its left edge.
var avoid: Legend

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40

func show_text(text: String) -> void:
	_text = text
	_t = 2.4
	queue_redraw()

## The message showing (if any) and every waiting one, in order; the toast is empty afterwards.
func take_all() -> Array:
	var out: Array = ([_text] if _t > 0.3 else []) + _queue
	_t = 0.0
	_queue = []
	queue_redraw()
	return out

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
	var room := max_width
	var cx := center.x
	if avoid:
		var right := avoid.left_x() - 40.0
		room = minf(room, right - 48.0)
		cx = minf(cx, right - room / 2.0)
	var fs := UIKit.fit_line(f, _text, room - 72.0, 32, 18)
	var w := minf(f.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, room - 72.0)
	var r := Rect2(cx - w / 2.0 - 36, center.y - 36 + (1.0 - a) * 16.0, w + 72, 72)
	if avoid:
		r.position.x = clampf(r.position.x, 48.0, avoid.left_x() - 40.0 - r.size.x)
	draw_style_box(UIKit.panel(Color(Color("0d2029"), 0.96 * a), 20, Color(Color("8fd3f0"), 0.6 * a)), r)
	draw_string(f, Vector2(r.position.x + 36, r.position.y + 47), _text, HORIZONTAL_ALIGNMENT_LEFT, w, fs, Color(UIKit.TEXT, a))
