class_name ProbeInput
## Probe steps for desk mode (keyboard and mouse plan), fed through Pad like real input. Coordinates are stage px
## (run probes at --resolution 1920x1080).
##   mouse:x,y            moves the mouse there (one motion event; over 4 px selects desk mode); every x,y may also be
##                        id=<target id>: the centre of that pointer target of the top layer (click:id=q:1; id=z:1:4:* the first
##                        target whose id starts with z:1:4:)
##   click:x,y            moves there, left press and release      rclick:x,y   the same with the right button
##   mousedown:x,y        moves there and holds the left button    mouseup:x,y  moves there and lets go
##   drag:x1,y1>x2,y2     press at the first point, eight motion steps over 0.16 s, release at the second
##   wheel:up|down[,f]    one wheel event at the pointer: a notch (factor 1), or factor f (a trackpad step, 0.25)
##   key:<name>           a key press and release by its web key name: p, q, Escape, Enter, Backspace, Space, ArrowLeft,
##                        F2, 1, … (key:ctrl+p holds Ctrl, key:alt+Enter holds Alt)
##   keydown:<name> / keyup:<name>   presses / lets go of a key without the other half (hold R to restart a run)
##   keyecho:<name>       one key repeat (echo) of a held key, as the OS sends while it is held
##   type:<text>          types the text key by key (press and release, with its character; "_" types a space)
##   mode:pad|desk        sets the input mode at once
##   wording:check        prints every control-naming text (Wording templates) in pad and in desk mode
##   hotkeys:check        prints the keymap's self-test (default conflicts, a swap, an override round trip; the table is
##                        hotkeys.js without title.prev / title.next / card.prev / card.next / duel.log)

const STEPS := ["mouse:", "click:", "rclick:", "mousedown:", "mouseup:", "drag:", "wheel:", "key:", "keydown:", "keyup:", "keyecho:", "type:", "mode:", "hotkeys:", "wording:"]
const KEYS := {
	"Escape": KEY_ESCAPE, "Enter": KEY_ENTER, "Backspace": KEY_BACKSPACE, "Space": KEY_SPACE, "Tab": KEY_TAB,
	"Delete": KEY_DELETE, "ArrowLeft": KEY_LEFT, "ArrowRight": KEY_RIGHT, "ArrowUp": KEY_UP, "ArrowDown": KEY_DOWN,
	"Home": KEY_HOME, "End": KEY_END, "PageUp": KEY_PAGEUP, "PageDown": KEY_PAGEDOWN,
}

static func handles(step: String) -> bool:
	for s in STEPS:
		if step.begins_with(s):
			return true
	return false

static func run(step: String, tree: SceneTree) -> void:
	var arg := step.substr(step.find(":") + 1)
	if step.begins_with("mouse:"):
		_move(_point(arg))
	elif step.begins_with("click:") or step.begins_with("rclick:"):
		var b := MOUSE_BUTTON_RIGHT if step.begins_with("rclick:") else MOUSE_BUTTON_LEFT
		_move(_point(arg))
		_button(b, true)
		_button(b, false)
	elif step.begins_with("mousedown:"):
		_move(_point(arg))
		_button(MOUSE_BUTTON_LEFT, true)
	elif step.begins_with("mouseup:"):
		_move(_point(arg))
		_button(MOUSE_BUTTON_LEFT, false)
	elif step.begins_with("drag:"):
		var ends := arg.split(">")
		var a := _point(ends[0])
		var z := _point(ends[1])
		_move(a)
		_button(MOUSE_BUTTON_LEFT, true)
		for i in 8:
			await tree.create_timer(0.02).timeout
			_move(a.lerp(z, (i + 1) / 8.0))
		_button(MOUSE_BUTTON_LEFT, false)
	elif step.begins_with("wheel:"):
		var parts := arg.split(",")
		var w := MOUSE_BUTTON_WHEEL_UP if parts[0] == "up" else MOUSE_BUTTON_WHEEL_DOWN
		var f := float(parts[1]) if parts.size() > 1 else 1.0
		_button(w, true, f)
		_button(w, false, f)
	elif step.begins_with("key:"):
		_key(arg, true)
		_key(arg, false)
	elif step.begins_with("keydown:"):
		_key(arg, true)
	elif step.begins_with("keyup:"):
		_key(arg, false)
	elif step.begins_with("keyecho:"):
		_key(arg, true, true)
	elif step.begins_with("type:"):
		for ch in arg.replace("_", " "):
			_key("Space" if ch == " " else ch, true)
			_key("Space" if ch == " " else ch, false)
	elif step.begins_with("mode:"):
		Pad.set_mode(arg)
	elif step == "hotkeys:check":
		_check()
	elif step == "wording:check":
		_wording()

## "x,y" on the stage, or "id=<target id>": the centre of that pointer target of the top layer (where it lies now).
static func _point(text: String) -> Vector2:
	if text.begins_with("id="):
		var layer := Pad.top_layer()
		var want := text.substr(3)
		if layer and layer.has_method("pointer_targets"):
			for t in layer.pointer_targets():
				if str(t.id) == want or (want.ends_with("*") and str(t.id).begins_with(want.trim_suffix("*"))):
					return (t.rect as Rect2).get_center()
		push_error("probe: no pointer target " + want)
		return Pointer.pos
	var xy := text.split(",")
	return Vector2(float(xy[0]), float(xy[1]))

