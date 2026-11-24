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
##   duel:mine           the same until you hold a Main Phase prompt (the CPU's opening turn played out)
##   duel:board          the same, your side Setting what it can, until both sides have cards on the field, yours
##                       including a Set card, one monster in attack position, and you hold the prompt (at most 400)
##   duel:focus=<key>    debug only: puts the focus on a place ("p:1:grave", "h:3", "z:0:4:2")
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
			# Your side Sets what it can (up to three cards), so the board shows Set cards next to the CPU's.
			var set_choice = null
			if int(m.get("player", -1)) == 0 and m.has("monster_sets") and _count(session, 0) < 3:
				for c in await Backend.duel("choices"):
					if str(c.label).begins_with("Set · "):
						set_choice = c.response
						break
			if set_choice != null:
				if not await session.respond(set_choice):
					break
			elif not await session.auto_step():
				break
		print("probe: board after turn ", session.snap.get("turn"), " phase ", session.snap.get("phase"))
	elif what.begins_with("focus="):
		screen.focus.set_key(what.substr(6))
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

## You have two cards on the field, one of them Set or in defence position, they have one, and a monster attacks.
func _board_ready(session: DuelSession) -> bool:
	var counts := [0, 0]
	var hidden := false
	for p in 2:
		for key in ["monsters", "spells"]:
			for c in session.side(p).get(key, []):
				if c is Dictionary:
					counts[p] += 1
					if p == 0 and (not DuelSession.face_up(c) or DuelSession.defense(c)):
						hidden = true
	var attack := false
	for p in 2:
		for c in session.side(p).get("monsters", []):
			if c is Dictionary and DuelSession.face_up(c) and not DuelSession.defense(c):
				attack = true
	return counts[0] >= 2 and counts[1] >= 1 and hidden and attack
