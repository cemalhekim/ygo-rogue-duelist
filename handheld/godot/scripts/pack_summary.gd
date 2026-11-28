class_name PackSummary
extends Control
## "All your pulls" (web pack-opening.js openAll, .pack-summary): every remaining pack's cards face up in one view,
## grouped under each pack's name with every card's name under it, whole (plan()). Two packs share a page so the names
## stay at 18 px or more; more packs are paged with LT/RT ("Page n/m" beside the Close button). Nothing scrolls.

## Ends 14 px above the Continue button's focus frame (button at y 906, frame reach up to 15).
const AREA := Rect2(48, 140, 1824, 737)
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
	for g in shown:
		var names: Array = []
		for c in g.cards:
			names.append(str(Game.card(int(c.id)).get("name", "")))
		titles.append(names)
	var lay := plan(titles)
	var gc: int = lay.gc
	var cc: int = lay.cc
	var w: float = lay.w
	var gw := cc * (w + 12.0) + (cc - 1) * GAP
	var cols := mini(gc, shown.size())
	var block_h: float = lay.height
	var origin := AREA.position + Vector2((AREA.size.x - (cols * gw + (cols - 1) * GROUP_GAP)) / 2.0, (AREA.size.y - block_h) / 2.0)
	var y0 := origin.y
	for gi in shown.size():
		var g: Dictionary = shown[gi]
		if gi > 0 and gi % gc == 0:
			y0 += lay.band_h[gi / gc - 1] + GROUP_GAP
		var at := Vector2(origin.x + (gi % gc) * (gw + GROUP_GAP), y0)
		_heads.append([str(g.name), Rect2(at, Vector2(gw, HEAD))])
		var row_y := at.y + HEAD
		var rows: Array = lay.rows[gi]
		for ci in g.cards.size():
			var c: Dictionary = g.cards[ci]
			var r: int = ci / cc
			if ci > 0 and ci % cc == 0:
				row_y += w * PackPull.RATIO + 12.0 + rows[r - 1] + GAP
			var pos := Vector2(at.x + (ci % cc) * (w + 12.0 + GAP), row_y)
			var pull := PackPull.new().setup(int(c.id), str(c.tier), pos, w, rows[r])
			pull.fresh = bool(c.fresh)
			pull.turn(true)
			if animate:
				pull.appear.value = 0.0
				pull.appear.velocity = 0.5 - ci * 0.08
				pull.modulate.a = 0.0
			tiles.append(pull)
			add_child(pull)
	queue_redraw()

## The page layout for `titles` (one array of card names per pack): the largest cards that fit AREA with every name
## whole. A name breaks between words only (a word wider than the card itself is hyphenated by draw_block); each card
## row reserves as many name lines as its longest name needs (at least two when any name on the page needs two), so
## one long name makes its own row taller instead of shrinking every card of the page.
## {gc: pack columns, cc: card columns, w: card width, rows: per pack the name box height of each card row,
##  band_h: height of each band of packs, height: the whole block's height}.
static func plan(titles: Array) -> Dictionary:
	var f := UIKit.font("text")
	var lh := roundf(f.get_height(UIKit.T_S))
	var n := titles.size()
	var most := 1
	for g in titles:
		most = maxi(most, g.size())
	var memo := {}
	var best := {}
	for gc in range(1, n + 1):
		var gw := (AREA.size.x - (gc - 1) * GROUP_GAP) / gc
		for cc in range(1, most + 1):
			var w := minf(MAX_W, (gw - (cc - 1) * GAP) / cc - 12.0)
			while w >= 40.0 and (best.is_empty() or w > best.w):
				var p := _layout(titles, gc, cc, w, lh, f, memo)
				if p.height <= AREA.size.y:
					best = p
					break
				w -= 4.0
	if best.is_empty():
		best = _layout(titles, 1, most, 40.0, lh, f, memo)
	return best

static func _layout(titles: Array, gc: int, cc: int, w: float, lh: float, f: Font, memo: Dictionary) -> Dictionary:
	var lines: Array = []
	var two := false
	for g in titles:
		var gl: Array = []
		for t in g:
			var key := "%s|%d" % [t, int(w)]
			if not memo.has(key):
				var fs := TextFit.fit_block(f, str(t), Vector2(w, 1e6), PackPull.NAME_START, PackPull.NAME_MIN)
				memo[key] = roundi(TextFit.block_height(f, str(t), w, fs) / lh) if str(t) != "" else 0
			gl.append(memo[key])
			two = two or memo[key] >= 2
		lines.append(gl)
	var rows: Array = []
	var heights: Array = []
	for gl in lines:
		var hs: Array = []
		var total := HEAD
		for r in ceili(gl.size() / float(cc)):
			var k := 2 if two else 1
			for i in range(r * cc, mini(gl.size(), r * cc + cc)):
				k = maxi(k, gl[i])
			hs.append(k * lh + 6.0)
			total += w * PackPull.RATIO + 12.0 + hs[r] + (GAP if r > 0 else 0.0)
		rows.append(hs)
		heights.append(total)
	var band_h: Array = []
	for i in range(0, heights.size(), gc):
		band_h.append(heights.slice(i, i + gc).max())
	var height: float = 0.0
	for b in band_h:
		height += b
	height += (band_h.size() - 1) * GROUP_GAP
	return {"gc": gc, "cc": cc, "w": w, "rows": rows, "band_h": band_h, "height": height}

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
		var text := _page_text()
		var d := UIKit.font("display")
		var x := 1650.0 - 52.0 - d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var pager := pager_rects()
		# A prompt only toward a page that exists, like the legend; desk mode: clickable arrows (the wheel pages too).
		for k in 2:
			if (page > 0) if k == 0 else (page < pages - 1):
				if Pad.desk():
					PixelGlyphs.icon(self, ["play_left", "play_right"][k], pager[k].get_center(), UIKit.TEXT)
				else:
					UIKit.draw_prompt(self, ["lt", "rt"][k], pager[k])
		draw_string(d, Vector2(x, 82), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)

func _page_text() -> String:
	return "Page %d/%d" % [page + 1, pages]

## The LT / RT prompts beside "Page n/m" (desk mode: the clickable arrows), on the stage.
func pager_rects() -> Array:
	var w := UIKit.font("display").get_string_size(_page_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var x := 1650.0 - 52.0 - w
	return [Rect2(x - 56.0, 51, 36, 36), Rect2(x + w + 16.0, 51, 36, 36)]
