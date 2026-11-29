class_name CoinScorecard
extends Modal
## The shop's "Coin scorecard" (web scorecard → coin-scorecard.js coinScorecardMarkup): every way a victory pays. The
## hero stats (Every victory 30, Win by turn N, Most per duel 400, the last duel's milestones), the rule line, the pace
## track (+coins by turn, the slow-duel penalties and their note), then the milestones by tab (All, Summoning, Battle,
## Spells & Traps, Feats): each tiered milestone with its tiers ("at+" and coins) and their total, the feats, and the
## hidden feats this player found, one per row so every tier stays readable. What the last duel earned is lit cyan. LB/RB switch the tab, LT/RT page, B closes.

const BASE_VICTORY := 30
const PAYOUT_CAP := 400
const SLOW := [[10, 7], [20, 12], [30, 15]]
const GROUPS := [
	["summon", "Summoning", ["summons", "normal_summons", "special_summons", "tribute_summons", "flip_summons", "fusion", "ritual", "normal_monsters", "effect_monsters", "high_level", "level_eight", "unique_monsters", "races", "attributes", "peak_field"]],
	["battle", "Battle", ["attacks", "damage", "big_hit", "effect_damage", "peak_attack", "peak_defense", "battle_destroy", "destroy", "destroyed_total", "banish", "healed"]],
	["cards", "Spells & Traps", ["spells", "traps", "effects", "sets", "monster_sets", "spell_trap_sets", "draws"]],
]
const GOT := UIKit.LIT
const PER_COLUMN := 9
const ROW_H := 50.0

var last: Dictionary = {}
var pace: Array = []
var tiered: Array = []
var feats: Array = []
var found: Array = []
var tabs: Array = []
var tab := 0
var page := 0
## The rows of the current tab: [{head} | {name, tiers, total, got} | {feat, coins, got, note}]
var rows: Array = []

func _init() -> void:
	super(Vector2(1800, 990), "Coin scorecard")
	card.position.y = 20
	var r := ShopRules.run()
	last = r.get("last_rewards") if r.get("last_rewards") is Dictionary else {}
	var rules: Array = Game.content.get("battleCoinRules", [])
	var seen: Array = Game.profile().get("secret_coin_feats", []) if Game.profile().get("secret_coin_feats") is Array else []
	found = (Game.content.get("secretCoinRules", []) as Array).filter(func(x): return str(x.get("id", "")) in seen)
	var pace_re := RegEx.create_from_string("^Win within (\\d+) total turns$")
	var tier_re := RegEx.create_from_string("^(.*): ([\\d,]+)\\+$")
	var groups := {}
	for x in rules:
		var m := pace_re.search(str(x.label))
		if m:
			pace.append({"turns": int(m.get_string(1)), "coins": int(x.coins), "label": str(x.label)})
			continue
		var t := tier_re.search(str(x.label))
		if not t:
			feats.append(x)
			continue
		var key := str(x.get("metric", t.get_string(1)))
		if not groups.has(key):
			groups[key] = {"name": t.get_string(1), "metric": str(x.get("metric", "")), "tiers": []}
			tiered.append(groups[key])
		groups[key].tiers.append({"at": t.get_string(2), "coins": int(x.coins), "label": str(x.label)})
	pace.sort_custom(func(a, b): return a.turns < b.turns)
	tabs = [["all", "All"]]
	for g in GROUPS:
		tabs.append([g[0], g[1]])
	if not feats.is_empty():
		tabs.append(["feats", "Feats"])
	_rows()

func _got(label: String) -> bool:
	return last.has(label)

func _group_of(metric: String) -> String:
	for g in GROUPS:
		if metric in g[2]:
			return g[0]
	return "cards"

func _order(metric: String) -> int:
	var all: Array = []
	for g in GROUPS:
		all += g[2]
	return all.find(metric)

func _rows() -> void:
	rows = []
	var want: String = tabs[tab][0]
	for g in GROUPS:
		if want != "all" and want != g[0]:
			continue
		var list := tiered.filter(func(x): return _group_of(x.metric) == g[0])
		list.sort_custom(func(a, b): return _order(a.metric) < _order(b.metric))
		if list.is_empty():
			continue
		rows.append({"head": g[1]})
		for x in list:
			var total := 0
			var got := false
			for t in x.tiers:
				total += int(t.coins)
				got = got or _got(str(t.label))
			rows.append({"name": x.name, "tiers": x.tiers, "total": total, "got": got})
	if want in ["all", "feats"]:
		if not feats.is_empty():
			rows.append({"head": "Feats"})
			for f in feats:
				rows.append({"feat": str(f.label), "coins": int(f.coins), "got": _got(str(f.label)), "note": "At victory" if f.get("victoryOnly", false) else ""})
		if not found.is_empty():
			rows.append({"head": "Hidden feats"})
			for f in found:
				rows.append({"feat": str(f.label) + (" — " + str(f.hint) if f.get("hint") else ""), "coins": int(f.coins), "got": _got(str(f.label)), "note": "Found"})
	page = 0
	_update_legend()

