extends Node
## Scripted test runs (development). YGO_PROBE holds steps separated by ";":
##   wait:1.5   up/down/left/right   a b x y lb rb lt rt start select   shot:/abs/path.png   quit
## Each input step waits 0.25 s afterwards so animations can play; tap:<input> sends it without the wait, so a
## following shot catches a transition mid-way (tap:start;wait:0.06;shot:...).
##   until:<ClassName>   waits (up to 20 s) until the active screen is of that class, e.g. until:RunPlaceholder
##   fail:<action>       makes the next campaign command with that action fail (failure feedback tests)
##   cmd:<action>=<value>  sends a campaign command and waits for it, e.g. cmd:cheat=alteregos (unlocks for a probe;
##                       the saves are the probe's own YGO_SAVES directory)
##   hold:<button> / release:<button>   presses / lets go of a button without waiting (hold LT to peek)
##   duel:ready / duel:wait  waits until you hold a prompt the screen shows (the CPU's turns play by themselves)
##   duel:until=<cue>    waits until a cue starts and its card is a moment into its flight: flight, cpu-flight, draw,
##                       lp, attack, turn
##   duel:seek=<action>  plays on until your Main Phase prompt offers that action ("Set", "Activate") on a card
##   duel:seekprompt=any|other  plays on until an answer window is open (other: of another kind than the last one)
##   duel:answer         answers the open answer window with the engine's choice, without waiting for it to resolve
##   duel:close          closes the action menu / phase bar / card views over the duel
##   duel:pick=<label>   moves the open action menu / Options / prompt window to that entry (then "a" chooses it)
##   duel:auto=<n>       answers your next n prompts with the engine's own choice (through the duel loop, recorded in
##                       the run like any answer)
##   duel:turn=<n>       the same until turn n and you hold the prompt
##   duel:play           the same until the duel ends and its result shows (a whole duel)
##   duel:board          the same, your side turning a monster to defence and Setting a Spell/Trap, until you have a
##                       face-up defence monster and a Set Spell/Trap, they have a card, a monster is in attack position
##                       and you hold the prompt (at most 400 answers)
##   duel:custom=<code>  debug only: a duel of two 40-card decks of that card, answers not saved (Final Countdown)
##   duel:activate=<name>  answers your prompt with that card's activation, then plays on to your next Main Phase prompt
##   duel:focus=<key>    debug only: puts the focus on a place ("p:1:grave", "h:3", "z:0:4:2", "r:0"; "random": the
##                       first randomized card in your hand; "defence": your first face-up defence monster; "act:Set":
##                       your first card offering that action; "noact": your first hand card with only Inspect)
##   duel:redeal=<n>     debug only: restarts the duel with n cards in your opening hand (not saved in the run)
## Every step is printed ("probe: <step> (<screen class>)"). A shot waits for the next drawn frame; when the window does
## not draw (covered by a full-screen app on macOS) it draws the frame itself.

var _no_draw := false
## The kind of the last answer window seekprompt stopped at.
var _last_prompt := -1

