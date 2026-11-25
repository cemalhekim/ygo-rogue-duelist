class_name Legend
extends Control
## The button guide (handheld design §1.3): one fixed bar, bottom right, whose contents change per screen but whose
## position and order do not. Entries: [["a", "Open"], ["dpad", "Browse"], ...]; an entry whose first item is a list of
## buttons ([["lb", "rb"], "Tabs"]) shows them side by side before its label.

var entries: Array = []
var _shown := Spring.new(0.0, 160.0, 18.0)

## The bar slides in when a screen first fills it; later changes only swap its contents in place.
func set_entries(list: Array) -> void:
	if entries.is_empty():
		_shown.value = 0.0
	entries = list
	_shown.target = 1.0

## The bar's left edge on the stage (a screen keeps its toasts clear of it).
func left_x() -> float:
	if entries.is_empty():
		return get_viewport_rect().size.x
	var f := UIKit.font("display")
	var total := 24.0
	for e in entries:
		total += 40.0 + 48.0 * (_buttons(e).size() - 1) + f.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 28.0
	return get_viewport_rect().size.x - total - 28.0

func _process(dt: float) -> void:
	_shown.step(dt)
	queue_redraw()

func _draw() -> void:
	if entries.is_empty():
		return
	var f := UIKit.font("display")
	var widths: Array = []
	var total := 24.0
	for e in entries:
		var w := 40.0 + 48.0 * (_buttons(e).size() - 1) + f.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 28.0
		widths.append(w)
		total += w
	var vp := get_viewport_rect().size
	var r := Rect2(vp.x - total - 28, vp.y - 72 + (1.0 - _shown.value) * 30, total, 52)
	draw_style_box(UIKit.panel(Color(0.02, 0.06, 0.09, 0.82), 26, Color(1, 1, 1, 0.06)), r)
	var x := r.position.x + 18
	for i in entries.size():
		var buttons := _buttons(entries[i])
		for k in buttons.size():
			UIKit.draw_prompt(self, buttons[k], Rect2(x + k * 48.0, r.position.y + 8, 36, 36))
		draw_string(f, Vector2(x + 48.0 * (buttons.size() - 1) + 44, r.position.y + 37), entries[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UIKit.TEXT)
		x += widths[i]

static func _buttons(e: Array) -> Array:
	return e[0] if e[0] is Array else [e[0]]
