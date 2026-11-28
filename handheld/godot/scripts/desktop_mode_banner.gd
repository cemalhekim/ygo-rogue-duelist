class_name DesktopModeBanner
extends CanvasLayer
## A non-blocking notice above everything when the controller sends keyboard or mouse input instead of gamepad input:
## the ROG Ally's built-in pad in Armoury Crate's Desktop mode (shown by Pad in exported Windows builds while a joypad
## is connected). It slides in from the top and leaves as soon as a real joypad button or stick arrives; a real mouse
## click or its own "Play with mouse and keyboard" button sends it away for the session.

const TEXT := "Your controller is in Desktop mode. Open Command Center → Control Mode → Gamepad, or add this game to Armoury Crate's Game Library."
const BUTTON := "Play with mouse and keyboard"
const BOX := Rect2(260, 28, 1400, 236)
const BUTTON_SIZE := Vector2(620, 72)
## A warning amber, not the focus gold.
const WARN := Color("ff8a3d")

var _view := _View.new()
var _button: GameButton
## 0 hidden (above the stage), 1 shown.
var _shown := Spring.new(0.0, 180.0, 22.0)

func _init() -> void:
	layer = 120
	_view.banner = self
	add_child(_view)
	_button = GameButton.make(BUTTON, Vector2.ZERO, BUTTON_SIZE)
	_button.font_size = 34
	_button.visible = false
	_view.add_child(_button)

func showing() -> bool:
	return _shown.target > 0.5

func set_shown(on: bool) -> void:
	_shown.target = 1.0 if on else 0.0
	_view.queue_redraw()

## The box as it sits now (sliding in from above the stage).
func box() -> Rect2:
	var rect := BOX
	rect.position.y = lerpf(-BOX.size.y - 20.0, BOX.position.y, _shown.value)
	return rect

## The dismiss button on the stage.
func button_rect() -> Rect2:
	return Rect2(_button.position, _button.size)

func _place() -> void:
	var r := box()
	_button.position = Vector2(r.get_center().x - BUTTON_SIZE.x / 2.0, r.end.y - BUTTON_SIZE.y - 22)
	_button.visible = _shown.value > 0.01
	# Lit teal while the cursor is on it: no gold frame, which stays the single selection marker on the screen below.
	_button.active = Pad.desk() and showing() and button_rect().has_point(Pointer.pos)

func _process(dt: float) -> void:
	if not _shown.settled():
		_shown.step(dt)
		_view.queue_redraw()
	_place()

class _View extends Control:
	var banner: DesktopModeBanner

	func _init() -> void:
		size = Vector2(1920, 1080)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if banner._shown.value <= 0.01:
			return
		var rect := banner.box()
		draw_style_box(UIKit.box(Color("3a1f12"), 18, WARN), rect)
		var f := UIKit.font("text")
		UIKit.draw_block(self, f, Rect2(rect.position.x + 36, rect.position.y + 16, rect.size.x - 72, 104), TEXT, 32, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
