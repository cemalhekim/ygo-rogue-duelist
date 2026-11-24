class_name TitleScreen
extends Control
## Main menu: the web title's card carousel, same entries and order (mobile.js baseMenu), on a fixed 1920x1080 stage.
## Left/right turns the carousel (wrapping), A opens the front card, Up reaches the Close button.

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
		status.text = "v0.2.43 · Fan Experiment · EDOPro core · Progress saved on this device"
	else:
		status.text = "The game backend did not start."
	for entry in MENU:
		if entry[4] == "continue" and not has_save:
			continue
		var c := MenuCard.new().setup(entry)
		cards.append(c)
		add_child(c)
	move_child(legend, -1)
	# Start on the saved run, else on New Run (web: menuIndex).
	for i in cards.size():
		if cards[i].action == ("continue" if has_save else "characters"):
			sel = i
	_layout(true)
	legend.set_entries([["dpad", "Browse"], ["a", "Open"]])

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
		c.pos.target = Vector2(960 + d * 300 + signi(d) * 70, 600 + ad * 18)
		c.scl.target = [1.12, 0.8, 0.68, 0.6][mini(ad, 3)]
		c.tilt.target = d * 0.035
		c.fade.target = 1.0 if ad <= 2 else (0.35 if ad == 3 else 0.0)
		c.z_index = 10 - ad
		if snap:
			c.pos.value = c.pos.target; c.scl.value = c.scl.target; c.tilt.value = c.tilt.target; c.fade.value = c.fade.target
	close_button.focused = on_close

var _dialog: Modal

## A dialog over the title (Resume a saved run): it takes the pad and the legend until it closes.
func open_dialog(m: Modal) -> void:
	_dialog = m
	m.closed.connect(_on_dialog_closed.bind(m))
	add_child(m)
	move_child(legend, -1)
	legend.set_entries(m.legend_entries)
	Pad.lock()

func _on_dialog_closed(m: Modal) -> void:
	if _dialog == m:
		_dialog = null
		legend.set_entries([["dpad", "Browse"], ["a", "Open"]])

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
	if name != "a" or cards.is_empty():
		return
	if on_close:
		close_button.punch()
		Sfx.play("back")
		await get_tree().create_timer(0.15).timeout
		get_tree().quit()
		return
	cards[sel].punch()
	Sfx.play("open")
	Pad.rumble(0.3, 0.2, 0.08)
	open.emit(cards[sel].action)
