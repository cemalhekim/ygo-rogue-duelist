class_name DesktopModeBanner
extends CanvasLayer
## A non-blocking notice above everything when the controller sends keyboard or mouse input instead of gamepad input:
## the ROG Ally's built-in pad in Armoury Crate's Desktop mode (shown by Pad in exported Windows builds). It slides in
## from the top and leaves as soon as a real joypad button or stick arrives.

const TEXT := "Your controller is in Desktop mode. Open Command Center → Control Mode → Gamepad, or add this game to Armoury Crate's Game Library."
const BOX := Rect2(260, 28, 1400, 132)
## A warning amber, not the focus gold.
const WARN := Color("ff8a3d")

var _view := _View.new()
## 0 hidden (above the stage), 1 shown.
var _shown := Spring.new(0.0, 180.0, 22.0)

func _init() -> void:
	layer = 120
	_view.banner = self
	add_child(_view)

func showing() -> bool:
	return _shown.target > 0.5

func set_shown(on: bool) -> void:
	_shown.target = 1.0 if on else 0.0
	_view.queue_redraw()

func _process(dt: float) -> void:
	if not _shown.settled():
		_shown.step(dt)
		_view.queue_redraw()

class _View extends Control:
	var banner: DesktopModeBanner

	func _init() -> void:
		size = Vector2(1920, 1080)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = banner._shown.value
		if s <= 0.01:
			return
		var rect := BOX
		rect.position.y = lerpf(-BOX.size.y - 20.0, BOX.position.y, s)
		draw_style_box(UIKit.panel(Color("3a1f12"), 18, WARN), rect)
		var f := UIKit.font("text")
		UIKit.draw_block(self, f, rect.grow_individual(-36, -18, -36, -18), TEXT, 32, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
