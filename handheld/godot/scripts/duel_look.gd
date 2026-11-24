class_name DuelLook
## What the duel shows of the run (web mobile.js): the two duelists, the card backs (sleeves.js) and the LP text
## (lp-cap.js).

const CARD_BACK := "assets/card-back.jpg"
const LP_CAP := 10000000

static func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

## web character(): your duelist, the alternate's look for a randomized variant run.
static func own() -> Dictionary:
	var r := run()
	var c := Game.character(int(r.get("character", -1)))
	var alt = c.get("alternate")
	if r.get("variant", false) and alt is Dictionary and alt.get("randomized", false):
		var merged := c.duplicate()
		merged.merge(alt, true)
		merged["name"] = c.get("name", "")
		return merged
	return c

## web renderDuel opponent: Angry Grandpa (the relicless secret challenge's Solomon Muto) or the run's opponent.
static func opponent() -> Dictionary:
	var r := run()
	if r.get("secret_challenge") == "relicless":
		for c in Game.content.get("characters", []):
			if c.get("name") == "Solomon Muto":
				var g: Dictionary = c.duplicate()
				g["name"] = "Angry Grandpa"
				return g
	return Game.character(int(r.get("opponent", -1)))

## The name on the opponent's LP bar (the World Champion's encore keeps its title).
static func opponent_name() -> String:
	var r := run()
	if r.get("encore_active", false) and r.get("secret_challenge") != "relicless":
		return "World Champion"
	return str(opponent().get("name", "Opponent"))

static func lp_text(lp) -> String:
	return "∞" if int(lp) >= LP_CAP else str(int(lp))

## sleeves.js backFor: your face-down cards and piles show your chosen sleeve (if still unlocked), the CPU's the
## normal back.
static func back_for(player: int) -> String:
	if player != 0:
		return CARD_BACK
	var settings: Dictionary = Game.state.get("settings") if Game.state.get("settings") is Dictionary else {}
	var key = settings.get("sleeve")
	var profile := Game.profile()
	if key == null or str(key) in ["", "-1", "<null>"]:
		return CARD_BACK
	var text := str(key)
	if text.is_valid_int() or key is float or key is int:
		var index := int(key)
		var levels = profile.get("character_levels", {})
		var level := int(levels.get(str(index), -1)) if levels is Dictionary else -1
		if index < 0 or not (profile.get("sleeves_all", false) or level >= 6):
			return CARD_BACK
		var playable: Array = Game.content.get("playable", [])
		var c := Game.character(index)
		if c.is_empty() or not (index in playable or float(index) in playable):
			return CARD_BACK
		return "assets/sleeves/%s.jpg" % _slug(str(c.get("name", "")))
	if not (profile.get("sleeves_all", false) or text in profile.get("sleeves_earned", [])):
		return CARD_BACK
	for s in Game.content.get("cardSleeves", []):
		if s is Dictionary and s.get("id") == text:
			return "assets/sleeves/cards/%s.jpg" % text
	return CARD_BACK

static func _slug(name: String) -> String:
	var s := RegEx.create_from_string("[^a-z0-9]+").sub(name.to_lower(), "-", true)
	return s.trim_prefix("-").trim_suffix("-")

## ui-art.js relicImage: art names with an extension as they are, card ids as <id>.jpg.
static func relic_art(key: String) -> String:
	var info = Game.content.get("artifactInfo", {}).get(key)
	if not info is Dictionary or info.get("art") == null:
		return ""
	var art := str(info.art)
	if art.ends_with(".png") or art.ends_with(".svg"):
		return "assets/relics/" + art
	return "assets/relics/%d.jpg" % int(float(art))

static func relic_name(key: String) -> String:
	var row = Game.content.get("artifacts", {}).get(key)
	return str(row[0]) if row is Array and row.size() > 0 else key

static func relic_text(key: String) -> String:
	var row = Game.content.get("artifacts", {}).get(key)
	return str(row[2]) if row is Array and row.size() > 2 else ""

static func _known_relic(key) -> bool:
	return Game.content.get("artifacts", {}).has(str(key)) and Game.content.get("artifactInfo", {}).has(str(key))

## mobile.js ownedRelics: your relics once each, [{key, count}].
static func own_relics() -> Array:
	var out: Array = []
	var seen := {}
	var all: Array = run().get("artifacts", []) if run().get("artifacts") is Array else []
	for k in all:
		if _known_relic(k) and not seen.has(str(k)):
			seen[str(k)] = true
			out.append({"key": str(k), "count": all.count(k)})
	return out

## mobile.js relicNegated: Relic Seal turns your relics off for this duel.
static func relics_negated() -> bool:
	var curses = run().get("curses", [])
	return curses is Array and "relic_seal" in curses

## mobile.js duelCurseMarkup: the opponent's relics (their relic(s), and yours mirrored under Relic Mirror).
static func enemy_relics() -> Array:
	var r := run()
	var list: Array = [r.get("opponent_relic")]
	list += r.get("opponent_relics", []) if r.get("opponent_relics") is Array else []
	var curses = r.get("curses", [])
	if curses is Array and "relic_mirror" in curses and r.get("mirrored_relics") is Array:
		list += r.mirrored_relics
	var out: Array = []
	for k in list:
		if k != null and Game.content.get("artifactInfo", {}).has(str(k)) and not str(k) in out:
			out.append(str(k))
	return out

static var _scenes := {}

## opponent-backgrounds.js opponentScene: every opponent duels in front of one of eight backdrops, by name. The web plays
## the scene's clip; its still (background-assets.js poster) is drawn here.
static func scene_image(name: String) -> String:
	if _scenes.is_empty():
		var text := FileAccess.get_file_as_string(Backend.asset("opponent-backgrounds.js"))
		var line_re := RegEx.create_from_string("(?m)^\\s*'?([a-z-]+)'?:\\[(.*)\\],?$")
		var name_re := RegEx.create_from_string("'((?:[^'\\\\]|\\\\.)*)'|\"((?:[^\"\\\\]|\\\\.)*)\"")
		for m in line_re.search_all(text):
			for n in name_re.search_all(m.get_string(2)):
				var who := n.get_string(1) if n.get_string(1) != "" else n.get_string(2)
				_scenes[who.replace("\\'", "'")] = m.get_string(1)
	var scene: String = _scenes.get(name, "duel")
	return "assets/duel-spiral-still.png" if scene == "duel" else "assets/backgrounds/%s.jpg" % scene
