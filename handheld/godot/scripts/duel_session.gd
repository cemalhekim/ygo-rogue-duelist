class_name DuelSession
extends RefCounted
## The engine conversation of one duel (web mobile.js startDuel / respond): starts the run's saved duel in the host's
## MobileDuel exactly as the web does, replays the saved responses when resuming, answers prompts and records every
## answer in the run (campaign "response", a checkpoint at each turn or phase change). The screen reads plain data:
## `snap` (the engine snapshot: lp, turn, phase, player, pending, finished, players[2]{monsters, spells, hand, grave,
## banished, deck, extra, deckTop, locked}).

signal changed
## Recording an answer in the run failed: the screen tells the player.
signal save_failed(message: String)

## Engine constants (ocgcore: OcgLocation, OcgPosition).
const HAND := 2
const MZONE := 4
const SZONE := 8
const GRAVE := 16
const REMOVED := 32
const EXTRA := 64
const DECK := 1
const FACEUP := 5
const DEFENSE := 12

var snap: Dictionary = {}
var error := ""
## Why the last respond() returned false: "refused" or "unsaved" ("" after a recorded answer).
var failure := ""
## Final Countdown copies that resolved: [{player, turn}] (MobileDuel.finalCountdowns).
var countdowns: Array = []
## Opponent's hand cards you have seen through an effect: {"<controller>:<sequence>": code} (MobileDuel.revealedHands[0]).
var revealed: Dictionary = {}
## Debug only (probe duel:custom): answers are not recorded in the run.
var unsaved := false
## Counts the engine's prompts: a new one with every answer the engine takes (DuelChain tells a held prompt by it).
var serial := 0

func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

func setup() -> Dictionary:
	var r := run()
	return r.get("mobile_duel") if r.get("mobile_duel") is Dictionary else {}

## web startDuel: a fresh engine duel from the run's mobile_duel; `resume` replays its saved responses. False (and
## `error`) when the host refused.
## `fresh`: the host builds a new engine first (the retry after a failed start).
func start(resume: bool, fresh: bool = false) -> bool:
	var d := setup()
	if d.is_empty():
		error = "No resumable mobile duel."
		return false
	if fresh:
		await Backend.duel_reset()
	# The web destroys the previous duel before starting the next one on the same engine.
	await Backend.duel("destroy")
	if not await _prepare_random(d):
		return false
	var s = await Backend.duel("start", [d.get("deck", []), d.get("enemy", []), d.get("lp", 8000), d.get("enemyLP", 8000), d.get("draw", 5), d.get("seed", 0), d.get("extra", []), d.get("enemyExtra", []), d.get("passives", ""), d.get("enemyDraw", 5) if d.get("enemyDraw") != null else 5])
	if not s is Dictionary:
		error = Backend.last_error
		return false
	if resume:
		for r in d.get("responses", []):
			s = await Backend.duel("respond", [r])
			if not s is Dictionary:
				error = Backend.last_error
				return false
	snap = s
	var sig = await Backend.duel("setSignatures", [signature_monsters()])
	print("duel: %d signature monster(s) for the signature-summon cue" % int(sig if sig != null else 0))
	await _read_extras()
	changed.emit()
	return true

## web duelSignatureMonsters: the monsters among both duelists' signature cards (their own and their variant's).
func signature_monsters() -> Array:
	var r := run()
	var ids: Array = []
	for who in [r.get("character"), r.get("opponent")]:
		if not (who is int or who is float):
			continue
		var c := Game.character(int(who))
		var names: Array = (c.get("cards", []) as Array).duplicate()
		if c.get("alternate") is Dictionary:
			names.append_array(c.alternate.get("cards", []))
		for name in names:
			var card := Game.card_named(str(name))
			var data = card.get("data")
			if not card.is_empty() and data is Dictionary and int(data.get("type", 0)) & 1 and int(card.id) not in ids:
				ids.append(int(card.id))
	return ids

## web prepareEngine: the engine learns the run's randomized cards before the duel starts. A deck holding one the
## host could not install is refused rather than started as a different duel.
func _prepare_random(d: Dictionary) -> bool:
	var needed: Array = []
	for key in ["deck", "enemy", "extra", "enemyExtra"]:
		for id in d.get(key, []):
			if DeckGenres.random_id(int(id)):
				needed.append(int(id))
	await Game.sync_random()
	if needed.is_empty() and Game.random_cards.is_empty():
		return true
	# The host fetches the cards from the campaign itself and answers with the ids it installed.
	var ids = await Backend.duel("prepareRandom")
	if not ids is Array:
		error = Backend.last_error
		return false
	var known := {}
	for id in ids:
		known[int(id)] = true
	for id in needed:
		if not known.has(id):
			error = "The run's randomized cards could not be loaded."
			return false
	return true

