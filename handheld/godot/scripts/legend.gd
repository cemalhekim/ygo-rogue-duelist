class_name Legend
extends Control
## The button guide (handheld design §1.3): one fixed bar, bottom right, whose contents change per screen but whose
## position and order do not. Entries: [["a", "Open"], ["dpad", "Browse"], ...]; an entry whose first item is a list of
## buttons ([["lb", "rb"], "Tabs"]) shows them side by side before its label.
##
## Desk mode (keyboard and mouse plan): the bar follows Pad's input mode. Each entry then shows its desk prompts
## (DeskGlyphs tokens) instead of the pad glyphs, same order, same labels: the entry's optional third item names them
## (a token or a list: [["lb", "rb"], "Tabs", ["hk:tab.prev", "hk:tab.next"]], ["lt", "Page", "mouse:wheel"]); without
## it every button takes DeskGlyphs.DEFAULTS (a = left click, b = the Back key, dpad = the arrow keys). An entry with no
## desk equivalent ("" or [] as third item, a button without a default, an action without a key) is not shown.
## A desk-only entry names no pad button ("" as first item: ["", "Browse", ["keys:arrows", "mouse:wheel"]]) and is not
## shown in pad mode.

const GAP := 12.0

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
	var list := _visible()
	if list.is_empty():
		return get_viewport_rect().size.x
	var total := 24.0
	for e in list:
		total += _width(e)
	return get_viewport_rect().size.x - total - 28.0

func _process(dt: float) -> void:
	_shown.step(dt)
	queue_redraw()

## The entries drawn in the current mode: in desk mode, those with a desk prompt.
func _visible() -> Array:
	if not Pad.desk():
		return entries.filter(func(e): return str(e[0]) != "")
	return entries.filter(func(e): return not desk_tokens(e).is_empty())

func _width(e: Array) -> float:
	var f := UIKit.font("display")
	var text := f.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	if not Pad.desk():
		return 40.0 + 48.0 * (_buttons(e).size() - 1) + text + 28.0
	return _desk_w(e) + 8.0 + text + 24.0

func _desk_w(e: Array) -> float:
	var w := 0.0
	var tokens := desk_tokens(e)
	for t in tokens:
		w += DeskGlyphs.width(t, 36)
	return w + GAP * (tokens.size() - 1)

func _draw() -> void:
	var list := _visible()
	if list.is_empty():
		return
	var f := UIKit.font("display")
	var widths: Array = []
	var total := 24.0
	for e in list:
		var w := _width(e)
		widths.append(w)
		total += w
	var vp := get_viewport_rect().size
	var r := Rect2(vp.x - total - 28, vp.y - 72 + (1.0 - _shown.value) * 30, total, 52)
	draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.82), 26, Color(1, 1, 1, 0.06)), r)
	var x := r.position.x + 18
	for i in list.size():
		if Pad.desk():
			var gx := x
			for t in desk_tokens(list[i]):
				DeskGlyphs.draw(self, t, Rect2(gx, r.position.y + 8, 36, 36))
				gx += DeskGlyphs.width(t, 36) + GAP
			draw_string(f, Vector2(x + _desk_w(list[i]) + 8, r.position.y + 37), list[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		else:
			var buttons := _buttons(list[i])
			for k in buttons.size():
				UIKit.draw_prompt(self, buttons[k], Rect2(x + k * 48.0, r.position.y + 8, 36, 36))
			draw_string(f, Vector2(x + 48.0 * (buttons.size() - 1) + 44, r.position.y + 37), list[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		x += widths[i]

## Desk mode: where the shown entry whose (first) pad button is `button` lies on the stage, an empty rect when it is
## not shown. A layer may offer it as a click target (a prompt's Confirm that has no button of its own on the board).
func entry_rect(button: String) -> Rect2:
	if not Pad.desk():
		return Rect2()
	var list := _visible()
	var total := 24.0
	for e in list:
		total += _width(e)
	var vp := get_viewport_rect().size
	var x := vp.x - total - 28 + 18
	for e in list:
		var w := _width(e)
		if str(_buttons(e)[0]) == button:
			return Rect2(x - 10, vp.y - 72, w, 52)
		x += w
	return Rect2()

static func _buttons(e: Array) -> Array:
	return e[0] if e[0] is Array else [e[0]]

## The entry's desk prompts (DeskGlyphs tokens), [] when it has none.
static func desk_tokens(e: Array) -> Array:
	var tokens: Array = []
	if e.size() > 2:
		tokens = e[2] if e[2] is Array else ([e[2]] if str(e[2]) != "" else [])
	else:
		for b in _buttons(e):
			if not DeskGlyphs.DEFAULTS.has(b):
				return []
			tokens.append(DeskGlyphs.DEFAULTS[b])
	return tokens.filter(func(t): return DeskGlyphs.shows(t))
