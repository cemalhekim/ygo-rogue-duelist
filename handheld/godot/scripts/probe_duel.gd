class_name ProbeDuel
extends RefCounted
## The probe's duel steps (split from probe.gd; the step list is documented there). Every answer goes through the
## duel loop (DuelFlow) while it waits for you, like a press of the pad would.

var tree: SceneTree
## The kind of the last answer window seekprompt stopped at.
var _last_prompt := -1

func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree

func run(what: String) -> void:
	var screen = Pad.screen
	if not screen is DuelScreen:
		push_error("probe: duel step outside the duel screen")
		return
	var session: DuelSession = screen.session
	var flow: DuelFlow = screen.flow
	if what == "ready" or what == "wait":
		await _yours(screen)
	elif what.begins_with("chain="):
		# Debug: the chain mode of web's chain toggle (always / sometimes / never) for this duel.
		flow.chain_mode = what.substr(6)
	elif what.begins_with("setting="):
		var kv := what.substr(8).split("=")
		if not Game.state.get("settings") is Dictionary:
			Game.state["settings"] = {}
		Game.state.settings[kv[0]] = kv[1] == "true"
	elif what == "answer":
		# The open answer window gets the engine's own choice; the step does not wait for it to resolve (so a following
		# duel:until can catch its cues).
		var top = screen.modals[-1] if not screen.modals.is_empty() else null
		if top is DuelPromptDialog:
			var r = await Backend.duel("auto")
			if r is Dictionary:
				flow.answer(r)
		print("probe: answer ", top.get_script().get_global_name() if top else "nothing")
	elif what == "close":
		for m in screen.modals.duplicate():
			if not m is DuelPromptDialog:
				m.close()
		await tree.create_timer(0.3).timeout
	elif what.begins_with("seek="):
		# Plays on (your prompts: the engine's own choice) until your Main Phase prompt offers that action on a card.
		var label := what.substr(5)
		var found := false
		for i in 400:
			if not await _yours(screen):
				break
			if session.pending().has("summons") and _offering(screen, label) != "":
				found = true
				break
			if not await _auto(screen):
				break
		print("probe: seek ", label, " found ", found, " turn ", session.snap.get("turn"))
	elif what.begins_with("seekprompt="):
		# Plays on until an answer window of another kind than the last one shown is open (any=the first one).
		var found := -1
		for i in 600:
			if not await _yours(screen):
				break
			var top = screen.modals[-1] if not screen.modals.is_empty() else null
			var args := what.substr(11).split("=")
			var want := args[0]
			if top is DuelPromptDialog and (want == "any" or (want == "other" and int(top.kind) != _last_prompt) or (want.is_valid_int() and int(top.kind) == int(want))):
				found = int(top.kind)
				_last_prompt = found
				break
			# Your Battle Phase is passed (no attacks), so the duel lasts until such a window comes.
			if session.pending().has("attacks") and session.pending().get("to_ep", false):
				await flow.answer({"type": DuelActions.R_BATTLECMD, "action": DuelActions.BATTLE_TO_EP, "index": null})
				continue
			# seekprompt=16=Trap Hole: that card is Set whenever your Main Phase offers it (a chain window to answer).
			var set_pick = null
			if args.size() > 1 and screen.actions.command_prompt():
				for c in screen.actions.choices:
					if str(c.label) == "Set · " + args[1]:
						set_pick = c.response
			if set_pick != null:
				await flow.answer(set_pick)
				continue
			if not await _auto(screen):
				break
		print("probe: prompt window type ", found, " turn ", session.snap.get("turn"))
	elif what.begins_with("pick="):
		# Moves the open action menu, Options window or prompt window to the entry with that label (A then chooses it).
		var top = screen.modals[-1] if not screen.modals.is_empty() else null
		if top is DuelActionMenu:
			for i in top.entries.size():
				if str(top.entries[i].label) == what.substr(5):
					top.sel = i
		elif top is DuelOptionsDialog:
			top.sel = maxi(0, DuelOptionsDialog.ENTRIES.find(what.substr(5)))
		elif top is DuelPromptDialog:
			for i in top.rows.size():
				if str(top.rows[i].label).begins_with(what.substr(5)):
					top.page = i / DuelPromptDialog.ROWS
					top._build()
					top.sel = i % DuelPromptDialog.ROWS
		print("probe: pick ", what.substr(5), " on ", top.get_script().get_global_name() if top else "nothing")
	elif what.begins_with("until="):
		await _until(screen, what.substr(6))
	elif what.begins_with("auto="):
		for i in int(what.substr(5)):
			if not await _auto(screen):
				break
		print("probe: turn ", session.snap.get("turn"), " countdowns ", session.countdowns, " finished ", session.finished())
	elif what.begins_with("turn="):
		# Answers with the engine's choices until that turn starts and you hold the prompt (at most 2000 answers).
		for i in 2000:
			if not await _yours(screen) or (int(session.snap.get("turn", 0)) >= int(what.substr(5))):
				break
			if not await _auto(screen):
				break
		print("probe: turn ", session.snap.get("turn"), " countdowns ", session.countdowns, " finished ", session.finished())
	elif what == "play":
		# A whole duel: your prompts answered with the engine's own choice (the CPU's simple policy), until it ends.
		var answers := 0
		for i in 3000:
			if not await _auto(screen):
				break
			answers += 1
		var deadline := Time.get_ticks_msec() + 20000
		while screen.ending.stage != "result" and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		print("probe: duel over after ", answers, " answers, turn ", session.snap.get("turn"), " winner ", screen.ending.winner, " lp ", session.snap.get("lp"))
	elif what == "board":
		for i in 400:
			if not await _yours(screen):
				break
			var m := session.pending()
			if _board_ready(session) and m.has("summons"):
				break
			var pick = null
			if m.has("monster_sets") or m.has("attacks"):
				pick = _board_pick(session, await Backend.duel("choices"))
			if pick != null:
				await flow.answer(pick)
			elif not await _auto(screen):
				break
		print("probe: board after turn ", session.snap.get("turn"), " phase ", session.snap.get("phase"), " ready ", _board_ready(session))
	elif what.begins_with("seekcard="):
		# Plays on until your card of that name offers that action (seekcard=Monster Reborn=Activate).
		var parts := what.substr(9).split("=")
		var found := false
		for i in 400:
			if not await _yours(screen):
				break
			if session.pending().has("summons") and _named(screen, parts[0], parts[1]) != "":
				found = true
				break
			if not await _auto(screen):
				break
		print("probe: seekcard ", parts[0], " found ", found, " turn ", session.snap.get("turn"))
	elif what.begins_with("seekpile="):
		# Plays on until one of your piles offers an action (seekpile=deck=Metalmorph: activating that card whenever
		# it is offered, the engine's own choice otherwise).
		var parts := what.substr(9).split("=")
		var found := false
		for i in 400:
			if not await _yours(screen):
				break
			if not screen.actions.pile_cards(parts[0]).is_empty():
				found = true
				break
			var pick = null
			if parts.size() > 1 and screen.actions.command_prompt():
				for c in screen.actions.choices:
					if str(c.label).begins_with("Activate · " + parts[1]):
						pick = c.response
				# The card is Set first (a Trap), once.
				if pick == null and not _has_set(session):
					for c in screen.actions.choices:
						if str(c.label) == "Set · " + parts[1]:
							pick = c.response
			# seekpile=deck=Metalmorph=Red-Eyes Black Dragon: a card pick takes that card when it is listed.
			var m := session.pending()
			if parts.size() > 2 and int(m.get("type", 0)) == DuelActions.M_CARD:
				var list: Array = m.get("selects", [])
				for j in list.size():
					if str(Game.card(int(list[j].get("code", 0))).get("name", "")) == parts[2]:
						pick = {"type": DuelActions.R_CARD, "indicies": [j]}
			if pick != null:
				await flow.answer(pick)
			elif not await _auto(screen):
				break
		print("probe: seekpile ", parts[0], " found ", found, " turn ", session.snap.get("turn"))
	elif what.begins_with("custom="):
		# Debug duel: both decks are 40 cards cycling through the listed codes, nothing is saved (Final Countdown, a
		# Deck Special Summon, …).
		await _yours(screen)
		# custom=<your codes>|<their codes>: two different decks.
		var halves := what.substr(7).split("|")
		var codes := halves[0].split(",")
		var deck: Array = []
		for i in 40:
			deck.append(int(codes[i % codes.size()]))
		var theirs: Array = deck
		if halves.size() > 1:
			var other := halves[1].split(",")
			theirs = []
			for i in 40:
				theirs.append(int(other[i % other.size()]))
		await Backend.duel("destroy")
		var s = await Backend.duel("start", [deck, theirs, 8000, 8000, 5, 1234, [], [], "", 5])
		if s is Dictionary:
			session.unsaved = true
			session.snap = s
			await session._read_extras()
			screen.sync()
			await flow.restart()
	elif what.begins_with("activate="):
		# Answers your prompt with "Activate · <name>" when it is offered, then plays on to your next Main Phase prompt.
		await _yours(screen)
		var choices = await Backend.duel("choices")
		for c in choices if choices is Array else []:
			if str(c.label).begins_with("Activate · " + what.substr(9)):
				await flow.answer(c.response)
				break
		for i in 50:
			if not await _yours(screen) or session.pending().has("summons"):
				break
			if not await _auto(screen):
				break
		print("probe: countdowns ", session.countdowns)
	elif what.begins_with("focus="):
		var key := what.substr(6)
		# focus=random: the first randomized card in your hand.
		if key == "random":
			var hand := session.hand(0)
			for i in hand.size():
				if DeckGenres.random_id(int(hand[i].get("code", 0))):
					key = "h:%d" % i
					break
		# focus=defence: your first face-up defence monster.
		if key == "defence":
			var mons: Array = session.side(0).get("monsters", [])
			for i in mons.size():
				if mons[i] is Dictionary and DuelSession.face_up(mons[i]) and DuelSession.defense(mons[i]):
					key = "z:0:%d:%d" % [DuelSession.MZONE, i]
					break
		# focus=act:<label>: your first card (hand, then field) whose action menu offers that action; focus=noact: your
		# first hand card with no legal action.
		# focus=card:<name>=<action>: your card of that name offering that action.
		if key.begins_with("card:"):
			var parts := key.substr(5).split("=")
			key = _named(screen, parts[0], parts[1] if parts.size() > 1 else "Inspect")
			print("probe: focus ", key)
		elif key.begins_with("act:"):
			key = _offering(screen, key.substr(4))
			print("probe: focus ", key)
		elif key == "noact":
			# Your hand first, then any card on the field.
			key = ""
			for it in screen.focus.items():
				var labels: Array = screen.commands.entries(it).map(func(e): return e.label)
				if labels == ["Inspect"] and (key == "" or str(it.key).begins_with("h:")) and (str(it.key).begins_with("h:") or str(it.key).begins_with("z:")):
					key = it.key
			print("probe: focus ", key)
		screen.focus.set_key(key)
		screen._apply_focus()
	elif what.begins_with("redeal="):
		await _yours(screen)
		var d := session.setup()
		await Backend.duel("destroy")
		var s = await Backend.duel("start", [d.deck, d.enemy, d.lp, d.enemyLP, int(what.substr(7)), d.seed, d.extra, d.enemyExtra, d.passives, d.get("enemyDraw", 5)])
		if s is Dictionary:
			session.snap = s
			screen.sync()
			await flow.restart()

