extends Control
## Screen host: shows one screen at a time and gives it the controller.

var current: Control

func _ready() -> void:
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_HIDDEN)
	show_title()

func show_title() -> void:
	var t := TitleScreen.new()
	t.open.connect(_on_open)
	_swap(t)

func _swap(next: Control) -> void:
	if current:
		current.queue_free()
	current = next
	add_child(next)
	Pad.screen = next
	Pad.lock()

func _on_open(action: String) -> void:
	print("open ", action)
