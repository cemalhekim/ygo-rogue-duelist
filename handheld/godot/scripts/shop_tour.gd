class_name ShopTour
extends Modal
## The shop tour (web shop-tour.js, the "?" button; shown by itself on the first shop of this device): one part of the
## shop per step — the rest dims around it, the part glows and a pointing hand points at it, a bubble names it and says
## what it does (controller wording; desk mode names the mouse). Steps whose part is missing are skipped. A next step, B
## closes. Desk mode: a click anywhere is A (the whole stage is the target), Escape closes.

const STEPS := [
	["stock", "Welcome to the shop", "These cards are for sale. Press A on a card to tick it. Press X to read it."],
	["buy", "Buy", "BUY buys everything you ticked at once. The price is shown under it."],
	["packs", "Booster packs and decks", "Booster packs open into random cards for your collection. Decks add all of their cards."],
	["relics", "Relics", "Relics help you for the rest of the run. Press A on one to tick it. Press X to read it."],
	["ledger", "Your relics", "This button lists the relics you own. You can sell them there."],
	["reroll", "Reroll", "REROLL replaces everything on sale with new stock, for the coins shown on it."],
	["edit", "Edit deck", "Change your deck between duels. Card stats there include your relics, and before a boss duel also the boss's known curses."],
	["strip", "Your run", "This track shows your duels: bosses are diamonds and the next duel is ringed in teal. Press A on it to see the next boss and its curses."],
	["next", "Next duel", "When you are done, choose your next opponent here."],
]
const GLOW := UIKit.LIT

var shop: ShopScreen
## [[rect, title, text]]
var steps: Array = []
var index := 0
var _t2 := 0.0
var _move := Spring.new(0.0, 160.0, 18.0)

## Whether this device has seen the tour (web localStorage "ygo-shop-tour-v1"; here a file beside the saves).
static func seen() -> bool:
	return FileAccess.file_exists(Backend._saves_dir().path_join("shop-tour-seen"))

static func remember() -> void:
	var f := FileAccess.open(Backend._saves_dir().path_join("shop-tour-seen"), FileAccess.WRITE)
	if f:
		f.store_string("1")

func _init(host: ShopScreen) -> void:
	super(Vector2(10, 10), "")
	card.visible = false
	shop = host
	var r := ShopRules.run()
	var top: float = ShopLayout.SHELF_Y[0] - 50.0
	var stock_rect := Rect2(ShopLayout.STOCK_X - 8, top, ShopLayout.STOCK_W + 16, ShopLayout.SHELF_Y[2] + ShopLayout.SHELF_H + 8.0 - top)
	var row := ShopLayout.relic_row(ShopRules.relic_only(r))
	var parts := {
		"stock": stock_rect if not ShopRules.relic_only(r) else Rect2(),
		"buy": shop.counter.buy_rect,
		"packs": Rect2(ShopLayout.STOCK_X - 8, ShopLayout.SHELF_Y[2] - 50, ShopLayout.STOCK_W + 16, ShopLayout.SHELF_H + 58) if not ShopRules.relic_only(r) else Rect2(),
		"relics": Rect2(row.position - Vector2(8, 50), row.size + Vector2(16, 58)) if ShopRules.level(r) != -1 else Rect2(),
		"ledger": Rect2(shop.buttons.relics.position, shop.buttons.relics.size),
		"reroll": Rect2(shop.buttons.reroll.position, shop.buttons.reroll.size),
		"edit": shop.counter.edit_rect if shop.counter.edit_on else Rect2(),
		"strip": Rect2(shop.strip.position, shop.strip.size),
		"next": shop.counter.next_rect,
	}
	for s in STEPS:
		var rect: Rect2 = parts[s[0]]
		if rect.size.x > 0:
			steps.append([rect.grow(8), s[1], s[2]])
	remember()
	_update_legend()

func _update_legend() -> void:
	set_legend([["a", "Next" if index < steps.size() - 1 else "Done"], ["b", "Close"]])

func _process(dt: float) -> void:
	super(dt)
	_t2 += dt
	_move.step(dt)