func _has_set(session: DuelSession) -> bool:
	var spells: Array = session.side(0).get("spells", [])
	for i in mini(5, spells.size()):
		if spells[i] is Dictionary and not DuelSession.face_up(spells[i]):
			return true
	return false

## Your card of that name whose action menu offers that action, "" when none does.
func _named(screen: DuelScreen, name: String, label: String) -> String:
	for it in screen.focus.items():
		if int(it.p) != 0 or not (str(it.key).begins_with("h:") or str(it.key).begins_with("z:")):
			continue
		if str(Game.card(screen.places.inspectable(it)).get("name", "")) == name and screen.commands.entries(it).any(func(e): return e.label == label):
			return it.key
	return ""

## Your first card (hand, then field) whose action menu offers that action, "" when none does.
func _offering(screen: DuelScreen, label: String) -> String:
	for it in screen.focus.items():
		if int(it.p) != 0 or not (str(it.key).begins_with("h:") or str(it.key).begins_with("z:")):
			continue
		if screen.commands.entries(it).any(func(e): return e.label == label):
			return it.key
	return ""

## Waits (up to 90 s) until you hold a prompt the screen shows; false when the duel ended or the wait ran out.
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

## Answers the prompt you hold with the engine's own choice (engine.auto), through the duel loop like any answer.
func _auto(screen: DuelScreen) -> bool:
	if not await _yours(screen):
		return false
	var r = await Backend.duel("auto")
	if not r is Dictionary:
		push_error("probe: engine auto failed: " + Backend.last_error)
		return false
	await screen.flow.answer(r)
	return true

