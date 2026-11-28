class_name DeckRules
## The deck editor's rules, ported from the web modules it mirrors: the Main Deck minimum and copy limit
## (deck-minimum.js), the Monster / Spell / Trap counts (deck-counts.js), the type tabs, filters and sorts
## (mobile.js draftSortedFresh, card-search.js matchesSearch) and the Deck / Collection split (splitDeckPanes).

const SORTS := ["Newest", "Default", "Name", "Type", "Attribute", "ATK", "DEF", "Level", "Oldest"]
const TABS := ["All", "Monster", "Spell", "Trap", "Extra"]
const TAB_BITS := {"Monster": 1, "Spell": 2, "Trap": 4, "Extra": 64}
const ATTRIBUTES := ["EARTH", "WATER", "FIRE", "WIND", "LIGHT", "DARK", "DIVINE"]
## card-search.js LEVEL_FILTERS: ranges by Tribute count, then single Levels. [value, label].
const LEVELS := [["1-4", "Levels 1-4"], ["5-6", "Levels 5-6"], ["7-8", "Levels 7-8"], ["9-12", "Levels 9-12"],
	["1", "Level 1"], ["2", "Level 2"], ["3", "Level 3"], ["4", "Level 4"], ["5", "Level 5"], ["6", "Level 6"],
	["7", "Level 7"], ["8", "Level 8"], ["9", "Level 9"], ["10", "Level 10"], ["11", "Level 11"], ["12", "Level 12"]]

static func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

static func pool(r: Dictionary) -> Array:
	return r.get("pool") if r.get("pool") is Array else []

static func selected(r: Dictionary) -> Array:
	var out: Array = []
	for i in (r.get("selected") if r.get("selected") is Array else []):
		out.append(int(i))
	return out

static func card_at(r: Dictionary, i: int) -> Dictionary:
	return Game.card(int(pool(r)[i]))

static func type_bits(c: Dictionary) -> int:
	var d = c.get("data")
	return int(d.get("type", 0)) if d is Dictionary else 0

## deck-minimum.js fixedDeck(): Copycat, or the Dueling Engine without its variant.
static func fixed(r: Dictionary) -> bool:
	var c := Game.run_character(r)
	return bool(c.get("copycat", false)) or (bool(c.get("engine_deck", false)) and not r.get("variant", 0))

static func _copies(r: Dictionary, key: String) -> int:
	if int(r.get("challenge_level", 0)) == -1:
		return 0
	var n := 0
	for k in (r.get("artifacts") if r.get("artifacts") is Array else []):
		n += 1 if str(k) == key else 0
	return n + (1 if str(r.get("mirror_copy", "")) == key else 0)

## deck-minimum.js deckMinimum().
static func minimum(r: Dictionary) -> int:
	if fixed(r):
		return 20
	var secret = r.get("secret_challenge")
	var progress := 0
	if secret and secret != null:
		progress = int(r.get("secret_deck_minimum")) if r.get("secret_deck_minimum") != null else 40
	elif int(r.get("loop", 0) if r.get("loop") != null else 0) > 0:
		progress = 40
	else:
		var rnd := int(r.get("round")) if r.get("round") != null else 0
		progress = mini(40, 20 + 10 * (maxi(0, rnd) / 3))
	if _copies(r, "cursed_singleton_pact"):
		return 20
	var thinning := 0 if (secret and secret != null) else 10 * _copies(r, "deck_thinning")
	return maxi(20, progress + 10 * _copies(r, "cursed_collectors_burden") - thinning)

## deck-minimum.js copyLimit(): -1 means no limit (Broken Limiter).
static func copy_limit(r: Dictionary) -> int:
	if "broken_limiter" in (r.get("artifacts") if r.get("artifacts") is Array else []):
		return -1
	return 1 if _copies(r, "cursed_singleton_pact") else 3

static func copy_limit_text(r: Dictionary) -> String:
	var limit := copy_limit(r)
	if limit < 0:
		return "No copy limit (Broken Limiter)."
	return "One copy of each card (Singleton Pact)." if limit == 1 else "Maximum three copies."

## The message the backend gives for an add over the limit (mobile_backend.py toggle).
static func limit_message(r: Dictionary) -> String:
	return "Singleton Pact allows only 1 copy of each card." if copy_limit(r) == 1 else "Maximum three copies of a card."

## campaign.limit_identity: a card treated as another (its alias) counts as that card.
static func identity(id: int) -> String:
	var c := Game.card(id)
	var d = c.get("data")
	var alias := int(d.get("alias", 0)) if d is Dictionary else 0
	if alias and not Game.card(alias).is_empty():
		return str(Game.card(alias).get("name", ""))
	return str(c.get("name", ""))

