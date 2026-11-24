class_name DuelActions
extends RefCounted
## The engine's prompt codes (ocgcore OcgMessageType / OcgResponseType / SelectIdleCMDAction / SelectBattleCMDAction)
## and the legal actions of your command prompt (web mobile.js legalCardActions, showCardActions, phaseAction): the
## engine's labelled choices for the pending Main Phase or Battle Phase prompt, read once per prompt.

const M_BATTLECMD := 10
const M_IDLECMD := 11
const M_EFFECTYN := 12
const M_YESNO := 13
const M_OPTION := 14
const M_CARD := 15
const M_CHAIN := 16
const M_PLACE := 18
const M_POSITION := 19
const M_TRIBUTE := 20
const M_SORT_CHAIN := 21
const M_COUNTER := 22
const M_SUM := 23
const M_DISFIELD := 24
const M_SORT_CARD := 25
const M_UNSELECT := 26
const M_RPS := 132
const M_RACE := 140
const M_ATTRIB := 141
const M_ANN_CARD := 142
const M_ANN_NUMBER := 143

const R_BATTLECMD := 0
const R_IDLECMD := 1
const R_CARD := 5
const R_UNSELECT := 7
const R_CHAIN := 8
const R_TRIBUTE := 12
const R_COUNTER := 13
const R_SUM := 14
const R_RACE := 16
const R_ATTRIB := 17

## Idle command actions and the pending prompt's list each one indexes.
const IDLE_LISTS := {0: "summons", 1: "special_summons", 2: "pos_changes", 3: "monster_sets", 4: "spell_sets", 5: "activates"}
const IDLE_ACTIVATE := 5
const IDLE_TO_BP := 6
const IDLE_TO_EP := 7
const BATTLE_LISTS := {0: "chains", 1: "attacks"}
const BATTLE_ATTACK := 1
const BATTLE_TO_M2 := 2
const BATTLE_TO_EP := 3

## Piles and the engine location of their cards.
const PILE_LOC := {"deck": 1, "grave": 16, "banished": 32, "extra": 64}

var session: DuelSession
## web battleBlockedUntil: a cancelled prompt keeps the Battle Phase out of reach for 500 ms (ticks in ms), so the
## press that cancelled cannot also enter it.
var battle_blocked_until := 0
## The engine's choices for the pending command prompt: [{label, response, code}] (answers as the host encoded them).
var choices: Array = []

## Your Main Phase or Battle Phase prompt.
func command_prompt() -> bool:
	var m := session.pending()
	return int(m.get("player", -1)) == 0 and int(m.get("type", -1)) in [M_IDLECMD, M_BATTLECMD]

## Reads the choices of the prompt you now hold (none for any other prompt).
func load() -> void:
	choices = []
	if command_prompt():
		var list = await Backend.duel("choices")
		choices = list if list is Array else []

## web legalCardActions + showCardActions: the actions the engine offers for your card at that place, in its order
## (Spells and Traps list Activate first); each {label, response}, the label being the web's button text.
func for_card(p: int, loc: int, seq: int, code: int) -> Array:
	var out: Array = []
	if p != 0 or not command_prompt():
		return out
	var m := session.pending()
	var battle := int(m.get("type", 0)) == M_BATTLECMD
	var lists: Dictionary = BATTLE_LISTS if battle else IDLE_LISTS
	for a in choices:
		if not a is Dictionary or not a.get("response") is Dictionary:
			continue
		var r: Dictionary = a.response
		var action := int(r.get("action", -1))
		if r.get("index") == null or not lists.has(action):
			continue
		var list: Array = m.get(lists[action], [])
		var i := int(r.index)
		if i < 0 or i >= list.size() or not list[i] is Dictionary:
			continue
		var c: Dictionary = list[i]
		if int(c.get("location", -1)) != loc or int(c.get("sequence", -1)) != seq:
			continue
		if int(a.get("code", 0)) != code and not (battle and action == BATTLE_ATTACK):
			continue
		out.append({"label": str(a.get("label", "")).split(" · ")[0], "response": r})
	if code > 0 and not CardFacts.is_monster(Game.card(code)):
		var first := out.filter(func(x): return not battle and int(x.response.get("action", -1)) == IDLE_ACTIVATE)
		out = first + out.filter(func(x): return not first.has(x))
	return out

## web phaseAction: the answer that goes to the Battle Phase (8), Main Phase 2 (256) or the End Phase (512) from the
## prompt you hold, null when the engine does not offer it.
func phase_action(phase: int) -> Variant:
	if phase == 8 and Time.get_ticks_msec() < battle_blocked_until:
		return null
	for a in choices:
		if not a is Dictionary or int(a.get("code", 0)) != 0 or not a.get("response") is Dictionary:
			continue
		var r: Dictionary = a.response
		var t := int(r.get("type", -1))
		var action := int(r.get("action", -1))
		if phase == 8 and t == R_IDLECMD and action == IDLE_TO_BP:
			return r
		if phase == 256 and t == R_BATTLECMD and action == BATTLE_TO_M2:
			return r
		if phase == 512 and ((t == R_IDLECMD and action == IDLE_TO_EP) or (t == R_BATTLECMD and action == BATTLE_TO_EP)):
			return r
	return null

## web guardBattleAfterCancel.
func guard_battle() -> void:
	battle_blocked_until = Time.get_ticks_msec() + 500

## web pileSummons + showPile's pile actions: the cards of your pile that have an action now, as
## [{code, seq, actions}] (the Deck lists only its cards that can Special Summon themselves from it).
func pile_cards(kind: String) -> Array:
	var out: Array = []
	if not command_prompt() or not PILE_LOC.has(kind):
		return out
	var loc: int = PILE_LOC[kind]
	var m := session.pending()
	var seen := {}
	for key in IDLE_LISTS.values() + BATTLE_LISTS.values():
		for c in m.get(key, []):
			if not c is Dictionary or int(c.get("location", -1)) != loc or int(c.get("controller", 0)) != 0:
				continue
			if kind == "deck" and key != "special_summons":
				continue
			var seq := int(c.get("sequence", -1))
			if seen.has(seq):
				continue
			seen[seq] = true
			var list := for_card(0, loc, seq, int(c.get("code", 0)))
			if not list.is_empty():
				out.append({"code": int(c.get("code", 0)), "seq": seq, "actions": list})
	return out

## The engine's label for a phase answer ("Enter battle phase", "Main phase 2", "End turn").
func phase_label(phase: int) -> String:
	var r = phase_action(phase)
	for a in choices:
		if a is Dictionary and a.get("response") == r:
			return str(a.get("label", "")).trim_suffix(" →")
	return ""
