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
