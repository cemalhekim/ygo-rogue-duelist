class_name PackFacts
## A booster's details window text and the favourite packs (web pack-summary.js packSummaryParts, card-links.js
## packSummaryHtml, pack-inspection.js, character-settings.js packsFor / setPackFavourite).

## pack-summary.js PACK_SERIES: archetypes found by name and text ("" = from the card type only).
const SERIES := [
	["Chaos", "\\bChaos\\b"], ["Amazoness", "\\bAmazoness\\b"], ["Archfiend", "\\bArchfiend\\b"], ["Blue-Eyes", "Blue-Eyes"],
	["Buster Blader", "Buster Blader"], ["Dark Magician", "Dark Magician"], ["Dark Scorpion", "Dark Scorpion"],
	["Destiny Board", "Destiny Board|Spirit Message"], ["Exodia", "Exodia|Forbidden One"], ["Gravekeeper", "Gravekeeper|Necrovalley"],
	["Harpie", "Harpie"], ["Horus LV", "Horus.*LV|^(?!.*Moth).*LV[0-9]"], ["Magnet Warrior", "Magnet Warrior"],
	["Ninja", "Ninja|Ninjitsu"], ["Ojama", "Ojama"], ["Red-Eyes", "Red-Eyes"], ["Relinquished", "Relinquished|Black Illusion Ritual"],
	["Spirit", ""], ["Toon", "Toon"],
	["Union", "\\bUnion\\b|X-Head Cannon|XY-Dragon|XYZ-Dragon|XZ-Tank|YZ-Tank"], ["Umi", "\\bUmi\\b|Legendary Fisherman"],
]
const SETCODES := {4: "Amazoness", 15: "Ojama", 26: "Dark Scorpion", 46: "Gravekeeper", 65: "LV", 69: "Archfiend", 100: "Harpie"}
const ALL_CARD_PACKS := {
	"WC4-20": "This pack includes all Spell cards in the game.", "WC4-21": "This pack includes all Trap cards in the game.",
	"WC4-22": "This pack includes all Monster cards in the game.", "WC4-23": "This pack includes all cards in the game.",
}
const RANDOM_PACK_TEXT := "Nine randomized cards: new names, art, stats and effects, made for you when you open it. Randomized cards last for this run only."

static var _res := {}

static func _re(pattern: String) -> RegEx:
	if not _res.has(pattern):
		_res[pattern] = RegEx.create_from_string("(?is)" + pattern)
	return _res[pattern]

static func _type(c: Dictionary) -> int:
	return int(c.get("data", {}).get("type", 0))

## pack-summary.js cardSeries: the archetype names one card adds to a pack summary.
static func card_series(c: Dictionary) -> Dictionary:
	var present := {}
	var text := "%s %s" % [c.get("name", ""), c.get("desc", "")]
	for s in SERIES:
		if s[1] != "" and _re(s[1]).search(text):
			present[s[0]] = true
	if _type(c) & 0x200:
		present["Spirit"] = true
	if _type(c) & 0x400000:
		present["Toon"] = true
	for code in c.get("data", {}).get("setcodes", []):
		var s: String = SETCODES.get(int(code) & 0xfff, "")
		if s != "":
			present[s] = true
	return present

## pack-summary.js packSummaryParts: {types, attributes, series, themes, count} or {} for an unknown pack.
static func parts(pid: String) -> Dictionary:
	var p := Rarity.pack_info(pid)
	if p.is_empty() or p.get("randomized", false):
		return {}
	var ids := {}
	for k in ["common", "rare"]:
		for id in p.get(k, []):
			ids[int(id)] = true
	var cards: Array = []
	for id in ids:
		var c := Game.card(id)
		if not c.is_empty():
			cards.append(c)
	var counts := {}
	var order: Array = []
	for c in cards:
		if _type(c) & 1:
			if not counts.has(c.race):
				order.append(c.race)
			counts[c.race] = counts.get(c.race, 0) + 1
	order.sort_custom(func(a, b): return counts[a] > counts[b])
	var themes: Array = []
	var theme_tests := [
		["Ritual Summoning", 1, func(c): return _type(c) & 128],
		["Fusion Summoning", 1, func(c): return _type(c) & 64],
		["removal and control", 6, func(c): return _re("destroy|banish|return.*hand").search(str(c.get("desc", ""))) != null],
		["LP recovery", 4, func(c): return _re("gain.*LP|increase.*Life Points").search(str(c.get("desc", ""))) != null],
	]
	for t in theme_tests:
		var n := 0
		for c in cards:
			if t[2].call(c):
				n += 1
		if n >= t[1]:
			themes.append(t[0])
	var present := {}
	for c in cards:
		present.merge(card_series(c))
	var series: Array = []
	for s in SERIES:
		if present.has(s[0]):
			series.append(s[0])
	var dartz := pid == "DRAFT-DARTZ"
	return {"types": [] if dartz else order.slice(0, 3), "attributes": ["LIGHT", "DARK"] if dartz else [],
		"series": ["Chaos"] if dartz else series, "themes": themes, "count": ids.size()}