static func _move(to: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = to
	m.global_position = to
	m.relative = to - Pointer.pos
	Pad.handle_real(m)

static func _button(index: MouseButton, down: bool, factor: float = 1.0) -> void:
	var e := InputEventMouseButton.new()
	e.factor = factor
	e.button_index = index
	e.pressed = down
	e.position = Pointer.pos
	e.global_position = Pointer.pos
	Pad.handle_real(e)

static func _key(name: String, down: bool, echo: bool = false) -> void:
	var e := InputEventKey.new()
	e.echo = echo
	if name.begins_with("ctrl+"):
		e.ctrl_pressed = true
		name = name.substr(5)
	if name.begins_with("alt+"):
		e.alt_pressed = true
		name = name.substr(4)
	var code: Key = KEYS.get(name, KEY_NONE)
	if code == KEY_NONE and name.length() == 1:
		code = OS.find_keycode_from_string(name.to_upper())
		e.unicode = name.to_lower().unicode_at(0)
	elif code == KEY_NONE:
		code = OS.find_keycode_from_string(name)
	if code == KEY_SPACE:
		e.unicode = 32
	e.keycode = code
	e.physical_keycode = code
	e.key_label = code
	e.pressed = down
	Pad.handle_real(e)

## The keymap's rules, checked against the web's own behaviour.
static func _check() -> void:
	var map := Hotkeys.resolve(null)
	var web := 29  # hotkeys.js ACTIONS (choice-1..5 expanded)
	var dropped := ["title.prev", "title.next", "card.prev", "card.next", "duel.log"]
	var added := ["pad.y"]  # handheld-only
	print("probe: hotkeys %d actions (hotkeys.js %d minus %s plus %s: %s), default conflicts %s" % [map.size(), web, dropped, added,
			"ok" if map.size() == web - dropped.size() + added.size() and dropped.all(func(id): return not map.has(id)) and added.all(func(id): return map.has(id)) else "MISMATCH", Hotkeys.conflicts(map)])
	var r := Hotkeys.bind(map, "tab.next", 0, "q")
	print("probe: hotkeys bind tab.next=q -> tab.next %s tab.prev %s swapped %s error '%s'" % [r.map["tab.next"], r.map["tab.prev"], r.swapped, r.error])
	print("probe: hotkeys bind back slot 0 -> error '%s'; bind settings=Tab -> error '%s'" % [Hotkeys.bind(map, "back", 0, "x").error, Hotkeys.bind(map, "settings", 0, "Tab").error])
	print("probe: hotkeys overrides after the swap %s" % JSON.stringify(Hotkeys.overrides(r.map)))
	# Fixed keys by what Pad treats as a direction (physical WASD): AZERTY's A (on the Q key) is free, its Z (on the
	# W key) moves.
	var az_a := InputEventKey.new()
	az_a.keycode = KEY_A
	az_a.physical_keycode = KEY_Q
	var az_z := InputEventKey.new()
	az_z.keycode = KEY_Z
	az_z.physical_keycode = KEY_W
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	print("probe: hotkeys fixed key: AZERTY a (Q key) %s, AZERTY z (W key) %s, Enter %s" % [SettingsHotkeys.fixed_key(az_a), SettingsHotkeys.fixed_key(az_z), SettingsHotkeys.fixed_key(enter)])
	print("probe: hotkeys resolve of a bad save %s" % [Hotkeys.resolve({"back": ["x", "Escape"], "settings": ["Tab", "p"]})["back"] + Hotkeys.resolve({"settings": ["Tab", "p"]})["settings"]])
	# A12: a hand-edited save is held to the window's rules: WASD, Enter, upper case and a clash are dropped.
	var bad := Hotkeys.resolve({"settings": ["w", "P"], "inspect": ["Enter", "k"], "tab.prev": ["e", "z"], "deck.search": ["d", "f"]})
	print("probe: hotkeys sanitised save settings %s inspect %s tab.prev %s deck.search %s (shop.deck keeps %s)" % [bad["settings"], bad["inspect"], bad["tab.prev"], bad["deck.search"], bad["shop.deck"]])

## Every text that names a control, worded in pad and in desk mode (the mode is put back afterwards).
static func _wording() -> void:
	var was: String = Pad.mode
	# Every registered template (Wording.all(): Wording.TEMPLATES, the classes' own, every shop tour step).
	var texts: Array = Wording.all()
	print("probe: wording %d registered templates" % texts.size())
	var bad: Array = []
	for t in texts:
		if not Wording.missing(t).is_empty():
			bad.append([t, Wording.missing(t)])
	if bad.is_empty():
		print("probe: wording every control has a desk name: ok")
	else:
		push_error("probe: wording controls without a desk name: %s" % [bad])
	# The check itself: a template naming Y without a desk token is caught.
	print("probe: wording missing() of \"{press y} to sort\": %s" % [Wording.missing("{press y} to sort")])
	for m in ["pad", "desk"]:
		Pad.mode = m
		for t in texts:
			print("probe: wording %s: %s" % [m, Wording.fill(t)])
		print("probe: wording %s: pages: %s; restart key: %s" % [m, Wording.pages(), Wording.desk_name("hk:run.restart")])
	Pad.mode = was
