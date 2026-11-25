class_name DuelLpBar
extends Control
## The bar over the field (web .lpbar): your Life Points and name on the blue left half, the turn counter in the
## middle, the opponent's name and Life Points on the red right half. Under it, on the field, the two duelists'
## portraits (web .field-character): the opponent at the top right, you at the bottom left. The LP count springs to a
## new value; the bar only redraws while something changes. A duelist with Duel Links art (DuelLook.face / art) shows
## its face portrait in a slot hanging under the outer end of its half (1:1, so the baked frame stays crisp) and its
## full-body figure, larger, in the field's free corner beside its side; one without keeps the game's own sprite. Final Countdown's turns left sit beside the turn counter
## (web finalCountdownChips: yours on your half, the opponent's on theirs, red from 3 turns left).

const BAR := Rect2(460, 0, 1460, 64)
const TURN_W := 150.0
const OWN_PORTRAIT := Rect2(466, 560, 104, 212)
const ENEMY_PORTRAIT := Rect2(1810, 150, 104, 212)
## Face slots (a portrait's own 118x141) under the bar's outer ends, and the full-body figures' boxes: yours between
## the opponent's Banished pile (ends y 434) and the top of your hand at its widest (a full fanned hand reaches x 540,
## a lifted card y 780), left of your Extra Deck (x 712); theirs under their face,
## right of their Extra Deck (x 1668), above the prompt strip (y 434). Their face slot ends at x 1902, so the
## focus frame of a direct attack aimed at it stays on the stage. Figures stand on the box's bottom.
const OWN_FACE := Rect2(462, 70, 118, 141)
const ENEMY_FACE := Rect2(1784, 70, 118, 141)
const OWN_FIGURE := Rect2(464, 440, 240, 336)
const ENEMY_FIGURE := Rect2(1682, 220, 234, 210)

var session: DuelSession
var lp: Array[Spring] = [Spring.new(0.0, 120.0, 18.0), Spring.new(0.0, 120.0, 18.0)]
var _from: Array = [0.0, 0.0]
var _own_name := ""
var _enemy_name := ""
var _own_sprite: Texture2D
var _enemy_sprite: Texture2D
## Duel Links art: {tex, region, framed} per side ({} when none) and the figures (null: the sprite stays).
var _faces: Array = [{}, {}]
var _figures: Array = [null, null]
var _turn := 0
## [{mine, left}]
var _countdowns: Array = []
var _dirty := true
## Portrait Reactions (JuicePortrait): per side {off: Vector2, rot: radians, alpha, lp: the LP count's scale}; {} at rest.
var pose: Array = [{}, {}]
## Low LP Warning (JuiceDanger): that side's LP count shows red (web .life.fx-critical).
var critical: Array = [false, false]

func set_pose(p: int, d: Dictionary) -> void:
	if d != pose[p]:
		pose[p] = d
		_dirty = true

## Low LP Warning (JuiceDanger): how far the side's portrait rim has reddened (web --danger, 0..0.9).
var danger: Array = [0.0, 0.0]
## The turn player (web portraitTurn): their portrait carries a rim in their side's colour (-1: none).
var turn_player := -1

func set_danger(p: int, v: float) -> void:
	if absf(v - danger[p]) > 0.004 or (v == 0.0 and danger[p] != 0.0):
		danger[p] = v
		_dirty = true

func set_turn(p: int) -> void:
	if p != turn_player:
		turn_player = p
		_dirty = true

func set_critical(p: int, v: bool) -> void:
	if v != critical[p]:
		critical[p] = v
		_dirty = true

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## Reads the duelists and the snapshot; `instant` sets the LP without counting (entering, resuming).
func refresh(instant: bool = false) -> void:
	var own := DuelLook.own()
	var opp := DuelLook.opponent()
	_own_name = DisplayNames.of(str(own.get("name", "")))
	_enemy_name = DisplayNames.of(DuelLook.opponent_name())
	_own_sprite = Backend.texture("assets/" + str(own.get("sprite", ""))) if own.get("sprite") else null
	_enemy_sprite = Backend.texture("assets/" + str(opp.get("sprite", ""))) if opp.get("sprite") else null
	_faces = [DuelLook.face(own), DuelLook.face(opp)]
	_figures = [DuelLook.art(own, "figure"), DuelLook.art(opp, "figure")]
	var values: Array = session.snap.get("lp", [0, 0])
	for p in 2:
		_aim(p, float(values[p]) if p < values.size() else 0.0)
		if instant:
			lp[p].value = lp[p].target
	_turn = session.display_turn()
	_countdowns = []
	var now := int(session.snap.get("turn", 0))
	for x in session.countdowns:
		if x is Dictionary:
			_countdowns.append({"mine": int(x.get("player", 0)) == 0, "left": maxi(0, 20 - (now - int(x.get("turn", 0))))})
	_dirty = true

## An LP cue: that bar counts to the new value before the snapshot is read again.
func count_to(p: int, value: int) -> void:
	_aim(p, float(maxi(0, value)))

