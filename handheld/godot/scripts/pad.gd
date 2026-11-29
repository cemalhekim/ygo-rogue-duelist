extends Node
## Input router (handheld design §2-3). One place turns joypad, keyboard and mouse input into the game's controls and
## hands them to the active screen:
##   screen.pad_dir(dir: Vector2i)     d-pad / left stick / arrow keys and WASD, with repeat (first after 300 ms, then
##                                     every 100 ms)
##   screen.pad_button(name: String)   a b x y lb rb lt rt start select (Enter = a, Escape / Backspace = b)
##   screen.pad_release(name: String)  for holds (hold A to reorder, hold LT to peek)
## The stick counts as a direction above 0.5 and lets go below 0.3, like Balatro. lock() swallows input for 100 ms
## after a layer opens or closes, so the press that opened it cannot act inside it; a lock never shortens a longer one
## already running (RunRestart's wait), only unlock() ends a lock early.
##
## Input mode (keyboard and mouse plan): "pad" (controller) or "desk" (mouse and keyboard) follows the device used last:
## any joypad button or stick movement selects pad; a mouse movement over 4 stage px, a mouse button, the wheel or a
## key selects desk. Mouse events go on to Pointer; keys are matched against Hotkeys in the top layer's scope first
## (top_layer().hotkey_scope() / hotkey(action)), then fall back to the movement keys, Enter and Escape / Backspace.
## A layer with a text field being typed into implements text_input(event: InputEventKey) -> bool: it gets every key
## press except the arrows (and Ctrl / Alt / Meta presses) before the hotkeys, also during Pad.lock(), and the key's
## repeats (echo) as well; true = the key was typed. A layer that acts while a hotkey is held implements
## hotkey_release(action) -> void: the release of a key bound to an action in its scope.

signal moved(dir: Vector2i)
signal pressed(name: String)
## The input mode changed ("pad" or "desk").
signal mode_changed(mode: String)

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
## Physical keycodes held down (key presses seen and not yet released), for holds that must check their key.
var _keys_down := {}
## The key press being handled (a hotkey that holds, RunRestart, reads which key to watch); null outside one.
var last_key: InputEventKey = null
## The hotkey action the last key press resolved to in the top layer's scope ("" for none).
var last_hotkey := ""
## Joypad axes as last seen ({[device, axis]: value}): only a movement from rest selects pad mode, never a level (a
## device whose axis rests at +-1 would otherwise take the mode back from the mouse on every event).
var _axes := {}
## Mouse movement toward showing the Desktop mode banner (the same accumulated threshold as the mode switch).
var _banner_drift := 0.0
var _banner_motion := 0

const BUTTONS := {
	JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_START: "start", JOY_BUTTON_BACK: "select",
}
const DPAD := {
	JOY_BUTTON_DPAD_UP: Vector2i(0, -1), JOY_BUTTON_DPAD_DOWN: Vector2i(0, 1),
	JOY_BUTTON_DPAD_LEFT: Vector2i(-1, 0), JOY_BUTTON_DPAD_RIGHT: Vector2i(1, 0),
}
## Keys that drive the pad paths everywhere (after the layer's hotkeys): arrows and WASD move, Enter is A, Escape and
## Backspace are B. WASD by position (physical keys), so ZQSD on AZERTY moves too.
const KEY_DIRS := {KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1), KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0)}
const WASD := {KEY_W: Vector2i(0, -1), KEY_S: Vector2i(0, 1), KEY_A: Vector2i(-1, 0), KEY_D: Vector2i(1, 0)}
## Page Up / Page Down are LT / RT (held like them: pages everywhere, a held LT peeks in a duel), so a keyboard-only
## player turns every window's pages (final fix B3 audit; the wheel and the page arrows are the mouse's way).
const MODIFIERS := [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK]
const KEY_BUTTONS := {KEY_ENTER: "a", KEY_KP_ENTER: "a", KEY_ESCAPE: "b", KEY_BACKSPACE: "b", KEY_PAGEUP: "lt", KEY_PAGEDOWN: "rt"}

var mode := "pad"
var _dpad := Vector2i.ZERO
var _keys_dir := Vector2i.ZERO
## Direction keys held, in press order (keycode or physical keycode -> direction); the last one held moves.
var _key_dirs: Array = []
## A scripted probe run (probe.gd) takes no real input: keys typed into other windows while the game window has the
## focus would otherwise leak into the test.
var _scripted := OS.get_environment("YGO_PROBE") != ""
## Keyboard or mouse input shows the Desktop mode banner (exported Windows builds; probe step padmode:exported) while a
## joypad is connected: the ROG Ally's own pad in Armoury Crate's Desktop mode. A real mouse click or the banner's own
## button dismisses it for the session (a real mouse and keyboard player).
var desktop_banner := not OS.has_feature("editor") and OS.get_name() == "Windows"
## Probe only: behave as if a joypad were connected (the test machine has none).
var assume_joypad := false
var _banner_dismissed := false
var _banner: DesktopModeBanner

