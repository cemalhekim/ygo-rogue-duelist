class_name DuelMotion
extends RefCounted
## Plays the engine's presentation cues after an answer (web mobile.js playDuelCues / playDuelCue / playBoardCue with
## duel-motion.js): every card that changes place travels from its old place to the new one as the same DuelCard node
## (hand, zone or pile), the LP bars count, banners and the chain panel show, an attack streaks to its target. Each cue
## waits the web's window (cueWindow: CPU pace, 1.2 x) or its flight, whichever is longer; the screen reads the
## snapshot again afterwards, so whatever a cue did not move settles there with springs.

## Emitted as a cue starts (the probe waits on these to catch frames mid-way).
signal cue_started(cue: Dictionary)

const PILE_KIND := {1: "deck", 16: "grave", 32: "banished", 64: "extra"}
const MOVE_TO := {2: "hand", 1: "Deck", 16: "Graveyard", 32: "banished cards", 64: "Extra Deck", 4: "monster zone", 8: "Spell/Trap zone"}
const PHASE_NAMES := {1: "DRAW PHASE", 2: "STANDBY PHASE", 4: "MAIN PHASE 1", 256: "MAIN PHASE 2", 512: "END PHASE"}
## web duelFlight durations (s): a move and a draw.
const MOVE_FLIGHT := 0.26
const DRAW_FLIGHT := 0.035

var screen: DuelScreen
var board: DuelBoard
var hand: DuelHand
var lp_bar: DuelLpBar
var fx: DuelFx
var session: DuelSession
## The effects that scale with the numbers (web juice.js): flames, shake, hits, finishers, cut-ins…
var juice: DuelJuice
## Cards in the air right now (the probe's "in flight" frames).
var flying := 0
var playing := false
## web playDuelCues quick: Faster Animations and the cues of your own action play at the quicker pace.
var quick := false

func _init(owner: DuelScreen) -> void:
	screen = owner
	board = owner.board
	hand = owner.hand
	lp_bar = owner.lp_bar
	fx = owner.fx
	session = owner.session
	juice = DuelJuice.new(owner)

static func phase_name(phase: int) -> String:
	return "BATTLE PHASE" if phase >= 8 and phase < 256 else PHASE_NAMES.get(phase, "DUEL")

## web cueWindow: the CPU pace of a cue, in seconds; `quick` caps it (70 ms, an attack 180 ms) before the 1.2 x.
func window(cue: Dictionary) -> float:
	var kind := str(cue.get("kind", ""))
	var cpu := 300.0
	if kind == "phase":
		cpu = 30.0 if int(cue.get("phase", 0)) in [1, 2] else 24.0
	elif kind == "turn" or kind == "move":
		cpu = 120.0
	elif kind == "draw":
		cpu = 35.0
	if quick:
		cpu = minf(cpu, 180.0 if kind == "attack" else 70.0)
	var extra := (120.0 if session.finished() and kind == "attack" else 0.0) + (350.0 if cue.get("cpuBattleEntry", false) else 0.0)
	return (extra + 1.2 * cpu) / 1000.0

func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await screen.wait(seconds)

