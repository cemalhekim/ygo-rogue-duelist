class_name ShopChrome
extends Control
## The shop's fixed drawing (web renderShop's headings): the run's LP in the header, the shelf headings (the featured
## label, General stock, Booster packs with "★ Favourites in stock: n"), the Relics heading ("— relics only" in a
## relic-only shop), a fixed deck's Bounty List banner and the shelf page. (REROLL's LB glyph is drawn by ShopFx, above
## the buttons.) The shadow relic screen has no LP header (web renderCursedRelics).

var s: ShopScreen
## Desk mode: the shelf page arrows drawn this frame, {dir: stage rect} (ShopInput's targets; a click is LT / RT).
var pagers := {}

func _init(screen: ShopScreen) -> void:
	s = screen
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var r := s.run()
	var d := UIKit.font("display")
	pagers = {}
	if s.shadow:
		return
	var lp := lp_rect()
	draw_string(d, Vector2(lp.position.x, 74), RouteRules.thousands(int(r.get("lp", 0))) + " LP", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	if not ShopRules.relic_only(r):
		var stock := ShopRules.shop(r)
		var favs := stock.filter(func(x): return str(x.kind) == "pack" and not x.get("sold", false) and PackFacts.favourite(str(x.id))).size()
		var heads := [ShopRules.featured_label(r), "General stock", "Booster packs"]
		for k in 3:
			_heading(heads[k], Vector2(ShopLayout.STOCK_X, ShopLayout.SHELF_Y[k] - ShopLayout.HEAD_ABOVE))
		if favs > 0:
			var hw := d.get_string_size("Booster packs", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
			draw_string(UIKit.font("text"), Vector2(ShopLayout.STOCK_X + hw + 24, ShopLayout.SHELF_Y[2] - ShopLayout.HEAD_ABOVE - 4), "★ Favourites in stock: %d" % favs, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.BOOST)
	elif DeckRules.fixed(r):
		_draw_bounty(Rect2(48, 590, 320, 250), r)
	if ShopRules.level(r) != -1:
		var label := "Relics" + (" — relics only" if ShopRules.relic_only(r) else "")
		_heading(label, Vector2(ShopLayout.relic_row(ShopRules.relic_only(r)).position.x, ShopLayout.relic_row(ShopRules.relic_only(r)).position.y - ShopLayout.HEAD_ABOVE - 2))
	if s.pages() > 1:
		var text := "Page %d/%d" % [s.page + 1, s.pages()]
		var tw := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var y: float = ShopLayout.SHELF_Y[0] - ShopLayout.HEAD_ABOVE - 2
		var x := ShopLayout.STOCK_X + ShopLayout.STOCK_W - tw
		# Desk mode: clickable arrows beside the page, only toward a page that exists.
		if Pad.desk():
			x -= 52.0
			if s.page > 0:
				pagers[-1] = Rect2(x - 56.0, y - 31, 36, 36)
			if s.page < s.pages() - 1:
				pagers[1] = Rect2(x + tw + 16.0, y - 31, 36, 36)
			for dir in pagers:
				UIKit.draw_pager(self, dir, pagers[dir])
		draw_string(d, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)

## The header's LP readout (right of the strip).
func lp_rect() -> Rect2:
	var w := UIKit.font("display").get_string_size(RouteRules.thousands(int(s.run().get("lp", 0))) + " LP", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	return Rect2(1872 - w, 28, w, 56)

## bounty-banner.js: the Bounty List objective (a fixed deck has no deck editor to show it in).
func _draw_bounty(box: Rect2, r: Dictionary) -> void:
	var b = r.get("bounty_objective")
	if not "bounty_list" in RouteRules.artifacts(r) or not b is Dictionary:
		return
	var reward := clampi(int(RouteRules.num(b.get("reward", 50))), 50, 120)
	draw_style_box(UIKit.box(Color("2a1f0c"), 14, Color("c06b3a", 0.8)), box)
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	draw_string(d, Vector2(box.position.x + 20, box.position.y + 44), "BOUNTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("ff9f6e"))
	UIKit.draw_block(self, d, Rect2(box.position.x + 20, box.position.y + 52, box.size.x - 40, 40), str(b.get("title", "Objective")), 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	UIKit.draw_block(self, f, Rect2(box.position.x + 20, box.position.y + 94, box.size.x - 40, box.size.y - 136), str(b.get("description", "Complete this Duel to earn coins.")), 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true, 18)
	draw_string(f, Vector2(box.position.x + 20, box.end.y - 16), "Reward: +%d coins" % reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ff9f6e"))

## web .shop-compact h3: white Arial Black with a dark stroke.
func _heading(text: String, at: Vector2) -> void:
	var d := UIKit.font("display")
	UIKit.outline_string(self, d, at, text, 40, Color.WHITE, Color("061014"), HORIZONTAL_ALIGNMENT_LEFT, -1)
