class_name Rarity
## Pack rarity tiers (web pack-opening.js cardMarkup, ultra-rarity.js): a card is Ultra Rare when it is a champion card
## or limited to one copy (and not a Super Rare of its pack), Super Rare or Rare when its pack displays it so.
## The ultra list is read from the web's own modules, so both clients always agree.

static var _ultra := {}
static var _loaded := false

static func ultra(id: int) -> bool:
	if not _loaded:
		_load()
	return _ultra.has(id)

static func _load() -> void:
	_loaded = true
	var champions := FileAccess.get_file_as_string(Backend.asset("champion-cards.js"))
	var list := RegEx.create_from_string("\\[([^\\]]*)\\]").search(champions)
	if list:
		for n in RegEx.create_from_string("\\d+").search_all(list.get_string(1)):
			_ultra[int(n.get_string())] = true
	var rules := FileAccess.get_file_as_string(Backend.asset("collector-rules.js"))
	var limits := RegEx.create_from_string("LIMITS\\s*=\\s*Object\\.freeze\\((\\{[^}]*\\})\\)").search(rules)
	if limits:
		var parsed = JSON.parse_string(limits.get_string(1))
		if parsed is Dictionary:
			for k in parsed:
				if int(parsed[k]) == 1:
					_ultra[int(k)] = true
	if _ultra.is_empty():
		push_error("Rarity: the ultra rare list could not be read")

## The pack's entry in content.packs (the Random Pack is not a real booster; web RANDOM_PACK).
static func pack_info(pack_id: String) -> Dictionary:
	for p in Game.content.get("packs", []):
		if str(p.get("id", "")) == pack_id:
			return p
	if pack_id == "RANDOM-PACK":
		return {"id": "RANDOM-PACK", "name": "Random Pack", "rare_display": [], "super_rare_display": [], "randomized": true}
	return {}

static func _lists(info: Dictionary, key: String, id: int) -> bool:
	for v in info.get(key, []):
		if int(v) == id:
			return true
	return false

## "ultra", "super", "rare" or "" for a card pulled from the pack described by `info`.
static func tier(info: Dictionary, id: int) -> String:
	var super_rare := _lists(info, "super_rare_display", id)
	if ultra(id) and not super_rare:
		return "ultra"
	if super_rare:
		return "super"
	if _lists(info, "rare_display", id):
		return "rare"
	return ""

## The label on a revealed card (web <b>ULTRA RARE</b> …).
static func label(t: String) -> String:
	return {"ultra": "ULTRA RARE", "super": "SUPER RARE", "rare": "RARE"}.get(t, "")

## A pack's cards in reveal order: Ultra Rares last, otherwise by each card's first position (web openPacks sort).
static func reveal_order(cards: Array) -> Array:
	var first := {}
	var keyed: Array = []
	for i in cards.size():
		var id := int(cards[i])
		if not first.has(id):
			first[id] = i
		keyed.append([1 if ultra(id) else 0, first[id], i, id])
	keyed.sort()
	var out: Array = []
	for k in keyed:
		out.append(k[3])
	return out