## Plays the cues in order. `player_action`: they follow your own answer (phase banners show then, as on the web).
## With Summon Cut-ins off the Fusion and signature cues are left out (web playDuelCues); with them on, a Fusion
## Summon's own summon cue gives way to its cut-in and a legendary monster's summon is its cut-in.
func play(cues: Array, player_action: bool) -> void:
	playing = true
	quick = player_action and GameSettings.flag("fasterAnimations")
	var cutins := GameSettings.effect_on("cutins")
	var fusion_code := -1
	var fusion_cue := {}
	for cue in cues:
		if cutins and cue is Dictionary and str(cue.get("kind", "")) == "fusion-summon":
			fusion_code = int(cue.get("code", 0))
			fusion_cue = cue
			break
	var legendary := {}
	var merged := {}
	# The places of the moves left to the Fusion cut-in: their cards are still there, hidden while it plays.
	var kept_back: Array = []
	for i in cues.size():
		var cue = cues[i]
		if not cue is Dictionary or not is_instance_valid(screen) or merged.has(i):
			continue
		var kind := str(cue.get("kind", ""))
		if kind in ["fusion-summon", "signature-summon"] and not cutins:
			continue
		if kind == "summon" and int(cue.get("code", 0)) == fusion_code:
			continue
		# web playDuelCues: the Fusion Monster's move out of the Extra Deck and its materials' moves are left to the
		# cut-in (the screen reads the snapshot afterwards).
		if kind == "move" and not fusion_cue.is_empty() and _fusion_move(cue, fusion_cue):
			kept_back.append(cue.get("from", {}))
			continue
		# Any other board action takes the stage back from the chain panel (web retireChainPanel).
		if kind not in ["chain", "effect-action", "flip-reveal", "flip-hide", "relic", "relic-ask"]:
			fx.retire_chain()
		cue_started.emit(cue)
		match kind:
			"move", "draw":
				await _move(cue)
			"summon", "set":
				var code := int(cue.get("code", 0))
				if kind == "summon" and cutins and JuiceCutin.legendary(code) and not legendary.has(code):
					legendary[code] = true
					await juice.legendary(code)
					continue
				_land(cue)
				if kind == "summon":
					juice.summon(cue)
				await _wait(window(cue))
			"attack":
				await _attack(cue)
			"lp":
				_life(cue)
			"lethal-hit":
				await _lethal(cue, cues, i, merged)
			"turn":
				var mine := int(cue.get("player", 0)) == 0
				lp_bar.next_turn()
				fx.banner("YOUR TURN" if mine else "OPPONENT’S TURN", maxf(window(cue), 0.95), true)
				await _wait(window(cue))
			"phase":
				var phase := int(cue.get("phase", 0))
				board.show_phase(phase)
				if player_action or cue.get("cpuBattleEntry", false):
					fx.banner(phase_name(phase), maxf(window(cue), 0.7))
				await _wait(window(cue))
			"chain":
				var stage := str(cue.get("stage", "activate"))
				fx.show_chain(int(cue.get("code", 0)), int(cue.get("link", 1)), str(cue.get("text", "")), "Resolving" if stage == "resolve" else "Negated" if stage == "negated" else "Activated")
				if stage == "activate":
					juice.chain_link(int(cue.get("link", 1)))
				await _wait(0.35 if stage == "resolve" else 0.25)
			"flip-reveal", "flip-hide":
				_flip(cue, kind == "flip-reveal")
			"reveal":
				await screen.commands.reveal(str(cue.get("text", "")), cue.get("cards", []))
			"coin", "dice":
				await _toss(cue)
			"effect-action", "announcement":
				if str(cue.get("text", "")) != "":
					fx.banner(str(cue.text), 1.1)
				await _wait(0.3 if int(cue.get("player", 0)) == 1 else 0.5)
			"fusion-summon":
				fx.clear_banner()
				await juice.fusion(cue, kept_back)
				var code := int(cue.get("code", 0))
				if JuiceCutin.legendary(code) and not legendary.has(code):
					legendary[code] = true
					await juice.legendary(code)
			"signature-summon":
				_land({"card": cue.get("card", {}), "kind": "summon"})
				if not legendary.has(int(cue.get("code", 0))):
					await juice.signature(cue)
			_:
				pass
	# web finishDuelAnimations: the duel's end waits for a finishing-blow banner still up.
	while session.finished() and juice.finishing() and not screen.closing:
		await screen.wait(0.05)
	playing = false
	quick = false

## A move the Fusion cut-in stands for: the Fusion Monster from the Extra Deck to a Monster Zone, or one of its
## materials leaving the place it was taken from.
static func _fusion_move(cue: Dictionary, fusion: Dictionary) -> bool:
	var from: Dictionary = cue.get("from") if cue.get("from") is Dictionary else {}
	var to: Dictionary = cue.get("to") if cue.get("to") is Dictionary else {}
	var code := int(cue.get("code", 0))
	if code == int(fusion.get("code", 0)) and int(from.get("location", 0)) == DuelSession.EXTRA and int(to.get("location", 0)) == DuelSession.MZONE:
		return true
	for m in fusion.get("materialCards", []):
		if m is Dictionary and int(m.get("code", 0)) == code and int(m.get("controller", -1)) == int(from.get("controller", -2)) and int(m.get("location", -1)) == int(from.get("location", -2)) and int(m.get("sequence", -1)) == int(from.get("sequence", -2)):
			return true
	return false

