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
##   duel:ready          waits until the duel screen has started (or resumed) its duel
##   duel:auto=<n>       the duel screen answers its next n prompts with the engine's own choice (both sides, recorded
##                       in the run like any answer)
##   duel:turn=<n>       the same until turn n and you hold the prompt
##   duel:mine           the same until you hold a Main Phase prompt (the CPU's opening turn played out)
##   duel:board          the same, your side turning a monster to defence and Setting a Spell/Trap, until you have a
##                       face-up defence monster and a Set Spell/Trap, they have a card, a monster is in attack position
##                       and you hold the prompt (at most 400 answers)
##   duel:custom=<code>  debug only: a duel of two 40-card decks of that card, answers not saved (Final Countdown)
##   duel:activate=<name>  answers your prompt with that card's activation, then plays on to your next Main Phase prompt
##   duel:focus=<key>    debug only: puts the focus on a place ("p:1:grave", "h:3", "z:0:4:2", "r:0"; "random": the
##                       first randomized card in your hand; "defence": your first face-up defence monster)
##   duel:redeal=<n>     debug only: restarts the duel with n cards in your opening hand (not saved in the run)
## Every step is printed ("probe: <step> (<screen class>)"). A shot waits for the next drawn frame; when the window does
## not draw (covered by a full-screen app on macOS) it draws the frame itself.

var _no_draw := false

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
	if what == "ready":
		var deadline := Time.get_ticks_msec() + 30000
		while screen.busy and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
	elif what.begins_with("auto="):
		for i in int(what.substr(5)):
			if session.finished() or not await session.auto_step():
				break
		print("probe: turn ", session.snap.get("turn"), " countdowns ", session.countdowns, " finished ", session.finished())
	elif what.begins_with("turn="):
		# Answers with the engine's choices until that turn starts and you hold the prompt (at most 2000 answers).
		for i in 2000:
			if session.finished() or (int(session.snap.get("turn", 0)) >= int(what.substr(5)) and int(session.pending().get("player", -1)) == 0):
				break
			if not await session.auto_step():
				break
		print("probe: turn ", session.snap.get("turn"), " countdowns ", session.countdowns, " finished ", session.finished())
	elif what == "mine":
		for i in 100:
			if session.finished() or (int(session.pending().get("player", -1)) == 0 and session.pending().has("summons")):
				break
			if not await session.auto_step():
				break
	elif what == "board":
		for i in 400:
			if session.finished():
				break
			var m := session.pending()
			if int(m.get("player", -1)) == 0 and _board_ready(session):
				break
			var pick = null
			if int(m.get("player", -1)) == 0 and (m.has("monster_sets") or m.has("attacks")):
				pick = _board_pick(session, await Backend.duel("choices"))
			if pick != null:
				if not await session.respond(pick):
					break
			elif not await session.auto_step():
				break
		print("probe: board after turn ", session.snap.get("turn"), " phase ", session.snap.get("phase"), " ready ", _board_ready(session))
	elif what.begins_with("custom="):
		# Debug duel: both decks are 40 copies of one card, nothing is saved (Final Countdown turns, …).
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
			session.changed.emit()
	elif what.begins_with("activate="):
		# Answers your prompt with "Activate · <name>" when it is offered, then lets the engine finish the chain.
		var choices = await Backend.duel("choices")
		for c in choices if choices is Array else []:
			if str(c.label).begins_with("Activate · " + what.substr(9)):
				await session.respond(c.response)
				break
		for i in 50:
			if session.finished() or (int(session.pending().get("player", -1)) == 0 and session.pending().has("summons")):
				break
			if not await session.auto_step():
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
		screen.focus.set_key(key)
		screen._apply_focus()
	elif what.begins_with("redeal="):
		var d := session.setup()
		await Backend.duel("destroy")
		var s = await Backend.duel("start", [d.deck, d.enemy, d.lp, d.enemyLP, int(what.substr(7)), d.seed, d.extra, d.enemyExtra, d.passives, d.get("enemyDraw", 5)])
		if s is Dictionary:
			session.snap = s
			session.changed.emit()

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
