class_name DuelPick
extends RefCounted
## What a card pick prompt asks and what you have marked (web selectionEntries, chooseTarget, materialStatus,
## confirmTargets), shared by the pick on the board (DuelPickInPlace) and the candidate grid (DuelPickGrid): choose
## card(s), tributes, materials for a sum, and select / unselect materials. Hidden cards are never named (web
## targetKnown, read by the host as `known`).

signal changed

var m: Dictionary
var kind := 0
## [{i, c, known, code}]: the prompt's cards in its own order (select/unselect: the selectable ones, then the selected).
var entries: Array = []
## Marked indices -> true. Select/unselect prompts mark the cards already selected (the engine's unselect list).
var picked := {}
var valid := false
var status := ""
var _asked := 0

func _init(prompt: Dictionary, info: Dictionary) -> void:
	m = prompt
	kind = int(m.get("type", 0))
	var list: Array = []
	if kind == DuelActions.M_UNSELECT:
		list = (m.get("select_cards", []) as Array) + (m.get("unselect_cards", []) as Array)
	else:
		list = m.get("selects", [])
	var known: Array = info.get("known", []) if info.get("known") is Array else []
	for i in list.size():
		var c: Dictionary = list[i]
		var k: bool = i < known.size() and known[i] == true
		entries.append({"i": i, "c": c, "known": k, "code": int(c.get("code", 0)) if k else 0})
	if kind == DuelActions.M_UNSELECT:
		for i in range((m.get("select_cards", []) as Array).size(), list.size()):
			picked[i] = true

## web boardEntry: a card on the field (either side) or in your own hand is picked where it is (zones the mat shows:
## Monster Zones 1-5, Spell & Trap Zones 1-5 and the Field Zone).
static func on_board(c: Dictionary) -> bool:
	var loc := int(c.get("location", 0))
	var seq := int(c.get("sequence", -1))
	if loc == DuelSession.MZONE:
		return seq >= 0 and seq < 5
	if loc == DuelSession.SZONE:
		return seq >= 0 and seq <= 5
	return loc == DuelSession.HAND and int(c.get("controller", c.get("player", 0))) == 0

func all_on_board() -> bool:
	for e in entries:
		if not on_board(e.c):
			return false
	return true

## web promptMarkup's label: the card's own hint, else the kind of pick.
func label(hint: String) -> String:
	if hint != "":
		return hint
	if kind == DuelActions.M_TRIBUTE:
		return "Choose tributes"
	if kind in [DuelActions.M_SUM, DuelActions.M_UNSELECT]:
		return "Choose materials"
	return "Choose a highlighted card"

## How far you are: "1/2" while a fixed number (above one) is asked, "2 selected" otherwise ("" before the first mark
## and for a one-card pick).
func count_text() -> String:
	# web: a select/unselect prompt stages each card instead of marking it, so it never shows a count.
	if kind == DuelActions.M_UNSELECT:
		return ""
	if kind == DuelActions.M_SUM:
		return "%d selected" % picked.size() if not picked.is_empty() else ""
	var lo := int(m.get("min", 1))
	var hi := int(m.get("max", 1))
	if lo == hi:
		return "%d/%d" % [units(), lo] if lo > 1 else ""
	return "%d selected" % picked.size() if not picked.is_empty() else ""

## Tribute value of the marked cards (a monster that counts as two tributes counts twice).
func units() -> int:
	var n := 0
	for i in picked:
		var rp := int(m.selects[i].get("release_param", 0)) if kind == DuelActions.M_TRIBUTE else 0
		n += rp if rp > 0 else 1
	return n

## A prompt for one card: picking it answers at once (web chooseTarget: the pick is full and valid).
func single() -> bool:
	return kind in [DuelActions.M_CARD, DuelActions.M_TRIBUTE] and int(m.get("max", 1)) == 1