## Engine data the snapshot leaves out: Final Countdown turns and the opponent's revealed hand cards.
func _read_extras() -> void:
	var fc = await Backend.duel_get("finalCountdowns")
	countdowns = fc if fc is Array else []
	var rh = await Backend.duel_get("revealedHands.0")
	revealed = rh if rh is Dictionary else {}

## web engine.handRevealed(0, c): a public card or one an effect showed you.
func hand_revealed(c: Dictionary) -> bool:
	if int(c.get("code", 0)) == 0:
		return false
	if c.get("isPublic", false) or c.get("is_public", false):
		return true
	var key := "%d:%d" % [int(c.get("controller", 1)), int(c.get("sequence", -1))]
	return revealed.has(key) and int(revealed[key]) == int(c.get("code", 0))

## Answers the pending prompt and records the answer in the run (web respond(): command "response" with a checkpoint
## when the turn or phase changed).
## The answer is sent and saved as the host gave it (BigInts as "123n", web encode); JSON floats that are whole numbers
## go back as integers so the save matches the web's. A save that fails is reported (web: toast "Selection could not
## resolve: …") and returns false, so the caller never carries on as if it was recorded.
## `failure` tells the two ways it can return false apart: "refused" (the engine did not take the answer, the duel is
## unchanged) and "unsaved" (the engine took it and the duel moved on, but the run could not record it).
func respond(response: Dictionary) -> bool:
	response = _ints(response)
	failure = ""
	var before := [int(snap.get("turn", 0)), int(snap.get("phase", 0))]
	var s = await Backend.duel("respond", [response])
	if not s is Dictionary:
		error = Backend.last_error
		failure = "refused"
		return false
	snap = s
	serial += 1
	await _read_extras()
	var saved := true
	if not unsaved:
		await Game.command("response", {"response": response, "checkpoint": before != [int(s.get("turn", 0)), int(s.get("phase", 0))]})
		saved = Game.last_ok
		if not saved:
			failure = "unsaved"
			error = Game.last_error if Game.last_error != "" else "the answer could not be saved"
			save_failed.emit("Selection could not resolve: " + error)
	changed.emit()
	return saved

static func _ints(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _ints(v[k])
		return out
	if v is Array:
		return v.map(func(x): return _ints(x))
	return v

## web pause: the run is saved with every response so far, to be resumed from Continue.
func checkpoint() -> void:
	await Game.command("duel-checkpoint")

func pending() -> Dictionary:
	return snap.get("pending") if snap.get("pending") is Dictionary else {}

func finished() -> bool:
	return snap.get("finished") is Dictionary

func side(p: int) -> Dictionary:
	var players: Array = snap.get("players", [])
	return players[p] if p < players.size() and players[p] is Dictionary else {}

## The live card at a place, or {} (field rows are padded with nulls by the engine).
func at(p: int, loc: int, seq: int) -> Dictionary:
	var key: String = {HAND: "hand", MZONE: "monsters", SZONE: "spells", GRAVE: "grave", REMOVED: "banished"}.get(loc, "")
	var list = side(p).get(key, [])
	if list is Array and seq >= 0 and seq < list.size() and list[seq] is Dictionary:
		return list[seq]
	return {}

func hand(p: int) -> Array:
	var out: Array = []
	for c in side(p).get("hand", []):
		if c is Dictionary:
			out.append(c)
	return out

## The cards of a pile (grave, banished) bottom first, or its count (deck, extra).
func pile_cards(p: int, kind: String) -> Array:
	var out: Array = []
	var list = side(p).get(kind, [])
	if list is Array:
		for c in list:
			if c is Dictionary:
				out.append(c)
	return out

func pile_count(p: int, kind: String) -> int:
	var v = side(p).get(kind, 0)
	return v.size() if v is Array else int(v)

## Your own Extra Deck cards (web showPile: engine.query(0, EXTRA)).
## null when the host could not answer.
func extra_cards() -> Variant:
	var rows = await Backend.duel("query", [0, EXTRA])
	if not rows is Array:
		error = Backend.last_error
		return null
	var out: Array = []
	for c in rows:
		if c is Dictionary:
			out.append(c)
	return out

## The turn number the web shows: the opponent's first turn counts as turn 0 when they start (renderDuel displayTurn).
func display_turn() -> int:
	return maxi(0, int(snap.get("turn", 0)) - (1 if int(run().get("first_player", 0)) == 1 else 0))

static func face_up(c: Dictionary) -> bool:
	return int(c.get("position", 0)) & FACEUP != 0

static func defense(c: Dictionary) -> bool:
	return int(c.get("position", 0)) & DEFENSE != 0
