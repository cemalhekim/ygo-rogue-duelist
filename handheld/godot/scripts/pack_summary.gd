class_name PackSummary
extends Control
## "All your pulls" (web pack-opening.js openAll, .pack-summary): every remaining pack's cards face up in one view,
## grouped under each pack's name. The groups and cards are sized to fill the stage without scrolling (sized for the
## four starting packs; paging for larger batches arrives with the shop's pack purchases). Four packs leave each card too narrow for a readable name under it (the web
## writes 11 px names there), so the focused card's name is the caption at the foot of the stage instead.

const AREA := Rect2(48, 140, 1824, 760)
const HEAD := 42.0
const GAP := 10.0
const GROUP_GAP := 30.0
const NAME_H := 0.0
const MAX_W := 220.0

## [{name, cards: [{id, tier, fresh}]}]
var groups: Array = []
var tiles: Array[PackPull] = []
var _heads: Array = []
## The focused card's name (set by the theatre).
var caption := ""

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
	var shown := groups
	var fit := _fit(shown)
	var gc: int = fit[0]
	var cc: int = fit[1]
	var w: float = fit[2]
	var tile := Vector2(w + 12.0, w * PackPull.RATIO + 12.0 + NAME_H)
	var most := 0
	for g in shown:
		most = maxi(most, g.cards.size())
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
			var pull := PackPull.new().setup(int(c.id), str(c.tier), pos, w, NAME_H)
			pull.fresh = bool(c.fresh)
			pull.turn(true)
			tiles.append(pull)
			add_child(pull)
	queue_redraw()

## [group columns, card columns, card width] giving the largest cards that fit AREA.
func _fit(shown: Array) -> Array:
	var n := shown.size()
	var most := 1
	for g in shown:
		most = maxi(most, g.cards.size())
	var best := [1, most, 40.0]
	for gc in range(1, n + 1):
		var grows := ceili(n / float(gc))
		var gw := (AREA.size.x - (gc - 1) * GROUP_GAP) / gc
		for cc in range(1, most + 1):
			var w := minf(MAX_W, (gw - (cc - 1) * GAP) / cc - 12.0)
			var crow := ceili(most / float(cc))
			var gh := HEAD + crow * (w * PackPull.RATIO + 12.0 + NAME_H) + (crow - 1) * GAP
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
		draw_string(f, Vector2(r.position.x, r.position.y + 30), h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe3a2"))
	if caption != "":
		var nf := UIKit.font("name")
		var cs := UIKit.fit_line(nf, caption, 900, 34, 18)
		var cw := nf.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
		draw_string(nf, Vector2(960.0 - cw / 2.0, 964), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, UIKit.TEXT)
