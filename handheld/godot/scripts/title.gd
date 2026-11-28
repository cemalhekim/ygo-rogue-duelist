class_name TitleScreen
extends Control
## Main menu: the web title's card carousel, same entries and order (mobile.js baseMenu, filtered as renderTitle does:
## no Tutorial or Achievements card, Watch CPU duel once unlocked, Continue while a slot holds a run, Gallery once
## unlocked), on a fixed 1920x1080 stage. Left/right turns the carousel (wrapping), A opens the front card, Up reaches the
## Close button, B asks "Quit game?" (a handheld has no window close button).
## Desk mode: a click on a side card turns it to the front, a click on the front card opens it, the pointer on a side
## card lifts it; hotkeys title.prev / title.next turn the carousel, settings opens Settings.

const MENU := [
	["Online", 14731897, "spell", "Tag Duels · Draft Duels · Ultimate Collector", "online"],
	["Continue", 30834988, "trap", "Return to your saved journey.", "continue"],
	["New Run", 71625222, "effect", "Choose a duelist. Draft a new beginning.", "characters"],
	["Cosmetics", 38033121, "effect", "Duel Looks and card sleeves.", "cosmetics"],
	["Settings", 23171610, "spell", "Adjust audio, visuals, gameplay, and data-sharing settings.", "settings"],
	["Watch CPU duel", 28566710, "trap", "Observe and test two opponent AIs.", "cpu"],
	["Collection", 75500286, "spell", "Every card, booster and relic.", "collection"],
	["Stats", 67048711, "spell", "Your device, worldwide and character records.", "stats"],
	["Achievements", 32012841, "normal", "Your feats and lifetime progress.", "achievements"],
	["Tutorial", 91595718, "spell", "Learn the field, shops and controls.", "tutorial"],
]

signal open(action: String)