## Waits until a cue of that sort starts and its card is a moment into its flight: flight (any move or draw),
## cpu-flight (the opponent's card moving), draw, destroy-flight (a destroyed card on its way to the Graveyard), lp,
## attack, turn. 90 s at most.
func _until(screen: DuelScreen, what: String) -> void:
	var hit := [false]
	var watch := func(cue: Dictionary):
		var kind := str(cue.get("kind", ""))
		var player := DuelMotion.player_of(cue)
		var to: Dictionary = cue.get("to") if cue.get("to") is Dictionary else {}
		match what:
			"flight":
				hit[0] = hit[0] or kind in ["move", "draw"]
			"cpu-flight":
				hit[0] = hit[0] or (kind == "move" and player == 1)
			"draw":
				hit[0] = hit[0] or (kind == "draw" and player == 0)
			"destroy-flight":
				hit[0] = hit[0] or (kind == "move" and int(cue.get("reason", 0)) & 1 != 0 and int(to.get("location", 0)) == DuelSession.GRAVE)
			_:
				hit[0] = hit[0] or kind == what
	screen.motion.cue_started.connect(watch)
	var deadline := Time.get_ticks_msec() + 90000
	while not hit[0] and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	screen.motion.cue_started.disconnect(watch)
	if not hit[0]:
		push_error("probe: no " + what + " cue for 90 s")
		return
	# An opponent's card often turns face up as it leaves the hand; a little later it is past edge-on. An attack is
	# caught once the answer window over it has closed, a destroyed card half-way to the Graveyard.
	await tree.create_timer({"cpu-flight": 0.16, "attack": 0.25, "destroy-flight": 0.14}.get(what, 0.07)).timeout

