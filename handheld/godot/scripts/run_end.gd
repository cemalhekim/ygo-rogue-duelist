class_name RunEnd
extends Control
## The run's end (web renderEnding, screen 'ending'): "Run complete" or "Game over"; left the unlocks (RunEndUnlocks),
## in the middle the run summary card (RunCard, three pages), right the next steps: the next Challenge Level for the
## duelist (a new run on it, through the save slots), "Gallery unlocked!" after the secret challenge, New Run, and after
## a win the loop: "Keep this deck? Face <challenger> and start looping." (Start Looping: the champion duel) or, once
## the challenger is beaten, "Begin next loop" — or "You conquered the final loop.".
## On entering, the victory rewards still waiting after the final boss show first (RewardSlots; Continue from the title
## shows the receipt before them), then the first Level 6 win's celebration (ShadowVictory), then the achievement
## toasts (web notices()).
## Pad: up/down move between the buttons, A presses, LT/RT turn the card's pages, LB/RB the unlocks' pages, Select opens
## Settings, B returns to the title (web header Menu).
## Desk mode: hover focuses a button, a click presses it; the page arrows of the summary card (LT / RT) and of the
## unlocks (LB / RB) are clicked; the wheel turns the unlocks' pages over that column and the card's elsewhere; P opens
## Settings; a click skips a moment as A does.

signal back
signal new_run
## A new run was started on the next Challenge Level (main shows it like any new run).
signal started
signal duel
signal loop_shop
signal rewards_deck

## Opened from the title's Continue (web load-slot → go('ending')): waiting rewards show the receipt first.
var resumed := false
## The run's end has been left (another screen, or quitting): a waiting step stops.
var gone := false
var won := false
var run_card: RunCard
var unlocks: RunEndUnlocks
var legend: Legend
var toast_box: Toast
var modals: Array = []
## A full-screen moment that A skips (the Level 6 celebration, the champion's versus cut-in).
var reel: Control
var buttons: Array[GameButton] = []
var actions: Array = []
var sel := 0
var busy := false
var next_level = null
## The loop section (web .run-end-loop): its box and line; the loop button sits inside it.
var _loop_box := Rect2()
var _loop_text := ""
var _layer: Control
var _in := Spring.new(0.0, 150.0, 18.0)
var _legend_now: Array = []
var _t := 0.0
## web shadowVictoryKey: the celebration plays once per run (started_at:character) in this session.
static var celebrated := ""

func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	_layer = Control.new()
	_layer.size = Vector2(1920, 1080)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_layer)
	add_child(_layer)
	toast_box = Toast.new()
	toast_box.center = Vector2(760, 1036)
	toast_box.max_width = 1000.0
	# Under the dialogs (Modal z 50): a toast fading out never sits over an open window.
	toast_box.z_index = 45
	add_child(toast_box)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Above the full-screen moments (z 70): the live "A Skip" stays fully lit over the celebration and the cut-in.
	legend.z_index = 75
	add_child(legend)
	toast_box.avoid = legend
	build()
	_in.target = 1.0
	_enter()

func _exit_tree() -> void:
	gone = true
	for m in modals.duplicate():
		m.closed.emit()
	if reel and reel.has_signal("finished"):
		reel.finished.emit()

## (Re)builds the columns from the run (after the rewards the deck and the coins changed).
func build() -> void:
	var r := run()
	won = str(r.get("stage", "")) == "complete"
	var secret := str(r.get("secret_challenge", "")) not in ["", "<null>", "false"]
	var level := int(r.get("challenge_level", 0)) if r.get("challenge_level") != null else 0
	next_level = level + 1 if won and not secret and level >= 0 and level < 6 else null
	for n in [run_card, unlocks]:
		if n:
			n.queue_free()
	for b in buttons:
		b.queue_free()
	buttons.clear()
	actions.clear()
	unlocks = RunEndUnlocks.new().setup(r)
	unlocks.position = Vector2(40, 130)
	_layer.add_child(unlocks)
	run_card = RunCard.new().setup(r)
	run_card.position = Vector2(630, 110)
	run_card.size = Vector2(660, 880)
	_layer.add_child(run_card)
	var y := 250.0
	if next_level != null:
		_button("Challenge level %d" % next_level, "next-level", y, UIKit.PRIMARY)
		y += 150.0
	if won and secret:
		y += 70.0
	_button("New Run", "characters", y, UIKit.PRIMARY if next_level == null else Color(0, 0, 0, 0))
	y += 120.0
	_loop_box = Rect2()
	if won and not secret:
		var who := RunCard.final_challenge_name(r)
		if r.get("final_loop", false):
			_loop_text = "You conquered the final loop."
			_loop_box = Rect2(1330, y + 20, 540, 140)
		else:
			_loop_text = ("%s defeated. Keep your cards, coins and relics. Each loop adds 100 enemy ATK/DEF and 2,000 enemy LP." % who) if r.get("encore_won", false) else "Keep this deck? Face %s and start looping." % who
			_loop_box = Rect2(1330, y + 20, 540, 290)
			_button("Begin next loop" if r.get("encore_won", false) else "Start Looping", "next-loop" if r.get("encore_won", false) else "champion", y + 196, UIKit.PRIMARY)
	sel = clampi(sel, 0, buttons.size() - 1)
	_apply_focus()