func _ready() -> void:
	_banner = DesktopModeBanner.new()
	add_child(_banner)

## Keyboard or mouse input arrived: in an exported Windows build with a joypad connected the pad may be sending desktop
## input, say so (until the player dismisses it).
func desktop_input() -> void:
	if desktop_banner and not _banner_dismissed and _joypad_present() and not _banner.showing():
		print("pad: keyboard/mouse input without the gamepad: Desktop mode banner shown")
		_banner.set_shown(true)

## A real joypad button or stick arrived: the pad is in gamepad mode.
func joypad_input() -> void:
	if _banner.showing():
		print("pad: gamepad input: Desktop mode banner hidden")
		_banner.set_shown(false)

func _joypad_present() -> bool:
	return assume_joypad or not Input.get_connected_joypads().is_empty()

## The banner goes for the rest of the session (a real mouse click, its own button, Escape, the first arrow or hotkey).
func dismiss_banner() -> void:
	_banner_dismissed = true
	if _banner.showing():
		print("pad: Desktop mode banner dismissed for this session")
		_banner.set_shown(false)

func desk() -> bool:
	return mode == "desk"

func set_mode(m: String) -> void:
	if m == mode:
		return
	mode = m
	print("pad: input mode ", m)
	mode_changed.emit(m)

## The layer Pad's buttons end up in: the overlay, else the screen's top dialog (its pointer_layer(), else the last of
## its `modals`, else its `_dialog`, followed down while a dialog hosts another), else the screen.
func top_layer() -> Node:
	if is_instance_valid(overlay):
		return overlay
	var layer: Node = screen if is_instance_valid(screen) else null
	for i in 8:
		if layer == null:
			break
		var next: Node = layer.pointer_layer() if layer.has_method("pointer_layer") else _dialog_of(layer)
		if next == null or next == layer:
			break
		layer = next
	return layer

static func _dialog_of(n: Node) -> Node:
	var list = n.get("modals")
	if list is Array and not list.is_empty() and is_instance_valid(list[-1]):
		return list[-1]
	var one = n.get("_dialog")
	return one if one is Node and is_instance_valid(one) else null

func lock(ms: int = 100) -> void:
	_locked_until = maxi(_locked_until, Time.get_ticks_msec() + ms)
	# A layer opened or closed: what lies under a resting mouse pointer changed.
	Pointer.request_hover()

## Ends any lock at once (RunRestart once "restart-run" returned).
func unlock() -> void:
	_locked_until = 0
	Pointer.request_hover()

func locked() -> bool:
	return Time.get_ticks_msec() < _locked_until

## Off when Settings › Effects › Vibration is off (web effect "vibration"), and in desk mode (no pad in hand).
func rumble(weak: float, strong: float, seconds: float) -> void:
	if not GameSettings.effect_on("vibration") or desk():
		return
	Input.start_joy_vibration(device, weak, strong, seconds)

func held(name: String) -> bool:
	return _held.get(name, false)

func _input(event: InputEvent) -> void:
	if _scripted:
		return
	handle_real(event)

## The window lost the focus (Alt+Tab): keys and buttons held now never send their release, so nothing stays held (a
## direction would keep repeating).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focus_lost()

func focus_lost() -> void:
	_key_dirs.clear()
	_keys_dir = Vector2i.ZERO
	_dpad = Vector2i.ZERO
	_dir = Vector2i.ZERO
	_keys_down.clear()
	for name in _held.keys():
		if _held[name]:
			_button(name, false)
	_held.clear()

## A key is still held down (by physical keycode): seen pressed and not released, and in a real session the OS agrees.
func key_held(physical: int) -> bool:
	return _keys_down.has(physical) and (_scripted or Input.is_physical_key_pressed(physical))

