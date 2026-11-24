class_name DeckGenres
## The effect categories of the web's search window (card-search.js genres(), data in android/web/card-genres.js, read
## at runtime): 48 categories, each with its Yugipedia icon. A card's categories come from the hand-made CARD_GENRES
## list, else from the category's type flag (Spirit, Union, Toon) or its text pattern. Normal Monsters have none.

static var _list: Array = []
static var _by_card := {}
static var _tests: Array = []
static var _cache := {}

static func _load() -> void:
	if not _list.is_empty():
		return
	var text := FileAccess.get_file_as_string(Backend.asset("card-genres.js"))
	var genres = _export(text, "GENRES")
	_list = genres if genres is Array else []
	var cards = _export(text, "CARD_GENRES")
	_by_card = cards if cards is Dictionary else {}
	for g in _list:
		var re: RegEx = null
		if g.get("pattern", "") != "":
			re = RegEx.create_from_string("(?i)" + str(g.pattern))
		_tests.append(re)

## The JSON value of `export const NAME=…;` in the module.
static func _export(text: String, name: String) -> Variant:
	var start := text.find("export const %s=" % name)
	if start < 0:
		return null
	start += ("export const %s=" % name).length()
	var end := text.find(";\n", start)
	return JSON.parse_string(text.substr(start, (end if end > 0 else text.length()) - start).strip_edges().trim_suffix(";"))

## [{id, name, icon}] in the web's order.
static func all() -> Array:
	_load()
	return _list

## The category ids of a card (web genres(c)).
static func of(c: Dictionary) -> Array:
	_load()
	var id := int(c.get("id", 0))
	if _cache.has(id):
		return _cache[id]
	var out: Array = []
	var t := DeckRules.type_bits(c)
	if not c.is_empty() and (t & 17) != 17:
		var listed = _by_card.get(str(id))
		for i in _list.size():
			var g: Dictionary = _list[i]
			if listed is Array:
				if g.id in listed:
					out.append(g.id)
			elif g.get("flag") != null:
				if t & int(g.flag):
					out.append(g.id)
			elif _tests[i] and _tests[i].search(str(c.get("desc", ""))):
				out.append(g.id)
	_cache[id] = out
	return out

## collector-rules.js isRandomId(): a randomized (rainbow) card.
static func random_id(id: int) -> bool:
	return id >= 191000000 and id < 201000000
