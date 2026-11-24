extends Control
## Screen host: shows one screen at a time and gives it the controller.

var current: Control

func _ready() -> void:
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_HIDDEN)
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
			editor.open_dialog(StartingDeckDialog.new(str(run.engine_deck)))
		return
	var list: Array = []
	for i in packs.size():
		list.append({"id": str(ids[i]), "cards": packs[i]})
	var theatre := PackTheatre.new(list)
	theatre.done.connect(show_deck_editor)
	_swap(theatre)

## The draft stage (web go('draft')): B returns to the title, Next duel to the route map, whose B comes back here (web
## screenBack from routes to the previous draft screen).
func show_deck_editor() -> DeckEditor:
	var e := DeckEditor.new()
	e.back.connect(show_title)
	e.next_duel.connect(func(): show_route_map(show_deck_editor))
	_swap(e)
	return e

## The route map (web go('routes')). B returns to `back_to` (the deck editor it came from), else to the title (web: the
## header's Menu); Select opens the deck editor; a started duel goes to the duel screen.
func show_route_map(back_to: Callable = Callable()) -> RouteMap:
	var m := RouteMap.new()
	m.back_label = "Back" if back_to.is_valid() else "Menu"
	m.back.connect(back_to if back_to.is_valid() else show_title)
	m.edit_deck.connect(show_deck_editor)
	m.duel_started.connect(func(): show_duel(false))
	_swap(m)
	return m

## The duel (web startDuel): a new duel after the map's versus cut-in, or the saved one (`resume`, Continue on a run in
## stage duel). Leaving saves the duel and returns to the title; a duel that cannot start returns to the map with the
## reason (web: toast, then the routes screen); a finished duel goes on to the run's next stage.
func show_duel(resume: bool) -> DuelScreen:
	var d := DuelScreen.new()
	d.resume = resume
	d.left.connect(show_title)
	d.failed.connect(func(message: String): show_route_map().toast(message))
	# web completeDuel: after "finish" a secret challenge returns to the title, every other run goes on to its next
	# stage (shop or ending), whose screens are not built yet.
	d.finished.connect(_after_duel)
	_swap(d)
	return d

## web completeDuel's routing: a secret challenge returns to the title; every other run goes on to its next stage
## (shop, ending), not built yet: the stand-in names the duel's result and that stage.
func _after_duel(to: String, note: String, won: bool) -> void:
	if to == "title":
		show_title()
		return
	var p := show_placeholder()
	p.heading = "Duel won" if won else "Duel lost"
	p.note = "The next screen (%s) is not in this build yet." % str(Game.state.run.get("stage", "?")) if Game.state.get("run") is Dictionary else "The next screen is not in this build yet."
	if note != "":
		p.toast(note)

## The stand-in for the screens not built yet. B returns to `back_to` (the title by default).
func show_placeholder(back_to: Callable = Callable()) -> RunPlaceholder:
	var p := RunPlaceholder.new()
	p.back.connect(back_to if back_to.is_valid() else show_title)
	_swap(p)
	return p

func _swap(next: Control) -> void:
	if current:
		current.queue_free()
	current = next
	add_child(next)
	Pad.screen = next
	Pad.lock()

func _on_open(action: String, title: TitleScreen) -> void:
	match action:
		"characters":
			show_characters()
		"continue":
			var d := SlotDialog.new(true)
			d.chosen.connect(_resume.bind(d))
			title.open_dialog(d)
		_:
			print("open ", action)

## web load-slot: select the slot, then the screen of the run's stage: the deck editor (draft), the duel (duel, resumed
## from its saved responses); the other stages (shop, ending) show the placeholder until their screens arrive.
func _resume(slot: int, _occupied: bool, dialog: SlotDialog) -> void:
	dialog.busy = true
	await Game.command("select-slot", slot, true)
	dialog.busy = false
	if not Game.last_ok or not Game.state.get("run") is Dictionary:
		dialog.status = "This slot has no valid saved run."
		return
	var stage := str(Game.state.run.get("stage", ""))
	if stage == "draft":
		show_deck_editor()
	elif stage == "duel":
		show_duel(true)
	elif stage == "routes":  # Deliberate guard: solo runs never save this stage today; the web's go(stage) would map it.
		show_route_map()
	else:
		show_placeholder()
