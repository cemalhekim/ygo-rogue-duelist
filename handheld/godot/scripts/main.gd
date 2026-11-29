extends Control
## Screen host: shows one screen at a time and gives it the controller.

var current: Control

## Messages for whichever screen shows (Game.notice), above every screen in the foot band (see _ready / _swap).
var _notices: Toast

func _ready() -> void:
	# Full screen or windowed as the player left it (F11 / Alt+Enter), unless started with --windowed.
	WindowMode.apply_saved(get_tree())
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_HIDDEN)
	# The pixel look's grid follows the stage when the window changes size.
	get_tree().root.size_changed.connect(PixelArt.resized)
	_notices = Toast.new()
	# The foot band left of the legend (Toast.avoid), under every focusable control, pager and window of the screens;
	# on the title above its status line. A screen whose own toasts use that band takes the notice into its own queue.
	_notices.max_width = 1000.0
	_notices.z_index = 90
	add_child(_notices)
	Game.notice.connect(_notice)
	show_title()

func show_title() -> void:
	var t := TitleScreen.new()
	t.open.connect(_on_open.bind(t))
	_swap(t)

func show_characters() -> void:
	var s := CharacterSelect.new()
	s.back.connect(show_title)
	s.started.connect(show_run)
	_swap(s)

## After `new` (web beginNew): a fixed deck (Copycat, the Dueling Engine's standard variant) goes to the route map;
## every other run goes to the deck editor, through the pack opening
## theatre when it has packs to open (web openDraftPack(0)), else with the Starting deck window over it.
func show_run() -> void:
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	var packs: Array = run.get("packs") if run.get("packs") is Array else []
	var ids: Array = run.get("pack_ids") if run.get("pack_ids") is Array else []
	if DeckRules.fixed(run):
		show_route_map()
		return
	if packs.is_empty() or ids.size() < packs.size():
		var editor := show_deck_editor()
		# web showStartingDeck(): a deck-building run without packs starts from a preconstructed deck.
		if packs.is_empty() and str(run.get("engine_deck", "")) not in ["", "<null>"]:
			# An unknown deck id (content without it) opens nothing rather than an empty window.
			var starting := StartingDeckDialog.new(str(run.engine_deck))
			if not starting.deck.is_empty():
				editor.open_dialog(starting)
			else:
				starting.free()
		return
	var list: Array = []
	for i in packs.size():
		list.append({"id": str(ids[i]), "cards": packs[i]})
	var theatre := PackTheatre.new(list)
	theatre.done.connect(show_deck_editor)
	_swap(theatre)

## The draft stage (web go('draft')): B returns to the title, Next duel to the route map, whose B comes back here (web
## screenBack from routes to the previous draft screen). Between duels (stage shop) the editor's B is "Back to shop"
## (web header button), or "Back to rewards" while the victory rewards wait (web reward-deck / reward-return), and Next
## duel with rewards waiting goes back to them (web go('routes') refuses while reward_slots are pending). At the run's
## end (the final boss's rewards) both go back to the run's end.
func show_deck_editor() -> DeckEditor:
	var e := DeckEditor.new()
	e.restarted.connect(show_run)
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	var stage := str(run.get("stage", ""))
	if stage == "shop":
		e.back_label = "Back to rewards" if _rewards_pending() else "Back to shop"
		e.back.connect(show_shop)
		e.next_duel.connect(func(): show_shop() if _rewards_pending() else show_route_map(show_deck_editor))
	elif stage in ["complete", "gameover"]:
		# The final boss's rewards opened the editor (web reward-deck → reward-return → go('ending')).
		e.back_label = "Back to rewards" if _rewards_pending() else "Back"
		e.back.connect(show_run_end)
		e.next_duel.connect(show_run_end)
	else:
		e.back.connect(show_title)
		e.next_duel.connect(func(): show_route_map(show_deck_editor))
	_swap(e)
	return e

func _rewards_pending() -> bool:
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	return run.get("reward_slots") is Dictionary and run.reward_slots.get("pending", false)

## The shop between duels (web go('shop')): its victory rewards and choices first; Start goes to the route map (whose
## B / Back to shop returns here), Select to the deck editor, B to the title; the shopkeeper's secret starts its duel.
func show_shop(resumed: bool = false) -> ShopScreen:
	var s := ShopScreen.new()
	s.resumed = resumed
	s.back.connect(show_title)
	s.next_duel.connect(func(): show_route_map(show_shop))
	s.edit_deck.connect(show_deck_editor)
	s.rewards_deck.connect(show_deck_editor)
	s.secret_duel.connect(func(): show_duel(false))
	_swap(s)
	return s

