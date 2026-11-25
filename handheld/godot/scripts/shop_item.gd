class_name ShopItem
extends Control
## One product on the shop's shelves (web renderShop product(): .shop-product): the art (a card, a pack, a deck box or a
## relic's art), the price badge top left ("SOLD", "LOCKED" or the price with its coin, or LP under Blood Toll), the
## copies you own bottom left (a single), the purchase tick bottom right, the relic lock (a relic; Y) and a relic's name
## under it. A sold item is grey, one you cannot pay is dimmed with its price in red, an Ultra Rare single shines and a
## favourite pack wears its star. Picked items carry a cyan frame and tick (gold is the focus frame's alone).

const PICK := Color("5fe0ff")
const BAD := Color("ff7a7a")

var index := 0
var item: Dictionary = {}
var picked := false
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
## {sold, locked (Cursed Restock), afford, owned, limit, relic_lock, lp, ultra, favourite}
var flags: Dictionary = {}
var scl := Spring.new(1.0, 320.0, 18.0)
## Dealing in on entry and after a reroll.
var appear := Spring.new(0.0, 210.0, 18.0)
## A bought item stamps once (web juice.buy).
var stamp := 0.0
var _tex: Texture2D
var _coin: Texture2D
var _t := 0.0

func setup(i: int, x: Dictionary, at: Rect2) -> ShopItem:
	index = i
	item = x
	position = at.position
	size = at.size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex = Backend.texture(ShopRules.item_art(x))
	return self

func refresh(r: Dictionary, owned: Dictionary, is_picked: bool) -> void:
	item = ShopRules.shop(r)[index]
	picked = is_picked
	var sold := bool(item.get("sold", false))
	var lock := ShopRules.restock_locked(r, item)
	flags = {
		"sold": sold, "locked": lock, "afford": sold or lock or ShopRules.can_pay(r, int(item.get("price", 0))),
		"owned": int(owned.get(int(item.id), 0)) if str(item.kind) == "single" else 0, "limit": ShopRules.copy_limit(r),
		"relic_lock": ShopRules.relic_locked(r, item), "lp": ShopRules.lp_pay(r), "ultra": ShopRules.ultra(item),
		"favourite": str(item.kind) == "pack" and PackFacts.favourite(str(item.id)),
		"selectable": ShopRules.selectable(r, item),
	}
	_coin = Backend.texture(ShopRules.currency_icon(r))

## The art's box: a relic keeps room for its name below.
func art_rect() -> Rect2:
	var name_h := 34.0 if str(item.get("kind", "")) == "artifact" else 0.0
	return Rect2(Vector2(6, 6), size - Vector2(12, 12 + name_h))

func _process(dt: float) -> void:
	_t += dt
	scl.target = 1.05 if focused else 1.0
	scl.step(dt)
	appear.step(dt)
	stamp = maxf(0.0, stamp - dt)
	var a := clampf(appear.value, 0.0, 1.0)
	scale = Vector2.ONE * scl.value * lerpf(0.8, 1.0, a)
	modulate.a = a
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sold: bool = flags.get("sold", false) or flags.get("locked", false)
	var edge := Color("59616a") if sold else (PICK if picked else Color(1, 1, 1, 0.16))
	draw_style_box(UIKit.panel(Color("0b1c26"), 10, edge), r)
	if picked:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(3)
		sb.border_color = PICK
		draw_style_box(sb, r.grow(1))
	var art := art_rect()
	if picked:
		art.position.y -= 3.0
	if _tex:
		var dest := UIKit.contain(_tex, art)
		# A sold item fades to grey (web grayscale + opacity .35); one you cannot pay dims (opacity .42).
		var tint := Color(0.55, 0.58, 0.6, 0.35) if sold else (Color(1, 1, 1, 0.42) if not flags.get("afford", true) else Color.WHITE)
		draw_texture_rect(_tex, dest, false, tint)
		if flags.get("ultra", false):
			_draw_shine(dest)
	if str(item.get("kind", "")) == "artifact":
		var f := UIKit.font("text")
		var label := DuelLook.relic_name(str(item.id))
		var fs := UIKit.fit_line(f, label, size.x - 12, 22, 18)
		var w := minf(f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, size.x - 12)
		draw_string(f, Vector2((size.x - w) / 2.0, size.y - 12), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, fs, UIKit.MUTED if sold else UIKit.TEXT)
	_draw_price()
	if int(flags.get("owned", 0)) > 0:
		_draw_owned()
	if flags.get("favourite", false):
		_draw_star()
	if str(item.get("kind", "")) == "artifact" and not item.get("sold", false):
		_draw_lock()
	if flags.get("selectable", false):
		_draw_tick()
	if stamp > 0.0:
		var k := stamp / 0.6
		var t := "SOLD"
		var f2 := UIKit.font("display")
		var fs2 := int(lerpf(44.0, 64.0, k))
		var w2 := f2.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		var at := art.get_center() + Vector2(-w2 / 2.0, fs2 * 0.3)
		draw_set_transform(art.get_center(), -0.25, Vector2.ONE)
		draw_string_outline(f2, at - art.get_center(), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 6, Color(0, 0, 0, k))
		draw_string(f2, at - art.get_center(), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1.0, 0.3, 0.3, k))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if focused:
		UIKit.draw_focus(self, r, 10, _t)

