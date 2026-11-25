class_name ProbeBoard
## The probe's duel:board step helpers (split from probe_duel.gd): which answer builds the board scene and when it is
## ready.

static func _count(session: DuelSession, p: int) -> int:
	var n := 0
	for key in ["monsters", "spells"]:
		for c in session.side(p).get(key, []):
			if c is Dictionary:
				n += 1
	return n

## Your side of the board scene: no attacks, a face-up monster turned to defence, a Set Spell/Trap, a monster summoned
## in attack position to turn later; the rest is the engine's own choice.
static func board_pick(session: DuelSession, choices) -> Variant:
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

static func _own(session: DuelSession) -> Dictionary:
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
static func board_ready(session: DuelSession) -> bool:
	var own := _own(session)
	if not (own.face_up_def and own.set_spell and _count(session, 1) >= 1):
		return false
	for p in 2:
		for c in session.side(p).get("monsters", []):
			if c is Dictionary and DuelSession.face_up(c) and not DuelSession.defense(c):
				return true
	return false
