class_name DuelOwed
## What a desk drag's drop still owes the engine (split from DuelDrag; web hand-drag.js placeFor / afterRender and
## attack-drag.js dragAttackStep): the duel loop asks before anything else answers a prompt you hold. A drop never
## invents an answer: it replays the menu's (the zone the card was dropped on, "Attack directly?", the target).

## The answer DuelDrag `d`'s last drop owes the prompt `m`, {} for none.
static func answer(d: DuelDrag, m: Dictionary) -> Dictionary:
	if int(m.get("player", -1)) != 0:
		return {}
	var kind := int(m.get("type", -1))
	var now := float(Time.get_ticks_msec())
	if kind in [DuelActions.M_IDLECMD, DuelActions.M_BATTLECMD]:
		# A new command prompt ends any play or attack in progress; a played card still in hand goes back.
		d._drop = {}
		d._intent = {}
		if d._parked and not d.active:
			d._release_card()
		return {}
	if not d._drop.is_empty() and now >= float(d._drop.until):
		d._drop = {}
	if not d._drop.is_empty():
		if kind == DuelActions.M_PLACE and int(m.get("count", 1)) <= 1:
			var drop: Dictionary = d._drop
			d._drop = {}
			var info = await Backend.duel("promptInfo")
			return place_for(drop, info.get("choices", []) if info is Dictionary and info.get("choices") is Array else [])
		# Another question on the way (tributes, a target): the zone answer waits 15 s more (web keepAlive).
		d.keep_alive()
	if d._intent.is_empty():
		return {}
	var it: Dictionary = d._intent
	if now > float(it.until):
		d._intent = {}
		return {}
	var info = await Backend.duel("promptInfo")
	if not info is Dictionary:
		return {}
	if info.get("direct", false):
		if it.direct:
			d._intent = {}
		for c in info.get("choices", []):
			if c is Dictionary and c.get("response") is Dictionary and c.response.get("yes") == it.direct:
				return c.response
		return {}
	d._intent = {}
	# web dragAttackStep: the target pick of this attack only (the engine's attacker is the dragged monster).
	var attacker = info.get("attacker")
	if not info.get("attackTarget", false) or it.direct or not attacker is Dictionary:
		return {}
	if int(attacker.get("controller", 1)) != 0 or int(attacker.get("sequence", -1)) != int(it.seq):
		return {}
	var list: Array = m.get("selects", [])
	for k in list.size():
		var c: Dictionary = list[k]
		if int(c.get("controller", 0)) == 1 and int(c.get("location", 0)) == DuelSession.MZONE and int(c.get("sequence", -1)) == int(it.target):
			return {"type": DuelActions.R_CARD, "indicies": [k]}
	return {}

## web dropPlace: the offered zone the card was dropped on, else the nearest offered one of yours.
static func place_for(drop: Dictionary, choices: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	for c in choices:
		if not c is Dictionary or not c.get("response") is Dictionary:
			continue
		var places = c.response.get("places")
		if not places is Array or places.is_empty() or not places[0] is Dictionary or int(places[0].get("player", 1)) != 0:
			continue
		var p: Dictionary = places[0]
		if int(p.location) == int(drop.zone.loc) and int(p.sequence) == int(drop.zone.seq):
			return c.response
		var dist := DuelBoard.zone_rect(0, int(p.location), int(p.sequence)).get_center().distance_to(drop.at)
		if dist < best_d:
			best_d = dist
			best = c.response
	return best
