extends Node
## Controller input router (handheld design §2-3). One place turns joypad (and, for development, keyboard) input into
## the game's controls and hands them to the active screen:
##   screen.pad_dir(dir: Vector2i)     d-pad / left stick, with repeat (first after 300 ms, then every 100 ms)
##   screen.pad_button(name: String)   a b x y lb rb lt rt start select
##   screen.pad_release(name: String)  for holds (hold A to reorder, hold LT to peek)
## The stick counts as a direction above 0.5 and lets go below 0.3, like Balatro. lock() swallows input for 100 ms
## after a layer opens or closes, so the press that opened it cannot act inside it.

signal moved(dir: Vector2i)
signal pressed(name: String)

const REPEAT_FIRST := 0.30
const REPEAT_EVERY := 0.10
const STICK_ON := 0.5
const STICK_OFF := 0.3

var screen: Node = null
## A layer that takes every button while it shows (EngineStoppedNotice); directions do nothing then.
var overlay: Node = null
var device := 0
var _dir := Vector2i.ZERO
var _repeat_at := 0.0
var _stick := Vector2i.ZERO
var _locked_until := 0
var _held := {}

const BUTTONS := {
	JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_START: "start", JOY_BUTTON_BACK: "select",
}
const DPAD := {
	JOY_BUTTON_DPAD_UP: Vector2i(0, -1), JOY_BUTTON_DPAD_DOWN: Vector2i(0, 1),
	JOY_BUTTON_DPAD_LEFT: Vector2i(-1, 0), JOY_BUTTON_DPAD_RIGHT: Vector2i(1, 0),
}
# Development only (editor / checkout runs): the Ally has no keyboard. An exported build ignores keys; in Windows the
# keyboard and mouse input it gets is the Ally's pad in Armoury Crate's Desktop mode, which shows DesktopModeBanner.
const KEYS := {
	KEY_ENTER: "a", KEY_SPACE: "a", KEY_ESCAPE: "b", KEY_BACKSPACE: "b", KEY_X: "x", KEY_Y: "y",
	KEY_Q: "lb", KEY_E: "rb", KEY_1: "lt", KEY_3: "rt", KEY_TAB: "start", KEY_SHIFT: "select",
}
const KEY_DIRS := {KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1), KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0)}

var _dpad := Vector2i.ZERO
var _keys_dir := Vector2i.ZERO
## A scripted probe run (probe.gd) takes no real input: keys typed into other windows while the game window has the
## focus would otherwise leak into the test.
var _scripted := OS.get_environment("YGO_PROBE") != ""
## Keys drive the game only outside an exported build (the plan: controller only).
var keyboard_map := OS.has_feature("editor")
## Keyboard or mouse input shows the Desktop mode banner (exported Windows builds; probe step padmode:exported).
var desktop_banner := not OS.has_feature("editor") and OS.get_name() == "Windows"
var _banner: DesktopModeBanner

func _ready() -> void:
	_banner = DesktopModeBanner.new()
	add_child(_banner)

## Keyboard or mouse input arrived: in an exported Windows build the pad is sending desktop input, say so.
func desktop_input() -> void:
	if desktop_banner and not _banner.showing():
		print("pad: keyboard/mouse input without the gamepad: Desktop mode banner shown")
		_banner.set_shown(true)

## A real joypad button or stick arrived: the pad is in gamepad mode.
func joypad_input() -> void:
	if _banner.showing():
		print("pad: gamepad input: Desktop mode banner hidden")
		_banner.set_shown(false)

func lock(ms: int = 100) -> void:
	_locked_until = Time.get_ticks_msec() + ms

func locked() -> bool:
	return Time.get_ticks_msec() < _locked_until

## Off when Settings › Effects › Vibration is off (web effect "vibration").
func rumble(weak: float, strong: float, seconds: float) -> void:
	if not GameSettings.effect_on("vibration"):
		return
	Input.start_joy_vibration(device, weak, strong, seconds)

