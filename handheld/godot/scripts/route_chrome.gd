class_name RouteChrome
extends Control
## The route map's fixed parts (web renderRoutes shell): the header "Loop n · Duel n / 9" (" — BOSS ENCOUNTER" on a boss
## round) with the run's LP and coins (no coins in the header on a boss round: the wallet shows them) and the Edit deck
## prompt; on a boss round the "Boss Duel" banner and the boss economy bar at the foot (YOUR COINS, beside the reroll
## button that RouteMap owns).

const BANNER := Rect2(48, 202, 1824, 62)
const ECONOMY := Rect2(48, 892, 1824, 100)

var run: Dictionary = {}
var boss := false
## The Edit deck prompt (Select) is shown unless the deck is fixed (web: no Edit deck button then).
var edit_deck := true
## Where the header's tools end on the right (the map's header buttons sit beyond it).
var tools_right := 1872.0
## The Edit deck prompt's box (a click target in desk mode; empty when it is not shown).
var edit_rect := Rect2()
var _t := 0.0

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	var d := UIKit.font("display")
	var title := "Loop %d · Duel %d / 9" % [int(RouteRules.num(run.get("loop"))) + 1, int(run.get("round", 0)) + 1]
	draw_string(d, Vector2(48, 92), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, UIKit.TEXT)
	if boss:
		var tw := d.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 80).x
		draw_string(d, Vector2(48 + tw, 92), " — BOSS ENCOUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 80, Color("ff8a6b"))
	_draw_tools()
	if boss:
		_draw_banner()
		_draw_economy()

## Right of the header: LP, coins (ordinary rounds), then the Edit deck prompt.
func _draw_tools() -> void:
	var d := UIKit.font("display")
	var x := tools_right
	var base := 82.0
	edit_rect = Rect2()
	if edit_deck:
		var label := "Edit deck"
		var w := d.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var r := Rect2(x - w - 76, 34, w + 76, 64)
		draw_style_box(UIKit.box(UIKit.PANEL, 14, Color(1, 1, 1, 0.14)), r)
		UIKit.draw_binding(self, "select", "hk:shop.deck", Rect2(r.position.x + 14, r.position.y + 14, 36, 36))
		edit_rect = r
		draw_string(d, Vector2(r.position.x + 60, base), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		x = r.position.x - 36.0
	if not boss:
		var coins := RouteRules.coin_label(run.get("gold", 0))
		var cw := d.get_string_size(coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string(d, Vector2(x - cw, base + 2), coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.COIN)
		var icon := Backend.texture("assets/ui/coins.png")
		if icon:
			PixelArt.rect(self, icon, Rect2(x - cw - 52, 40, 44, 44))
		x -= cw + 52.0 + 36.0
	var lp := RouteRules.thousands(int(run.get("lp", 0)))
	var lw := d.get_string_size(" LP", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(d, Vector2(x - lw, base), " LP", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.MUTED)
	var nw := d.get_string_size(lp, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(d, Vector2(x - lw - nw, base + 2), lp, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)

## web .boss-banner: "Boss Duel" on a dark ember band.
func _draw_banner() -> void:
	var r := BANNER
	draw_style_box(UIKit.box(Color("2a0f18e6"), 14, Color(Color("d9774f"), 0.45)), r)
	var glow := 0.5 + 0.2 * sin(_t * 2.0)
	UIKit.draw_fade(self, Rect2(r.position.x + 8, r.position.y + r.size.y * 0.4, r.size.x - 16, r.size.y * 0.6 - 4), Color(Color("ff5a2a"), 0.18 * glow))
	UIKit.draw_outlined(self, UIKit.font("display"), "BOSS DUEL", r.get_center().x, r.position.y + 48, 800, 48, UIKit.NOTICE, 24)

## web .boss-economy: the wallet (YOUR COINS and the amount) left of the reroll button.
func _draw_economy() -> void:
	var r := ECONOMY
	draw_style_box(UIKit.box(Color("05080fee"), 14, Color(Color("b58753"), 0.25)), r)
	var wallet := Rect2(r.get_center().x - 330, r.position.y + 14, 300, 72)
	draw_style_box(UIKit.box(Color("1f2030e8"), 12, Color(UIKit.NAME, 0.35)), wallet)
	var icon := Backend.texture("assets/ui/coins.png")
	if icon:
		PixelArt.rect(self, icon, Rect2(wallet.position.x + 14, wallet.position.y + 12, 48, 48))
	var d := UIKit.font("display")
	draw_string(UIKit.font("text"), Vector2(wallet.position.x + 76, wallet.position.y + 30), "YOUR COINS", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED)
	draw_string(d, Vector2(wallet.position.x + 76, wallet.position.y + 64), RouteRules.coin_label(run.get("gold", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.COIN)
