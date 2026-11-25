class_name ProbeJuice
## The probe's duel-juice waits (split from probe_duel.gd): duel:until=<effect> returns a moment into that effect, so a
## following shot catches it mid-way.
##   fired by DuelJuice: hit, heal, finisher, summon (a heavy summon's dust), stat, cutin, fusion, signature, chain (a
##                       fourth link's rattle)
##   states:             flames (a monster burns), critical (an LP count is critical), handwarn (your hand is over the
##                       limit), deckwarn (your Deck warns: 10 cards or fewer), raised (a monster on the field shows
##                       more ATK than it has printed: the moment a raise lands, with the stat pop-up on or off)

## Seconds after the effect starts at which the frame is taken.
const DELAY := {"hit": 0.09, "heal": 0.3, "finisher": 0.45, "summon": 0.12, "stat": 0.22, "cutin": 1.3, "fusion": 0.9, "signature": 0.3, "chain": 0.06}
const STATES := ["flames", "critical", "handwarn", "deckwarn", "raised"]

static func handles(what: String) -> bool:
	return DELAY.has(what) or what in STATES

static func until(screen: DuelScreen, what: String, tree: SceneTree) -> void:
	var juice: DuelJuice = screen.motion.juice
	var hit := [false]
	var watch := func(effect: String): hit[0] = hit[0] or effect == what
	if DELAY.has(what):
		juice.fired.connect(watch)
	var deadline := Time.get_ticks_msec() + 90000
	while not hit[0] and Time.get_ticks_msec() < deadline:
		if what in STATES and _state(screen, what):
			hit[0] = true
			break
		ProbeDuel.start_toss(screen)
		await tree.process_frame
	if DELAY.has(what):
		juice.fired.disconnect(watch)
	if not hit[0]:
		push_error("probe: no " + what + " effect for 90 s")
		return
	print("probe: juice ", what)
	await tree.create_timer(DELAY.get(what, 0.0)).timeout

static func _state(screen: DuelScreen, what: String) -> bool:
	match what:
		"flames":
			return screen.board.cards.values().any(func(n): return is_instance_valid(n) and n.power > 0)
		"critical":
			return screen.motion.juice.danger.critical.has(true)
		"handwarn":
			return screen.hand.own.any(func(n): return n.excess)
		"deckwarn":
			return screen.board.deck_warn != ""
		"raised":
			return screen.board.cards.values().any(func(n): return is_instance_valid(n) and int(n.stats.get("attack", -1)) > int(n.stats.get("base_attack", 1 << 30)))
	return false
