class_name PackSummary
extends Control
## "All your pulls" (web pack-opening.js openAll, .pack-summary): every remaining pack's cards face up in one view,
## grouped under each pack's name with every card's name under it. Two packs share a page so the names stay at 18 px
## or more; more packs are paged with LT/RT ("Page n/m" beside the Close button). Nothing scrolls.

const AREA := Rect2(48, 140, 1824, 760)
const HEAD := 42.0
const GAP := 10.0
const GROUP_GAP := 30.0
const PER_PAGE := 2
const MAX_W := 220.0

## [{name, cards: [{id, tier, fresh}]}]
var groups: Array = []
var tiles: Array[PackPull] = []
var _heads: Array = []
var page := 0
var pages := 1

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## The summary groups for these packs (web openAll group()): each card with its tier, and NEW on the first copy of a
## card not in `owned` (a Dictionary of ids; null marks nothing).
static func groups_for(packs: Array, owned) -> Array:
	var seen := {}
	var out: Array = []
	for p in packs:
		var info := Rarity.pack_info(str(p.id))
		var cards: Array = []
		for id in p.cards:
			var fresh: bool = owned is Dictionary and not owned.has(int(id)) and not seen.has(int(id))
			seen[int(id)] = true
			cards.append({"id": int(id), "tier": Rarity.tier(info, int(id)), "fresh": fresh})
		out.append({"name": str(info.get("name", "Your cards")), "cards": cards})
	return out

func has_tier(tiers: Array) -> bool:
	for g in groups:
		for c in g.cards:
			if c.tier in tiers:
				return true
	return false

## [cards, new cards] over every page.
func counts() -> Array:
	var total := 0
	var fresh := 0
	for g in groups:
		for c in g.cards:
			total += 1
			fresh += 1 if c.fresh else 0
	return [total, fresh]

func setup(list: Array) -> void:
	groups = list
	pages = maxi(1, ceili(groups.size() / float(PER_PAGE)))
	show_page(0, false)

## Shows page `p`; `animate` deals its cards in (a page turn) instead of showing them at once.
func show_page(p: int, animate: bool = true) -> void:
	page = clampi(p, 0, pages - 1)
	for t in tiles:
		t.queue_free()
	tiles.clear()
	_heads.clear()
	var shown := groups.slice(page * PER_PAGE, page * PER_PAGE + PER_PAGE)
	var titles: Array = []
	var most := 1
	for g in shown:
		most = maxi(most, g.cards.size())
		for c in g.cards:
			titles.append(Game.card(int(c.id)).get("name", ""))
	var choice := choose(shown, most, titles)
	var fit: Array = choice[0]
	var name_h: float = choice[1]
	var gc: int = fit[0]
	var cc: int = fit[1]
	var w: float = fit[2]
	var tile := Vector2(w + 12.0, w * PackPull.RATIO + 12.0 + name_h)
	var crow := ceili(most / float(cc))
	var gw := cc * tile.x + (cc - 1) * GAP
	var gh := HEAD + crow * tile.y + (crow - 1) * GAP
	var grows := ceili(shown.size() / float(gc))
	var cols := mini(gc, shown.size())
	var origin := AREA.position + Vector2((AREA.size.x - (cols * gw + (cols - 1) * GROUP_GAP)) / 2.0, (AREA.size.y - (grows * gh + (grows - 1) * GROUP_GAP)) / 2.0)
	for gi in shown.size():
		var g: Dictionary = shown[gi]
		var at := origin + Vector2((gi % gc) * (gw + GROUP_GAP), (gi / gc) * (gh + GROUP_GAP))
		_heads.append([str(g.name), Rect2(at, Vector2(gw, HEAD))])
		for ci in g.cards.size():
			var c: Dictionary = g.cards[ci]
			var pos := at + Vector2(0, HEAD) + Vector2((ci % cc) * (tile.x + GAP), (ci / cc) * (tile.y + GAP))
			var pull := PackPull.new().setup(int(c.id), str(c.tier), pos, w, name_h)
			pull.fresh = bool(c.fresh)
			pull.turn(true)
			if animate:
				pull.appear.value = 0.0
				pull.appear.velocity = 0.5 - ci * 0.08
				pull.modulate.a = 0.0
			tiles.append(pull)
			add_child(pull)
	queue_redraw()

## [group columns, card columns, card width] giving the largest cards that fit AREA with `name_h` names under them.
## [grid fit, name box height]: the largest cards whose names all fit whole in a box of two to six lines (every word
## included: an over-wide word is hyphenated by UIKit.wrap_lines), else the six-line box.
static func choose(shown: Array, most: int, titles: Array) -> Array:
	var lh := roundf(UIKit.font("text").get_height(UIKit.T_S))
	var best: Array = []
	var best_h := 0.0
	for n in range(2, 7):
		var h := n * lh + 6.0
		var f2 := _fit(shown, most, h)
		if _names_fit(titles, f2[2], h) and (best.is_empty() or f2[2] > best[2]):
			best = f2
			best_h = h
	if best.is_empty():
		best_h = 6 * lh + 6.0
		best = _fit(shown, most, best_h)
	return [best, best_h]

## Every title fits a `w` wide name box of height `h` (PackPull's box: h - 4), wrapped at the size draw_block picks.
static func _names_fit(titles: Array, w: float, h: float) -> bool:
	var f := UIKit.font("text")
	for t in titles:
		var fs := UIKit.fit_block(f, str(t), Vector2(w, h - 4.0), PackPull.NAME_START, PackPull.NAME_MIN)
		if UIKit.wrap_lines(f, str(t), w, fs).size() * roundf(f.get_height(fs)) > h - 4.0:
			return false
	return true

static func _fit(shown: Array, most: int, name_h: float) -> Array:
	var n := shown.size()
	var best := [1, most, 40.0]
	for gc in range(1, n + 1):
		var grows := ceili(n / float(gc))
		var gw := (AREA.size.x - (gc - 1) * GROUP_GAP) / gc
		for cc in range(1, most + 1):
			var w := minf(MAX_W, (gw - (cc - 1) * GAP) / cc - 12.0)
			var crow := ceili(most / float(cc))
			var gh := HEAD + crow * (w * PackPull.RATIO + 12.0 + name_h) + (crow - 1) * GAP
			if grows * gh + (grows - 1) * GROUP_GAP <= AREA.size.y and w > best[2]:
				best = [gc, cc, w]
	return best

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var f := UIKit.spaced("name", 1)
	for h in _heads:
		var r: Rect2 = h[1]
		var fs := UIKit.fit_line(f, h[0], r.size.x, 28, 18)
		draw_string(f, Vector2(r.position.x, r.position.y + 30), h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME)
	if pages > 1:
		# Page n/m with its LT/RT prompts, left of the Close button.
		var text := "Page %d/%d" % [page + 1, pages]
		var d := UIKit.font("display")
		var w := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
		var x := 1650.0 - 52.0 - w
		# A prompt only toward a page that exists, like the legend.
		if page > 0:
			UIKit.draw_prompt(self, "lt", Rect2(x - 56.0, 51, 36, 36))
		draw_string(d, Vector2(x, 82), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, UIKit.TEXT)
		if page < pages - 1:
			UIKit.draw_prompt(self, "rt", Rect2(x + w + 16.0, 51, 36, 36))