## Whether adding pool index `i` would break the copy limit.
static func over_limit(r: Dictionary, i: int) -> bool:
	var limit := copy_limit(r)
	if limit < 0:
		return false
	var p := pool(r)
	var name := identity(int(p[i]))
	var n := 0
	for j in selected(r):
		n += 1 if identity(int(p[j])) == name else 0
	return n >= limit

## [main, monsters, spells, traps, extra] of the deck (deck-counts.js deckKindCounts; Extra is type & 64).
static func counts(r: Dictionary) -> Array:
	var out := [0, 0, 0, 0, 0]
	for i in selected(r):
		var t := type_bits(card_at(r, i))
		if t & 64:
			out[4] += 1
			continue
		out[0] += 1
		if t & 1:
			out[1] += 1
		elif t & 2:
			out[2] += 1
		elif t & 4:
			out[3] += 1
	return out

## card-search.js inLevel(): monsters only; "N" or "lo-hi".
static func in_level(c: Dictionary, value: String) -> bool:
	if not (type_bits(c) & 1):
		return false
	var parts := value.split("-")
	var lo := int(parts[0])
	var hi := int(parts[1]) if parts.size() > 1 else lo
	var lv := int(c.get("level", 0))
	return lv >= lo and lv <= hi

## card-search.js matchesSearch(): Randomized only, Marked Yes, the text search "q" (desk mode's search field; the pad
## menu has no text field), Monster Type, Attribute, Level and the effect categories (any or all of them).
static func matches(c: Dictionary, filters: Dictionary, r: Dictionary = {}) -> bool:
	if c.is_empty():
		return false
	if filters.get("random", false) and not DeckGenres.random_id(int(c.get("id", 0))):
		return false
	if filters.get("marked", false) and mark(r, int(c.get("id", 0))) != 1:
		return false
	if str(filters.get("q", "")) != "" and not query_matches(c, str(filters.q)):
		return false
	if filters.get("race", "") != "" and str(c.get("race", "")) != filters.race:
		return false
	if filters.get("attribute", "") != "" and str(c.get("attribute", "")) != filters.attribute:
		return false
	if filters.get("level", "") != "" and not in_level(c, filters.level):
		return false
	var effects: Array = filters.get("effects", [])
	if effects.is_empty():
		return true
	var tags := DeckGenres.of(c)
	if filters.get("all", false):
		return effects.all(func(e): return e in tags)
	return effects.any(func(e): return e in tags)

## i18n.js cardMatchesQuery(): every word of the query appears in the card's name or text, both folded (fold()).
static func query_matches(c: Dictionary, query: String) -> bool:
	var text := fold(str(c.get("name", "")) + " " + str(c.get("desc", "")))
	for w in fold(query).split(" ", false):
		if not text.contains(w):
			return false
	return true