func held(name: String) -> bool:
	return _held.get(name, false)

func _input(event: InputEvent) -> void:
	if _scripted:
		return
	handle_real(event)

## Real input (probe runs feed test events here; their own real input is ignored).
func handle_real(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		device = event.device
		joypad_input()
		if DPAD.has(event.button_index):
			var d: Vector2i = DPAD[event.button_index]
			_dpad = (_dpad + d) if event.pressed else (_dpad - d)
			_dpad = _dpad.clamp(Vector2i(-1, -1), Vector2i(1, 1))
		elif BUTTONS.has(event.button_index):
			_button(BUTTONS[event.button_index], event.pressed)
	elif event is InputEventJoypadMotion:
		device = event.device
		if absf(event.axis_value) > STICK_ON:
			joypad_input()
		if event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT:
			var name := "lt" if event.axis == JOY_AXIS_TRIGGER_LEFT else "rt"
			var on: bool = _held.get(name, false)
			if not on and event.axis_value > STICK_ON:
				_button(name, true)
			elif on and event.axis_value < STICK_OFF:
				_button(name, false)
	elif (event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 2.0)) \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Real mouse input only: touches turned into mouse events (touch emulation is off in project.godot anyway) and
		# touch events themselves never show the banner.
		desktop_input()
	elif event is InputEventKey and not event.echo:
		desktop_input()
		if not keyboard_map:
			return
		if KEY_DIRS.has(event.keycode):
			var d: Vector2i = KEY_DIRS[event.keycode]
			_keys_dir = d if event.pressed else (Vector2i.ZERO if _keys_dir == d else _keys_dir)
		elif KEYS.has(event.keycode):
			_button(KEYS[event.keycode], event.pressed)

func _button(name: String, down: bool) -> void:
	_held[name] = down
	if locked():
		return
	if is_instance_valid(overlay):
		if down:
			overlay.pad_button(name)
		return
	if down:
		pressed.emit(name)
		if screen and screen.has_method("pad_button"):
			screen.pad_button(name)
	elif screen and screen.has_method("pad_release"):
		screen.pad_release(name)

## Synthetic input for tests (probe.gd): a direction name or a button name.
func inject(name: String) -> void:
	var dirs := {"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0)}
	if dirs.has(name):
		_step(dirs[name])
	else:
		_button(name, true)
		_button(name, false)

## Synthetic hold for tests (probe.gd hold:/release:): presses or lets go of a button.
func inject_hold(name: String, down: bool) -> void:
	_button(name, down)

func _step(d: Vector2i) -> void:
	if locked() or is_instance_valid(overlay):
		return
	moved.emit(d)
	if screen and screen.has_method("pad_dir"):
		screen.pad_dir(d)

func _process(_delta: float) -> void:
	if _scripted:
		return
	var axis := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	# Stick hysteresis: the dominant axis turns on above 0.5 and holds until it falls below 0.3.
	if _stick == Vector2i.ZERO:
		if absf(axis.x) > STICK_ON and absf(axis.x) >= absf(axis.y):
			_stick = Vector2i(signi(int(signf(axis.x))), 0)
		elif absf(axis.y) > STICK_ON:
			_stick = Vector2i(0, signi(int(signf(axis.y))))
	elif (_stick.x != 0 and absf(axis.x) < STICK_OFF) or (_stick.y != 0 and absf(axis.y) < STICK_OFF):
		_stick = Vector2i.ZERO
	var d := _dpad if _dpad != Vector2i.ZERO else (_keys_dir if _keys_dir != Vector2i.ZERO else _stick)
	if d.x != 0 and d.y != 0:
		d.y = 0
	var now := Time.get_ticks_msec() / 1000.0
	if d != _dir:
		_dir = d
		if d != Vector2i.ZERO:
			_repeat_at = now + REPEAT_FIRST
			_step(d)
	elif d != Vector2i.ZERO and now >= _repeat_at:
		_repeat_at = now + REPEAT_EVERY
		_step(d)
