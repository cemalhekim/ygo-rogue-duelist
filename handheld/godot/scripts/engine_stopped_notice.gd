class_name EngineStoppedNotice
extends CanvasLayer
## Shown by Backend when the game engine (handheld/host/host.mjs and its campaign process) stopped or never started:
## a persistent notice above every screen that takes the controller. A restarts the game (a fresh game process, which
## starts a new engine and opens the title), B quits. Nothing else reacts while it shows.

## Worded for the input mode (Wording): desk mode names Enter and the Back key (the notice takes no clicks).
const TEXT := "The game engine stopped. {press a=key:Enter} to restart the game."
const BOX := Rect2(460, 330, 1000, 300)

signal chosen(button: String)

var detail := ""
var _view := _View.new()
var _legend := Legend.new()
var _shown := Spring.new(0.0, 200.0, 22.0)
var _t := 0.0

func _init() -> void:
	layer = 125
	_view.notice = self
	add_child(_view)
	_legend.size = Vector2(1920, 1080)
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_legend)

func _ready() -> void:
	_shown.target = 1.0
	# Desk mode: Enter restarts (the notice takes no clicks, so no mouse glyph), as its text says.
	_legend.set_entries([["a", "Restart", "key:Enter"], ["b", "Quit"]])

func pad_button(name: String) -> void:
	if name == "a" or name == "b":
		Sfx.play("press" if name == "a" else "back")
		Pad.rumble(0.4, 0.6, 0.12)
		chosen.emit(name)

func _process(dt: float) -> void:
	_t += dt
	_shown.step(dt)
	_view.queue_redraw()

class _View extends Control:
	var notice: EngineStoppedNotice

	func _init() -> void:
		size = Vector2(1920, 1080)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = notice._shown.value
		draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.INK, 0.94 * clampf(s, 0.0, 1.0)))
		var rect := BOX
		rect.position.y += (1.0 - s) * 60.0
		draw_style_box(UIKit.box(UIKit.PANEL_HI, 20, Color("ff6b5a")), rect)
		var f := UIKit.font("display")
		var body := UIKit.font("text")
		UIKit.draw_block(self, f, Rect2(rect.position + Vector2(40, 34), Vector2(rect.size.x - 80, 120)), Wording.fill(TEXT), 46, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 24)
		var sub := Wording.fill("{name b} quits.") + ("  (" + notice.detail + ")" if notice.detail != "" else "")
		UIKit.draw_block(self, body, Rect2(rect.position + Vector2(40, 170), Vector2(rect.size.x - 80, 96)), sub, 28, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
