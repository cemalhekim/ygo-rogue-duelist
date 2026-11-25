class_name RewardSlotView
extends Control
## One reward slot (web reward-slots.js .reward-slot): a card back with "Spin" until it is spun; then a reel of the
## defeated deck's other cards rolls past a centre pointer and stops on the prize (already decided by the backend:
## the reel is cosmetic), which lands with its rarity pill (COMMON, RARE, ULTRA RARE) and its name. A deck reward shows
## the deck's art (portrait) and its name only for a starter or structure deck. Picked decks wear a cyan frame.

signal landed(slot: int)

const RATIO := 420.0 / 288.0
const TIER_COLORS := {"common": [Color("9fb4bf"), Color("1b2a33")], "rare": [UIKit.TIER.rare, Color("0a1a33")], "ultra": [Color("b8feff"), Color("231139")]}

var slot := 0
## A card id, or a deck index into the offer's source.
var prize = null
var image := ""
var title := ""
var tier := "common"
var portrait := false
## waiting, spinning, landed
var state := "waiting"
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
var chosen := false
var scl := Spring.new(1.0, 320.0, 18.0)
var _strip: Array = []
var _winner := 0
var _bias := 0.0
var _duration := 3.2
var _age := 0.0
var _last_tick := -1
var _land := 0.0
var _textures := {}
var _t := 0.0

func setup(i: int, at: Rect2, deck: bool) -> RewardSlotView:
	slot = i
	portrait = deck
	position = at.position
	size = at.size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self

## The card area inside the slot frame.
func card_rect() -> Rect2:
	# A card slot keeps a band under the card for the rarity pill (it never covers the card's title).
	var room := Rect2(10, 10, size.x - 20, size.y - (70.0 if portrait else 110.0))
	var w := minf(room.size.x, room.size.y / (1.0 if portrait else RATIO))
	var h := w * (1.0 if portrait else RATIO)
	return Rect2(room.position.x + (room.size.x - w) / 2.0, room.position.y + (room.size.y - h) / 2.0, w, h)

## Lands at once (a slot revealed before the window was reopened, or reduced motion).
func show_landed(p, img: String, name: String, t: String) -> void:
	prize = p
	image = img
	title = name
	tier = t
	state = "landed"
	_land = 0.0

## Rolls past `pool` images and stops on `img`. `pool`: other image paths of the source.
func spin(p, img: String, name: String, t: String, pool: Array, reduced: bool) -> void:
	prize = p
	image = img
	title = name
	tier = t
	_strip = []
	var others := pool.filter(func(x): return x != img)
	for n in 14:
		var next: String = others[randi() % others.size()] if not others.is_empty() else img
		if others.size() > 1 and n > 0 and next == _strip[n - 1]:
			next = others[randi() % others.size()]
		_strip.append(next)
	_winner = _strip.size()
	_strip.append(img)
	_strip.append(others[randi() % others.size()] if not others.is_empty() else img)
	_bias = randf_range(-1.0, 1.0)
	_duration = 0.18 if reduced else 3.2 + mini(slot, 6) * 0.08
	_age = 0.0
	_last_tick = -1
	state = "spinning"

func _tex(path: String) -> Texture2D:
	if not _textures.has(path):
		# A deck prize's duelist picture: the Duel Links figure, head and shoulders, else the sprite (DuelistArt).
		var who := DuelistArt.by_sprite(path) if portrait else {}
		_textures[path] = DuelistArt.picture(who, Vector2(1, 1), "head") if not who.is_empty() else Backend.texture(path)
	return _textures[path]