## The summary's terms in its order (web: each a link with data-pack-term): [{kind, value}] — attribute, race, series,
## theme. A Millennium Puzzle pack names only its archetypes.
static func terms(pid: String) -> Array:
	var p := parts(pid)
	if p.is_empty():
		return []
	var out: Array = []
	var all_cards := ALL_CARD_PACKS.has(pid)
	if not all_cards:
		for v in p.attributes:
			out.append({"kind": "attribute", "value": v})
		for v in p.types:
			out.append({"kind": "race", "value": v})
	for v in p.series:
		out.append({"kind": "series", "value": v})
	if not all_cards:
		for v in p.themes:
			out.append({"kind": "theme", "value": v})
	return out

## pack-summary.js packTermMatcher: whether card `c` stands for the term.
static func matches(term: Dictionary, c: Dictionary) -> bool:
	if c.is_empty():
		return false
	var monster := (_type(c) & 1) != 0
	var desc := str(c.get("desc", ""))
	match str(term.kind):
		"race":
			return monster and str(c.get("race", "")) == term.value
		"attribute":
			return monster and str(c.get("attribute", "")) == term.value
		"theme":
			match str(term.value):
				"Ritual Summoning":
					return (_type(c) & 128) != 0 or _re("Ritual Summon").search(desc) != null
				"Fusion Summoning":
					return (_type(c) & 64) != 0 or _re("Fusion Summon|Polymerization").search(desc) != null or c.get("name") == "Polymerization"
				"removal and control":
					return _re("destroy|banish|return.*hand").search(desc) != null
				"LP recovery":
					return _re("gain.*LP|increase.*Life Points").search(desc) != null
			return false
		"series":
			if card_series(c).has(term.value):
				return true
			for a in Game.content.get("archetypes", []):
				if str(a.get("name", "")).to_lower() == str(term.value).to_lower():
					var set := int(a.get("setcode", 0))
					for code in c.get("data", {}).get("setcodes", []):
						# related-cards.js inSet
						if (int(code) & 0xfff) == (set & 0xfff) and (int(code) & set) == set:
							return true
			return false
	return false

## card-links.js packSummaryHtml as plain text, in controller wording ("Click to inspect." becomes the legend's X).
static func summary(pid: String) -> String:
	var p := parts(pid)
	if p.is_empty():
		return ""
	var base: String = ALL_CARD_PACKS.get(pid, "")
	if base != "":
		return base + (" Archetypes: " + ", ".join(PackedStringArray(p.series)) if not p.series.is_empty() else "")
	var out := ""
	if not p.attributes.is_empty():
		out += "Attributes: %s. " % ", ".join(PackedStringArray(p.attributes))
	if not p.types.is_empty():
		out += "Main monster types: %s. " % ", ".join(PackedStringArray(p.types))
	if not p.series.is_empty():
		out += "Archetypes: %s. " % ", ".join(PackedStringArray(p.series))
	out += "Support: " + (", ".join(PackedStringArray(p.themes)) if not p.themes.is_empty() else "mixed monsters, Spells and Traps")
	return out + ". %d different cards." % int(p.count)

## pack-inspection.js formatPackChance.
static func chance(v) -> String:
	var f := float(v) if v != null else 0.0
	if f > 0.0 and roundi(f * 100.0) == 0:
		return "<1%"
	return "%d%%" % roundi(f * 100.0)

## The favourite packs of the run's duelist (web favouriteCharacter + packsFor).
static func favourites() -> Array:
	var index := int(RouteRules.run().get("character", -1))
	var s = Game.state.get("settings")
	var all = s.get("characterSettings") if s is Dictionary else null
	var row = all.get(str(index)) if all is Dictionary else null
	return row.get("packs") if row is Dictionary and row.get("packs") is Array else []

static func favourite(pid: String) -> bool:
	return pid in favourites()

## character-settings.js setPackFavourite on a copy of the settings: the settings to save.
static func with_favourite(pid: String, on: bool) -> Dictionary:
	var s: Dictionary = (Game.state.get("settings") if Game.state.get("settings") is Dictionary else {}).duplicate(true)
	var index := str(int(RouteRules.run().get("character", -1)))
	var all: Dictionary = s.get("characterSettings") if s.get("characterSettings") is Dictionary else {}
	var row: Dictionary = all.get(index) if all.get(index) is Dictionary else {"marks": {}, "keepRunMarks": false}
	var packs: Array = row.get("packs") if row.get("packs") is Array else []
	if on and not pid in packs:
		packs.append(pid)
		packs = packs.slice(-300)
	elif not on:
		packs.erase(pid)
	if packs.is_empty():
		row.erase("packs")
	else:
		row["packs"] = packs
	if not row.get("marks", {}).is_empty() or row.get("keepRunMarks", false) or row.has("packs"):
		all[index] = row
	else:
		all.erase(index)
	s["characterSettings"] = all
	return s
