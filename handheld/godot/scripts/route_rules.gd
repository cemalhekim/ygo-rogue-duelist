class_name RouteRules
## The route map's rules and labels, ported from the web (encounter-reveal.js, jar-relics.js, reward-icons.js,
## coin-label.js, run-progress.js, run-card.js): which round is a boss round, what revealing and rerolling cost, the
## shop boost icon, the victories strip and the next boss preview.

const BOSS_EVERY := 3
const MAX_COINS := 999999
const GREED_JARS := ["cyber_jar", "golden_jar", "jar_of_avarice", "jar_of_bounty", "jar_of_fortune"]
## reward-icons.js ICONS: a shop boost key that is not a Type or Attribute.
const BOOST_ICONS := {
	"amazoness": "t:Warrior", "archfiend": "t:Fiend", "darkmagician": "t:Spellcaster", "darkscorpion": "t:Warrior",
	"exodia": "t:Spellcaster", "gravekeeper": "t:Spellcaster", "guardian": "t:Warrior", "harpie": "t:WingedBeast",
	"dragon": "t:Dragon", "warrior": "t:Warrior", "zombie": "t:Zombie", "machine": "t:Machine", "insect": "t:Insect",
	"aqua": "t:Aqua", "goblin": "t:Fiend", "magician": "t:Spellcaster",
	"banish": "g:remove-card-from-play", "bounce": "g:return-card", "burn": "g:reduce-life-points", "control": "g:get-control",
	"destruction": "g:destroy-monster", "direct": "g:direct-attack", "discard": "g:hand-destruction", "draw": "g:increase-draw",
	"flip": "g:flip-effect", "fusion": "g:fusion-material", "gambling": "g:gamble", "graveyard": "g:recover-cards-from-graveyard",
	"heal": "g:recover-life-points", "negation": "g:cancel-out-effect", "pierce": "g:pierce", "spirit": "g:spirit",
	"stall": "g:cannot-be-destroyed", "summon": "g:special-summon", "toon": "g:toon", "union": "g:union",
	"lowlevel": "g:lv-monsters", "midlevel": "g:lv-monsters", "highlevel": "g:lv-monsters", "toplevel": "g:lv-monsters",
	"continuous": "p:type-continuous-spell", "effect": "p:type-effect", "equip": "p:type-equip-spell", "field": "p:type-field-spell",
	"hole": "p:action-vortex", "monster_removal": "g:destroy-monster", "spelltrap_removal": "g:destroy-spell-trap",
	"jar": "p:action-card-stack", "normal": "p:type-normal", "normal_spell": "p:type-normal-spell",
	"normal_trap": "p:type-normal-trap", "quick_counter": "p:type-quick-play-spell", "ritual": "p:type-ritual",
}
const ATTRIBUTES := ["DARK", "DIVINE", "EARTH", "FIRE", "LIGHT", "WATER", "WIND"]

static func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

static func boss(r: Dictionary) -> bool:
	return (int(r.get("round", 0)) + 1) % BOSS_EVERY == 0

## The portrait frame tier (encounterPortrait data-tier): 1-3 by the run's stretch, 4 in later loops.
static func tier(r: Dictionary) -> int:
	return 4 if int(num(r.get("loop"))) > 0 else mini(3, int(r.get("round", 0)) / 3 + 1)

static func num(v) -> float:
	return 0.0 if v == null else float(v)

static func artifacts(r: Dictionary) -> Array:
	return r.get("artifacts") if r.get("artifacts") is Array else []

static func owns(r: Dictionary, relic: String) -> bool:
	return relic in artifacts(r) or str(r.get("mirror_copy", "")) == relic or (relic in GREED_JARS and owns(r, "jar_of_greed"))

## jar-relics.js freeJarUse: a jar's free use, once per duel.
static func free_jar_use(r: Dictionary, relic: String, kind: String) -> bool:
	var stamp := "%d:%d" % [int(num(r.get("loop"))), int(r.get("round", 0))]
	return int(num(r.get("challenge_level"))) != -1 and owns(r, relic) and str(r.get("jar_%s_used" % kind, "")) != stamp

static func spyglass(r: Dictionary) -> bool:
	return "deck_spyglass" in artifacts(r) or str(r.get("mirror_copy", "")) == "deck_spyglass"

static func revealed(r: Dictionary, i: int) -> bool:
	if boss(r) or spyglass(r):
		return true
	for v in r.get("revealed_opponents", []) if r.get("revealed_opponents") is Array else []:
		if int(v) == i:
			return true
	return false

## revealCost: coins, or LP under Blood Toll (keeping 1 LP). {amount, unit, can}
static func reveal_cost(r: Dictionary) -> Dictionary:
	var price := 0 if free_jar_use(r, "cyber_jar", "reveal") else 15
	if "cursed_blood_toll" in artifacts(r) and r.get("history_mode") != "tag":
		return {"amount": price * 10, "unit": "LP", "can": int(r.get("lp", 0)) - price * 10 >= 1}
	return {"amount": price, "unit": "coins", "can": int(r.get("gold", 0)) >= price}