## web chooseTarget: marks or unmarks a card. A one-card pick replaces its mark; a full pick refuses another
## ("full"). Returns "picked", "unpicked" or "full".
func toggle(i: int) -> String:
	if picked.has(i):
		picked.erase(i)
		check()
		return "unpicked"
	var most := int(m.get("max", 0))
	if most == 1:
		picked.clear()
	if most > 0 and picked.size() + 1 > most:
		return "full"
	picked[i] = true
	check()
	return "picked"

## Select / unselect prompts: Start finishes when the engine allows it (web "Confirm materials"), B cancels when it
## allows that instead.
func can_finish() -> bool:
	return kind == DuelActions.M_UNSELECT and m.get("can_finish", false) == true

func can_cancel() -> bool:
	if kind == DuelActions.M_UNSELECT:
		return m.get("can_cancel", false) == true and not can_finish()
	return m.get("can_cancel", false) == true

## web materialStatus: whether the marks answer the prompt and the status line. A sum asks the engine
## (MobileDuel.sumValid); a reply to older marks is dropped.
func check() -> void:
	if kind == DuelActions.M_UNSELECT:
		valid = can_finish()
		status = "Selection is valid." if valid else "Choose or remove materials to complete the selection."
		changed.emit()
		return
	if kind == DuelActions.M_SUM:
		valid = false
		_asked += 1
		_check_sum(picked.keys(), _asked)
		return
	var n := units()
	valid = n >= int(m.get("min", 1)) and picked.size() <= int(m.get("max", 1))
	status = "Selection is valid." if valid else "Selected %d; choose %d–%d%s." % [n, int(m.get("min", 1)), int(m.get("max", 1)), " tribute value" if kind == DuelActions.M_TRIBUTE else " cards"]
	changed.emit()

func _check_sum(indices: Array, asked: int) -> void:
	var low := 0
	var high := 0
	for c in (m.get("selects_must", []) as Array) + indices.map(func(i): return m.selects[i]):
		var a := int(c.get("amount", 0))
		var x := a & 65535
		var y := (a >> 16) if a >> 16 else x
		low += mini(x, y)
		high += maxi(x, y)
	_ask_sum(weakref(self), indices, asked, "%d" % low if low == high else "%d–%d" % [low, high])

## The engine's answer arrives in a static function holding only a weak reference, so a pick dropped (or a game quit)
## while the question is on its way is not kept alive by it.
static func _ask_sum(me: WeakRef, indices: Array, asked: int, levels: String) -> void:
	var ok = await Backend.duel("sumValid", [indices])
	var pick: DuelPick = me.get_ref()
	if pick == null or asked != pick._asked:
		return
	pick.valid = ok == true
	pick.status = "Selected Levels: %s / %d%s. %s" % [levels, int(pick.m.get("amount", 0)), " or more" if pick.m.get("select_max", false) else "", "Valid materials." if pick.valid else "Choose a valid combination; extra unnecessary materials cannot be used."]
	pick.changed.emit()

## A sum card's value line under its tile ("Value 3", "Value 4 / 6").
func value_text(e: Dictionary) -> String:
	if kind != DuelActions.M_SUM:
		return ""
	var a := int(e.c.get("amount", 0))
	return "Value %d%s" % [a & 65535, (" / %d" % (a >> 16)) if a >> 16 else ""]

## web confirmTargets: the marked cards in the prompt's order. Indices stay plain ints.
func response() -> Dictionary:
	if kind == DuelActions.M_UNSELECT:
		return {"type": DuelActions.R_UNSELECT, "index": null}
	var indices: Array = picked.keys()
	indices.sort()
	return {"type": _type(), "indicies": indices}

## web chooseTarget on a select/unselect prompt: the card answers at once (the engine asks again with the new lists).
func unselect_response(i: int) -> Dictionary:
	return {"type": DuelActions.R_UNSELECT, "index": i}

func cancel_response() -> Dictionary:
	if kind == DuelActions.M_UNSELECT:
		return {"type": DuelActions.R_UNSELECT, "index": null}
	return {"type": _type(), "indicies": null}

func _type() -> int:
	return DuelActions.R_TRIBUTE if kind == DuelActions.M_TRIBUTE else DuelActions.R_SUM if kind == DuelActions.M_SUM else DuelActions.R_CARD
