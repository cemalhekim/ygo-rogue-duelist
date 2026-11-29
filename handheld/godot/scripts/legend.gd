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
## X entries that inspect the focused item: in desk mode they also show the inspect key (Pad: with the keyboard in use
## that key inspects the focused item as X does).
const INSPECT_LABELS := ["Inspect", "Info", "View Deck"]

var entries: Array = []
var _shown := Spring.new(0.0, 160.0, 18.0)
## Layout cache (A10): the entries shown in the current mode, their desk tokens and widths, built once per change of
## the entries, the input mode, the keymap (Hotkeys.version) or the desk device in use (Pointer.active), never per frame.
var _list: Array = []
var _tokens: Array = []
var _widths: Array = []
var _total := 24.0
var _built_mode := ""
var _built_keys := -1
var _built_active := false

## The bar slides in when a screen first fills it; later changes only swap its contents in place.
func set_entries(list: Array) -> void:
	if entries.is_empty():
		_shown.value = 0.0
	entries = list
	_shown.target = 1.0
	_build()

## The bar's left edge on the stage (a screen keeps its toasts clear of it).
func left_x() -> float:
	_fresh()
	if _list.is_empty():
		return get_viewport_rect().size.x
	return get_viewport_rect().size.x - _total - 28.0

func _process(dt: float) -> void:
	_shown.step(dt)
	_fresh()
	queue_redraw()

## Rebuilds the cache when the mode or the keymap changed since it was built.
func _fresh() -> void:
	if _built_mode != Pad.mode or _built_keys != Hotkeys.version or _built_active != Pointer.active:
		_build()

func _build() -> void:
	_built_mode = Pad.mode
	_built_keys = Hotkeys.version
	_built_active = Pointer.active
	_list = []
	_tokens = []
	_widths = []
	_total = 24.0
	var desk := Pad.desk()
	var f := UIKit.font("display")
	for e in entries:
		var tokens: Array = desk_tokens(e) if desk else []
		if (desk and tokens.is_empty()) or (not desk and str(e[0]) == ""):
			continue
		var text := f.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var w := 0.0
		if desk:
			w = _tokens_w(tokens) + 8.0 + text + 24.0
		else:
			w = 40.0 + 48.0 * (_buttons(e).size() - 1) + text + 28.0
		_list.append(e)
		_tokens.append(tokens)
		_widths.append(w)
		_total += w

static func _tokens_w(tokens: Array) -> float:
	var w := 0.0
	for t in tokens:
		w += DeskGlyphs.width(t, 36)
	return w + GAP * (tokens.size() - 1)

func _draw() -> void:
	if _list.is_empty():
		return
	var f := UIKit.font("display")
	var vp := get_viewport_rect().size
	var r := Rect2(vp.x - _total - 28, vp.y - 72 + (1.0 - _shown.value) * 30, _total, 52)
	draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.82), 26, Color(1, 1, 1, 0.06)), r)
	var x := r.position.x + 18
	var desk := Pad.desk()
	for i in _list.size():
		var e: Array = _list[i]
		if desk:
			var gx := x
			for t in _tokens[i]:
				DeskGlyphs.draw(self, t, Rect2(gx, r.position.y + 8, 36, 36))
				gx += DeskGlyphs.width(t, 36) + GAP
			draw_string(f, Vector2(x + _tokens_w(_tokens[i]) + 8, r.position.y + 37), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		else:
			var buttons := _buttons(e)
			for k in buttons.size():
				UIKit.draw_prompt(self, buttons[k], Rect2(x + k * 48.0, r.position.y + 8, 36, 36))
			draw_string(f, Vector2(x + 48.0 * (buttons.size() - 1) + 44, r.position.y + 37), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		x += _widths[i]

## Desk mode: where the shown entry whose (first) pad button is `button` lies on the stage, an empty rect when it is
## not shown. A layer may offer it as a click target (a prompt's Confirm that has no button of its own on the board).
func entry_rect(button: String) -> Rect2:
	if not Pad.desk():
		return Rect2()
	_fresh()
	var vp := get_viewport_rect().size
	var x := vp.x - _total - 28 + 18
	for i in _list.size():
		if str(_buttons(_list[i])[0]) == button:
			return Rect2(x - 10, vp.y - 72, _widths[i], 52)
		x += _widths[i]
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
	var inspects := (str(e[0]) == "x" and str(e[1]) in INSPECT_LABELS) or (str(e[0]) == "" and str(e[1]) == "Inspect")
	if inspects and not "hk:inspect" in tokens:
		tokens = tokens + ["hk:inspect"]
	# With the keyboard in use (Pointer not active) A shows Enter and an inspect shows only its key.
	if not Pointer.active:
		if str(e[0]) == "a":
			tokens = tokens.map(func(t): return "key:Enter" if t == "mouse:left" else t)
		if inspects:
			tokens = tokens.filter(func(t): return not t in ["mouse:right", "mouse:left"])
	return tokens.filter(func(t): return DeskGlyphs.shows(t))