func _process(dt: float) -> void:
	_t += dt
	scl.target = 1.04 if focused else 1.0
	scl.step(dt)
	scale = Vector2.ONE * scl.value
	if state == "spinning":
		_age += dt
		var t := minf(1.0, _age / _duration)
		var index := roundi(_winner * (1.0 - pow(1.0 - t, 3.0)))
		if index != _last_tick:
			_last_tick = index
			Sfx.play("slot-tick", -14.0 - 4.0 * t)
		if t >= 1.0:
			state = "landed"
			_land = 1.0
			scl.kick(4.0)
			landed.emit(slot)
	_land = maxf(0.0, _land - dt * 1.5)
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var edge := Color("6d8fa3")
	if state == "landed" and tier == "ultra":
		edge = Color("b8feff")
	draw_style_box(UIKit.panel(Color("1a3040"), 12, edge), r)
	UIKit.draw_fade(self, Rect2(4, size.y * 0.5, size.x - 8, size.y * 0.5 - 4), Color("0b1728"))
	var cr := card_rect()
	match state:
		"waiting":
			var back := _tex("assets/card-back.jpg")
			if back:
				PixelDraw.card(self, back, cr)
			draw_rect(Rect2(cr.position.x, cr.get_center().y - 36, cr.size.x, 72), Color(0.02, 0.06, 0.09, 0.78))
			UIKit.draw_outlined(self, UIKit.font("display"), "SPIN", cr.get_center().x, cr.get_center().y + 18, cr.size.x - 20, 52, UIKit.COIN, 24)
		"spinning":
			_draw_reel(cr)
		"landed":
			var face := _tex(image)
			if face:
				PixelDraw.card(self, face, UIKit.contain(face, cr) if portrait else cr)
			# web .performance-mode .reward-slot.ultra-reward .reward-card::before/::after: no light sweep.
			if tier == "ultra" and not GameSettings.lite():
				_draw_sweep(cr)
			if _land > 0.0:
				draw_rect(cr, Color(1, 1, 1, 0.5 * _land))
			_draw_rarity(cr)
	var name := "Ready to spin" if state == "waiting" else ("Revealing…" if state == "spinning" else title)
	if name != "":
		var f := UIKit.font("name")
		var fs := UIKit.fit_line(f, name, size.x - 24, 28, 18)
		var w := minf(f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, size.x - 24)
		var ink := UIKit.TIER.ultra if state == "landed" and tier == "ultra" else UIKit.TEXT
		draw_string(f, Vector2((size.x - w) / 2.0, size.y - 24), name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, fs, ink)
	if chosen:
		var sb := PixelBox.new()
		sb.draw_center = false
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(5)
		sb.border_color = ShopItem.PICK
		draw_style_box(sb, r.grow(2))
	if focused:
		UIKit.draw_focus(self, r, 12, _t)

## The reel: cards in a row sliding left with a cubic ease-out, clipped to the card area; the pointer marks the centre.
func _draw_reel(cr: Rect2) -> void:
	var t := minf(1.0, _age / _duration)
	var w := cr.size.x * 0.66 if not portrait else cr.size.x * 0.66
	var h := w * (1.0 if portrait else RATIO)
	var step := w + 6.0
	var room := maxf(0.0, (cr.size.x - w) / 2.0 - 5.0)
	var distance := _winner * step - _bias * minf(room, w * 0.22)
	var shift := distance * (1.0 - pow(1.0 - t, 3.0))
	var offset := cr.position.x + (cr.size.x - w) / 2.0
	var y := cr.get_center().y - h / 2.0
	draw_rect(cr, Color("06101a"))
	for n in _strip.size():
		var x := offset + n * step - shift
		var dest := Rect2(x, y, w, h)
		var tex := _tex(_strip[n])
		if tex:
			UIKit.draw_clipped(self, tex, dest, cr, Color(1, 1, 1, 0.92))
	var c := cr.get_center()
	PixelDraw.polygon(self, PackedVector2Array([Vector2(c.x - 14, cr.position.y), Vector2(c.x + 14, cr.position.y), Vector2(c.x, cr.position.y + 22)]), UIKit.COIN)
	PixelDraw.polygon(self, PackedVector2Array([Vector2(c.x - 14, cr.end.y), Vector2(c.x + 14, cr.end.y), Vector2(c.x, cr.end.y - 22)]), UIKit.COIN)

func _draw_rarity(cr: Rect2) -> void:
	if portrait:
		return
	var text := "ULTRA RARE" if tier == "ultra" else ("RARE" if tier == "rare" else "COMMON")
	var d := UIKit.font("display")
	var tw := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var box := Rect2(cr.get_center().x - tw / 2.0 - 14, cr.end.y + 6, tw + 28, 34)
	var cols: Array = TIER_COLORS[tier]
	var sb := UIKit.panel(cols[0], 17, Color(1, 1, 1, 0.3))
	sb.shadow_size = 4
	draw_style_box(sb, box)
	draw_string(UIKit.font("text"), Vector2(box.position.x + 14, box.position.y + 27), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, cols[1])

func _draw_sweep(cr: Rect2) -> void:
	var p := fmod(_t * 0.5, 1.5) - 0.25
	var x := cr.position.x + cr.size.x * p
	var w := cr.size.x * 0.25
	var a := Color(1, 1, 1, 0)
	var b := Color(1.0, 0.95, 0.7, 0.4)
	var lo := maxf(cr.position.x, x - w)
	var hi := minf(cr.end.x, x + w)
	if hi > lo:
		draw_polygon(PackedVector2Array([Vector2(lo, cr.position.y), Vector2(clampf(x, lo, hi), cr.position.y), Vector2(clampf(x, lo, hi), cr.end.y), Vector2(lo, cr.end.y)]), PackedColorArray([a, b, b, a]))
		draw_polygon(PackedVector2Array([Vector2(clampf(x, lo, hi), cr.position.y), Vector2(hi, cr.position.y), Vector2(hi, cr.end.y), Vector2(clampf(x, lo, hi), cr.end.y)]), PackedColorArray([b, a, a, b]))