## Top left: SOLD, LOCKED or the price (red when you cannot pay it).
func _draw_price() -> void:
	var f := UIKit.font("display")
	var fs := 28
	var sold: bool = item.get("sold", false)
	var text := "SOLD" if sold else ("LOCKED" if flags.get("locked", false) else str(ShopRules.pay_cost(ShopRules.run(), int(item.get("price", 0)))))
	var icon: bool = not sold and not flags.get("locked", false)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (30.0 if icon else 0.0) + 14.0
	var box := Rect2(8, 8, w, 36)
	var sb := UIKit.panel(Color("18222e") if sold else Color("071822dd"), 6, Color(0, 0, 0, 0))
	sb.shadow_size = 0
	draw_style_box(sb, box)
	var ink := Color("cccccc") if sold or flags.get("locked", false) else (BAD if not flags.get("afford", true) else Color("ffdc75"))
	draw_string(f, Vector2(box.position.x + 7, box.position.y + 29), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	if icon and _coin:
		draw_texture_rect(_coin, Rect2(box.end.x - 32, box.position.y + 5, 26, 26), false)

## Bottom left: the copies already owned ("×2"; gold-toned at the copy limit in the web, here white on cyan).
func _draw_owned() -> void:
	var f := UIKit.font("text")
	var n := int(flags.owned)
	var text := str(n)
	var full: bool = int(flags.get("limit", 3)) > 0 and n >= int(flags.get("limit", 3))
	var ink := Color("8ff3ff") if full else Color("b9cdd6")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 34.0
	var art := art_rect()
	var box := Rect2(art.position.x + 2, art.end.y - 32, w, 28)
	var sb := UIKit.panel(Color("071822cc"), 5, Color(0, 0, 0, 0))
	sb.shadow_size = 0
	draw_style_box(sb, box)
	# web shop-badges.js: a stack of two cards, then the count.
	var p := box.position + Vector2(6, 5)
	draw_rect(Rect2(p + Vector2(5, 0), Vector2(11, 14)), ink, false, 2.0)
	draw_polyline(PackedVector2Array([p + Vector2(2, 4), p + Vector2(2, 18), p + Vector2(13, 18)]), ink, 2.0)
	draw_string(f, Vector2(box.position.x + 26, box.position.y + 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)

## Bottom right: the purchase tick (filled cyan when picked).
func _draw_tick() -> void:
	var art := art_rect()
	var box := Rect2(art.end.x - 38, art.end.y - 38, 36, 36)
	var sb := UIKit.panel(PICK if picked else Color("122b3be8"), 6, Color("d8f7ff") if picked else Color(1, 1, 1, 0.5))
	sb.shadow_size = 0
	draw_style_box(sb, box)
	if picked:
		var c := box.get_center()
		draw_polyline(PackedVector2Array([c + Vector2(-10, 0), c + Vector2(-3, 8), c + Vector2(11, -8)]), Color("061418"), 4.0, true)

## Top right of a relic: the lock (closed and lit when locked).
func _draw_lock() -> void:
	var art := art_rect()
	var box := Rect2(art.end.x - 36, art.position.y + 2, 34, 34)
	var on: bool = flags.get("relic_lock", false)
	var sb := UIKit.panel(Color("9fe8ff") if on else Color("061418cc"), 7, Color("e2fbff") if on else Color(1, 1, 1, 0.3))
	sb.shadow_size = 0
	draw_style_box(sb, box)
	var ink := Color("0b3140") if on else Color("c9d6da")
	var c := box.get_center()
	draw_rect(Rect2(c.x - 9, c.y - 1, 18, 13), ink)
	if on:
		draw_arc(Vector2(c.x, c.y - 3), 6.0, PI, TAU, 10, ink, 3.0, true)
		draw_line(Vector2(c.x - 6, c.y - 3), Vector2(c.x - 6, c.y), ink, 3.0)
		draw_line(Vector2(c.x + 6, c.y - 3), Vector2(c.x + 6, c.y), ink, 3.0)
	else:
		draw_arc(Vector2(c.x, c.y - 5), 6.0, PI, TAU * 0.93, 10, ink, 3.0, true)
		draw_line(Vector2(c.x - 6, c.y - 5), Vector2(c.x - 6, c.y), ink, 3.0)

func _draw_star() -> void:
	var art := art_rect()
	var c := Vector2(art.end.x - 20, art.position.y + 20)
	var pts := PackedVector2Array()
	for k in 10:
		var rad := 15.0 if k % 2 == 0 else 6.5
		pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * rad)
	draw_colored_polygon(pts, Color("ffd84a"))
	pts.append(pts[0])
	draw_polyline(pts, Color("3a2a05"), 2.0, true)

## web .shop-ultra: a light sweep over the art.
func _draw_shine(dest: Rect2) -> void:
	var p := fmod(_t * 0.45, 1.6) - 0.3
	var x := dest.position.x + dest.size.x * p
	var w := dest.size.x * 0.22
	var a := Color(1, 1, 1, 0.0)
	var b := Color(0.75, 0.97, 1.0, 0.32)
	var lo := maxf(dest.position.x, x - w)
	var hi := minf(dest.end.x, x + w)
	if hi <= lo:
		return
	draw_polygon(PackedVector2Array([Vector2(lo, dest.position.y), Vector2(x, dest.position.y), Vector2(x, dest.end.y), Vector2(lo, dest.end.y)]), PackedColorArray([a, b, b, a]))
	draw_polygon(PackedVector2Array([Vector2(x, dest.position.y), Vector2(hi, dest.position.y), Vector2(hi, dest.end.y), Vector2(x, dest.end.y)]), PackedColorArray([b, a, a, b]))