## web lethal-hit: the blow that follows lands now as one impact (exact lethal: no shake), its LP count pulses for
## 0.52 s; without a following LP cue the board takes a single heavy shake.
func _lethal(cue: Dictionary, cues: Array, at: int, merged: Dictionary) -> void:
	var p := int(cue.get("player", 1))
	var hit := -1
	for j in range(at + 1, cues.size()):
		var c = cues[j]
		if c is Dictionary and str(c.get("kind", "")) == "lp" and int(c.get("player", -1)) == p and (int(c.get("amount", 0)) < 0 or hit < 0):
			hit = j
			if int(c.get("amount", 0)) < 0:
				break
	if hit >= 0:
		merged[hit] = true
		_life(cues[hit], true)
	if GameSettings.reduced_motion():
		return
	if hit < 0:
		juice.shake.start(6.0, 0.38)
	juice.portrait.lp_pulse(p)
	await _wait(0.52)

## The player a cue is about (the card's controller, else the cue's player; -1 when neither).
static func player_of(cue: Dictionary) -> int:
	for k in ["to", "from", "card"]:
		if cue.get(k) is Dictionary and cue[k].get("controller") != null:
			return int(cue[k].controller)
	return int(cue.get("player", -1)) if cue.get("player") != null else -1

## web playBoardCue move / draw: the card's node flies from its old place to the new one.
func _move(cue: Dictionary) -> void:
	var from: Dictionary = cue.get("from") if cue.get("from") is Dictionary else {}
	var to: Dictionary = cue.get("to") if cue.get("to") is Dictionary else {}
	var code := int(cue.get("code", 0))
	var draw := str(cue.kind) == "draw"
	var fp := int(from.get("controller", 0))
	var tp := int(to.get("controller", fp))
	var floc := int(from.get("location", 0))
	var tloc := int(to.get("location", 0))
	var pos := int(to.get("position", 0))
	var reason := int(cue.get("reason", 0))
	var removal := "tribute" if reason & 2 else "destroy" if reason & 1 else ""
	var node := _depart(fp, floc, int(from.get("sequence", -1)), code, int(from.get("position", DuelSession.FACEUP)) & DuelSession.FACEUP != 0)
	if node == null:
		return
	if removal != "":
		node.scl.kick(-2.5)
	# A card that lands face down flies face down; one landing in Defense Position flies sideways (web cardFlight).
	var field := tloc == DuelSession.MZONE or tloc == DuelSession.SZONE
	var up := code > 0
	if field:
		up = up and pos & DuelSession.FACEUP != 0
	elif tloc == DuelSession.HAND:
		up = up and tp == 0
	elif tloc == DuelSession.REMOVED:
		up = up and pos & DuelSession.FACEUP != 0
	elif tloc in [DuelSession.DECK, DuelSession.EXTRA]:
		up = false
	if draw:
		up = false
	node.set_face(code if code > 0 else node.code, up and (code > 0 or node.code > 0), DuelLook.back_for(tp))
	node.pos.velocity += Vector2(0, -260)
	node.z_index = 10
	flying += 1
	# web duelFlight: a draw 35 ms, a move 260 ms, 100 ms at the quick pace.
	var flight := DRAW_FLIGHT if draw else (0.1 if quick else MOVE_FLIGHT)
	# web: the caption shows when the cue lasts 200 ms or more (every move; a draw is quicker).
	if maxf(window(cue), flight) >= 0.2:
		var caption := "Destroyed" if removal == "destroy" else "Tributed" if removal == "tribute" else "Card moved to " + str(MOVE_TO.get(tloc, "another zone"))
		fx.banner(caption, maxf(window(cue), flight))
	if field:
		board.put(node, tp, tloc, int(to.get("sequence", 0)))
		node.set_sideways(tloc == DuelSession.MZONE and pos & DuelSession.DEFENSE != 0)
	elif tloc == DuelSession.HAND:
		hand.put(tp, int(to.get("sequence", -1)) if not draw else -1, node)
	elif PILE_KIND.has(tloc):
		var kind: String = PILE_KIND[tloc]
		var r := DuelBoard.pile_rect(tp, kind)
		node.set_sideways(false)
		if node.get_parent() != board.layer:
			node.reparent(board.layer, true)
		node.move_to(r.get_center(), r.size)
		_arrive_later(node, tp, kind, code if up else 0)
	else:
		# A token leaving the field: it fades where it is.
		node.vanish()
	screen.after(0.4, func(): flying -= 1)
	await _wait(maxf(window(cue), flight))

