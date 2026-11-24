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

func show_characters() -> void:
	var s := CharacterSelect.new()
	s.back.connect(show_title)
	s.started.connect(show_run)
	_swap(s)

## The run screens arrive with Task 2; until then a placeholder names the started run.
func show_run() -> void:
	var p := RunPlaceholder.new()
	p.back.connect(show_title)
	_swap(p)

func _swap(next: Control) -> void:
	if current:
		current.queue_free()
	current = next
	add_child(next)
	Pad.screen = next
	Pad.lock()

func _on_open(action: String) -> void:
	match action:
		"characters":
			show_characters()
		_:
			print("open ", action)
