class_name ShopCounter
extends Control
## The shop's counter (web .shop-counter in the landscape shop): the shopkeeper behind it, the balance top right, BUY
## (RB) bottom left with the price of what is picked, Edit deck (Select) in the middle and the Next duel arrow (Start)
## bottom right. Each button wears its pad glyph; a button that cannot act is greyed and shows none. The shopkeeper can
## be focused (web: he is a button); his lines show in a speech bubble above his head for 4 seconds. The buttons sit
## beside and under him, never over him, so his focus frame stays whole. Gold is the focus frame's alone: the buttons
## use teal, blue and red faces.

var area := Rect2()
var keeper_rect := Rect2()
var buy_rect := Rect2()
var edit_rect := Rect2()
var next_rect := Rect2()

var gold_text := "0"
var lp_text := ""
var buy_price := 0
var buy_on := false
var edit_on := true
var next_on := true
var keeper_focused := false
## The pad glyphs show only while the shop has the pad (no window, theatre or moment covers it).
var glyphs := true
var currency: Texture2D
var bubble := ""
var _bubble_age := 99.0
var _keeper: Texture2D
var _punch := {"buy": Spring.new(1.0, 320.0, 16.0), "edit": Spring.new(1.0, 320.0, 16.0), "next": Spring.new(1.0, 320.0, 16.0), "keeper": Spring.new(1.0, 260.0, 12.0)}
var _t := 0.0

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keeper = Backend.texture("assets/shopkeeper.png")

## Places the counter in `a` (the right column, or a relic-only shop's full width): the keeper centred, BUY to his
## left, Next duel to his right, Edit deck under him.
func layout(a: Rect2) -> void:
	area = a
	keeper_rect = Rect2(a.get_center().x - 135, a.position.y + 50, 270, 280)
	edit_rect = Rect2(keeper_rect.get_center().x - 95, keeper_rect.end.y + 16, 190, 64)
	buy_rect = Rect2(keeper_rect.position.x - 162, a.position.y + 288, 150, 118)
	next_rect = Rect2(keeper_rect.end.x + 24, a.position.y + 276, 140, 136)

func punch(which: String) -> void:
	_punch[which].kick(-3.0 if which != "keeper" else -5.0)

## shopkeeper-talk.js say(): one line at a time, replacing the last, shown for 4 s.
func say(line: String) -> void:
	bubble = line
	_bubble_age = 0.0

func _process(dt: float) -> void:
	_t += dt
	_bubble_age += dt
	for s in _punch.values():
		s.step(dt)
	queue_redraw()

func _draw() -> void:
	draw_style_box(UIKit.box(Color("10232c99"), 18, Color(1, 1, 1, 0.08)), area)
	if _keeper:
		var k: float = _punch.keeper.value
		var dest := UIKit.contain(_keeper, keeper_rect, 1.0)
		var c := Vector2(dest.get_center().x, dest.end.y)
		dest = Rect2(c - Vector2(dest.size.x * k / 2.0, dest.size.y * (2.0 - k)), Vector2(dest.size.x * k, dest.size.y * (2.0 - k)))
		PixelArt.rect(self, _keeper, dest)
	_draw_balance()
	_draw_button(buy_rect, "buy", buy_on, "rb")
	if edit_on:
		_draw_button(edit_rect, "edit", true, "select")
	_draw_next()
	# Drawn last: nothing covers the keeper's focus frame.
	if keeper_focused:
		UIKit.draw_focus(self, keeper_rect, 18, _t)
	if bubble != "" and _bubble_age < 4.2:
		_draw_bubble()

