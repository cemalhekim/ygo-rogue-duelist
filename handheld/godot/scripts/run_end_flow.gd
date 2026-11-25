class_name RunEndFlow
## What the run's end does (web renderEnding's steps and its actions next-level-run, characters, champion, next-loop),
## with the web's commands.

## web showVictoryReceipt / showRewardSlots over the ending: the rewards of the final boss while they wait (Continue
## shows the receipt first; Copycat takes its card at once outside a deck choice), with the reward music.
## The run's end has been left (another screen, or quitting) while a step waited.
static func _gone(s) -> bool:
	return not is_instance_valid(s) or s.gone

static func rewards(s: RunEnd) -> void:
	var r := s.run()
	var offer = r.get("reward_slots")
	if not (offer is Dictionary and offer.get("pending", false)):
		return
	Music.play("packs")
	if s.resumed:
		s.resumed = false
		var receipt := VictoryReceipt.new()
		s.push(receipt)
		await receipt.closed
		if _gone(s):
			return
	if bool(Game.character(int(r.get("character", -1))).get("copycat", false)) and str(offer.get("kind", "")) != "deck":
		await Game.command("reward-accept", null, true)
		if _gone(s):
			return
		if not Game.last_ok:
			s.toast(ShopFlow.error_text("The reward could not be taken."))
	else:
		var m := RewardSlots.new()
		m.deck_editor.connect(func(): s.rewards_deck.emit())
		m.relics.connect(func(): s.push(RelicLedger.new(false)))
		m.breakdown.connect(func(): s.push(CoinBreakdown.new()))
		m.inspect.connect(func(id: int): s.push(CardDialog.new(id)))
		m.view_deck.connect(func(d: Dictionary): s.push(DeckItemDialog.new(str(d.get("name", "Deck")) + (" - Tier %d" % int(d.tier) if d.get("tier") else ""), "", (d.get("main", []) as Array) + (d.get("extra", []) as Array))))
		s.push(m)
		await m.closed
		if _gone(s):
			return
	Music.play(Music.for_screen(s))
	s.build()

## web renderEnding: the first Challenge Level 6 win (not the secret challenge) celebrates once, after the rewards.
static func celebrate(s: RunEnd) -> void:
	var r := s.run()
	var key := "%s:%s" % [str(r.get("started_at")), str(r.get("character"))]
	if not s.won or int(r.get("challenge_level", 0) if r.get("challenge_level") != null else 0) != 6 \
			or str(r.get("secret_challenge", "")) not in ["", "<null>", "false"] or RunEnd.celebrated == key:
		return
	RunEnd.celebrated = key
	var v := ShadowVictory.new()
	s.reel = v
	s.add_child(v)
	s.move_child(s.legend, -1)
	s._apply_focus()
	Pad.lock()
	await v.finished
	if _gone(s):
		return
	s.reel = null
	s._apply_focus()

## web notices(): "Achievement complete: <name> — <reward>" for each new achievement.
static func notices(s: RunEnd) -> void:
	var list = Game.profile().get("achievement_notices")
	if not list is Array or list.is_empty():
		return
	await Game.command("notices", null, true)
	if _gone(s) or not Game.last_ok:
		return
	for n in list:
		s.toast("Achievement complete: %s — %s" % [DisplayNames.of(str(n.get("name", ""))), str(n.get("reward", ""))])

static func act(s: RunEnd, action: String) -> void:
	match action:
		"characters":
			Sfx.play("open")
			Pad.rumble(0.3, 0.2, 0.08)
			s.new_run.emit()
		"next-level":
			_next_level(s)
		"champion":
			_champion(s)
		"next-loop":
			_next_loop(s)

## web next-level-run: the save slots under "Start a new run on Level n?", then a new run of the same duelist and
## variant on that level (web new-slot / confirm-new → beginNew).
static func _next_level(s: RunEnd) -> void:
	Sfx.play("open")
	Pad.rumble(0.3, 0.2, 0.08)
	var level: int = s.next_level
	var dialog := SlotDialog.new(false, "Start a new run on Level %d?" % level)
	dialog.chosen.connect(func(slot: int, occupied: bool):
		if not occupied:
			_begin(s, slot, false, level)
			return
		var confirm := ConfirmDialog.new("Replace saved run?", "Replace the run in slot %d? Your other slots will be kept." % slot, "Replace this run")
		confirm.confirmed.connect(func(): _begin(s, slot, true, level))
		s.push(confirm))
	s.push(dialog)

static func _begin(s: RunEnd, slot: int, replace: bool, level: int) -> void:
	for m in s.modals:
		m.busy = true
	var top: Modal = s.modals[-1]
	top.status = "Starting run…"
	var r := s.run()
	await Game.command("new", {"character": int(r.get("character", 0)), "level": level, "variant": int(r.get("variant", 0)) if r.get("variant") != null else 0, "slot": slot, "replace": replace}, true)
	if _gone(s):
		return
	if Game.last_ok and Game.state.get("run") is Dictionary:
		s.started.emit()
		return
	for m in s.modals:
		m.busy = false
	top.status = Game.last_error if Game.last_error != "" else "The run could not be started."

## web champion: the loop challenge, then its duel (web startDuel: choose, begin, the versus cut-in). The web chooses
## opponent 0; from loop 2 the challenger is Obelisk, so the run's own route is chosen here.
static func _champion(s: RunEnd) -> void:
	Sfx.play("press")
	Pad.rumble(0.4, 0.3, 0.12)
	s.busy = true
	s._apply_focus()
	await Game.command("champion", null, true)
	if not _gone(s) and Game.last_ok:
		var routes: Array = s.run().get("routes", [0])
		await Game.command("choose", int(routes[0]) if not routes.is_empty() else 0, true)
	if not _gone(s) and Game.last_ok:
		await Game.command("begin", null, true)
	if _gone(s):
		return
	if not Game.last_ok:
		s.busy = false
		s.build()
		s.toast("Duel could not start: " + (Game.last_error if Game.last_error != "" else "no reply"))
		return
	var r := s.run()
	var duel: Dictionary = r.get("mobile_duel") if r.get("mobile_duel") is Dictionary else {}
	var who := int(r.get("opponent", 0))
	var v := EncounterReel.new().setup("versus", [who], [int(r.get("character", 0))], [int(duel.get("lp", 8000)), int(duel.get("enemyLP", 8000))], {})
	s.reel = v
	s.add_child(v)
	s.move_child(s.legend, -1)
	s._apply_focus()
	await v.finished
	if _gone(s):
		return
	s.duel.emit()

## web next-loop: the next loop starts in the shop; a refusal (the final loop) is told.
static func _next_loop(s: RunEnd) -> void:
	Sfx.play("press")
	Pad.rumble(0.4, 0.3, 0.12)
	s.busy = true
	s._apply_focus()
	await Game.command("next-loop", null, true)
	if _gone(s):
		return
	s.busy = false
	if str(s.run().get("stage", "")) == "shop":
		s.loop_shop.emit()
		return
	s.build()
	s.toast(Game.last_error if Game.last_error != "" else "The next loop could not start.")
