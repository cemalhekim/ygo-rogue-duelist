class_name EngineStoppedNotice
extends CanvasLayer
## Shown by Backend when the game engine (handheld/host/host.mjs and its campaign process) stopped or never started:
## a persistent notice above every screen that takes the controller. A restarts the game (a fresh game process, which
## starts a new engine and opens the title), B quits. Nothing else reacts while it shows.
## Desk mode: the notice also holds two buttons, Restart and Quit, for the mouse (Pointer targets; a right click does
## nothing); Enter and the Back key still answer. Pad mode shows no buttons (unchanged).

## Worded for the input mode (Wording): desk mode names Enter and the Back key beside the two buttons.
const TEXT := "The game engine stopped. {press a=key:Enter} to restart the game."
const BOX := Rect2(460, 330, 1000, 300)
## Desk mode: the box grows downward for the buttons.
const DESK_BOX := Rect2(460, 290, 1000, 420)
const BUTTON_SIZE := Vector2(340, 80)

signal chosen(button: String)

var detail := ""
var _view := _View.new()
var _legend := Legend.new()
var _shown := Spring.new(0.0, 200.0, 22.0)
var _t := 0.0
## Desk mode: [Restart, Quit] (ids "a" / "b": the pad button each one stands for).
var _buttons: Array[GameButton] = []

func _init() -> void:
	layer = 125
	_view.notice = self
	add_child(_view)
	for i in 2:
		var b := GameButton.make(["Restart", "Quit"][i], Vector2.ZERO, BUTTON_SIZE)
		b.font_size = 40
		b.visible = false
		_buttons.append(b)
		_view.add_child(b)
	_legend.size = Vector2(1920, 1080)
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_legend)

func _ready() -> void:
	_shown.target = 1.0
	# Desk mode: a click on Restart or Enter restarts, a click on Quit or the Back key quits.
	_legend.set_entries([["a", "Restart", ["mouse:left", "key:Enter"]], ["b", "Quit"]])

func pad_button(name: String) -> void:
	if name == "a" or name == "b":
		Sfx.play("press" if name == "a" else "back")
		Pad.rumble(0.4, 0.6, 0.12)
		chosen.emit(name)

## The box as it sits now (it slides up into place).
func box() -> Rect2:
	var rect := DESK_BOX if Pad.desk() else BOX
	rect.position.y += (1.0 - _shown.value) * 60.0
	return rect

## Desk mode (Pointer contract): the two buttons, click-only (the hover look, no focus frame).
func pointer_targets() -> Array:
	if not Pad.desk():
		return []
	return [{"id": "a", "rect": _buttons[0].stage_rect(), "hot": true}, {"id": "b", "rect": _buttons[1].stage_rect(), "hot": true}]

func pointer_focus(_id: Variant) -> void:
	pass

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_LEFT:
		pad_button(str(id))
	# Every other button on a button does nothing.
	return true

## A right click (on empty space) never quits: only the Quit button or the Back key do.
func pointer_right_back() -> bool:
	return false

func _process(dt: float) -> void:
	_t += dt
	_shown.step(dt)
	var r := box()
	var x0 := r.get_center().x - BUTTON_SIZE.x - 20.0
	for i in _buttons.size():
		_buttons[i].visible = Pad.desk()
		_buttons[i].position = Vector2(x0 + i * (BUTTON_SIZE.x + 40.0), r.end.y - BUTTON_SIZE.y - 36.0)
	_view.queue_redraw()

class _View extends Control:
	var notice: EngineStoppedNotice

	func _init() -> void:
		size = Vector2(1920, 1080)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = notice._shown.value
		draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.INK, 0.94 * clampf(s, 0.0, 1.0)))
		var rect := notice.box()
		draw_style_box(UIKit.box(UIKit.PANEL_HI, 20, Color("ff6b5a")), rect)
		var f := UIKit.font("display")
		var body := UIKit.font("text")
		UIKit.draw_block(self, f, Rect2(rect.position + Vector2(40, 34), Vector2(rect.size.x - 80, 120)), Wording.fill(TEXT), 46, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 24)
		var sub := Wording.fill("{name b} quits.") + ("  (" + notice.detail + ")" if notice.detail != "" else "")
		UIKit.draw_block(self, body, Rect2(rect.position + Vector2(40, 170), Vector2(rect.size.x - 80, 96)), sub, 28, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