func _button(label: String, action: String, y: float, tint: Color) -> void:
	var b := GameButton.make(label, Vector2(1340, y), Vector2(520, 92))
	b.font_size = 40
	# Only the recommended (first, focused by default) action is primary; a later primary request stays neutral.
	if tint == UIKit.PRIMARY and buttons.any(func(o: GameButton) -> bool: return o.tint == UIKit.PRIMARY):
		tint = Color(0, 0, 0, 0)
	b.tint = tint
	buttons.append(b)
	actions.append(action)
	_layer.add_child(b)

func _apply_focus() -> void:
	for i in buttons.size():
		buttons[i].focused = i == sel and modals.is_empty() and reel == null and not busy
	_update_legend()

func _update_legend() -> void:
	var list: Array = []
	if not modals.is_empty():
		list = modals[-1].legend_entries
	elif reel:
		list = [["a", "Skip"]]
	elif not busy:
		list.append(["a", "Choose"])
		# Only the directions that turn a page (the web's arrows show only toward a page that exists).
		if unlocks:
			var ub: Array = (["lb"] if unlocks.page > 0 else []) + (["rb"] if unlocks.page < unlocks.pages() - 1 else [])
			if not ub.is_empty():
				list.append([ub, "Unlocks", "mouse:wheel"])
		if run_card:
			var cb: Array = (["lt"] if run_card.page > 0 else []) + (["rt"] if run_card.page < RunCard.PAGES - 1 else [])
			list.append([cb, "Summary", "mouse:wheel"])
		list.append(["select", "Settings", "hk:settings"])
		list.append(["b", "Menu"])
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func toast(text: String) -> void:
	toast_box.queue_text(text)

## A game-wide notice (main.gd): queued with this screen's own toasts, in their band.
func notice(text: String) -> void:
	toast_box.queue_text(text)

func _process(dt: float) -> void:
	_t += dt
	_in.step(dt)
	_layer.modulate.a = clampf(_in.value, 0.0, 1.0)
	_layer.position.y = (1.0 - clampf(_in.value, 0.0, 1.2)) * 40.0
	_layer.queue_redraw()

static var _glows := {}