## The node that leaves a place: the hand's or the zone's own card; a pile hands out a new one on top of itself (face
## up from the Graveyard, from the banished pile only when it lay there face up: `from_up`, hidden information).
func _depart(p: int, loc: int, seq: int, code: int, from_up: bool = true) -> DuelCard:
	var node: DuelCard = null
	if loc == DuelSession.HAND:
		node = hand.take(p, seq)
		if node == null:
			node = _spawn(DuelHand.anchor(p), DuelHand.card_box(p), code, p, false)
	elif loc == DuelSession.MZONE or loc == DuelSession.SZONE:
		node = board.take(p, loc, seq)
		if node == null:
			var r := DuelBoard.zone_rect(p, loc, seq)
			node = _spawn(r.get_center(), r.size, code, p, code > 0)
	elif PILE_KIND.has(loc):
		var kind: String = PILE_KIND[loc]
		board.take_pile(p, kind)
		var r := DuelBoard.pile_rect(p, kind)
		node = _spawn(r.get_center(), r.size, code, p, code > 0 and (kind == "grave" or kind == "banished" and from_up))
	return node

func _spawn(at: Vector2, box: Vector2, code: int, p: int, up: bool) -> DuelCard:
	var node := DuelCard.new()
	board.layer.add_child(node)
	node.snap_to(at, box)
	node.set_face(code, up, DuelLook.back_for(p))
	return node

## A card that flew to a pile joins it as it arrives and leaves the screen.
func _arrive_later(node: DuelCard, p: int, kind: String, code: int) -> void:
	screen.after(0.24, func():
		board.land_pile(p, kind, code)
		if is_instance_valid(node):
			node.vanish())

## web summonImpact: the summoned or Set card lands with a bump.
func _land(cue: Dictionary) -> void:
	var c: Dictionary = cue.get("card") if cue.get("card") is Dictionary else {}
	var node := board.node_at(int(c.get("controller", 0)), int(c.get("location", 0)), int(c.get("sequence", 0)))
	if node:
		juice.action(node, 3.0 if str(cue.kind) == "summon" else 1.5, int(c.get("controller", 0)) == 0)

## web attack cue: the attacker lights and lunges, a streak runs to its target (a monster, else the defender's hand).
func _attack(cue: Dictionary) -> void:
	var c: Dictionary = cue.get("card") if cue.get("card") is Dictionary else {}
	var p := int(c.get("controller", 0))
	var from := DuelBoard.zone_rect(p, DuelSession.MZONE, int(c.get("sequence", 0))).get_center()
	var t = cue.get("target")
	var to := DuelHand.anchor(1 - p)
	if t is Dictionary and int(t.get("location", 0)) == DuelSession.MZONE:
		to = DuelBoard.zone_rect(int(t.get("controller", 1 - p)), DuelSession.MZONE, int(t.get("sequence", 0))).get_center()
	var pace := window(cue)
	fx.beam(from, to, minf(0.65, pace))
	var node := board.node_at(p, DuelSession.MZONE, int(c.get("sequence", 0)))
	if node:
		node.pos.velocity += (to - from).normalized() * 900.0
		juice.action(node, 2.0, p == 0)
	await _wait(pace)

## web playLifeCue: the bar counts to the new LP and the amount floats by it, with its juice; it never blocks.
## `lethal`: the blow a lethal-hit cue announced.
func _life(cue: Dictionary, lethal: bool = false) -> void:
	var p := int(cue.get("player", 0))
	var amount := int(cue.get("amount", 0))
	lp_bar.count_to(p, int(cue.get("before", lp_bar.lp[p].target)) + amount)
	fx.float_lp(p, amount)
	juice.life(cue, lethal)

func _flip(cue: Dictionary, up: bool) -> void:
	var c: Dictionary = cue.get("card") if cue.get("card") is Dictionary else {}
	var p := int(c.get("controller", 0))
	var node := board.node_at(p, int(c.get("location", 0)), int(c.get("sequence", 0)))
	if node == null:
		return
	var code := int(cue.get("code", 0))
	node.set_face(code if code > 0 else node.code, up and (code > 0 or node.code > 0), DuelLook.back_for(p))

## web coin / dice (play3DToss): the toss plays over the field (DuelToss), the chain panel and banner put away.
func _toss(cue: Dictionary) -> void:
	fx.retire_chain()
	fx.clear_banner()
	await DuelToss.play(screen, cue)