## Lower-case Latin letters with a mark (NFD: base letter + combining marks) -> the base letter.
const FOLDS := {"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "ç": "c", "è": "e", "é": "e", "ê": "e", "ë": "e", "ì": "i", "í": "i", "î": "i", "ï": "i", "ñ": "n", "ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ù": "u", "ú": "u", "û": "u", "ü": "u", "ý": "y", "ÿ": "y", "ā": "a", "ă": "a", "ą": "a", "ć": "c", "ĉ": "c", "ċ": "c", "č": "c", "ď": "d", "ē": "e", "ĕ": "e", "ė": "e", "ę": "e", "ě": "e", "ĝ": "g", "ğ": "g", "ġ": "g", "ģ": "g", "ĥ": "h", "ĩ": "i", "ī": "i", "ĭ": "i", "į": "i", "ĵ": "j", "ķ": "k", "ĺ": "l", "ļ": "l", "ľ": "l", "ń": "n", "ņ": "n", "ň": "n", "ō": "o", "ŏ": "o", "ő": "o", "ŕ": "r", "ŗ": "r", "ř": "r", "ś": "s", "ŝ": "s", "ş": "s", "š": "s", "ţ": "t", "ť": "t", "ũ": "u", "ū": "u", "ŭ": "u", "ů": "u", "ű": "u", "ų": "u", "ŵ": "w", "ŷ": "y", "ź": "z", "ż": "z", "ž": "z", "ơ": "o", "ư": "u", "ǎ": "a", "ǐ": "i", "ǒ": "o", "ǔ": "u", "ǖ": "u", "ǘ": "u", "ǚ": "u", "ǜ": "u", "ǟ": "a", "ǡ": "a", "ǣ": "æ", "ǧ": "g", "ǩ": "k", "ǫ": "o", "ǭ": "o", "ǯ": "ʒ", "ǰ": "j", "ǵ": "g", "ǹ": "n", "ǻ": "a", "ǽ": "æ", "ǿ": "ø", "ȁ": "a", "ȃ": "a", "ȅ": "e", "ȇ": "e", "ȉ": "i", "ȋ": "i", "ȍ": "o", "ȏ": "o", "ȑ": "r", "ȓ": "r", "ȕ": "u", "ȗ": "u", "ș": "s", "ț": "t", "ȟ": "h", "ȧ": "a", "ȩ": "e", "ȫ": "o", "ȭ": "o", "ȯ": "o", "ȱ": "o", "ȳ": "y"}

## i18n.js foldSearch(): NFD, combining marks (U+0300-U+036F) dropped, lower case. Godot has no NFD, so the precomposed
## Latin letters are mapped to their base letters (FOLDS) and stray combining marks are dropped.
static func fold(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		var u := ch.unicode_at(0)
		if u >= 0x300 and u <= 0x36f:
			continue
		out += FOLDS.get(ch, ch)
	return out

## card-marks.js cardMark(): 1 Yes, -1 No, 0 none (Maybe), from run.card_marks {id: mark}.
static func mark(r: Dictionary, id: int) -> int:
	var marks = r.get("card_marks")
	return int(marks.get(str(id), 0)) if marks is Dictionary and marks.get(str(id)) != null else 0

## card-marks.js nextMark(): Maybe → Yes → No → Maybe.
static func next_mark(m: int) -> int:
	return 1 if m == 0 else (-1 if m == 1 else 0)

## Every Monster Type in the run's collection, sorted (the search window's Monster Type list).
static func races(r: Dictionary) -> Array:
	var seen := {}
	for id in pool(r):
		var c := Game.card(int(id))
		if type_bits(c) & 1:
			seen[str(c.get("race", ""))] = true
	var out := seen.keys()
	out.sort()
	return out

## mobile.js draftSortedFresh(pool, selected, anyStatus=true): pool indices passing the tab and filters, in sort order.
static func order(r: Dictionary, tab: String, sort: String, filters: Dictionary) -> Array:
	var p := pool(r)
	var base: Array = []
	for i in p.size():
		var c := Game.card(int(p[i]))
		if not matches(c, filters, r):
			continue
		if tab != "All" and not (type_bits(c) & int(TAB_BITS[tab])):
			continue
		base.append(i)
	var first := {}
	var last := {}
	for i in base:
		var n := _nm(p, i)
		if not first.has(n):
			first[n] = i
		last[n] = i
	match sort:
		"Default":
			base.sort_custom(func(a, b): return _cmp_chain([_frame_level_name(_c(p, a), _c(p, b)), a - b]) < 0)
		"Attribute":
			base.sort_custom(func(a, b):
				var ca := _c(p, a)
				var cb := _c(p, b)
				var va := str(ca.get("attribute", "")) if type_bits(ca) & 1 else "~"
				var vb := str(cb.get("attribute", "")) if type_bits(cb) & 1 else "~"
				return _cmp_chain([int(not (type_bits(ca) & 1)) - int(not (type_bits(cb) & 1)), va.casecmp_to(vb), _frame_level_name(ca, cb), a - b]) < 0)
		"Name":
			base.sort_custom(func(a, b): return _cmp_chain([_nm(p, a).casecmp_to(_nm(p, b)), int(p[a]) - int(p[b])]) < 0)
		"Type":
			base.sort_custom(func(a, b):
				var ca := _c(p, a)
				var cb := _c(p, b)
				return _cmp_chain([_cat(ca) - _cat(cb), str(ca.get("race", "")).casecmp_to(str(cb.get("race", ""))), _nm(p, a).casecmp_to(_nm(p, b)), a - b]) < 0)
		"ATK", "DEF":
			var key := "atk" if sort == "ATK" else "defense"
			base.sort_custom(func(a, b):
				var ca := _c(p, a)
				var cb := _c(p, b)
				var sa := _stat(r, ca, a, key)
				var sb := _stat(r, cb, b, key)
				return _cmp_chain([int(not (type_bits(ca) & 1)) - int(not (type_bits(cb) & 1)), sb - sa, (type_bits(ca) & 6) - (type_bits(cb) & 6), _nm(p, a).casecmp_to(_nm(p, b)), a - b]) < 0)
		"Level":
			base.sort_custom(func(a, b):
				var ca := _c(p, a)
				var cb := _c(p, b)
				var sa := _stat(r, ca, a, "atk") if type_bits(ca) & 1 else -1
				var sb := _stat(r, cb, b, "atk") if type_bits(cb) & 1 else -1
				return _cmp_chain([int(cb.get("level", 0)) - int(ca.get("level", 0)), sb - sa, _nm(p, a).casecmp_to(_nm(p, b)), a - b]) < 0)
		"Newest":
			base.sort_custom(func(a, b): return _cmp_chain([int(last[_nm(p, b)]) - int(last[_nm(p, a)]), a - b]) < 0)
		_:
			base.sort_custom(func(a, b): return _cmp_chain([int(first[_nm(p, a)]) - int(first[_nm(p, b)]), a - b]) < 0)
	return base

## mobile.js draftSorted(): the sorted order with No-marked cards last, keeping the order otherwise.
static func order_marked(r: Dictionary, tab: String, sort: String, filters: Dictionary) -> Array:
	var list := order(r, tab, sort, filters)
	var p := pool(r)
	var keep: Array = []
	var no: Array = []
	for i in list:
		(no if mark(r, int(p[i])) == -1 else keep).append(i)
	return keep + no

## deck-stacks.js groupStacks for one pane of the split view: copies of a card (a misprinted copy keeps its own tile)
## collapse into the first of them in `list` order. Returns [representatives, {representative: copies},
## {representative: [its pool indices in list order]}].
static func stacked(r: Dictionary, list: Array) -> Array:
	var p := pool(r)
	var mods = r.get("card_mods")
	var groups := {}
	var reps: Array = []
	var copies := {}
	var members := {}
	for i in list:
		var key := "%s#%d" % [str(p[int(i)]), int(i)] if mods is Dictionary and mods.has(str(i)) else str(p[int(i)])
		if not groups.has(key):
			groups[key] = int(i)
			reps.append(int(i))
			copies[int(i)] = 0
			members[int(i)] = []
		copies[groups[key]] += 1
		members[groups[key]].append(int(i))
	return [reps, copies, members]

## splitDeckPanes(): [deck side, collection side] of an order.
static func split(r: Dictionary, list: Array) -> Array:
	var in_deck := {}
	for i in selected(r):
		in_deck[i] = true
	var deck: Array = []
	var rest: Array = []
	for i in list:
		(deck if in_deck.has(i) else rest).append(i)
	return [deck, rest]

## ATK / DEF shown on a monster tile (feedback-ui.js deckStats with the card's misprint, card_mods [atk, def, ...]).
## Relic and curse adjustments are not applied here.
static func stat(r: Dictionary, i: int, key: String) -> int:
	return _stat(r, card_at(r, i), i, key)

static func _stat(r: Dictionary, c: Dictionary, i: int, key: String) -> int:
	var v := int(c.get(key, 0))
	var mods = r.get("card_mods")
	if mods is Dictionary and mods.get(str(i)) is Array:
		var m: Array = mods[str(i)]
		var d = m[0 if key == "atk" else 1] if m.size() > 1 else 0
		v = maxi(0, v + int(d if d != null else 0))
	return v

static func _c(p: Array, i: int) -> Dictionary:
	return Game.card(int(p[i]))

static func _nm(p: Array, i: int) -> String:
	return str(Game.card(int(p[i])).get("name", "")).to_lower()

static func _cat(c: Dictionary) -> int:
	var t := type_bits(c)
	return 0 if t & 1 else (1 if t & 2 else (2 if t & 4 else 3))

## feedback-ui.js frameLevelName(): Normal/Effect/Ritual/Fusion monsters, Spells, Traps; then Level (high first), name.
static func _frame_level_name(a: Dictionary, b: Dictionary) -> int:
	var fa := _frame(a)
	var fb := _frame(b)
	if fa != fb:
		return fa - fb
	var lv := int(b.get("level", 0)) - int(a.get("level", 0))
	if lv != 0:
		return lv
	var n := str(a.get("name", "")).casecmp_to(str(b.get("name", "")))
	return n if n != 0 else int(a.get("id", 0)) - int(b.get("id", 0))

static func _frame(c: Dictionary) -> int:
	var t := type_bits(c)
	if t & 1:
		if t & 64:
			return 3
		if t & 128:
			return 2
		return 0 if t & 16 else 1
	return 4 if t & 2 else 5

static func _cmp_chain(parts: Array) -> int:
	for v in parts:
		if v != 0:
			return v
	return 0

## web keepRunMark(): with the character's "Save marks from runs" switch on, a mark set in a run also goes to the
## character's saved marks. Returns the settings to save, or null when nothing changes.
static func keep_run_mark(settings, index: int, id: int, m: int) -> Variant:
	if index < 0 or not settings is Dictionary:
		return null
	var all = settings.get("characterSettings")
	var row = all.get(str(index)) if all is Dictionary else null
	if not row is Dictionary or not row.get("keepRunMarks", false):
		return null
	var marks: Dictionary = row.get("marks") if row.get("marks") is Dictionary else {}
	if m:
		marks[str(id)] = m
	else:
		marks.erase(str(id))
	row["marks"] = marks
	return settings
