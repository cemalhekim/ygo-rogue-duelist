class_name ProbeAim
extends RefCounted
## The probe's pad-aimed duel (development; probe step duel:playaim): plays a whole duel like duel:play (your other
## prompts get the engine's own choice through the duel loop), but every attack you can declare is made with pad
## presses: the focus goes to the attacker, A opens its menu, the Attack row is chosen with A, and the aim that opens
## is confirmed with A on its first legal target. Stops when the result screen shows.

var tree: SceneTree

func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree

func run() -> void:
	var screen = Pad.screen
	if not screen is DuelScreen:
		push_error("probe: duel step outside the duel screen")
		return
	var aimed := 0
	var answers := 0
	for i in 3000:
		if not await _yours(screen):
			break
		var key := _attacker(screen)
		if key != "" and await _aim(screen, key):
			aimed += 1
			continue
		var r = await Backend.duel("auto")
		if not r is Dictionary:
			push_error("probe: engine auto failed: " + Backend.last_error)
			break
		await screen.flow.answer(r)
		answers += 1
	var deadline := Time.get_ticks_msec() + 20000
	while screen.ending.stage != "result" and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	print("probe: aimed duel over: %d attacks aimed by pad, %d other answers, turn %s, winner %d, lp %s" % [aimed, answers, screen.session.snap.get("turn"), screen.ending.winner, screen.session.snap.get("lp")])

## Your monster whose menu offers Attack now, "" when none.
func _attacker(screen: DuelScreen) -> String:
	if not screen.actions.command_prompt() or not screen.session.pending().has("attacks"):
		return ""
	for it in screen.focus.field_items():
		if int(it.p) == 0 and str(it.key).begins_with("z:") and screen.commands.entries(it).any(func(e): return e.label == "Attack"):
			return it.key
	return ""

## Focus, A, the Attack row, A, then A on the aim. False when the menu or the aim did not show (the step falls back).
func _aim(screen: DuelScreen, key: String) -> bool:
	screen.focus.set_key(key)
	screen._apply_focus()
	await _pause(0.2)
	Pad.inject("a")
	if not await _top(screen, "DuelActionMenu", 2.0):
		return false
	var menu: DuelActionMenu = screen.modals[-1]
	for j in menu.entries.size():
		if str(menu.entries[j].label) == "Attack":
			menu.sel = j
	await _pause(0.2)
	Pad.inject("a")
	if not await _top(screen, "DuelAim", 10.0):
		print("probe: attack declared without an aim (", screen.modals.map(func(m): return m.get_script().get_global_name()), ")")
		return true
	var aim: DuelAim = screen.modals[-1]
	print("probe: aim ", aim.mode, " with ", aim.targets.size(), " target(s)")
	await _pause(0.35)
	Pad.inject("a")
	await _pause(0.2)
	return true

func _pause(seconds: float) -> void:
	await tree.create_timer(seconds).timeout

## Waits until the top layer over the duel is of that class.
func _top(screen: DuelScreen, cls: String, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if screen.flow.ended:
			return false
		if not screen.modals.is_empty() and screen.modals[-1].get_script().get_global_name() == cls:
			return true
		ProbeDuel.start_toss(screen)
		await tree.process_frame
	return false

func _yours(screen: DuelScreen) -> bool:
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		if screen.flow.ended or screen.session.finished():
			return false
		if screen.flow.yours and screen.flow.shown:
			return true
		ProbeDuel.start_toss(screen)
		await tree.process_frame
	push_error("probe: no prompt for 90 s")
	return false
