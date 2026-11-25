class_name PackPull
extends Control
## One card of an opened pack (web .pack-pull and .pack-summary-card): dealt face down, turned over with a flip, then
## the picture, the name and the rarity treatment: Rare gold, Super Rare lilac, Ultra Rare cyan with a looping foil and
## sparkles. A "NEW" badge marks a card the player did not own before (Open all summary). Grows on focus.

const RATIO := 420.0 / 288.0
const BORDER := {"": Color("6d719a"), "rare": UIKit.TIER.rare, "super": Color("d6c4f4"), "ultra": Color("a5f5ff")}
const FILL := {
	"": [Color("101725"), Color("101725")], "rare": [Color("59422c"), Color("131326")],
	"super": [Color("443755"), Color("171528")], "ultra": [Color("362462"), Color("143747")],
}
const GLOW := {"rare": UIKit.TIER.rare, "super": Color("b89bdf"), "ultra": Color("af65ff")}
const BADGE := {"rare": [UIKit.TIER.rare, Color("0a1a33")], "super": [Color("c9aff1"), Color("291c37")], "ultra": [Color("b8feff"), Color("231139")]}

const NAME_START := 20
const NAME_MIN := 18

var id := 0
var tier := ""
var fresh := false
var title := ""
## Drawn under the picture instead of the name (the pack details window's pull chance, "12%").
var caption := ""
var turned := false
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
var name_h := 52.0
## 0 face down, 1 face up; the card squashes to its edge and opens again on the other side.
var flip := Spring.new(0.0, 190.0, 19.0)
## Dealing in: scale and fade from nothing.
var appear := Spring.new(0.0, 210.0, 18.0)
var scl := Spring.new(1.0, 320.0, 18.0)
var _face: Texture2D
var _back: Texture2D
var _t := 0.0
var _turned_t := -1.0

func setup(card_id: int, card_tier: String, at: Vector2, card_w: float, name_height: float) -> PackPull:
	id = card_id
	tier = card_tier
	title = str(Game.card(id).get("name", ""))
	name_h = name_height
	position = at
	size = Vector2(card_w + 12.0, card_w * RATIO + 12.0 + name_h)
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Drawn as it deals in from its very first frame (before the first _process).
	modulate.a = 0.0
	scale = Vector2.ONE * 0.7
	_face = Game.card_texture(id)
	_back = Backend.texture("assets/card-back.jpg")
	if _face == null:
		_face = _back
	return self

## The name box height (two or three lines) in which every one of `titles` fits a `card_w` wide tile at 18 px or more.
static func name_height(titles: Array, card_w: float) -> float:
	var f := UIKit.font("text")
	for lines_h in [62.0, 90.0]:
		var box := Vector2(card_w, lines_h - 4.0)
		var ok := true
		for t in titles:
			var fs := UIKit.fit_block(f, str(t), box, NAME_START, NAME_MIN)
			if f.get_multiline_string_size(str(t), HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, UIKit.WRAP).y > box.y:
				ok = false
				break
		if ok:
			return lines_h
	return 118.0

## The web's pack grid (.pack-pulls, `cols` columns) centred in `area`: the largest cards whose names all fit at 18 px.
## {w: card width, name_h: name box height, rects: one tile rect per card}.
static func grid(ids: Array, area: Rect2, cols: int, gap: float) -> Dictionary:
	var rows := ceili(ids.size() / float(cols))
	var titles: Array = []
	for id in ids:
		titles.append(Game.card(int(id)).get("name", ""))
	var name_h := 62.0
	var w := 0.0
	for attempt in 3:
		w = minf((area.size.y - (rows - 1) * gap) / rows - name_h - 12.0, 240.0 * RATIO) / RATIO
		w = minf(w, (area.size.x - (cols - 1) * gap) / cols - 12.0)
		var need := name_height(titles, w)
		if need <= name_h:
			break
		name_h = need
	var tile := Vector2(w + 12.0, w * RATIO + 12.0 + name_h)
	var block := Vector2(cols * tile.x + (cols - 1) * gap, rows * tile.y + (rows - 1) * gap)
	var origin := area.position + (area.size - block) / 2.0
	var rects: Array = []
	for i in ids.size():
		rects.append(Rect2(origin + Vector2((i % cols) * (tile.x + gap), (i / cols) * (tile.y + gap)), tile))
	return {"w": w, "name_h": name_h, "rects": rects}

## Turns the card face up; `instant` skips the flip (Open all and Reveal all show the cards as they are).
func turn(instant: bool = false) -> void:
	turned = true
	flip.target = 1.0
	if instant:
		flip.value = 1.0
		appear.value = 1.0
		appear.target = 1.0
		modulate.a = 1.0
		scale = Vector2.ONE
	_turned_t = _t

func _process(dt: float) -> void:
	_t += dt
	flip.step(dt)
	appear.step(dt)
	scl.target = 1.06 if focused else 1.0
	scl.step(dt)
	var a := clampf(appear.value, 0.0, 1.0)
	scale = Vector2.ONE * scl.value * lerpf(0.7, 1.0, a)
	modulate.a = a
	z_index = 3 if focused else 0
	queue_redraw()

func image_rect() -> Rect2:
	var w := size.x - 12.0
	return Rect2(6, 6, w, w * RATIO)