## Top right: the coins (∞ beyond the cap) and, under them, the LP (web header LP beside the shop).
## The coin wallet chip (top right of the counter).
func balance_rect() -> Rect2:
	var w := UIKit.font("display").get_string_size(gold_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
	return Rect2(area.end.x - w - 92, area.position.y + 14, w + 80, 70)

func _draw_balance() -> void:
	var d := UIKit.font("display")
	var box := balance_rect()
	draw_style_box(UIKit.box(Color("10232cdd"), 10, Color(0, 0, 0, 0)), box)
	var coin := Backend.texture("assets/ui/coins.png")
	if coin:
		PixelArt.rect(self, coin, Rect2(box.position.x + 10, box.position.y + 12, 46, 46))
	draw_string(d, Vector2(box.position.x + 64, box.position.y + 56), gold_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 60, UIKit.COIN)

func _draw_button(r: Rect2, which: String, on: bool, glyph: String) -> void:
	var k: float = _punch[which].value
	var box := Rect2(r.get_center() - r.size * k / 2.0, r.size * k)
	# Edit deck is a plain secondary key (teal/blue would read as "selected"); BUY is an action key (UIKit.ACT): Next duel
	# is the screen's one primary.
	var face := UIKit.PANEL_HI if which == "edit" else UIKit.ACT
	if not on:
		face = UIKit.DISABLED
	draw_style_box(UIKit.box(face, 12, UIKit.EDGE.lightened(0.25) if on and which == "edit" else (UIKit.ACT_EDGE if on else Color(1, 1, 1, 0.1))), box)
	var d := UIKit.font("display")
	var ink := UIKit.TEXT if on else UIKit.MUTED
	if which == "edit":
		var fs := UIKit.fit_line(d, "Edit deck", box.size.x - 20, 34, 18)
		var tw := d.get_string_size("Edit deck", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(d, Vector2(box.get_center().x - tw / 2.0, box.get_center().y + fs * 0.36), "Edit deck", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	else:
		var tw := d.get_string_size("BUY", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string(d, Vector2(box.get_center().x - tw / 2.0, box.position.y + 50), "BUY", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, ink)
		var price := str(buy_price)
		var pw := d.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 36.0
		var x := box.get_center().x - pw / 2.0
		if currency:
			PixelArt.rect(self, currency, Rect2(x, box.position.y + 64, 30, 30), Color(1, 1, 1, 1.0 if on else 0.5))
		draw_string(d, Vector2(x + 36, box.position.y + 92), price, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, ink)
	if on and glyphs:
		# Edit deck sits under the keeper: its glyph goes on its left side, clear of the keeper's focus frame.
		var at := Vector2(r.position.x - 30, r.get_center().y - 26) if which == "edit" else r.position - Vector2(16, 20)
		UIKit.draw_binding(self, glyph, {"rb": "hk:shop.buy", "select": "hk:shop.deck"}[glyph], Rect2(at, Vector2(52, 52)))

## web .shop-next: an arrow with crossed swords ("Next Duel!"), Start; red here (gold is the focus frame's).
func _draw_next() -> void:
	var k: float = _punch.next.value
	var c := next_rect.get_center()
	var s := next_rect.size * k
	var p := PackedVector2Array([c + Vector2(-s.x / 2.0, -s.y / 2.0), c + Vector2(s.x / 2.0, 0), c + Vector2(-s.x / 2.0, s.y / 2.0)])
	var shadow := PackedVector2Array()
	for v in p:
		shadow.append(v + Vector2(0, 5))
	PixelDraw.polygon(self, shadow, Color(0, 0, 0, 0.5))
	PixelDraw.polygon(self, p, Color("b8463a") if next_on else UIKit.DISABLED)
	var ink := Color("fff2cf") if next_on else UIKit.MUTED
	var sc := c + Vector2(-s.x * 0.12, 0)
	var r := s.x * 0.2
	PixelDraw.line(self, sc + Vector2(-r, -r), sc + Vector2(r, r), ink, 2)
	PixelDraw.line(self, sc + Vector2(r, -r), sc + Vector2(-r, r), ink, 2)
	PixelDraw.line(self, sc + Vector2(-r * 0.55, r * 0.25), sc + Vector2(-r * 0.15, r * 0.65), ink, 2)
	PixelDraw.line(self, sc + Vector2(r * 0.55, r * 0.25), sc + Vector2(r * 0.15, r * 0.65), ink, 2)
	if next_on and glyphs:
		UIKit.draw_binding(self, "start", "hk:shop.next", Rect2(next_rect.position.x - 18, next_rect.position.y - 18, 52, 52))

## shopkeeper-talk.js: a pixel speech bubble above his head (cream on dark brown, a tail pointing down).
func _draw_bubble() -> void:
	var a := clampf(minf(_bubble_age / 0.18, (4.2 - _bubble_age) / 0.2), 0.0, 1.0)
	var f := UIKit.font("text")
	var fs := TextFit.fit_block(f, bubble, Vector2(380, 70), 24, 18)
	var w := minf(f.get_string_size(bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 380.0) + 32.0
	var h := f.get_multiline_string_size(bubble, HORIZONTAL_ALIGNMENT_CENTER, w - 32, fs, -1, UIKit.WRAP).y + 22.0
	# Clear of the coin pill (top right of the counter) and under the header's LP line (y 96).
	var d := UIKit.font("display")
	var pill_left := area.end.x - d.get_string_size(gold_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x - 92.0
	var x := clampf(keeper_rect.get_center().x - w / 2.0 + 30, area.position.x + 8, minf(area.end.x, pill_left - 14.0) - w)
	var box := Rect2(x, maxf(98.0, keeper_rect.position.y - h - 8) + (1.0 - a) * 8, w, h)
	# Above his head it would run into the VICTORIES strip (the relic-only shop's wide counter): beside his head instead.
	var beside := box.position.y < 96.0 and box.position.x < 1210.0
	if beside:
		box.position = Vector2(keeper_rect.end.x + 18, keeper_rect.position.y + 6 + (1.0 - a) * 8)
	draw_rect(box.grow(3), Color(Color("2b1a0e"), a))
	draw_rect(box, Color(Color("fff6dc"), a))
	var ink := Color(Color("2b1a0e"), a)
	if beside:
		var ty := box.position.y + 24
		PixelDraw.polygon(self, PackedVector2Array([Vector2(box.position.x, ty - 10), Vector2(box.position.x, ty + 10), Vector2(box.position.x - 14, ty)]), ink)
	else:
		var tail := clampf(keeper_rect.get_center().x, box.position.x + 14, box.end.x - 14)
		PixelDraw.polygon(self, PackedVector2Array([Vector2(tail - 10, box.end.y), Vector2(tail + 10, box.end.y), Vector2(tail, box.end.y + 14)]), ink)
	UIKit.draw_block(self, f, box.grow(-12), bubble, fs, Color(Color("2b1a0e"), a), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