## The route map (web go('routes')). B returns to `back_to` (the deck editor it came from), else to the title (web: the
## header's Menu); Select opens the deck editor; a started duel goes to the duel screen.
func show_route_map(back_to: Callable = Callable()) -> RouteMap:
	var m := RouteMap.new()
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	m.back_label = ("Back to shop" if back_to == Callable(self, "show_shop") else "Back") if back_to.is_valid() else "Menu"
	# Between duels the header keeps "Back to shop" (web renderRoutes: stage shop).
	if str(run.get("stage", "")) == "shop":
		m.shop_back.connect(show_shop)
	m.back.connect(back_to if back_to.is_valid() else show_title)
	m.edit_deck.connect(show_deck_editor)
	m.duel_started.connect(func(): show_duel(false))
	m.restarted.connect(show_run)
	_swap(m)
	return m

## The duel (web startDuel): a new duel after the map's versus cut-in, or the saved one (`resume`, Continue on a run in
## stage duel). Leaving saves the duel and returns to the title; a duel that cannot start returns to the map with the
## reason (web: toast, then the routes screen); a finished duel goes on to the run's next stage.
func show_duel(resume: bool) -> DuelScreen:
	var d := DuelScreen.new()
	d.resume = resume
	d.left.connect(show_title)
	d.restarted.connect(show_run)
	# Between duels (stage shop) the map keeps "Back to shop".
	d.failed.connect(func(message: String):
		var in_shop: bool = Game.state.get("run") is Dictionary and str(Game.state.run.get("stage", "")) == "shop"
		show_route_map(show_shop if in_shop else Callable()).toast(message))
	# web completeDuel: after "finish" a secret challenge returns to the title, every other run goes on to its next
	# stage (the shop, or the run's end).
	d.finished.connect(_after_duel)
	_swap(d)
	return d

## web completeDuel's routing: a secret challenge returns to the title; every other run goes on to its next stage: the
## shop (with the victory rewards), or the run's end (complete / gameover).
func _after_duel(to: String, note: String, _won: bool) -> void:
	if to == "title":
		show_title()
		return
	if Game.state.get("run") is Dictionary and str(Game.state.run.get("stage", "")) == "shop":
		var s := show_shop()
		if note != "":
			s.toast(note)
		return
	show_run_end()

## The run's end (web go('ending')): New Run goes to the duelists, a run on the next level starts like any new run, the
## champion's duel and the next loop's shop follow the run, B returns to the title.
func show_run_end(resumed: bool = false) -> RunEnd:
	var e := RunEnd.new()
	e.resumed = resumed
	e.back.connect(show_title)
	e.new_run.connect(show_characters)
	e.started.connect(show_run)
	e.duel.connect(func(): show_duel(false))
	e.loop_shop.connect(show_shop)
	e.rewards_deck.connect(show_deck_editor)
	_swap(e)
	return e

func _swap(next: Control) -> void:
	if current:
		current.queue_free()
	current = next
	# Before the screen starts: a window it opens at once (the rewards) plays its own music over the screen's.
	Music.play(Music.for_screen(next))
	add_child(next)
	_notices.avoid = next.get("legend") if next.get("legend") is Legend else null
	_notices.center = Vector2(960, 950) if next is TitleScreen else Vector2(700, 1036)
	# A screen with its own queue in the foot band takes over the notices still showing or waiting, so two toasts never
	# sit on top of each other.
	if next.has_method("notice"):
		for text in _notices.take_all():
			next.notice(text)
	Pad.screen = next
	Pad.lock()

## Game.notice: queued after the screen's own messages when its toasts sit in the same band, else in main's own queue.
func _notice(text: String) -> void:
	if current and current.has_method("notice"):
		current.notice(text)
	else:
		_notices.queue_text(text)

func _on_open(action: String, title: TitleScreen) -> void:
	match action:
		"characters":
			show_characters()
		"continue":
			var d := SlotDialog.new(true)
			d.chosen.connect(_resume.bind(d))
			title.open_dialog(d)
		"settings":
			title.open_dialog(SettingsWindow.new())
		_:
			# Online, Cosmetics, Watch CPU duel, Collection, Stats, Gallery: one panel names the feature.
			title.open_dialog(NotBuiltDialog.new(title.cards[title.sel].label))

## web load-slot: select the slot, then the screen of the run's stage: the deck editor (draft), the duel (duel, resumed
## from its saved responses), the shop (shop: its rewards, shadow relic choice and windows), the run's end (complete,
## gameover).
func _resume(slot: int, _occupied: bool, dialog: SlotDialog) -> void:
	dialog.busy = true
	await Game.command("select-slot", slot, true)
	dialog.busy = false
	if not Game.last_ok or not Game.state.get("run") is Dictionary:
		dialog.status = Game.last_error if not Game.last_ok and Game.last_error != "" else "This slot has no valid saved run."
		return
	var stage := str(Game.state.run.get("stage", ""))
	if stage == "draft":
		show_deck_editor()
	elif stage == "duel":
		show_duel(true)
	elif stage == "shop":
		show_shop(true)
	elif stage in ["complete", "gameover"]:
		show_run_end(true)
	elif stage == "routes":  # Deliberate guard: solo runs never save this stage today; the web's go(stage) would map it.
		show_route_map()
	else:
		dialog.status = "This slot has no valid saved run."