var cards: Array[MenuCard] = []
var sel := 0
var on_close := false
var legend: Legend
var close_button: GameButton
var logo: TextureRect
var status: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	logo = TextureRect.new()
	logo.texture = Backend.texture("assets/rogue-duelist-logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(960 - 300, 24)
	logo.size = Vector2(600, 190)
	PixelArt.attach(logo)
	add_child(logo)
	close_button = GameButton.make("✕", Vector2(1812, 28), Vector2(80, 80))
	add_child(close_button)
	status = Label.new()
	status.add_theme_font_override("font", UIKit.font("text"))
	status.add_theme_font_size_override("font_size", 22)
	status.add_theme_color_override("font_color", UIKit.MUTED)
	status.position = Vector2(32, 1036)
	status.text = "Connecting…"
	add_child(status)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	Game.load_content()
	await Game.command("init")
	var has_save := false
	if Game.last_ok:
		for s in Game.state.get("slots", []):
			has_save = has_save or bool(s.get("occupied", false))
		status.text = "v%s%s · Fan Experiment · EDOPro core · Progress saved on this device" % [Game.version(), _completion()]
	else:
		status.text = "The game backend did not start."
	var profile := Game.profile()
	var entries: Array = MENU.filter(func(e): return not e[4] in ["tutorial", "achievements"] \
			and (e[4] != "cpu" or profile.get("cpu_viewer_unlocked", false)) and (e[4] != "continue" or has_save))
	if profile.get("gallery_unlocked", false):
		entries.append(["Gallery", 75500286, "spell", "Under construction", "gallery", "assets/Meerkat.png"])
	for entry in entries:
		var c := MenuCard.new().setup(entry)
		cards.append(c)
		add_child(c)
	move_child(legend, -1)
	# Start on the saved run, else on New Run (web: menuIndex).
	for i in cards.size():
		if cards[i].action == ("continue" if has_save else "characters"):
			sel = i
	_layout(true)
	legend.set_entries(LEGEND)

const LEGEND := [["dpad", "Browse"], ["a", "Open"], ["b", "Quit"]]

## web titleCompletion(): the share of achievements done, " · n% complete" (none without achievements).
func _completion() -> String:
	var all: Array = (Game.state.get("achievements", []) as Array).filter(func(a): return a is Dictionary and not a.get("testing", false))
	if all.is_empty():
		return ""
	var done := all.filter(func(a): return a.get("done", false)).size()
	return " · %d%% complete" % floori(100.0 * done / all.size())

func _wrap(d: int) -> int:
	var n := cards.size()
	d = ((d % n) + n) % n
	return d - n if d > n / 2 else d

func _layout(snap := false) -> void:
	for i in cards.size():
		var c := cards[i]
		var d := _wrap(i - sel)
		var ad := absi(d)
		c.front = d == 0 and not on_close
		# Task 8F: every card rests at scale 1.0 and unrotated (its blocks and text on the PX grid); depth is shown by
		# spacing, a small drop and fading, not by scaling. Springs still glide between these rests.
		c.pos.target = Vector2(960 + d * 330 + signi(d) * 40, 600 + ad * 18)
		c.scl.target = 1.0
		c.tilt.target = 0.0
		c.fade.target = [1.0, 0.85, 0.5, 0.0][mini(ad, 3)]
		c.z_index = 10 - ad
		if snap:
			c.pos.value = c.pos.target; c.scl.value = c.scl.target; c.tilt.value = c.tilt.target; c.fade.value = c.fade.target
	close_button.focused = on_close

var _dialog: Modal

## A dialog over the title (Resume a saved run): it takes the pad and the legend until it closes.
func open_dialog(m: Modal) -> void:
	_dialog = m
	# The title under a dialog is a covered layer: no live focus frame on its card or close button.
	for c in cards:
		c.front = false
	close_button.focused = false
	m.closed.connect(_on_dialog_closed.bind(m))
	m.legend_changed.connect(func(): legend.set_entries(m.legend_entries))
	add_child(m)
	move_child(legend, -1)
	legend.set_entries(m.legend_entries)
	Pad.lock()

func _on_dialog_closed(m: Modal) -> void:
	if _dialog == m:
		_dialog = null
		legend.set_entries(LEGEND)
		_layout()

func _process(_dt: float) -> void:
	var over = Pointer.hovered(self)
	for i in cards.size():
		cards[i].hover = over is int and over == i

## Desk mode: the visible cards (nearest the front last) and the close button.
func pointer_targets() -> Array:
	var list: Array = []
	var order: Array = range(cards.size()).filter(func(i): return cards[i].fade.target > 0.1)
	order.sort_custom(func(a, b): return cards[a].z_index < cards[b].z_index)
	for i in order:
		list.append({"id": i, "rect": Rect2(cards[i].pos.target - MenuCard.SIZE / 2, MenuCard.SIZE)})
	list.append({"id": "close", "rect": close_button.stage_rect()})
	return list

## The close button takes the focus as Up does; on a card the focus goes back to the carousel as Down does (the
## carousel itself turns only on a click, so the cards never slide away under a resting pointer).
func pointer_focus(id: Variant) -> void:
	if cards.is_empty():
		return
	if id is String:
		if not on_close:
			pad_dir(Vector2i(0, -1))
	elif on_close:
		pad_dir(Vector2i(0, 1))

## A click on a side card turns it to the front (as left / right would); the front card falls through to A.
func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT or not id is int or id == sel:
		return false
	sel = id
	on_close = false
	Sfx.play("tick")
	_layout()
	return true

func hotkey_scope() -> String:
	return "title"

func hotkey(action: String) -> bool:
	if cards.is_empty():
		return false
	match action:
		"title.prev", "title.next":
			on_close = false
			pad_dir(Vector2i(-1 if action == "title.prev" else 1, 0))
			return true
		"settings":
			Sfx.play("open")
			open.emit("settings")
			return true
	return false

func pad_dir(d: Vector2i) -> void:
	if _dialog:
		_dialog.pad_dir(d)
		return
	if cards.is_empty():
		return
	if on_close:
		if d.y > 0:
			on_close = false
			Sfx.play("tick")
			_layout()
		return
	if d.y < 0:
		on_close = true
		Sfx.play("tick")
		_layout()
		return
	if d.x != 0:
		sel = (sel + d.x + cards.size()) % cards.size()
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_layout()

func pad_button(name: String) -> void:
	if _dialog:
		_dialog.pad_button(name)
		return
	if name == "b":
		_ask_quit()
		return
	if name != "a" or cards.is_empty():
		return
	if on_close:
		# web close-game: the ✕ closes the game at once.
		close_button.punch()
		Sfx.play("back")
		_quit()
		return
	cards[sel].punch()
	Sfx.play("open")
	Pad.rumble(0.3, 0.2, 0.08)
	open.emit(cards[sel].action)

## B on the title: "Quit game?" (web closeGame, behind one deliberate step since B is also the back button).
func _ask_quit() -> void:
	Sfx.play("back")
	var sure := ConfirmDialog.new("Quit game?", "Your progress is saved on this device.", "Quit game")
	# An irreversible choice takes a deliberate step (as Surrender): Cancel sits first and holds the focus.
	sure.cancel_first()
	sure.confirmed.connect(_quit)
	open_dialog(sure)

func _quit() -> void:
	if _dialog:
		_dialog.busy = true
	# The players let go of their streams first and the audio server gets a mix to free them (a stream still held at
	# exit leaks), then the host stops and the game quits.
	Sfx.release()
	Music.release()
	await get_tree().create_timer(0.12).timeout
	Backend.shutdown()
	get_tree().quit()
