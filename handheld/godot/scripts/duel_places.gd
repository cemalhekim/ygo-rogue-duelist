class_name DuelPlaces
extends RefCounted
## What the duel screen knows about a focusable place (split from DuelScreen): what the card panel shows for it (web
## previewMarkup / data-preview; hidden cards keep their secret), its stat forecast, whether X can inspect it, whether
## A lists it as a pile (web showPile) and the pile list itself.

const PILE_TITLES := {"extra": "Extra Deck", "grave": "Graveyard", "banished": "Banished cards"}

var screen: DuelScreen
## Stat forecasts already asked for this snapshot, by focus key.
var _forecasts := {}
## Counts snapshot changes, so a forecast asked before one is not stored after it.
var _generation := 0

func _init(owner: DuelScreen) -> void:
	screen = owner

## The snapshot changed: forecasts are asked again.
func forget() -> void:
	_forecasts.clear()
	_generation += 1

func describe(it: Dictionary) -> Dictionary:
	var session := screen.session
	var p: int = it.p
	if str(it.key).begins_with("r:"):
		return screen.rail.describe(it.seq)
	if str(it.key).begins_with("h:"):
		var hand := session.hand(0)
		if int(it.seq) >= hand.size():
			return {"hidden": true, "title": "Hand"}
		var c: Dictionary = hand[it.seq]
		return {"code": int(c.get("code", 0)), "live": c}
	if str(it.key).begins_with("e:"):
		var enemy := session.hand(1)
		if int(it.seq) >= enemy.size():
			return {"hidden": true, "title": "Hand"}
		var e: Dictionary = enemy[it.seq]
		return {"code": int(e.get("code", 0)), "live": {}}
	if str(it.pile) != "":
		var top := screen.board.pile_top(p, it.pile)
		if top > 0:
			return {"code": top, "live": {}}
		var count := session.pile_count(p, it.pile)
		return {"hidden": true, "title": DuelBoard.PILE_NAMES[it.pile], "note": "%d %s" % [count, "card" if count == 1 else "cards"], "back": DuelLook.back_for(p) if count > 0 else ""}
	var c2 := session.at(p, it.loc, it.seq)
	if p == 0 or DuelSession.face_up(c2):
		return {"code": int(c2.get("code", 0)), "live": c2 if DuelSession.face_up(c2) or it.loc == DuelSession.MZONE else {}}
	return {"hidden": true, "title": "Face-down card", "back": DuelLook.back_for(int(c2.get("owner", p)) if c2.get("owner") != null else p)}

## web previewMarkup's summonedStats / activeEffects: asked from the host for a known monster (your hand, a Monster
## Zone, your Graveyard's top); the panel adds the lines when the answer comes, if the focus is still there.
func ask_forecast(it: Dictionary, what: Dictionary) -> void:
	var code := int(what.get("code", 0))
	if code == 0 or what.get("hidden", false) or what.get("info", false) or not CardFacts.is_monster(Game.card(code)):
		return
	var key: String = it.key
	var place := []
	if key.begins_with("h:"):
		place = [0, DuelSession.HAND, int(it.seq)]
	elif key.begins_with("z:") and int(it.loc) == DuelSession.MZONE:
		place = [int(it.p), DuelSession.MZONE, int(it.seq)]
	elif str(it.pile) in ["grave", "banished"]:
		var list := screen.session.pile_cards(int(it.p), it.pile)
		if not list.is_empty():
			place = [int(it.p), DuelSession.GRAVE if it.pile == "grave" else DuelSession.REMOVED, int(list[-1].get("sequence", list.size() - 1))]
	if place.is_empty():
		return
	if not _forecasts.has(key):
		var asked := _generation
		var reply = await Backend.duel("statForecast", place + [DuelLook.relics_negated()])
		# A reply for an older snapshot is dropped: the duel changed while it was on its way.
		if asked != _generation or not is_instance_valid(screen):
			return
		_forecasts[key] = reply
	if screen.focus.key == key and _forecasts.get(key) is Dictionary:
		screen.detail.set_forecast(_forecasts[key])

## The code X inspects, 0 when the place shows no card.
func inspectable(it: Dictionary) -> int:
	if it.is_empty():
		return 0
	var d := describe(it)
	return 0 if d.get("hidden", false) else int(d.get("code", 0))

## A pile A can list (web showPile): Graveyards, banished piles and your Extra Deck; the Deck and their Extra Deck
## are hidden.
static func listable(it: Dictionary) -> bool:
	return str(it.get("pile", "")) in ["grave", "banished"] or (it.get("pile", "") == "extra" and int(it.p) == 0)

## web showPile: the pile's cards in a grid; a face-down banished card of the opponent shows only its back.
func list_pile(p: int, kind: String) -> void:
	Sfx.play("open")
	Pad.rumble(0.3, 0.2, 0.08)
	var cards: Array
	if kind == "extra":
		var rows = await screen.session.extra_cards()
		if rows == null:
			var failed_grid := CardGridDialog.new("Your Extra Deck")
			failed_grid.message = "Your Extra Deck could not be read: " + screen.session.error
			screen.push(failed_grid)
			failed_grid.set_entries([])
			return
		cards = rows
	else:
		cards = screen.session.pile_cards(p, kind)
	var grid := CardGridDialog.new(("Opponent’s " if p == 1 else "Your ") + PILE_TITLES[kind])
	var list: Array = []
	for c in cards:
		var public: bool = p == 0 or kind == "grave" or DuelSession.face_up(c)
		list.append({"id": int(c.get("code", 0)), "hidden": not public})
	grid.inspect.connect(func(id): screen.push(CardDialog.new(id)))
	screen.push(grid)
	grid.message = "This pile is empty."
	grid.set_entries(list)
