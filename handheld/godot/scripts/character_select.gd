class_name CharacterSelect
extends Control
## Character select (web renderCharacters / showRunSlots / beginNew): the roster on the left, the focused duelist's
## details on the right, then a save slot dialog that starts the run.
## Focus areas: "roster" (D-pad in the grid), "variant" (RB; left/right picks, A confirms), "start" (START RUN).
## A on a tile goes to START RUN, A on START RUN or Start opens the slot dialog, LB returns to the roster, B to the title.

signal back
signal started

const COLS := 6
const ROSTER := Rect2(32, 32, 1206, 956)
const GAP := 12.0

var tiles: Array[PortraitTile] = []
var sel := 0
var area := "roster"
var variants := {}
var panel: DuelistPanel
var legend: Legend
var modals: Array[Modal] = []
var _legend_now: Array = []
var _starting := false
## Entrance: the roster fades in and the details panel slides in from the right.
var _in := Spring.new(0.0, 170.0, 20.0)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = Backend.texture("assets/character-select-background.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.size = Vector2(1920, 1080)
	bg.modulate = Color(0.45, 0.55, 0.6)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PixelArt.attach(bg)
	add_child(bg)
	var playable: Array = Game.content.get("playable", [])
	var rows := ceili(playable.size() / float(COLS))
	var tw := (ROSTER.size.x - GAP * (COLS - 1)) / COLS
	var th := minf(tw * 0.75, (ROSTER.size.y - GAP * (rows - 1)) / rows)
	for n in playable.size():
		var at := ROSTER.position + Vector2((n % COLS) * (tw + GAP), (n / COLS) * (th + GAP))
		var tile := PortraitTile.new().setup(int(playable[n]), at, Vector2(tw, th))
		tiles.append(tile)
		add_child(tile)
	PortraitTile.share_face(tiles, tw - 14)
	panel = DuelistPanel.new()
	panel.position = Vector2(1268, 24)
	add_child(panel)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	_refresh()

func _process(dt: float) -> void:
	_in.target = 1.0
	_in.step(dt)
	var k := clampf(_in.value, 0.0, 1.0)
	for t in tiles:
		t.modulate.a = k
	panel.modulate.a = k
	panel.position.x = 1268.0 + (1.0 - float(_in.value)) * 90.0

func _index() -> int:
	return tiles[sel].index if sel < tiles.size() else 0

func _refresh() -> void:
	if tiles.is_empty():
		return
	var i := _index()
	panel.show_duelist(i, int(variants.get(i, 0)))
	for n in tiles.size():
		tiles[n].focused = area == "roster" and n == sel and modals.is_empty()
		tiles[n].selected = n == sel
	for n in 2:
		panel.variant_buttons[n].focused = area == "variant" and n == panel.variant and modals.is_empty()
	panel.start_button.focused = area == "start" and modals.is_empty()
	if not modals.is_empty():
		_set_legend(modals[-1].legend_entries)
		return
	var list: Array = []
	if area != "roster" or not panel.locked:
		list.append(["a", "Choose"])
	if area != "roster":
		list.append(["lb", "Roster"])
	if panel.has_alternate and area != "variant":
		list.append(["rb", "Variants"])
	if not panel.locked:
		list.append(["start", "Start run"])
	list.append(["b", "Back"])
	_set_legend(list)

func _set_legend(list: Array) -> void:
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func _focus(next_area: String) -> void:
	if next_area == area:
		return
	area = next_area
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_refresh()

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	match area:
		"roster":
			var col := sel % COLS + d.x
			var next := sel + d.x + d.y * COLS
			if col < 0 or col >= COLS or next < 0 or next >= tiles.size():
				return
			sel = next
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			_refresh()
		"variant":
			if d.x != 0:
				var v := clampi(panel.variant + d.x, 0, 1 if panel.alternate_open else 0)
				if v != panel.variant:
					variants[_index()] = v
					Sfx.play("tick")
					Pad.rumble(0.15, 0.0, 0.04)
					_refresh()
			elif d.y < 0:
				_focus("roster")
			elif d.y > 0 and not panel.locked:
				_focus("start")
		"start":
			if d.y < 0:
				_focus("variant" if panel.has_alternate else "roster")
			elif d.x < 0:
				_focus("roster")

func pad_button(name: String) -> void:
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	match name:
		"a":
			if area == "roster":
				if not panel.locked:
					tiles[sel].scl.kick(-2.0)
					_focus("start")
			elif area == "variant":
				panel.variant_buttons[panel.variant].punch()
				Sfx.play("press")
				Pad.rumble(0.3, 0.2, 0.08)
				area = "start" if not panel.locked else "roster"
				_refresh()
			else:
				_open_slots()
		"start":
			_open_slots()
		"rb":
			if panel.has_alternate:
				_focus("variant")
		"lb":
			_focus("roster")
		"b":
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

func _open_slots() -> void:
	if panel.locked:
		return
	panel.start_button.punch()
	Pad.rumble(0.3, 0.2, 0.08)
	var dialog := SlotDialog.new()
	dialog.chosen.connect(_on_slot)
	_push(dialog)

func _on_slot(slot: int, occupied: bool) -> void:
	if not occupied:
		_begin(slot, false)
		return
	var confirm := ConfirmDialog.new("Replace saved run?", "Replace the run in slot %d? Your other slots will be kept." % slot, "Replace this run")
	confirm.confirmed.connect(_begin.bind(slot, true))
	_push(confirm)

func _push(m: Modal) -> void:
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	add_child(m)
	move_child(legend, -1)
	Pad.lock()
	_refresh()

func _pop(m: Modal) -> void:
	modals.erase(m)
	_refresh()

## One new run per pick (web beginNew): every open dialog ignores input until the backend answers.
func _begin(slot: int, replace: bool) -> void:
	if _starting:
		return
	_starting = true
	for m in modals:
		m.busy = true
	var top: Modal = modals[-1]
	top.status = "Starting run…"
	var i := _index()
	await Game.command("new", {"character": i, "level": Game.remembered_level(i), "variant": panel.variant, "slot": slot, "replace": replace}, true)
	_starting = false
	if Game.last_ok and Game.state.get("run") is Dictionary:
		started.emit()
		return
	# Feedback goes to the dialog the player is looking at (the replace confirmation when replacing).
	for m in modals:
		m.busy = false
	top.status = Game.last_error if Game.last_error != "" else "The run could not be started."
