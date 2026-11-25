class_name DisplayNames
## Original Japanese Names (Settings › Display, web character-names.js japaneseNames('en') + i18n.js): with the
## setting on, duelists show their original names (romanized, given name first) wherever a duelist's name meets the
## screen; card names never change (duelists who share a card's name are not in the table). The table is read at
## runtime from the web's character-names.js (ROMAJI and the English WORDS).

static var _map := {}
static var _keys: Array = []
static var _re: RegEx

static func _load() -> void:
	if not _map.is_empty():
		return
	var text := FileAccess.get_file_as_string(Backend.asset("character-names.js"))
	var romaji := text.substr(text.find("const ROMAJI={"), text.find("};", text.find("const ROMAJI={")) - text.find("const ROMAJI={"))
	for m in RegEx.create_from_string("'([^']+)':'([^']+)'").search_all(romaji):
		_map[m.get_string(1)] = m.get_string(2)
	var start := text.find("const WORDS={")
	var words := text.substr(start, text.find("\n};", start) - start)
	for m in RegEx.create_from_string("(?:'([^']+)'|\"([^\"]+)\"):\\{en:(?:'([^']*)'|\"([^\"]*)\")").search_all(words):
		var key := m.get_string(1) if m.get_string(1) != "" else m.get_string(2)
		var value := m.get_string(3) if m.get_string(3) != "" else m.get_string(4)
		if key != "" and value != "":
			_map[key] = value
	_keys = _map.keys()
	# Longest first, so a name inside a longer one is never replaced half-way.
	_keys.sort_custom(func(a, b): return str(a).length() > str(b).length())
	var parts: Array = []
	for k in _keys:
		var esc := ""
		for ch in str(k):
			esc += ("\\" + ch) if ch in ".^$*+?()[]{}|/\\" else ch
		parts.append(esc)
	# Whole names only (web i18n.js replaces whole text runs): never inside a longer word ("Sid" in "Inside").
	_re = RegEx.create_from_string("(?<![\\p{L}\\p{N}])(?:" + "|".join(parts) + ")(?![\\p{L}\\p{N}])")

## `text` with every duelist name replaced by its original one while the setting is on.
static func of(text: String) -> String:
	if not GameSettings.flag("japaneseNames") or text == "":
		return text
	_load()
	if _re == null:
		return text
	# One pass: a replacement is never matched again.
	var out := ""
	var at := 0
	for m in _re.search_all(text):
		out += text.substr(at, m.get_start() - at) + str(_map[m.get_string()])
		at = m.get_end()
	return out + text.substr(at)
