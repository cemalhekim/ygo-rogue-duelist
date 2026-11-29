class_name DuelFlow
extends RefCounted
## The duel loop (web mobile.js respond → playDuelCues → renderDuel → scheduleAI): after every answer the cues play,
## the screen reads the snapshot again, then the next prompt is handled. The CPU's prompts are answered with the
## engine's own choice (engine.auto) at the web's pace (120 ms, 50 ms in the Damage Step, a chain pass at once); your
## prompts the web answers by itself (chain windows the chain mode does not offer, single forced triggers,
## Auto-Placement, Auto-Pick Single Choices) after its short delay; every other prompt waits for you. The duel's end
## goes to the screen's finish. Nothing else answers the engine, so the loop and the screen never disagree.

## You hold a prompt (the screen shows it); the probe waits on this.
signal waiting

var screen: DuelScreen
var session: DuelSession
## True while answers and cues are being played (the CPU's turn, your answer resolving).
var running := false
## True while the engine waits for your answer; `shown` once the screen shows that prompt.
var yours := false
var shown := false
## Answers the engine refused in a row for the prompt you hold (reset when one is taken).
var refusals := 0
var ended := false
## The loop stopped without handing you a prompt (the CPU paused, no prompt, a refused automatic answer): the screen
## offers Retry / Save and menu, and Options stay reachable.
var stalled := false
## The duel has begun (the chain indicator and the running legend show from then on).
var started := false

func _init(owner: DuelScreen) -> void:
	screen = owner
	session = owner.session

## The duel has started or resumed: the opening cues are the entrance's (dropped), then the loop runs. On a resume
## they include every cue of the replayed answers, the fusion-summon cues the host's ensureFusionCue queued for them
## too (web: engine.visuals = [] after the replay), so no cut-in of a past summon plays.
func begin() -> void:
	started = true
	var dropped = await Backend.duel("takeCues")
	if dropped is Array:
		print_verbose("duel: %d opening cue(s) dropped (%d fusion-summon)" % [dropped.size(), dropped.filter(func(c): return c is Dictionary and str(c.get("kind", "")) == "fusion-summon").size()])
	await _run(false)

## Your answer (an action, a phase, a prompt choice). False when the engine refused it (the prompt stays yours).
func answer(response: Dictionary) -> bool:
	if not yours or ended:
		return false
	yours = false
	shown = false
	running = true
	screen.answered()
	var kind := int(session.pending().get("type", -1))
	var ok := await session.respond(response)
	if not ok and session.failure == "refused":
		# web respond(): "Selection could not resolve: …", the board is drawn again and the prompt stays.
		refusals += 1
		print("duel: answer refused (prompt %d): %s — %s" % [kind, JSON.stringify(response), session.error])
		screen.toast("Selection could not resolve: " + session.error)
		running = false
		await _hand_over()
		return false
	refusals = 0
	print("duel: answer accepted (prompt %d): %s" % [kind, JSON.stringify(DuelSession._ints(response))])
	await _run(true)
	return true

func _wait(seconds: float) -> void:
	await screen.wait(seconds)

func _run(player_action: bool) -> void:
	running = true
	stalled = false
	while is_instance_valid(screen) and not ended:
		screen.chain.lead_from = Time.get_ticks_msec()
		var cues = await Backend.duel("takeCues")
		await screen.motion.play(cues if cues is Array else [], player_action)
		player_action = false
		screen.sync()
		if session.finished():
			running = false
			await screen.finish(int(session.snap.finished.get("player", 1)))
			return
		var m := session.pending()
		if m.is_empty():
			screen.toast("The duel is waiting without a prompt.")
			break
		if int(m.get("player", 0)) == 1:
			if not await _cpu(m):
				break
			continue
		# A desk drag's drop still owes this prompt its answer (the zone it was dropped on, the attack's target).
		var owed: Dictionary = await screen.drag.owed(m)
		if not owed.is_empty():
			print("duel: answered by the drop (prompt %d): %s" % [int(m.get("type", -1)), JSON.stringify(DuelSession._ints(owed))])
			if not await session.respond(owed) and session.failure == "refused":
				screen.toast("Selection could not resolve: " + session.error)
				break
			continue
		var plan = await Backend.duel("playerPlan", [screen.chain.plan_mode(session.serial), _setting("autoPlacement", true), _setting("autoPickSingle", true), clampi(int(_setting("manualResponseWindow", 200)), 0, 2000)])
		if plan is Dictionary and plan.get("response") is Dictionary:
			# web manual response window: your cards that could answer glow; A (or a hold) offers the window after all.
			if plan.get("manual", false):
				if await screen.chain.response_window(float(plan.get("delay", 200)) / 1000.0, m) == "respond":
					screen.chain.held_prompt = session.serial
					continue
			else:
				await _wait(float(plan.get("delay", 50)) / 1000.0)
			print("duel: answered for you (prompt %d): %s" % [int(m.get("type", -1)), JSON.stringify(DuelSession._ints(plan.response))])
			if not await session.respond(plan.response) and session.failure == "refused":
				screen.toast("Selection could not resolve: " + session.error)
				break
			continue
		break
	running = false
	await _hand_over()
	if not yours and not ended and is_instance_valid(screen) and not session.finished():
		stalled = true
		screen.stalled()

## Retry after a stall: the loop runs again from the prompt the engine holds.
func retry() -> void:
	if running or ended or not stalled:
		return
	stalled = false
	await _run(false)

## The prompt is yours: the screen shows it.
func _hand_over() -> void:
	if ended or session.finished() or not is_instance_valid(screen):
		return
	if int(session.pending().get("player", -1)) != 0:
		return
	yours = true
	await screen.commands.your_prompt()
	shown = true
	waiting.emit()

## Debug (probe): the engine duel was replaced; the loop starts over from its first prompt.
func restart() -> void:
	screen.motion.juice.reset()
	yours = false
	shown = false
	await begin()

## web scheduleAI for the CPU: engine.auto(), answered after 120 ms (50 ms in the Damage Step; a chain pass at once).
## Should the engine refuse its own pick, its other listed choices are tried in turn, so the duel never stalls.
func _cpu(m: Dictionary) -> bool:
	var r = await Backend.duel("auto")
	if not r is Dictionary:
		screen.toast("Opponent paused: " + Backend.last_error)
		return await _cpu_fallback()
	var passing: bool = int(m.get("type", 0)) == DuelActions.M_CHAIN and r.get("index") == null
	if not passing:
		var damage = await Backend.duel_get("inDamageStep")
		await _wait(0.05 if damage == true else 0.12)
	# Taken (recorded or not, the duel moved on): the loop goes on. Only a refusal tries the other choices.
	if await session.respond(r) or session.failure != "refused":
		return true
	return await _cpu_fallback()

## The engine refused its own pick: its listed choices for that same prompt are tried in turn, and the first one it
## takes ends the search (a taken answer moves the duel to a new prompt, so nothing more is sent to the old one).
func _cpu_fallback() -> bool:
	var choices = await Backend.duel("choices")
	for c in choices if choices is Array else []:
		if not c is Dictionary or not c.get("response") is Dictionary:
			continue
		if await session.respond(c.response) or session.failure != "refused":
			return true
	screen.toast("Opponent paused: " + session.error)
	return false

func _setting(key: String, fallback: Variant) -> Variant:
	var s = Game.state.get("settings")
	if s is Dictionary and s.get(key) != null:
		return bool(s[key]) if fallback is bool else s[key]
	return fallback