## Real input (probe runs feed test events here; their own real input is ignored).
func handle_real(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		device = event.device
		joypad_input()
		set_mode("pad")
		if DPAD.has(event.button_index):
			var d: Vector2i = DPAD[event.button_index]
			_dpad = (_dpad + d) if event.pressed else (_dpad - d)
			_dpad = _dpad.clamp(Vector2i(-1, -1), Vector2i(1, 1))
		elif BUTTONS.has(event.button_index):
			_button(BUTTONS[event.button_index], event.pressed)
	elif event is InputEventJoypadMotion:
		device = event.device
		var axis_id := [event.device, event.axis]
		var was: float = _axes.get(axis_id, 0.0)
		_axes[axis_id] = event.axis_value
		# A rising edge only: crossing 0.5 from below selects pad mode; an axis that stays above it does not again.
		if absf(was) <= STICK_ON and absf(event.axis_value) > STICK_ON:
			joypad_input()
			set_mode("pad")
		if event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT:
			var name := "lt" if event.axis == JOY_AXIS_TRIGGER_LEFT else "rt"
			var on: bool = _held.get(name, false)
			if not on and event.axis_value > STICK_ON:
				_button(name, true)
			elif on and event.axis_value < STICK_OFF:
				_button(name, false)
	elif event is InputEventMouse:
		# Real mouse input only: touches turned into mouse events (touch emulation is off in project.godot anyway) and
		# touch events themselves never show the banner or drive the pointer.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			# A real click: a real mouse is in hand, the banner goes for the session; a click on the banner (its button or
			# its body) does nothing else.
			var on_banner := _banner.showing() and _banner.box().has_point(event.position)
			dismiss_banner()
			if on_banner:
				set_mode("desk")
				return
		elif event is InputEventMouseButton:
			desktop_input()
		else:
			# Motion shows the banner on the same accumulated threshold as the mode switch (Pointer), not on one nudge.
			var now := Time.get_ticks_msec()
			if now - _banner_motion > Pointer.MOVE_GAP_MS:
				_banner_drift = 0.0
			_banner_motion = now
			_banner_drift += event.relative.length()
			if _banner_drift > Pointer.THRESHOLD:
				desktop_input()
		Pointer.handle(event)
	elif event is InputEventKey and event.echo:
		# Key repeat reaches only a text field (a held Backspace deletes on); every other key repeats through _process.
		var layer := top_layer()
		if event.pressed and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed) and layer and layer.has_method("text_input"):
			layer.text_input(event)
	elif event is InputEventKey:
		# The banner shows on a key, and goes for the session on the next Escape (swallowed), arrow or hotkey.
		var was_showing := _banner.showing()
		desktop_input()
		if was_showing and event.pressed and event.keycode == KEY_ESCAPE:
			dismiss_banner()
			return
		_key(event)
		if was_showing and event.pressed and _banner.showing() and (KEY_DIRS.has(event.keycode) or last_hotkey != ""):
			dismiss_banner()