func _count(session: DuelSession, p: int) -> int:
	var n := 0
	for key in ["monsters", "spells"]:
		for c in session.side(p).get(key, []):
			if c is Dictionary:
				n += 1
	return n

## Your side of the board scene: no attacks, a face-up monster turned to defence, a Set Spell/Trap, a monster summoned
## in attack position to turn later; the rest is the engine's own choice.
func _board_pick(session: DuelSession, choices) -> Variant:
	if not choices is Array:
		return null
	var own := _own(session)
	# Your side does not attack, so the duel lasts until the board is set.
	for c in choices:
		if str(c.label).begins_with("Main phase 2") or str(c.label).begins_with("End turn"):
			if session.pending().has("attacks"):
				return c.response
	for c in choices:
		var label := str(c.label)
		if not own.face_up_def and label.begins_with("Change position · "):
			return c.response
	for c in choices:
		if not own.set_spell and str(c.label).begins_with("Set · ") and int(c.response.get("action", -1)) == 4:
			return c.response
	if own.monsters == 0:
		for c in choices:
			if str(c.label).begins_with("Summon · "):
				return c.response
	return null

func _own(session: DuelSession) -> Dictionary:
	var out := {"face_up_def": false, "set_spell": false, "monsters": 0}
	for c in session.side(0).get("monsters", []):
		if c is Dictionary:
			out.monsters += 1
			if DuelSession.face_up(c) and DuelSession.defense(c):
				out.face_up_def = true
	var spells: Array = session.side(0).get("spells", [])
	for i in mini(5, spells.size()):
		if spells[i] is Dictionary and not DuelSession.face_up(spells[i]):
			out.set_spell = true
	return out

## Your side has a face-up defence monster and a Set Spell/Trap, the opponent has a card, and a monster is in attack
## position somewhere.
func _board_ready(session: DuelSession) -> bool:
	var own := _own(session)
	if not (own.face_up_def and own.set_spell and _count(session, 1) >= 1):
		return false
	for p in 2:
		for c in session.side(p).get("monsters", []):
			if c is Dictionary and DuelSession.face_up(c) and not DuelSession.defense(c):
				return true
	return false