static func _glow(victory: bool) -> GradientTexture2D:
	if not _glows.has(victory):
		var g := Gradient.new()
		var c := Color(0.1, 0.45, 0.38, 0.24) if victory else Color(0.5, 0.05, 0.08, 0.28)
		g.set_color(0, c)
		g.set_color(1, Color(c, 0.0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 256
		t.height = 256
		_glows[victory] = t
	return _glows[victory]

func _draw_layer() -> void:
	# web vortex-victory / vortex-defeat: a tint that fades out toward the edges (no hard rim).
	_layer.draw_texture_rect(_glow(won), Rect2(-200, -300, 2320, 1680), false)
	var f := UIKit.font("display")
	var title := "Run complete" if won else "Game over"
	_layer.draw_string(f, Vector2(48, 92), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, UIKit.TEXT)
	var r := run()
	var name := DisplayNames.of(str(Game.character(int(r.get("character", -1))).get("name", "")))
	var text := UIKit.font("text")
	# The right column's lines (web .run-end-next): the duelist over the next-level button, the gallery note, the loop.
	if next_level != null and not buttons.is_empty():
		UIKit.draw_block(_layer, f, Rect2(1340, buttons[0].position.y - 70, 520, 60), name, 44, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var secret := str(r.get("secret_challenge", "")) not in ["", "<null>", "false"]
	if won and secret:
		UIKit.draw_block(_layer, f, Rect2(1340, 250, 520, 60), "Gallery unlocked!", 48, Color("c59cf0"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if _loop_box.size.x > 0.0:
		_layer.draw_style_box(UIKit.box(Color("1a1030"), 18, Color("6b3d8f")), _loop_box)
		UIKit.draw_block(_layer, text, Rect2(_loop_box.position + Vector2(20, 14), Vector2(_loop_box.size.x - 40, 140)), _loop_text, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)

## web go('ending') after the duel / Continue: the rewards owed after the final boss, the Level 6 celebration, then
## the achievement toasts.
func _enter() -> void:
	busy = true
	_apply_focus()
	await RunEndFlow.rewards(self)
	if gone:
		return
	await RunEndFlow.celebrate(self)
	if gone:
		return
	busy = false
	_apply_focus()
	await RunEndFlow.notices(self)

## A dialog over the run's end: it takes the pad and the legend; closing it restores the focus.
func push(m: Modal) -> void:
	if not modals.is_empty():
		modals[-1].covered = true
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	m.legend_changed.connect(_update_legend)
	add_child(m)
	move_child(legend, -1)
	Pad.lock()
	_apply_focus()

func _pop(m: Modal) -> void:
	modals.erase(m)
	if not modals.is_empty():
		modals[-1].covered = false
	_apply_focus()

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	if reel or busy or d.y == 0:
		return
	var next := clampi(sel + d.y, 0, buttons.size() - 1)
	if next != sel:
		sel = next
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_apply_focus()

func pad_button(name: String) -> void:
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if reel:
		if name == "a" and reel.has_method("skip"):
			reel.skip()
		return
	if busy:
		return
	match name:
		"a":
			buttons[sel].punch()
			RunEndFlow.act(self, str(actions[sel]))
		"lt", "rt":
			if run_card.turn(1 if name == "rt" else -1):
				Sfx.play("tick")
				Pad.rumble(0.15, 0.0, 0.04)
				_update_legend()
		"lb", "rb":
			if unlocks.turn(1 if name == "rb" else -1):
				Sfx.play("tick")
				Pad.rumble(0.15, 0.0, 0.04)
				_update_legend()
		"select":
			Sfx.play("open")
			push(SettingsWindow.new())
		"b":
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

## Desk mode: the buttons ("b:<i>"), the summary card ("card", its arrows "card:<dir>") and the unlocks column ("unl",
## its arrows "unl:<dir>"); while a moment plays, the whole stage ("reel").
func pointer_targets() -> Array:
	if reel:
		return [{"id": "reel", "rect": Rect2(0, 0, 1920, 1080)}]
	if busy or not modals.is_empty():
		return []
	var out: Array = []
	for pair in [["unl", unlocks], ["card", run_card]]:
		var c: Control = pair[1]
		var t := c.get_global_transform()
		out.append({"id": pair[0], "rect": t * Rect2(Vector2.ZERO, c.size)})
		for dir in c.pagers:
			out.append({"id": "%s:%d" % [pair[0], dir], "rect": t * (c.pagers[dir] as Rect2), "hot": true})
	for i in buttons.size():
		out.append({"id": "b:%d" % i, "rect": buttons[i].stage_rect()})
	return out

func pointer_focus(id: Variant) -> void:
	if not str(id).begins_with("b:"):
		return
	var i := int(str(id).substr(2))
	if i != sel:
		sel = i
		Sfx.play("tick")
		_apply_focus()

## The page arrows turn their pages; the wheel over the unlocks turns theirs (LB / RB); a click on the columns does
## nothing.
func pointer_click(id: Variant, button: MouseButton) -> bool:
	var parts := str(id).split(":")
	if not parts[0] in ["unl", "card"]:
		return false
	var dir := 0
	if parts.size() > 1 and button == MOUSE_BUTTON_LEFT:
		dir = int(parts[1])
	elif button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		dir = -1 if button == MOUSE_BUTTON_WHEEL_UP else 1
	if dir != 0:
		if parts[0] == "unl":
			pad_button("lb" if dir < 0 else "rb")
		else:
			pad_button("lt" if dir < 0 else "rt")
	return button == MOUSE_BUTTON_LEFT or dir != 0

## The wheel turns the summary card's pages (over the unlocks: theirs, see pointer_click).
func pointer_pages() -> bool:
	return reel == null and not busy

func hotkey(action: String) -> bool:
	if action != "settings" or reel or busy:
		return false
	pad_button("select")
	return true
