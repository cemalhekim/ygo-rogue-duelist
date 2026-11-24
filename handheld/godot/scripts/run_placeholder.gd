class_name RunPlaceholder
extends Control
## Stand-in for the run screens not built yet (the duel, the shop, the ending): names the run's duelist and stage from
## Game.state.run. B goes back (to the title, or to the deck editor it came from).

signal back

## The heading and the line under the stage (a run just started, or a duel's result).
var heading := "Run started"
var note := "This screen arrives with the next update."
var _in := Spring.new(0.0, 160.0, 18.0)
var legend: Legend
var _content: Control
var _toast: Toast
var _pending_toast := ""

## A message for the player as the stand-in opens (web toast after a screen change).
func toast(text: String) -> void:
	if _toast:
		_toast.show_text(text)
	else:
		_pending_toast = text

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	# Drawn by a child above the backdrop (a parent's own drawing sits under its children).
	_content = Control.new()
	_content.size = Vector2(1920, 1080)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.draw.connect(_draw_content)
	add_child(_content)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Above a dialog's dim (Modal z 50), like the other screens' legends.
	legend.z_index = 60
	add_child(legend)
	legend.set_entries([["b", "Back"]])
	_toast = Toast.new()
	add_child(_toast)
	if _pending_toast != "":
		_toast.show_text(_pending_toast)
	_in.target = 1.0

func _process(dt: float) -> void:
	_in.step(dt)
	_content.queue_redraw()

func _draw_content() -> void:
	var run: Dictionary = Game.state.get("run", {}) if Game.state.get("run") is Dictionary else {}
	var c := Game.character(int(run.get("character", -1)))
	var box := Rect2(560, 250 + (1.0 - _in.value) * 60, 800, 520)
	var k := clampf(_in.value, 0.0, 1.0)
	_content.draw_style_box(UIKit.panel(Color(UIKit.PANEL, k), 22, Color(1, 1, 1, 0.12 * k)), box)
	var sprite := Backend.texture("assets/" + str(c.get("sprite", ""))) if not c.is_empty() else null
	if sprite:
		_content.draw_texture_rect(sprite, UIKit.contain(sprite, Rect2(box.position + Vector2(250, 30), Vector2(300, 260))), false, Color(1, 1, 1, k))
	var f := UIKit.font("display")
	UIKit.draw_outlined(_content, f, heading, box.get_center().x, box.position.y + 350, box.size.x - 60, 64, Color(UIKit.TEXT, k), 24)
	var line := "%s · Stage: %s" % [str(c.get("name", "?")), str(run.get("stage", "?"))]
	UIKit.draw_block(_content, UIKit.font("text"), Rect2(box.position.x + 40, box.position.y + 380, box.size.x - 80, 50), line, 34, Color(UIKit.TEXT, k))
	UIKit.draw_block(_content, UIKit.font("text"), Rect2(box.position.x + 40, box.position.y + 440, box.size.x - 80, 50), note, 24, Color(UIKit.MUTED, k))

var _dialog: Modal

## A dialog over the stand-in (the Starting deck window the web shows over the draft screen): it takes the pad and
## the legend until B closes it.
func open_dialog(m: Modal) -> void:
	_dialog = m
	m.closed.connect(_on_dialog_closed)
	add_child(m)
	move_child(legend, -1)
	legend.set_entries(m.legend_entries)
	Pad.lock()

func _on_dialog_closed() -> void:
	_dialog = null
	legend.set_entries([["b", "Back"]])

func pad_dir(d: Vector2i) -> void:
	if _dialog:
		_dialog.pad_dir(d)

func pad_button(name: String) -> void:
	if _dialog:
		_dialog.pad_button(name)
		return
	if name == "b":
		Sfx.play("back")
		Pad.rumble(0.2, 0.1, 0.05)
		back.emit()