## A new LP target: the count starts from the number shown now, and never shows one outside the way there.
func _aim(p: int, value: float) -> void:
	if value != lp[p].target:
		_from[p] = _shown(p)
	lp[p].target = value

## The LP number to show: the spring's value kept between where the count started and its target (its overshoot
## never shows a number the engine did not give), exactly the target once within 0.5.
func _shown(p: int) -> float:
	var s: Spring = lp[p]
	if absf(s.value - s.target) < 0.5:
		return s.target
	return clampf(s.value, minf(_from[p], s.target), maxf(_from[p], s.target))

## A turn cue: the counter moves on before the snapshot is read again.
func next_turn() -> void:
	_turn += 1
	_dirty = true

func _process(dt: float) -> void:
	var moving := false
	for s in lp:
		if not s.settled():
			s.step(dt)
			moving = true
			if absf(s.value - s.target) < 0.5 and absf(s.velocity) < 1.0:
				s.value = s.target
				s.velocity = 0.0
	if moving or _dirty:
		_dirty = false
		queue_redraw()

func _draw() -> void:
	if session == null:
		return
	_figure(1, ENEMY_FIGURE, _enemy_sprite, ENEMY_PORTRAIT, 0.0)
	_figure(0, OWN_FIGURE, _own_sprite, OWN_PORTRAIT, 1.0)
	_face(0, OWN_FACE)
	_face(1, ENEMY_FACE)
	var half := (BAR.size.x - TURN_W) / 2.0
	var own_r := Rect2(BAR.position, Vector2(half, BAR.size.y))
	var turn_r := Rect2(BAR.position.x + half, 0, TURN_W, BAR.size.y)
	var enemy_r := Rect2(turn_r.end.x, 0, half, BAR.size.y)
	var mine := _countdowns.filter(func(c): return c.mine).size()
	var theirs := _countdowns.size() - mine
	_life(own_r, Color("568ee5"), Color("1b3d7c"), Color("80b2e4"), _own_name, DuelLook.lp_text(roundi(_shown(0))), false, mine * 90.0)
	_life(enemy_r, Color("bc4f65"), Color("60112d"), Color("c96777"), _enemy_name, DuelLook.lp_text(roundi(_shown(1))), true, theirs * 90.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("16375c")
	sb.set_border_width_all(3)
	sb.border_color = Color("aed1e0")
	draw_style_box(sb, turn_r)
	var f := UIKit.font("display")
	_centered(f, "TURN", turn_r.get_center().x, 24, 22, UIKit.TEXT)
	_centered(f, str(_turn), turn_r.get_center().x, 58, 38, UIKit.TEXT)
	var own_x := own_r.end.x - 10.0
	var enemy_x := enemy_r.position.x + 10.0
	for c in _countdowns:
		if c.mine:
			own_x -= _chip(own_x, int(c.left), true) + 8.0
		else:
			enemy_x += _chip(enemy_x, int(c.left), false) + 8.0

## Where a direct attack aims (web: the opponent's portrait): their face slot, else their sprite.
func enemy_rect() -> Rect2:
	return ENEMY_FACE if not (_faces[1] as Dictionary).is_empty() else ENEMY_PORTRAIT

## A side's standing figure: the Duel Links art kept in its aspect, standing on the box's bottom (centred), else the
## game's sprite exactly where it always was.
func _figure(p: int, box: Rect2, sprite: Texture2D, old: Rect2, ay: float) -> void:
	var tex: Texture2D = _figures[p]
	# A reaction turns the figure about its middle and moves it (web .field-character translate / rotate / opacity).
	var pz: Dictionary = pose[p]
	var tint := Color(1, 1, 1, float(pz.get("alpha", 1.0)))
	if not pz.is_empty():
		var mid := (box if tex else old).get_center()
		draw_set_transform_matrix(Transform2D(float(pz.get("rot", 0.0)), mid + pz.get("off", Vector2.ZERO)) * Transform2D(0.0, -mid))
	if tex:
		var s := minf(box.size.x / tex.get_width(), box.size.y / tex.get_height())
		var sz := tex.get_size() * s
		draw_texture_rect(tex, Rect2(Vector2(box.get_center().x - sz.x / 2.0, box.end.y - sz.y).round(), sz.round()), false, tint)
	elif sprite:
		draw_texture_rect(sprite, UIKit.contain(sprite, old, ay), false, Color(1, 1, 1, 0.92 * tint.a))
	draw_set_transform_matrix(Transform2D.IDENTITY)

## A side's face slot: a portrait at its own size (frame included), or a head cut from full art in a drawn frame. The
## turn player's portrait glows in its side's colour (web .field-character.fx-turn, blue for you, red for them; never
## the focus frame's gold), and its rim mixes toward red as that side's LP drains (web --danger → #ff3a3a). A duelist
## without a face slot shows both on its sprite's box.
func _face(p: int, slot: Rect2) -> void:
	var f: Dictionary = _faces[p]
	if f.is_empty():
		_rims(p, OWN_PORTRAIT if p == 0 else ENEMY_PORTRAIT, false)
		return
	if p == turn_player:
		_turn_glow(p, slot)
	if f.framed:
		draw_texture_rect_region(f.tex, slot, f.region)
		_rims(p, slot, true)
		return
	draw_style_box(UIKit.panel(Color("0b1d2b"), 8, Color("e9eef2")), slot)
	draw_texture_rect_region(f.tex, slot.grow(-4), f.region)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(4)
	sb.border_color = Color("e9eef2").lerp(Color("ff3a3a"), clampf(danger[p], 0.0, 1.0))
	draw_style_box(sb, slot)

const SIDE := [Color(119 / 255.0, 185 / 255.0, 214 / 255.0), Color(214 / 255.0, 120 / 255.0, 110 / 255.0)]

func _turn_glow(p: int, r: Rect2) -> void:
	var g := StyleBoxFlat.new()
	g.bg_color = Color(SIDE[p], 0.35)
	g.set_corner_radius_all(10)
	g.shadow_color = Color(SIDE[p], 0.75)
	g.shadow_size = 18
	draw_style_box(g, r.grow(3.0))

## The rims over a framed portrait or a sprite's box: the turn glow (sprites only; a face slot has it behind) and the
## danger stroke.
func _rims(p: int, r: Rect2, framed: bool) -> void:
	if not framed and p == turn_player:
		var t := StyleBoxFlat.new()
		t.draw_center = false
		t.set_corner_radius_all(10)
		t.set_border_width_all(3)
		t.border_color = Color(SIDE[p], 0.9)
		t.shadow_color = Color(SIDE[p], 0.5)
		t.shadow_size = 12
		draw_style_box(t, r)
	if danger[p] > 0.01:
		var d := StyleBoxFlat.new()
		d.draw_center = false
		d.set_corner_radius_all(8)
		d.set_border_width_all(4)
		d.border_color = Color("ff3a3a", clampf(danger[p], 0.0, 1.0))
		draw_style_box(d, r)

## One Final Countdown chip: an hourglass and the turns left; `right_edge` grows it leftwards from x. Returns its width.
func _chip(x: float, left: int, right_edge: bool) -> float:
	var f := UIKit.font("display")
	var text := str(left)
	var w := 34.0 + f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 12.0
	var r := Rect2(x - w if right_edge else x, 10, w, 44)
	var urgent := left <= 3
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.bg_color = Color("6b1020") if urgent else Color("0b1d2b")
	sb.set_border_width_all(2)
	sb.border_color = Color("ff5a5a") if urgent else Color("ffe291")
	if urgent:
		sb.shadow_color = Color("ff3434", 0.7)
		sb.shadow_size = 8
	draw_style_box(sb, r)
	var ink := Color("ffd0d0") if urgent else Color("ffe291")
	var hx := r.position.x + 18.0
	var top := r.position.y + 9.0
	var bottom := r.end.y - 9.0
	var mid := (top + bottom) / 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(hx - 9, top), Vector2(hx + 9, top), Vector2(hx, mid)]), ink)
	draw_colored_polygon(PackedVector2Array([Vector2(hx, mid), Vector2(hx + 9, bottom), Vector2(hx - 9, bottom)]), ink)
	draw_string(f, Vector2(r.position.x + 34, r.position.y + 35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, ink)
	return w

## `reserve`: room kept free at the turn counter's side for Final Countdown chips.
func _life(r: Rect2, top: Color, bottom: Color, border: Color, name: String, lp_text: String, enemy: bool, reserve: float) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))
	draw_rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), border)
	var big := UIKit.font("display")
	var lp_w := big.get_string_size(lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
	var tf := UIKit.font("name")
	var room := r.size.x - lp_w - 60.0 - reserve
	var fs := UIKit.fit_line(tf, name, room, 30, 18)
	var name_w := tf.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lp_x := r.end.x - 20.0 - lp_w if enemy else r.position.x + 20.0
	var name_x := lp_x - 16.0 - name_w if enemy else lp_x + lp_w + 16.0
	# A lethal blow pulses the count (web lethal-hit: 1.13 x, brightened); a critical LP count is red (JuiceDanger).
	var p := 1 if enemy else 0
	var pulse := float(pose[p].get("lp", 1.0))
	if pulse != 1.0:
		var c := Vector2(lp_x + lp_w / 2.0, 34)
		draw_set_transform_matrix(Transform2D(0.0, Vector2.ONE * pulse, 0.0, c) * Transform2D(0.0, -c))
	var ink := Color("ff6b6b") if critical[p] else Color("fff761")
	if pulse > 1.0:
		ink = ink.lerp(Color.WHITE, (pulse - 1.0) / 0.13 * 0.5)
	draw_string(big, Vector2(lp_x + 2, 53), lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color("263516"))
	draw_string(big, Vector2(lp_x, 51), lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, ink)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_string(tf, Vector2(name_x, 43), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

func _centered(f: Font, text: String, x: float, baseline: float, fs: int, color: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(x - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
