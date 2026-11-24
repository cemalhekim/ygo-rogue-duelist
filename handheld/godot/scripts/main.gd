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

## After `new` (web beginNew): a fixed deck (Copycat, the Dueling Engine's standard variant) goes to the route map
## (not built yet: the placeholder names the run); every other run goes to the deck editor, through the pack opening
## theatre when it has packs to open (web openDraftPack(0)), else with the Starting deck window over it.
func show_run() -> void:
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	var packs: Array = run.get("packs") if run.get("packs") is Array else []
	var ids: Array = run.get("pack_ids") if run.get("pack_ids") is Array else []
	if DeckRules.fixed(run):
		show_placeholder()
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

## The draft stage (web go('draft')): B returns to the title, Next duel to the route map (the placeholder for now),
## whose B comes back here (web screenBack from routes to the previous draft screen).
func show_deck_editor() -> DeckEditor:
	var e := DeckEditor.new()
	e.back.connect(show_title)
	e.next_duel.connect(func(): show_placeholder(show_deck_editor))
	_swap(e)
	return e

## The route map's stand-in. B returns to `back_to` (the title, or the deck editor it came from).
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

## web load-slot: select the slot, then the screen of the run's stage. Only the draft stage (the deck editor) is built;
## the other stages show the placeholder until their screens arrive.
func _resume(slot: int, _occupied: bool, dialog: SlotDialog) -> void:
	dialog.busy = true
	await Game.command("select-slot", slot)
	dialog.busy = false
	if not Game.last_ok or not Game.state.get("run") is Dictionary:
		dialog.status = "This slot has no valid saved run."
		return
	if str(Game.state.run.get("stage", "")) == "draft":
		show_deck_editor()
	else:
		show_placeholder()