func _draw() -> void:
	var f := clampf(flip.value, 0.0, 1.0)
	var face_up := f >= 0.5
	# The flip squashes the whole tile across its centre (web pack-flip).
	var sx := maxf(0.02, absf(cos(f * PI)))
	draw_set_transform(Vector2(size.x * (1.0 - sx) / 2.0, 0), 0.0, Vector2(sx, 1.0))
	var r := Rect2(Vector2.ZERO, size)
	var t := tier if face_up else ""
	if face_up and GLOW.has(t):
		for i in 4:
			var g := 4.0 + i * 5.0
			draw_style_box(_soft(Color(GLOW[t], 0.16 - i * 0.035), 6 + g), r.grow(g))
	_draw_fill(r, FILL[t][0], FILL[t][1])
	var bw := 3 if t == "ultra" else (2 if t != "" else 1)
	var border: Color = BORDER[t]
	if t == "ultra":
		border = border.lerp(Color("d7adff"), 0.5 + 0.5 * sin(_t * 2.1))
	var sb := PixelBox.new()
	sb.draw_center = false
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(6)
	sb.border_color = border
	draw_style_box(sb, r)
	var img := image_rect()
	PixelDraw.card(self, _face if face_up else _back, img)
	var name_box := Rect2(6, img.end.y + 2, size.x - 12, name_h - 4)
	if face_up and name_h >= 20.0:
		# The theatre sizes the name box so every name of the pack fits at 18 px or more (name_height()).
		if caption != "":
			UIKit.draw_block(self, UIKit.font("display"), name_box, caption, 30, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, NAME_MIN)
		else:
			UIKit.draw_block(self, UIKit.font("text"), name_box, title, NAME_START, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, NAME_MIN)
	if face_up:
		_draw_foil(img)
		# web .performance-mode .reward-card::before/::after: no sparkles in Performance Mode.
		if t == "ultra" and not GameSettings.lite():
			_draw_sparkles(img)
		# Badges sit on the foot of the picture, never on the card's printed name bar (the web puts them top left/right,
		# where they hide the name). On a tile too narrow for both, NEW goes above the rarity.
		var foot := img.end.y - 32.0
		var used := 0.0
		if t != "":
			var label := Rarity.label(t)
			if _badge_w(label) > img.size.x - 8.0:
				# Too wide for the tile ("ULTRA RARE" on a small pull): the badge takes two lines, upward.
				label = label.replace(" ", "\n")
			used = _draw_badge(label, BADGE[t][0], BADGE[t][1], Vector2(img.position.x + 4, foot), false)
		if fresh:
			var y := foot if used + _badge_w("NEW") + 12.0 <= img.size.x else foot - 32.0
			_draw_badge("NEW", UIKit.BOOST, Color("15212b"), Vector2(img.end.x - 4, y), true)
	else:
		UIKit.draw_block(self, UIKit.font("display"), name_box, "?", 34, UIKit.MUTED)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if focused:
		UIKit.draw_focus(self, r, 6, _t)

func _soft(c: Color, radius: float) -> PixelBox:
	var s := PixelBox.new()
	s.bg_color = c
	s.set_corner_radius_all(int(radius))
	s.anti_aliasing = true
	return s

## Diagonal gradient (web linear-gradient(140deg, …)).
func _draw_fill(r: Rect2, a: Color, b: Color) -> void:
	var m := a.lerp(b, 0.5)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([a, m, b, m]))

## A light band sweeping across the picture: once when a rare turns (1.2 s), every 3 s on an ultra.
func _draw_foil(img: Rect2) -> void:
	if tier == "" or _turned_t < 0.0:
		return
	var since := _t - _turned_t
	var p := since / 1.2 if tier != "ultra" else fmod(since, 3.0) / 1.2
	if p > 1.0:
		return
	var cx := lerpf(img.position.x - img.size.x * 0.6, img.end.x + img.size.x * 0.6, 1.0 - pow(1.0 - p, 2.0))
	var half := img.size.x * 0.18
	var lean := img.size.y * 0.36
	var band := PackedVector2Array([
		Vector2(cx - half + lean, img.position.y), Vector2(cx + half + lean, img.position.y),
		Vector2(cx + half - lean, img.end.y), Vector2(cx - half - lean, img.end.y)])
	var box := PackedVector2Array([img.position, Vector2(img.end.x, img.position.y), img.end, Vector2(img.position.x, img.end.y)])
	for poly in Geometry2D.intersect_polygons(band, box):
		draw_colored_polygon(poly, Color(1, 1, 1, 0.32 * sin(p * PI)))

## Twinkling four-point stars over an Ultra Rare (web .card-sparkles).
func _draw_sparkles(img: Rect2) -> void:
	var spots := [Vector2(0.86, 0.12), Vector2(0.14, 0.78), Vector2(0.78, 0.86)]
	for i in spots.size():
		var k := 0.5 + 0.5 * sin(_t * 3.0 + i * 2.1)
		var c: Vector2 = img.position + img.size * spots[i]
		var s := (8.0 + 6.0 * k) * img.size.x / 200.0
		var pts := PackedVector2Array()
		for j in 8:
			var rad := s if j % 2 == 0 else s * 0.28
			pts.append(c + Vector2.from_angle(j * PI / 4.0 - PI / 2.0) * rad)
		draw_colored_polygon(pts, Color(Color("e8f4ff"), 0.45 + 0.55 * k))

func _badge_w(text: String) -> float:
	return UIKit.font("text").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x + 12.0

## A small label on the picture (web .pack-pull b, .new-card-marker); returns its width.
func _draw_badge(text: String, bg: Color, ink: Color, at: Vector2, right: bool) -> float:
	var f := UIKit.font("display")
	var lines := text.split("\n")
	var w := 0.0
	for l in lines:
		w = maxf(w, _badge_w(l))
	var extra := 24.0 * (lines.size() - 1)
	var box := Rect2(at - Vector2(w if right else 0.0, extra), Vector2(w, 28.0 + extra))
	draw_style_box(_soft(bg, 4), box)
	for i in lines.size():
		draw_string(UIKit.font("text"), Vector2(box.position.x + 6, box.position.y + 22 + 24.0 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, ink)
	return w
