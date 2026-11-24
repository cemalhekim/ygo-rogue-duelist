extends Control
## Screen host: shows one screen at a time and gives it the controller.

var current: Control

func _ready() -> void:
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_HIDDEN)
	show_title()

func show_title() -> void:
	var t := TitleScreen.new()
	t.open.connect(_on_open)
	_swap(t)

func show_characters() -> void:
	var s := CharacterSelect.new()
	s.back.connect(show_title)
	s.started.connect(show_run)
	_swap(s)

## After `new` (web beginNew): a run with packs to open starts in the pack opening theatre (web openDraftPack(0));
## a fixed deck (Copycat, the Dueling Engine's standard variant) skips it. The deck editor and the route map are not
## built yet: the placeholder names the run instead.
func show_run() -> void:
	var run: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	var packs: Array = run.get("packs") if run.get("packs") is Array else []
	var ids: Array = run.get("pack_ids") if run.get("pack_ids") is Array else []
	if packs.is_empty() or ids.size() < packs.size() or _fixed_deck(run):
		var p := show_placeholder()
		# web showStartingDeck(): a deck-building run without packs starts from a preconstructed deck.
		if not _fixed_deck(run) and packs.is_empty() and str(run.get("engine_deck", "")) not in ["", "<null>"]:
			p.open_dialog(StartingDeckDialog.new(str(run.engine_deck)))
		return
	var list: Array = []
	for i in packs.size():
		list.append({"id": str(ids[i]), "cards": packs[i]})
	var theatre := PackTheatre.new(list)
	theatre.done.connect(show_placeholder)
	_swap(theatre)

func show_placeholder() -> RunPlaceholder:
	var p := RunPlaceholder.new()
	p.back.connect(show_title)
	_swap(p)
	return p

## deck-minimum.js fixedDeck(): Copycat, or the Dueling Engine without its variant, plays a deck it does not build.
func _fixed_deck(run: Dictionary) -> bool:
	var c := Game.character(int(run.get("character", -1)))
	return bool(c.get("copycat", false)) or (bool(c.get("engine_deck", false)) and not run.get("variant", 0))

func _swap(next: Control) -> void:
	if current:
		current.queue_free()
	current = next
	add_child(next)
	Pad.screen = next
	Pad.lock()

func _on_open(action: String) -> void:
	match action:
		"characters":
			show_characters()
		_:
			print("open ", action)
