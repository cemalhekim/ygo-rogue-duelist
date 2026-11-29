class_name WindowMode
## Full screen or windowed (keyboard and mouse plan): F11 and Alt+Enter toggle it (Pad; fixed keys, not rebindable).
## The choice is kept in the device settings (handheld-device.json "fullscreen": true / false) and applied at start.
## Without a saved choice the project's own mode stays (full screen). A start whose command line asked for another mode
## (--windowed: the window does not open in the project's mode) and a scripted probe run (YGO_PROBE, whose shots need
## the stage window) keep their window; Godot does not pass its own arguments to OS.get_cmdline_args().

const KEY := "fullscreen"

static func _forced_windowed() -> bool:
	return OS.get_environment("YGO_PROBE") != "" or DisplayServer.window_get_mode() != int(ProjectSettings.get_setting("display/window/size/mode"))

static func fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

## At start: the saved choice, unless the command line asked for a window. Set again a second later if the window
## does not show it yet: macOS animates the project's own full screen in after start and undoes an earlier change.
## `force`: also in a probe run (probe step windowmode:apply tests this path).
static func apply_saved(tree: SceneTree, force: bool = false) -> void:
	var saved = GameSettings.device(KEY, null)
	if (_forced_windowed() and not force) or not saved is bool:
		return
	print("window: full screen ", "on" if saved else "off", " (saved choice)")
	_apply(saved)
	tree.create_timer(1.0).timeout.connect(func():
		if fullscreen() != saved:
			_apply(saved))

static func toggle() -> void:
	var on := not fullscreen()
	GameSettings.set_device(KEY, on)
	print("window: full screen ", "on" if on else "off", " (saved)")
	_apply(on)

static func _apply(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