## The cost written on a reveal ("Free", "15", or the LP amount); the icon is drawn beside it.
static func cost_text(cost: Dictionary) -> String:
	return "Free" if int(cost.amount) == 0 else str(cost.amount)

static func boss_reroll_price(r: Dictionary) -> int:
	if free_jar_use(r, "cyber_jar", "boss"):
		return 0
	var n := maxi(0, int(num(r.get("boss_rerolls"))))
	return [30, 50][n] if n < 2 else 100 + (n - 2) * 50

static func coin_label(n) -> String:
	return "∞" if num(n) >= MAX_COINS else thousands(int(num(n)))

## 8000 -> "8,000" (toLocaleString en-US).
static func thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

## reward-icons.js rewardIcon: the icon beside a shop boost.
static func boost_icon(key: String) -> String:
	if key in ATTRIBUTES:
		return "assets/icons/pixel/attribute-%s.png" % key.to_lower()
	var v: String = BOOST_ICONS.get(key, "")
	if v == "":
		var race := RegEx.create_from_string("[^a-zA-Z]").sub(key, "", true)
		var file := "assets/icons/yugipedia/types-%s.png" % race.to_lower()
		return file if race != "" and FileAccess.file_exists(Backend.asset(file)) else "textures/attack.png"
	match v.substr(0, 2):
		"t:":
			return "assets/icons/yugipedia/types-%s.png" % v.substr(2).to_lower()
		"g:":
			return "assets/icons/yugipedia/genres-%s.png" % v.substr(2)
	return "assets/icons/pixel/%s.png" % v.substr(2)

## run-progress.js runProgress: one entry per duel of the current loop: {n, boss, state (won/lost/next/ahead)}.
static func progress(r: Dictionary) -> Array:
	var length := int(Game.content.get("runLength", 9))
	var round := int(r.get("round", 0))
	var loop := int(num(r.get("loop"))) + 1
	var timeline: Array = r.get("timeline") if r.get("timeline") is Array else []
	var out: Array = []
	for i in length:
		var entry = null
		for x in timeline:
			if x is Dictionary and int(num(x.get("loop", 1))) == loop and int(num(x.get("duel"))) == i + 1:
				entry = x
		var state := "ahead"
		if entry != null:
			state = "won" if entry.get("won", false) else "lost"
		elif i < round:
			state = "won"
		elif i == round:
			state = "next"
		out.append({"n": i + 1, "boss": (i + 1) % BOSS_EVERY == 0, "state": state})
	return out

## run-progress.js nextBoss: the boss of the current stretch and its curses, or {} (solo runs only).
static func next_boss(r: Dictionary) -> Dictionary:
	var plan = r.get("next_boss")
	var round := int(r.get("round", 0))
	if not plan is Dictionary or r.get("history_mode") == "tag" or r.get("encore_active", false) or round >= 9:
		return {}
	if int(num(plan.get("loop"))) != int(num(r.get("loop"))) or int(num(plan.get("round"))) != round - round % 3 + 2:
		return {}
	var pending: bool = plan.get("curses") == null
	var curses = plan.get("curses")
	if pending:
		var chosen = r.get("route_curses", {}).get(str(r.get("opponent")), []) if r.get("route_curses") is Dictionary else []
		var key := ",".join(PackedStringArray(chosen if chosen is Array else []))
		curses = plan.get("variants", {}).get(key) if plan.get("variants") is Dictionary else null
	if not curses is Array:
		return {}
	return {"opponent": int(plan.opponent), "duel": int(plan.round) + 1, "curses": curses, "pending": pending}

## The character's background picture (encounterPortrait: its own, else character-backgrounds/<i>.jpg).
static func background(i: int) -> String:
	var c := Game.character(i)
	return "assets/" + str(c.get("background", "character-backgrounds/%d.jpg" % i))

## An Ultimate Collector opponent (the "UC" tag): by character or as this run's fallen collector.
static func collector(r: Dictionary, i: int) -> bool:
	if Game.character(i).get("ultimate_collector", false):
		return true
	var fallen = r.get("fallen_routes")
	return fallen is Dictionary and fallen.get(str(i)) != null

## encounter-reveal.js bossVoice: the recorded line saying the boss's name (boss-<i>.*, or the one Ultimate Collector
## line), "" when the round is not a boss round or no line exists. Path under android/web.
static func boss_voice(r: Dictionary, i: int, is_collector: bool) -> String:
	if not boss(r):
		return ""
	var uc: bool = is_collector or int(i) in Game.content.get("ultimateCollectors", []).map(func(v): return int(v))
	var prefix := "ultimate-collector." if uc else "boss-%d." % i
	for f in Game.content.get("bossVoices", []):
		if str(f).begins_with(prefix):
			return "assets/sfx/boss/" + str(f)
	return ""