func _draw() -> void:
	if steps.is_empty():
		return
	var k := clampf(_shown.value, 0.0, 1.0)
	var r: Rect2 = steps[index][0]
	var dim := Color(0.01, 0.03, 0.05, 0.74 * k)
	draw_rect(Rect2(0, 0, 1920, r.position.y), dim)
	draw_rect(Rect2(0, r.end.y, 1920, 1080 - r.end.y), dim)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
	draw_rect(Rect2(r.end.x, r.position.y, 1920 - r.end.x, r.size.y), dim)
	var glow := 0.6 + 0.3 * sin(_t2 * 4.0)
	var sb := PixelBox.new()
	sb.draw_center = false
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(4)
	sb.border_color = Color(GLOW, glow * k)
	draw_style_box(sb, r)
	# The bubble sits below the part, else above, else beside it, else (a part as big as the stock) inside it near its
	# foot; it is always wholly on the stage. The hand points from the bubble at the part (not when inside).
	var bw := 600.0
	# As tall as its text needs (title line + wrapped text), so it stays clear of the counter's buttons.
	var tf := UIKit.font("text")
	var bh := 76.0 + tf.get_multiline_string_size(text_for(str(steps[index][2])), HORIZONTAL_ALIGNMENT_LEFT, bw - 48.0, 22, -1, UIKit.WRAP).y
	var side := "below"
	var bubble := Rect2()
	if r.end.y + 70.0 + bh < 1000.0:
		bubble = Rect2(clampf(r.get_center().x - bw / 2.0, 24.0, 1896.0 - bw), r.end.y + 70.0, bw, bh)
	elif r.position.y - 70.0 - bh > 24.0:
		side = "above"
		bubble = Rect2(clampf(r.get_center().x - bw / 2.0, 24.0, 1896.0 - bw), r.position.y - 70.0 - bh, bw, bh)
	elif r.end.x + 70.0 + bw < 1896.0:
		# Beside a tall part the bubble rides at the part's top, under the header (the stock: over the counter, clear of
		# the relic row).
		side = "right"
		bubble = Rect2(r.end.x + 70.0, clampf(r.position.y, 100.0, 980.0 - bh), bw, bh)
	elif r.position.x - 70.0 - bw > 24.0:
		side = "left"
		bubble = Rect2(r.position.x - 70.0 - bw, clampf(r.position.y, 100.0, 980.0 - bh), bw, bh)
	else:
		side = "inside"
		bubble = Rect2(clampf(r.get_center().x - bw / 2.0, 24.0, 1896.0 - bw), clampf(r.end.y - bh - 40.0, 24.0, 980.0 - bh), bw, bh)
	# Never over the header (run strip, LP, coin wallet): a bubble that would touch one moves below it.
	for h in shop.header_rects():
		if bubble.intersects((h as Rect2).grow(10)):
			bubble.position.y = (h as Rect2).end.y + 12.0
	bubble.position.y += (1.0 - _move.value) * 20.0
	draw_style_box(UIKit.box(Color(Color("fff6dc"), k), 16, Color(Color("2b1a0e"), k)), bubble)
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	draw_string(d, bubble.position + Vector2(24, 46), str(steps[index][1]), HORIZONTAL_ALIGNMENT_LEFT, bw - 140, 40, Color(Color("2b1a0e"), k))
	var count := "%d / %d" % [index + 1, steps.size()]
	var cw := f.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(f, Vector2(bubble.end.x - cw - 20, bubble.position.y + 40), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(Color("6b5130"), k))
	UIKit.draw_block(self, f, Rect2(bubble.position.x + 24, bubble.position.y + 60, bw - 48, bh - 68), text_for(str(steps[index][2])), 26, Color(Color("2b1a0e"), k), HORIZONTAL_ALIGNMENT_LEFT, true, 18)
	var dirs := {"below": Vector2(0, -1), "above": Vector2(0, 1), "right": Vector2(-1, 0), "left": Vector2(1, 0)}
	var side_y := clampf(bubble.get_center().y, r.position.y + 20.0, r.end.y - 20.0)
	var tips := {"below": Vector2(r.get_center().x, r.end.y + 6.0), "above": Vector2(r.get_center().x, r.position.y - 6.0), "right": Vector2(r.end.x + 6.0, side_y), "left": Vector2(r.position.x - 6.0, side_y)}
	if side != "inside":
		_draw_hand(tips[side], dirs[side], k)

## A pointing hand (shop-tour.js HAND: a cream glove with a dark outline), its finger on `tip`, pointing along `dir`,
## bobbing toward the part.
func _draw_hand(tip: Vector2, dir: Vector2, k: float) -> void:
	var bob := (0.5 + 0.5 * sin(_t2 * 5.0)) * 10.0
	var p := tip - dir * (6.0 + bob)
	var ang := dir.angle() + PI / 2.0
	draw_set_transform(p, ang, Vector2.ONE)
	var ink := Color(Color("1d1405"), k)
	var skin := Color(Color("fff6c9"), k)
	# Finger up to the tip (0,0), palm below it.
	var finger := Rect2(-7, 0, 14, 30)
	var palm := Rect2(-18, 26, 40, 34)
	draw_style_box(UIKit.box(skin, 7, ink), finger)
	draw_style_box(UIKit.box(skin, 10, ink), palm)
	for i in 3:
		PixelDraw.line(self, Vector2(-6 + i * 10, 34), Vector2(-6 + i * 10, 46), ink, 1)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_card(_time: float) -> void:
	pass

func pad_button(name: String) -> void:
	if is_closing():
		return
	if name == "a":
		Sfx.play("press")
		if index < steps.size() - 1:
			index += 1
			_move.value = 0.0
			_move.target = 1.0
			_update_legend()
		else:
			close()
		return
	super(name)

## Desk mode wording of the steps that name a pad button.
const DESK := {
	"Press A on a card to tick it. Press X to read it.": "Click a card to tick it. Right click it to read it.",
	"Press A on one to tick it. Press X to read it.": "Click one to tick it. Right click it to read it.",
	"Press A on it to see the next boss and its curses.": "Click it to see the next boss and its curses.",
}

## A step's text in the input mode in use.
static func text_for(text: String) -> String:
	if Pad.desk():
		for k in DESK:
			text = text.replace(k, DESK[k])
	return text

func pointer_targets() -> Array:
	return [] if is_closing() else [{"id": "next", "rect": Rect2(0, 0, 1920, 1080)}]