func pages() -> int:
	return maxi(1, ceili(rows.size() / float(PER_COLUMN)))

func _update_legend() -> void:
	var list: Array = [[["lb", "rb"], "Tab", ["hk:tab.prev", "hk:tab.next"]]]
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page", "mouse:wheel"])
	list.append(["b", "Close"])
	set_legend(list)

func _pace_from(turns: int) -> int:
	var n := 0
	for p in pace:
		if p.turns >= turns:
			n += int(p.coins)
	return n

func draw_card(_t: float) -> void:
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	var coin := Backend.texture("assets/ui/coins.png")
	var earned := 0
	var count := 0
	for x in (Game.content.get("battleCoinRules", []) as Array) + found:
		if _got(str(x.label)):
			earned += int(x.coins)
			count += 1
	var stats: Array = [[str(BASE_VICTORY), "Every victory", false]]
	if not pace.is_empty():
		stats.append(["+%d" % _pace_from(pace[0].turns), "Win by turn %d" % pace[0].turns, false])
	stats.append([str(PAYOUT_CAP), "Most per duel", false])
	if count > 0:
		stats.append(["+%d" % earned, "Last duel · %d milestone%s" % [count, "" if count == 1 else "s"], true])
	var sw := (card.size.x - 80.0 - (stats.size() - 1) * 20.0) / stats.size()
	for i in stats.size():
		var box := Rect2(40 + i * (sw + 20.0), 90, sw, 100)
		card.draw_style_box(UIKit.box(Color("10303a") if stats[i][2] else UIKit.PANEL, 12, GOT if stats[i][2] else Color(1, 1, 1, 0.1)), box)
		if coin:
			PixelArt.rect(card, coin, Rect2(box.position.x + 20, box.position.y + 14, 40, 40))
		card.draw_string(d, Vector2(box.position.x + 70, box.position.y + 50), stats[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.COIN)
		UIKit.draw_block(card, f, Rect2(box.position.x + 20, box.position.y + 58, box.size.x - 40, 36), stats[i][1], 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	var rule := "Every milestone pays once per duel, and its tiers stack." + (" Earned in your last duel." if count > 0 else "")
	UIKit.draw_block(card, f, Rect2(40, 198, card.size.x - 80, 32), rule, 24, GOT if count > 0 else UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	_draw_pace(Rect2(40, 238, card.size.x - 80, 150))
	for i in tabs.size():
		var r := _tab_rect(i)
		card.draw_style_box(UIKit.box(UIKit.TAB_ON if i == tab else UIKit.PANEL, 26, UIKit.TAB_ON_EDGE if i == tab else Color(1, 1, 1, 0.12)), r)
		card.draw_string(d, Vector2(r.position.x + 20, r.position.y + 38), tabs[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	_draw_rows(Rect2(40, 466, card.size.x - 80, PER_COLUMN * ROW_H))
	if pages() > 1:
		var tw := d.get_string_size("Page %d/%d" % [page + 1, pages()], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		page_line(Vector2(card.size.x - 40 - tw, 440), page, pages())

## The pace bonuses: one stop per "Win within N total turns" (the coins from that turn on), then the slow penalties.
func _draw_pace(box: Rect2) -> void:
	if pace.is_empty():
		return
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	card.draw_string(d, Vector2(box.position.x, box.position.y + 30), "Pace", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	var stops: Array = []
	for p in pace:
		stops.append(["+%d" % _pace_from(p.turns), "by turn %d" % p.turns, _got(str(p.label)), false])
	for s in SLOW:
		stops.append(["−%d" % s[1], "after %d" % s[0], false, true])
	var w := (box.size.x - 90.0 - (stops.size() - 1) * 8.0) / stops.size()
	for i in stops.size():
		var r := Rect2(box.position.x + 90 + i * (w + 8.0), box.position.y, w, 70)
		var ink := GOT if stops[i][2] else (Color("ff9a9a") if stops[i][3] else UIKit.COIN)
		card.draw_style_box(UIKit.box(Color("10303a") if stops[i][2] else UIKit.PANEL, 8, Color(ink, 0.5)), r)
		UIKit.draw_block(card, d, Rect2(r.position.x + 4, r.position.y + 2, r.size.x - 8, 30), stops[i][0], 28, ink, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		UIKit.draw_block(card, f, Rect2(r.position.x + 4, r.position.y + 32, r.size.x - 8, 36), stops[i][1], 22, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 22)
	var note := "Win by a turn to collect every bonus from that turn on. Past turn %d, each extra turn costs coins: %s, then 3 more per turn every 10 turns. Turns count both players, and a slow win still pays at least %d." % [SLOW[0][0], ", ".join(SLOW.map(func(s): return "%d after turn %d" % [s[1], s[0]])), BASE_VICTORY]
	UIKit.draw_block(card, f, Rect2(box.position.x, box.position.y + 76, box.size.x, 76), note, 22, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

func _draw_rows(area: Rect2) -> void:
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	var first := page * PER_COLUMN
	var total_w := 0.0
	for x in tiered:
		var sum := 0
		for t in x.tiers:
			sum += int(t.coins)
		total_w = maxf(total_w, f.get_string_size("+%d" % sum, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x)
	for k in range(first, mini(rows.size(), first + PER_COLUMN)):
		var i := k - first
		var row: Dictionary = rows[k]
		var r := Rect2(area.position.x, area.position.y + i * ROW_H, area.size.x, ROW_H - 6)
		if row.has("head"):
			card.draw_string(d, Vector2(r.position.x, r.position.y + 34), str(row.head), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.COIN)
			continue
		card.draw_rect(r, Color(0.37, 0.88, 1.0, 0.08) if row.got else Color(1, 1, 1, 0.04))
		if row.has("feat"):
			var coins := "+%d" % int(row.coins)
			card.draw_string(d, Vector2(r.position.x + 10, r.position.y + 33), coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, GOT if row.got else UIKit.COIN)
			var note := str(row.note)
			var nw := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x if note != "" else 0.0
			var room := r.size.x - 80.0 - nw - 16.0
			var fs := UIKit.fit_line(f, str(row.feat), room, 24, 18)
			card.draw_string(f, Vector2(r.position.x + 76, r.position.y + 30), str(row.feat), HORIZONTAL_ALIGNMENT_LEFT, room, fs, UIKit.TEXT)
			if note != "":
				card.draw_string(f, Vector2(r.end.x - nw - 8, r.position.y + 30), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
			continue
		var name_w := 460.0
		UIKit.draw_block(card, f, Rect2(r.position.x + 10, r.position.y, name_w - 16, r.size.y), str(row.name), 22, GOT if row.got else UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
		var total := "+%d" % int(row.total)
		# Totals start at one column (the widest total's) and the chips end there, so no row sits a few px off the
		# others (a narrow "+51" right-aligned looked shifted).
		card.draw_string(f, Vector2(r.end.x - total_w - 10, r.position.y + 32), total, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.COIN)
		var tiers: Array = row.tiers
		var tx := r.position.x + name_w
		var tier_w := (r.size.x - name_w - total_w - 30.0) / maxi(1, tiers.size())
		for t in tiers:
			var chip := Rect2(tx, r.position.y + 4, tier_w - 4, r.size.y - 8)
			var on := _got(str(t.label))
			card.draw_style_box(UIKit.box(Color("10303a") if on else Color("0b1c26"), 6, GOT if on else Color(1, 1, 1, 0.08)), chip)
			UIKit.draw_block(card, f, chip.grow(-2), "%s+ +%d" % [str(t.at), int(t.coins)], 20, GOT if on else UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
			tx += tier_w

func pad_button(name: String) -> void:
	match name:
		"lb", "rb":
			tab = posmod(tab + (1 if name == "rb" else -1), tabs.size())
			Sfx.play("tick")
			_rows()
			return
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				Sfx.play("tick")
				_update_legend()
			return
	super(name)

## The tab chip `i` (on `card`).
func _tab_rect(i: int) -> Rect2:
	var d := UIKit.font("display")
	var x := 40.0
	for k in i:
		x += d.get_string_size(tabs[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 52.0
	return Rect2(x, 400, d.get_string_size(tabs[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 40.0, 52)

## Desk mode: the tab chips (a click picks the tab) and the page arrows; Q / E switch tabs as LB / RB do.
func pointer_targets() -> Array:
	if is_closing():
		return []
	var out: Array = []
	for i in tabs.size():
		out.append({"id": "tab:%d" % i, "rect": to_stage(_tab_rect(i)), "hot": true})
	return out + pager_targets()

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_LEFT and str(id).begins_with("tab:"):
		var i := int(str(id).substr(4))
		if i != tab:
			tab = i
			Sfx.play("tick")
			_rows()
		return true
	return super(id, button)

func hotkey(action: String) -> bool:
	if action in ["tab.prev", "tab.next"]:
		pad_button("lb" if action == "tab.prev" else "rb")
		return true
	return false
