class_name RunCard
extends Control
## The run summary card of the run's end (web run-card.js runCardData / drawRunCard), drawn on the stage instead of a
## 1080x1350 share image so its text stays readable, in three pages (LT / RT): 1. the eyebrow, title and subtitle, the
## duelist's portrait, VICTORIES n / 9 and the nine stats; 2. the final deck (a win) or the cause of defeat (a loss),
## and the relics; 3. the duel record of the loop and the footer (date, run time, version). The share buttons (Copy
## image, Download) are not part of this client.

const PAGES := 3
const WIN := UIKit.IN_DECK
const LOSS := Color("ff7a7a")

var d := {}
var page := 0
## Desk mode: the page arrows drawn this frame, {dir: rect on this card} (a click turns the page, RunEnd).
var pagers := {}
var _flip := Spring.new(0.0, 240.0, 22.0)

func setup(r: Dictionary) -> RunCard:
	d = data(r)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

func turn(dir: int) -> bool:
	var next := page + dir
	if next < 0 or next >= PAGES:
		return false
	page = next
	_flip.value = float(dir) * 0.6
	_flip.target = 0.0
	return true

func _process(dt: float) -> void:
	_flip.step(dt)
	queue_redraw()

## web finalChallengeName: the loop challenger's name.
static func final_challenge_name(r: Dictionary) -> String:
	var opponent = r.get("encore_opponent")
	if opponent == null:
		opponent = 0 if r.get("encore_won", false) else (75 if int(r.get("loop", 0)) >= 1 else 0)
	if int(opponent) == 75:
		var c := Game.character(75)
		return str(c.get("name", "Obelisk the Tormentor")) if not c.is_empty() else "Obelisk the Tormentor"
	return "2004 World Champion"

## A count with thousands separators (web toLocaleString('en-US')).
static func _count(v) -> String:
	var digits := str(absi(int(v) if v is float or v is int else 0))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if (v is float or v is int) and v < 0 else "") + digits + out

## web runCardData for a solo run.
static func data(r: Dictionary) -> Dictionary:
	var won := str(r.get("stage", "")) == "complete"
	var level := int(r.get("challenge_level", 0)) if r.get("challenge_level") != null else 0
	var run_length := int(Game.content.get("runLength", 9))
	var played := run_length if won else mini(run_length, int(r.get("round", 0)) + 1)
	var timeline: Array = r.get("timeline") if r.get("timeline") is Array else []
	var loop := 1
	for x in timeline:
		loop = maxi(loop, int(x.get("loop", 1)))
	var latest := timeline.filter(func(x): return int(x.get("loop", 1)) == loop)
	var duels: Array = []
	for i in run_length:
		var x = null
		for y in latest:
			if int(y.get("duel", 0)) == i + 1:
				x = y
		if x:
			var c := Game.character(int(x.get("opponent", -1)))
			duels.append({"name": DisplayNames.of(str(c.get("name", "Unknown duelist"))), "sprite": str(c.get("sprite", "")), "won": bool(x.get("won", false)), "lp": int(x.get("lp_after_healing", 0))})
		else:
			duels.append({"missing": i < played})
	var lost = null
	for x in latest:
		if not x.get("won", false) and lost == null:
			lost = x
	var lost_duel := int(lost.get("duel", played)) if lost else played
	var counts := {}
	var order: Array = []
	for id in r.get("artifacts", []):
		if Game.content.get("artifacts", {}).has(str(id)) and Game.content.get("artifactInfo", {}).has(str(id)):
			if not counts.has(id):
				order.append(id)
			counts[id] = counts.get(id, 0) + 1
	# Boss rewards record their cursed picks; older runs only have the cursed_ prefix to go on.
	var cursed: Array = (r.get("cursed_artifacts") if r.get("cursed_artifacts") is Array else []).duplicate()
	var relics: Array = order.map(func(id): return {"key": id, "count": counts[id], "cursed": id in cursed or str(id).begins_with("cursed_")})
	# Only the curses of the duel that ended the run (the loss, or the final win).
	var last_curses: Array = latest[-1].get("curses", []) if not latest.is_empty() and latest[-1].get("curses") is Array else []
	var curses: Array = Curses.stacks(last_curses)
	var s: Dictionary = r.get("stats") if r.get("stats") is Dictionary else {}
	var stats := [["DAMAGE DEALT", s.get("damage_dealt")], ["ATTACKS", s.get("attacks_declared")], ["SUMMONS", s.get("monsters_summoned")], ["ACTIVATIONS", s.get("cards_activated")], ["BOSSES", s.get("bosses_defeated")], ["PACKS", s.get("packs_bought")], ["COINS EARNED", s.get("coins_earned")], ["COINS SPENT", s.get("coins_spent")], ["COINS LEFT", r.get("gold")]].map(func(p): return [p[0], _count(p[1])])
	var c := Game.character(int(r.get("character", -1)))
	var out := {"won": won, "level": level, "name": DisplayNames.of(str(c.get("name", ""))), "sprite": str(c.get("sprite", "")), "victories": int(r.get("round", 0)), "run_length": run_length, "duels": duels, "relics": relics, "curses": curses, "stats": stats,
		"record": "DUEL RECORD · LOOP %d" % loop if loop > 1 else "DUEL RECORD", "footer_left": _when(r), "footer_right": "YGO ROGUE DUELIST · v" + Game.version(), "eyebrow": "", "subtitle": ""}
	if won:
		if s.get("damage_taken") != null and int(s.damage_taken) == 0:
			out.eyebrow = "FLAWLESS RUN · NO DAMAGE TAKEN"
		out.title = "SECRET CHALLENGE CLEARED" if str(r.get("secret_challenge", "")) not in ["", "<null>", "false"] else ("%s DEFEATED" % final_challenge_name(r) if r.get("encore_won", false) else ("RELICLESS RUN CLEARED" if level < 0 else "CHALLENGE LEVEL %d CLEARED" % level))
		var pool: Array = r.get("pool", [])
		var ids: Array = []
		for i in r.get("selected", []):
			if int(i) >= 0 and int(i) < pool.size() and not Game.card(int(pool[int(i)])).is_empty():
				ids.append(int(pool[int(i)]))
		out.deck = {"main": _deck_order(ids.filter(func(id): return not _extra(id))), "extra": _deck_order(ids.filter(func(id): return _extra(id)))}
	else:
		out.eyebrow = "RUN LOST · DUEL %d OF %d" % [lost_duel, run_length]
		out.title = "THE SHADOWS CLAIM THIS RUN"
		out.subtitle = "Challenge LVL %d" % level
		var loss: Dictionary = r.get("loss") if r.get("loss") is Dictionary else {}
		var killer := Game.card(int(loss.get("card", 0))) if loss.get("card") != null else {}
		var text := RegEx.create_from_string("\\s+—\\s+[\\d,]+ damage$").sub(str(loss.get("text", "Your life points reached 0")), "")
		var at := text.rfind(str(killer.get("name", ""))) if not killer.is_empty() else -1
		var lead := text.substr(0, at).strip_edges().trim_suffix("\"").trim_suffix("“").strip_edges() if at > 0 else text
		var opp := Game.character(int(lost.get("opponent", -1))) if lost else {}
		out.outcome = {"lead": lead, "card_name": str(killer.get("name", "")) if at > 0 else "", "card": int(killer.get("id", 0)) if at > 0 else 0,
			"amount": _count(loss.get("damage")) if (loss.get("damage") is float or loss.get("damage") is int) and loss.damage > 0 else "",
			"detail": "Duel %d · %s" % [int(lost.duel), DisplayNames.of(str(opp.get("name", "Unknown duelist")))] if lost else "Duel %d" % lost_duel}
	return out