## A key: direction keys move (held, with repeat), then the top layer's hotkeys, then Enter / Escape / Backspace.
func _key(e: InputEventKey) -> void:
	var d := _dir_of(e)
	last_hotkey = ""
	if not e.pressed:
		_keys_down.erase(e.physical_keycode)
		if d != Vector2i.ZERO:
			_key_dirs = _key_dirs.filter(func(x): return x[0] != e.keycode and x[0] != e.physical_keycode)
			_keys_dir = _key_dirs[-1][1] if not _key_dirs.is_empty() else Vector2i.ZERO
		if KEY_BUTTONS.has(e.keycode) and _held.get(KEY_BUTTONS[e.keycode], false):
			_button(KEY_BUTTONS[e.keycode], false)
		# A hotkey held down (run.restart) learns that it was let go, whatever modifier is down by then.
		var top := top_layer()
		var released := Hotkeys.action_for(e, _scope(top), true) if top else ""
		# duel.confirm is A (a held Enter or its rebound key forces a response): its release lets go of A.
		if released == "duel.confirm" and _held.get("a", false):
			_button("a", false)
		if released != "" and top.has_method("hotkey_release"):
			top.hotkey_release(released)
		return
	_keys_down[e.physical_keycode] = true
	set_mode("desk")
	var layer := top_layer()
	# The keyboard is the desk input now: the mouse pointer goes until the mouse is used again. Not for a lone modifier
	# (Shift / Ctrl / Alt / Meta) nor for the inspect key, which acts on the card under a pointer in use.
	if not e.keycode in MODIFIERS and not (layer and Hotkeys.action_for(e, _scope(layer)) == "inspect"):
		Pointer.keyboard_used()
	# A layer waiting for a key to bind (Settings > Hotkeys) takes every key press first: nothing else acts on it.
	if layer and layer.has_method("key_capture") and layer.key_capture(e):
		return
	# F11 and Alt+Enter toggle full screen everywhere (not rebindable; WindowMode remembers the choice).
	if e.keycode == KEY_F11 or (e.alt_pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		WindowMode.toggle()
		return
	if e.ctrl_pressed or e.alt_pressed or e.meta_pressed:
		return
	# Arrows always move the focus (the D-pad path).
	if KEY_DIRS.has(e.keycode):
		_hold_dir(e.keycode, d)
		return
	# A text field being typed into takes the key first (letters, digits, Space, Backspace): no hotkey, no WASD. Also
	# during the lock after a window opens, so the first letters typed after the search key are not lost.
	if layer and layer.has_method("text_input") and layer.text_input(e):
		return
	if not locked():
		if layer:
			var act := Hotkeys.action_for(e, _scope(layer))
			last_hotkey = act
			if act == "back":
				_button("b", true)
				_button("b", false)
				return
			# duel.confirm ("Confirm selection or activation", Enter by default, rebindable) is A in every duel layer,
			# held like Enter (a held A forces a response), released with its key.
			if act == "duel.confirm":
				_button("a", true)
				return
			last_key = e
			var done: bool = act != "" and layer.has_method("hotkey") and layer.hotkey(act)
			last_key = null
			if done:
				return
			# web "inspect": the card under the mouse, as a right click on it, while the mouse is the desk input in use;
			# with the keyboard in use the focused card, as X (where the layer's legend offers X as an inspect).
			if act == "inspect":
				if Pointer.active and Pointer.inspect_under(layer):
					return
				if not Pointer.active and offers_inspect(layer):
					_button("x", true)
					_button("x", false)
					return
			# The controller's Y by position (Hotkeys "pad.y"): the screen's Y action where it has no hotkey of its own.
			if act == "pad.y":
				_button("y", true)
				_button("y", false)
				return
			# A key bound to an action this layer owns does not fall through to WASD when the action refuses now (D in a
			# busy shop does not move the focus); where the layer has no such job at all (D in the relic picker, in the
			# first deck editor of a run) the key moves. Enter keeps its fixed A.
			if act != "" and not KEY_BUTTONS.has(e.keycode) and (d == Vector2i.ZERO or _owns(layer, act)):
				return
	if d != Vector2i.ZERO:
		_hold_dir(e.physical_keycode, d)
	elif KEY_BUTTONS.has(e.keycode):
		_button(KEY_BUTTONS[e.keycode], true)

## The layer has a job for `action` (hotkey_owns(action); a layer that does not say owns none), even if it refuses it
## at this moment.
static func _owns(layer: Node, action: String) -> bool:
	return layer.has_method("hotkey_owns") and layer.hotkey_owns(action)

## The layer's legend offers X as an inspect of its focused item ("Inspect", "Info", "View Deck").
static func offers_inspect(layer: Node) -> bool:
	var list = layer.get("legend_entries") if layer is Modal else null
	if list == null and layer.get("legend") is Legend:
		list = layer.legend.entries
	if not list is Array:
		return false
	for e in list:
		if str(e[0]) == "x" and str(e[1]) in Legend.INSPECT_LABELS:
			return true
	return false

## The hotkey scope of a layer (hotkey_scope(), else "dialog" for a window and "menu" for a screen).
static func _scope(layer: Node) -> String:
	return layer.hotkey_scope() if layer.has_method("hotkey_scope") else ("dialog" if layer is Modal else "menu")

func _dir_of(e: InputEventKey) -> Vector2i:
	if KEY_DIRS.has(e.keycode):
		return KEY_DIRS[e.keycode]
	return WASD.get(e.physical_keycode, Vector2i.ZERO)

## A direction key steps at once (a tap shorter than a frame still moves); _process repeats it while held.
func _hold_dir(code: int, d: Vector2i) -> void:
	_key_dirs = _key_dirs.filter(func(x): return x[0] != code)
	_key_dirs.append([code, d])
	_keys_dir = d
	if _dpad == Vector2i.ZERO:
		_dir = d
		_repeat_at = Time.get_ticks_msec() / 1000.0 + REPEAT_FIRST
		_step(d)

## One press and release of a pad button from the mouse or a hotkey (desk mode; no mode change, Pad.lock applies).
func press(name: String) -> void:
	_button(name, true)
	_button(name, false)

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

## Synthetic input for tests (probe.gd): a direction name or a button name, as a pad press (selects pad mode).
func inject(name: String) -> void:
	set_mode("pad")
	var dirs := {"up": Vector2i(0, -1), "down": Vector2i(0, 1), "left": Vector2i(-1, 0), "right": Vector2i(1, 0)}
	if dirs.has(name):
		_step(dirs[name])
	else:
		_button(name, true)
		_button(name, false)

## Synthetic hold for tests (probe.gd hold:/release:): presses or lets go of a button.
func inject_hold(name: String, down: bool) -> void:
	set_mode("pad")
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
