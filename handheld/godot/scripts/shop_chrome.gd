class_name ShopChrome
extends Control
## The shop's fixed drawing (web renderShop's headings): the run's LP in the header, the shelf headings (the featured
## label, General stock, Booster packs with "★ Favourites in stock: n"), the Relics heading ("— relics only" in a
## relic-only shop), a fixed deck's Bounty List banner, the shelf page and the REROLL button's LB glyph.

var s: ShopScreen

func _init(screen: ShopScreen) -> void:
	s = screen
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var r := s.run()
	var d := UIKit.font("display")
	var lp := RouteRules.thousands(int(r.get("lp", 0))) + " LP"
	var w := d.get_string_size(lp, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
	draw_string(d, Vector2(1872 - w, 74), lp, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, UIKit.TEXT)
	if s.shadow:
		return
	if not ShopRules.relic_only(r):
		var stock := ShopRules.shop(r)
		var favs := stock.filter(func(x): return str(x.kind) == "pack" and not x.get("sold", false) and PackFacts.favourite(str(x.id))).size()
		var heads := [ShopRules.featured_label(r), "General stock", "Booster packs"]
		for k in 3:
			_heading(heads[k], Vector2(ShopScreen.STOCK_X, ShopScreen.SHELF_Y[k] - 10))
		if favs > 0:
			var hw := d.get_string_size("Booster packs", HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
			draw_string(UIKit.font("text"), Vector2(ShopScreen.STOCK_X + hw + 24, ShopScreen.SHELF_Y[2] - 14), "★ Favourites in stock: %d" % favs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffd84a"))
	elif DeckRules.fixed(r):
		_draw_bounty(Rect2(ShopScreen.STOCK_X, 142, ShopScreen.STOCK_W, 220), r)
	if ShopRules.level(r) != -1:
		var label := "Relics" + (" — relics only" if ShopRules.relic_only(r) else "")
		_heading(label, Vector2(ShopScreen.RELIC_ROW.position.x, ShopScreen.RELIC_ROW.position.y - 12))
	if s.pages() > 1:
		var text := "Page %d/%d" % [s.page + 1, s.pages()]
		var tw := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		draw_string(d, Vector2(ShopScreen.STOCK_X + ShopScreen.STOCK_W - tw, ShopScreen.SHELF_Y[0] - 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UIKit.TEXT)

## bounty-banner.js: the Bounty List objective (a fixed deck has no deck editor to show it in).
func _draw_bounty(box: Rect2, r: Dictionary) -> void:
	var b = r.get("bounty_objective")
	if not "bounty_list" in RouteRules.artifacts(r) or not b is Dictionary:
		return
	var reward := clampi(int(RouteRules.num(b.get("reward", 50))), 50, 120)
	draw_style_box(UIKit.panel(Color("2a1f0c"), 14, Color("d9a54a", 0.7)), box)
	var d := UIKit.font("display")
	draw_string(d, Vector2(box.position.x + 24, box.position.y + 50), "BOUNTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("ffcf6e"))
	UIKit.draw_block(self, d, Rect2(box.position.x + 180, box.position.y + 14, box.size.x - 200, 44), str(b.get("title", "Objective")), 34, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	UIKit.draw_block(self, UIKit.font("text"), Rect2(box.position.x + 24, box.position.y + 70, box.size.x - 48, 100), str(b.get("description", "Complete this Duel to earn coins.")), 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	draw_string(UIKit.font("text"), Vector2(box.position.x + 24, box.end.y - 18), "Reward: +%d coins" % reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffcf6e"))

## web .shop-compact h3: white Arial Black with a dark stroke.
func _heading(text: String, at: Vector2) -> void:
	var d := UIKit.font("display")
	draw_string_outline(d, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 6, Color("061014"))
	draw_string(d, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.WHITE)