static func _extra(id: int) -> bool:
	return int(Game.card(id).get("data", {}).get("type", 0)) & 64 != 0

## Monsters by ATK (highest first), then spells, then traps; copies together (by name, then id).
static func _deck_order(ids: Array) -> Array:
	var kind := func(id):
		var t := int(Game.card(id).get("data", {}).get("type", 0))
		return [0, -int(Game.card(id).get("atk", 0) if Game.card(id).get("atk") != null else 0)] if t & 1 else ([1, 0] if t & 2 else [2, 0])
	var list := ids.duplicate()
	list.sort_custom(func(a, b):
		var x: Array = kind.call(a)
		var y: Array = kind.call(b)
		if x != y:
			return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1])
		var na := str(Game.card(a).get("name", ""))
		var nb := str(Game.card(b).get("name", ""))
		return na < nb if na != nb else a < b)
	return list

static func _when(r: Dictionary) -> String:
	var end := float(r.get("finished_at")) if r.get("finished_at") is float or r.get("finished_at") is int else Time.get_unix_time_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(int(end) + bias)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var when := "%d %s %d" % [t.day, months[t.month - 1], t.year]
	var start := float(r.get("started_at")) if r.get("started_at") is float or r.get("started_at") is int else 0.0
	if start <= 0.0 or end <= start:
		return when
	var minutes := maxi(1, roundi((end - start) / 60.0))
	return "%s · Run time %s" % [when, "%d min" % minutes if minutes < 60 else "%d h %d min" % [minutes / 60, minutes % 60]]

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var accent: Color = WIN if d.won else LOSS
	draw_style_box(UIKit.box(Color("0b1c25"), 22, Color(accent, 0.55)), r)
	var inner := r.grow(-28)
	inner.position.x += _flip.value * 40.0
	var k := clampf(1.0 - absf(_flip.value), 0.0, 1.0)
	match page:
		0:
			RunCardPages.identity(self, d, inner, accent, k)
		1:
			RunCardPages.deck_and_relics(self, d, inner, accent, k)
		_:
			RunCardPages.record(self, d, inner, accent, k)
	var f := UIKit.font("display")
	var label := "page %d / %d" % [page + 1, PAGES]
	var w := UIKit.font("text").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
	var y := r.end.y - 22
	draw_string(UIKit.font("text"), Vector2(r.get_center().x - w / 2.0, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED)
	pagers = {}
	if page > 0:
		pagers[-1] = Rect2(r.get_center().x - w / 2.0 - 56, y - 26, 36, 32)
	if page < PAGES - 1:
		pagers[1] = Rect2(r.get_center().x + w / 2.0 + 20, y - 26, 36, 32)
	for dir in pagers:
		if Pad.desk():
			UIKit.draw_pager(self, dir, pagers[dir])
		else:
			UIKit.draw_prompt(self, "lt" if dir < 0 else "rt", pagers[dir])
