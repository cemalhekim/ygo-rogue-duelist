class_name CardFacts
## What the web inspection window says about a card (card-inspection.js cardFacts, cardTypeLabel, displayCardText):
## the card type with its monster subtypes, and for monsters Attribute, Level, Monster Type, ATK and DEF.

const SUBTYPES := [[0x200, "Spirit"], [0x400, "Union"], [0x800, "Gemini"], [0x400000, "Toon"], [0x1000, "Tuner"], [0x200000, "Flip"]]

static func type_bits(c: Dictionary) -> int:
	var data = c.get("data", {})
	return int(data.get("type", 0)) if data is Dictionary else 0

static func is_monster(c: Dictionary) -> bool:
	return type_bits(c) & 1 != 0

## spell, trap, fusion, ritual, normal or effect (the card frame and the type badge).
static func kind(c: Dictionary) -> String:
	var t := type_bits(c)
	if t & 2:
		return "spell"
	if t & 4:
		return "trap"
	if t & 64:
		return "fusion"
	if t & 128:
		return "ritual"
	if t & 16:
		return "normal"
	return "effect"

static func type_label(c: Dictionary) -> String:
	var t := type_bits(c)
	if t & 2:
		if t & 0x80: return "Ritual Spell"
		if t & 0x80000: return "Field Spell"
		if t & 0x40000: return "Equip Spell"
		if t & 0x20000: return "Continuous Spell"
		if t & 0x10000: return "Quick-Play Spell"
		return "Normal Spell"
	if t & 4:
		if t & 0x100000: return "Counter Trap"
		if t & 0x20000: return "Continuous Trap"
		return "Normal Trap"
	if t & 1:
		if t & 0x40: return "Fusion Monster"
		if t & 0x80: return "Ritual Monster"
		if t & 0x10: return "Normal Monster"
		return "Effect Monster"
	return str(c.get("type", "Card"))

static func subtypes(c: Dictionary) -> Array:
	var out: Array = []
	if not is_monster(c):
		return out
	for s in SUBTYPES:
		if type_bits(c) & int(s[0]):
			out.append(s[1])
	return out

## The fact rows: [label, value, icon path (relative to android/web) or "", web-gold (a non-gold role here, Task 8F) prefix (monster subtypes) or ""].
static func rows(c: Dictionary) -> Array:
	var label := type_label(c)
	var subs := subtypes(c)
	var out: Array = []
	if subs.is_empty():
		out.append(["Card type", label, "assets/icons/pixel/type-%s.png" % kind(c), ""])
	else:
		out.append(["Card type", label.trim_suffix(" Monster"), "assets/icons/pixel/type-%s.png" % kind(c), " · ".join(subs) + " · "])
	if not is_monster(c):
		return out
	var attribute := str(c.get("attribute", ""))
	out.append(["Attribute", attribute, "assets/icons/pixel/attribute-%s.png" % attribute.split("/")[0].strip_edges().to_lower(), ""])
	out.append(["Level", str(int(c.get("level", 0))), "assets/icons/level-star.png", ""])
	var race := str(c.get("race", ""))
	var letters := RegEx.create_from_string("[^a-zA-Z]").sub(race, "", true).to_lower()
	out.append(["Monster Type", race, "assets/icons/yugipedia/types-%s.png" % letters, ""])
	out.append(["ATK", _stat(c.get("atk", 0)), "", ""])
	out.append(["DEF", _stat(c.get("defense", 0)), "", ""])
	return out

static func _stat(v) -> String:
	return "?" if (v is float or v is int) and v < 0 else str(int(v)) if (v is float or v is int) else str(v)

## The card text without the database's editorial footnote.
static func text(c: Dictionary) -> String:
	var re := RegEx.create_from_string("(?:\\r?\\n)*\\* The above text is unofficial and describes the card's functionality in the OCG\\.[ \\t]*(?=\\r?\\n|$)")
	return re.sub(str(c.get("desc", "")), "", true).strip_edges()