func _ready() -> void:
	var script := OS.get_environment("YGO_PROBE")
	if script == "":
		return
	# Probe runs are silent (user, 2026-11-24), even without --audio-driver Dummy.
	AudioServer.set_bus_mute(0, true)
	await get_tree().create_timer(0.5).timeout
	for raw in script.split(";"):
		var step := raw.strip_edges()
		if step == "":
			continue
		print("probe: ", step, " (", Pad.screen.get_script().get_global_name() if Pad.screen and Pad.screen.get_script() else "", ")")
		if step.begins_with("wait:"):
			await get_tree().create_timer(float(step.substr(5))).timeout
		elif step.begins_with("shot:"):
			# macOS skips drawing while the window is covered (another app full screen); the shot then draws the frame itself.
			# Once the window turned out not to draw, later shots draw at once, so a mid-animation shot stays mid-way.
			var drawn := [false]
			if not _no_draw:
				RenderingServer.frame_post_draw.connect(func(): drawn[0] = true, CONNECT_ONE_SHOT)
				var until := Time.get_ticks_msec() + 500
				while not drawn[0] and Time.get_ticks_msec() < until:
					await get_tree().process_frame
			if not drawn[0]:
				_no_draw = true
				RenderingServer.force_draw(false)
			get_viewport().get_texture().get_image().save_png(step.substr(5))
			print("probe: shot ", step.substr(5))
		elif step.begins_with("until:"):
			var deadline := Time.get_ticks_msec() + 20000
			while Time.get_ticks_msec() < deadline and not (Pad.screen and Pad.screen.get_script() and Pad.screen.get_script().get_global_name() == step.substr(6)):
				await get_tree().process_frame
		elif step.begins_with("cmd:"):
			var parts := step.substr(4).split("=", true, 1)
			await Game.command(parts[0], parts[1] if parts.size() > 1 else null)
		elif step.begins_with("fail:"):
			Game.fail_next = step.substr(5)
		elif step.begins_with("hold:"):
			Pad.inject_hold(step.substr(5), true)
		elif step.begins_with("release:"):
			Pad.inject_hold(step.substr(8), false)
		elif step.begins_with("duel:"):
			await _duel(step.substr(5))
		elif step.begins_with("tap:"):
			Pad.inject(step.substr(4))
		elif step == "quit":
			# The audio server lets go of a stream only on a later mix; quitting while one plays leaks it.
			Sfx.release()
			await get_tree().create_timer(0.1).timeout
			get_tree().quit()
			return
		else:
			Pad.inject(step)
			await get_tree().create_timer(0.25).timeout

func _duel(what: String) -> void:
	var screen = Pad.screen
	if not screen is DuelScreen:
		push_error("probe: duel step outside the duel screen")
		return
	var session: DuelSession = screen.session
	var flow: DuelFlow = screen.flow
	if what == "ready" or what == "wait":
		await _yours(screen)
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
		await get_tree().create_timer(0.3).timeout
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
			if top is DuelPromptDialog and (what.substr(11) == "any" or int(top.kind) != _last_prompt):
				found = int(top.kind)
				_last_prompt = found
				break
			# Your Battle Phase is passed (no attacks), so the duel lasts until such a window comes.
			if session.pending().has("attacks") and session.pending().get("to_ep", false):
				await flow.answer({"type": DuelActions.R_BATTLECMD, "action": DuelActions.BATTLE_TO_EP, "index": null})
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
			await get_tree().process_frame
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
	elif what.begins_with("custom="):
		# Debug duel: both decks are 40 copies of one card, nothing is saved (Final Countdown turns, …).
		await _yours(screen)
		var code := int(what.substr(7))
		var deck: Array = []
		for i in 40:
			deck.append(code)
		await Backend.duel("destroy")
		var s = await Backend.duel("start", [deck, deck, 8000, 8000, 5, 1234, [], [], "", 5])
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
		if key.begins_with("act:"):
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
		await get_tree().process_frame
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
## cpu-flight (the opponent's card moving), draw, lp, attack, turn. 90 s at most.
func _until(screen: DuelScreen, what: String) -> void:
	var hit := [false]
	var watch := func(kind: String, player: int):
		match what:
			"flight":
				hit[0] = hit[0] or kind in ["move", "draw"]
			"cpu-flight":
				hit[0] = hit[0] or (kind == "move" and player == 1)
			"draw":
				hit[0] = hit[0] or (kind == "draw" and player == 0)
			_:
				hit[0] = hit[0] or kind == what
	screen.motion.cue_started.connect(watch)
	var deadline := Time.get_ticks_msec() + 90000
	while not hit[0] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	screen.motion.cue_started.disconnect(watch)
	if not hit[0]:
		push_error("probe: no " + what + " cue for 90 s")
		return
	# An opponent's card often turns face up as it leaves the hand; a little later it is past edge-on.
	await get_tree().create_timer(0.16 if what == "cpu-flight" else 0.07).timeout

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
