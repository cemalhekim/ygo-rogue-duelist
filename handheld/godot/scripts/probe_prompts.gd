class_name ProbePrompts
extends RefCounted
## The probe's prompt-screen steps (development; split from probe_duel.gd). They set up debug duels that raise a
## given engine prompt; the prompt itself is then answered with pad presses (probe input steps).
##   duel:deal=<draws>|<filler>|<their codes>[|<extra>]  debug only, answers not saved: a duel whose Deck is the
##                       filler code with the listed codes on top in draw order (the engine draws from the top and
##                       does not shuffle a debug Deck), the opponent's Deck cycling through their codes, your Extra Deck
##                       the listed codes
##   duel:do=<label>     answers your prompt with the engine's choice whose label starts with <label> (set-up moves:
##                       "Summon · Celtic Guardian", "Set · Trap Hole", "End turn"), through the duel loop
##   duel:seekui=<type>  plays on with the engine's own choices until a prompt window of that type is open
##                       (15 card, 16 chain, 18 place, 19 position, …); seekui=16=<name>: a chain window offering
##                       that card; at most 300 answers
##   duel:saving         plays on with the engine's own choices until the duel is over (the end overlay shows); a
##                       following quit drains the end-of-duel save against a host that has already left

const STEPS := ["deal", "do", "seekui", "saving"]

var tree: SceneTree

func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree

static func handles(what: String) -> bool:
	return what.split("=")[0] in STEPS

func run(what: String) -> void:
	var screen = Pad.screen
	if not screen is DuelScreen:
		push_error("probe: duel step outside the duel screen")
		return
	var session: DuelSession = screen.session
	var flow: DuelFlow = screen.flow
	var arg := what.substr(what.find("=") + 1)
	if what.begins_with("deal="):
		await _yours(screen)
		var parts := arg.split("|")
		var draws := _codes(parts[0])
		var filler := int(parts[1])
		var deck: Array = []
		for i in 40 - draws.size():
			deck.append(filler)
		for i in range(draws.size() - 1, -1, -1):
			deck.append(draws[i])
		var other := _codes(parts[2])
		var theirs: Array = []
		for i in 40:
			theirs.append(other[i % other.size()])
		var extra := _codes(parts[3]) if parts.size() > 3 else []
		await Backend.duel("destroy")
		var s = await Backend.duel("start", [deck, theirs, 8000, 8000, 5, 1234, extra, [], "", 5])
		if not s is Dictionary:
			push_error("probe: debug duel did not start: " + Backend.last_error)
			return
		for m in screen.modals.duplicate():
			m.close()
		session.unsaved = true
		session.snap = s
		await session._read_extras()
		screen.sync()
		await flow.restart()
		print("probe: dealt ", session.hand(0).map(func(c): return Game.card(int(c.get("code", 0))).get("name", "")))
	elif what.begins_with("do="):
		if not await _yours(screen):
			return
		var choices = await Backend.duel("choices")
		for c in choices if choices is Array else []:
			var label := str(c.get("label", ""))
			# A chain window names its choices "Chain · <card>" once a chain is open.
			if label.begins_with(arg) or label.begins_with(arg.replace("Activate · ", "Chain · ")):
				print("probe: do ", c.label)
				await flow.answer(c.response)
				return
		push_error("probe: no choice %s among %s" % [arg, (choices if choices is Array else []).map(func(c): return c.get("label", ""))])
	elif what.begins_with("seekui="):
		var found := false
		for i in 300:
			if not await _yours(screen):
				break
			var top = screen.modals[-1] if not screen.modals.is_empty() else null
			var want := arg.split("=")
			if top is DuelPromptUI and int(top.kind) == int(want[0]) and (want.size() < 2 or _offers(top, want[1])):
				found = true
				break
			var r = await Backend.duel("auto")
			if not r is Dictionary:
				break
			await flow.answer(r)
		var shown = screen.modals[-1] if not screen.modals.is_empty() else null
		print("probe: seekui ", arg, " found ", found, " (", shown.get_script().get_global_name() if shown else "", ") turn ", session.snap.get("turn"))

	elif what == "saving":
		# The answer that ends the duel only returns once the result is recorded, so answers are not awaited here.
		for i in 3000:
			while not (flow.yours and flow.shown) and screen.ending.stage == "":
				await tree.process_frame
			if screen.ending.stage != "":
				break
			var r = await Backend.duel("auto")
			if not r is Dictionary:
				break
			flow.answer(r)
			await tree.process_frame
		var deadline := Time.get_ticks_msec() + 20000
		while screen.ending.stage == "" and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		print("probe: duel over, end stage ", screen.ending.stage)

## The open window lists a choice for that card ("Activate · <name>" or "Chain · <name>").
static func _offers(ui: DuelPromptUI, name: String) -> bool:
	for c in ui.info.get("choices", []):
		var label := str(c.get("label", ""))
		if label.begins_with("Activate · " + name) or label.begins_with("Chain · " + name):
			return true
	return false

static func _codes(text: String) -> Array:
	var out: Array = []
	for x in text.split(",", false):
		out.append(int(x))
	return out

func _yours(screen: DuelScreen) -> bool:
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		if screen.flow.ended or screen.session.finished():
			return false
		if screen.flow.yours and screen.flow.shown:
			return true
		await tree.process_frame
	push_error("probe: no prompt for 90 s")
	return false
