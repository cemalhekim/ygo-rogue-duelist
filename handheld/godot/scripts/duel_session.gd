class_name DuelSession
extends RefCounted
## The engine conversation of one duel (web mobile.js startDuel / respond): starts the run's saved duel in the host's
## MobileDuel exactly as the web does, replays the saved responses when resuming, answers prompts and records every
## answer in the run (campaign "response", a checkpoint at each turn or phase change). The screen reads plain data:
## `snap` (the engine snapshot: lp, turn, phase, player, pending, finished, players[2]{monsters, spells, hand, grave,
## banished, deck, extra, deckTop, locked}).

signal changed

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

func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

func setup() -> Dictionary:
	var r := run()
	return r.get("mobile_duel") if r.get("mobile_duel") is Dictionary else {}

## web startDuel: a fresh engine duel from the run's mobile_duel; `resume` replays its saved responses. False (and
## `error`) when the host refused.
func start(resume: bool) -> bool:
	var d := setup()
	if d.is_empty():
		error = "No resumable mobile duel."
		return false
	# The web destroys the previous duel before starting the next one on the same engine.
	await Backend.duel("destroy")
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
	changed.emit()
	return true

## Answers the pending prompt and records the answer in the run (web respond(): command "response" with a checkpoint
## when the turn or phase changed).
func respond(response: Dictionary) -> bool:
	var before := [int(snap.get("turn", 0)), int(snap.get("phase", 0))]
	var s = await Backend.duel("respond", [response])
	if not s is Dictionary:
		error = Backend.last_error
		return false
	snap = s
	await Game.command("response", {"response": response, "checkpoint": before != [int(s.get("turn", 0)), int(s.get("phase", 0))]})
	changed.emit()
	return true

## The engine's own choice for the pending prompt (web engine.auto(): the CPU's decision), answered and recorded.
func auto_step() -> bool:
	var r = await Backend.duel("auto")
	if not r is Dictionary:
		error = Backend.last_error
		return false
	return await respond(r)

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
func extra_cards() -> Array:
	var rows = await Backend.duel("query", [0, EXTRA])
	var out: Array = []
	if rows is Array:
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
