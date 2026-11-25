class_name DuelLpBar
extends Control
## The bar over the field (web .lpbar): your Life Points and name on the blue left half, the turn counter in the
## middle, the opponent's name and Life Points on the red right half. Under it, on the field, the two duelists'
## portraits (web .field-character) as face slots hanging under the outer ends of the bar. The LP count springs to a
## new value; the bar only redraws while something changes. A duelist with Duel Links art (DuelLook.face) shows its
## face portrait there (1:1, so the baked frame stays crisp); one without shows its game sprite, head first, in the
## same slot. No standing figures beside the field (user, 2026-11-25). Final Countdown's turns left sit beside the turn counter
## (web finalCountdownChips: yours on your half, the opponent's on theirs, red from 3 turns left).

const BAR := Rect2(460, 0, 1460, 64)
const TURN_W := 150.0
## Face slots in the mat's two free corner columns (Duel Links style): each face at its native 118x141 (one portrait
## pixel = one stage px, never stretched) in ONE cell — yours in column 1 row 4 beside your Monster Zones, theirs in
## column 9 row 1 beside their Spell & Trap Zones — with the duelist's name plate in the cell under it. The 9 px the
## face is taller than a cell overhang into its own plate cell. Derived from DuelBoard's grid.
const FACE_SIZE := Vector2(118, 141)
static var OWN_FACE := _face_slot(DuelBoard.cell(1, 4))
static var ENEMY_FACE := _face_slot(DuelBoard.cell(9, 1))
static var OWN_PLATE := _plate(DuelBoard.cell(1, 5), OWN_FACE)
static var ENEMY_PLATE := _plate(DuelBoard.cell(9, 2), ENEMY_FACE)

static func _face_slot(cell: Rect2) -> Rect2:
	return Rect2(PixelDraw.snap(cell.position.x + (cell.size.x - FACE_SIZE.x) / 2.0), floorf(cell.position.y / UIKit.PX) * UIKit.PX, FACE_SIZE.x, FACE_SIZE.y)

static func _plate(cell: Rect2, face: Rect2) -> Rect2:
	var top := maxf(cell.position.y, face.end.y + UIKit.PX)
	return Rect2(cell.position.x, top, cell.size.x, cell.end.y - top)

var session: DuelSession
var lp: Array[Spring] = [Spring.new(0.0, 120.0, 18.0), Spring.new(0.0, 120.0, 18.0)]
var _from: Array = [0.0, 0.0]
var _own_name := ""
var _enemy_name := ""
var _own_sprite: Texture2D
var _enemy_sprite: Texture2D
## Duel Links art: {tex, region, framed} per side ({} when none) and the figures (null: the sprite stays).
var _faces: Array = [{}, {}]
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
	_name_plate(OWN_PLATE, _own_name)
	_name_plate(ENEMY_PLATE, _enemy_name)
	_posed_face(0, OWN_FACE)
	_posed_face(1, ENEMY_FACE)
	var half := (BAR.size.x - TURN_W) / 2.0
	var own_r := Rect2(BAR.position, Vector2(half, BAR.size.y))
	var turn_r := Rect2(BAR.position.x + half, 0, TURN_W, BAR.size.y)
	var enemy_r := Rect2(turn_r.end.x, 0, half, BAR.size.y)
	var mine := _countdowns.filter(func(c): return c.mine).size()
	var theirs := _countdowns.size() - mine
	_life(own_r, Color("568ee5"), Color("1b3d7c"), Color("80b2e4"), _own_name, DuelLook.lp_text(roundi(_shown(0))), false, mine * 90.0)
	_life(enemy_r, Color("bc4f65"), Color("60112d"), Color("c96777"), _enemy_name, DuelLook.lp_text(roundi(_shown(1))), true, theirs * 90.0)
	var sb := PixelBox.new()
	sb.bg_color = Color("16375c")
	sb.set_border_width_all(3)
	sb.border_color = Color("aed1e0")
	draw_style_box(sb, turn_r)
	var f := UIKit.font("display")
	_centered(UIKit.font("text"), "TURN", turn_r.get_center().x, 22, UIKit.T_S, UIKit.TEXT)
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
	return ENEMY_FACE

## A side's face slot under its reaction pose: a hit turns the face about its middle and moves it (web
## .field-character translate / rotate / opacity). No standing figures beside the field (user, 2026-11-25).
func _posed_face(p: int, slot: Rect2) -> void:
	var pz: Dictionary = pose[p]
	if not pz.is_empty():
		var mid := slot.get_center()
		draw_set_transform_matrix(Transform2D(float(pz.get("rot", 0.0)), mid + pz.get("off", Vector2.ZERO)) * Transform2D(0.0, -mid))
	_face(p, slot, float(pz.get("alpha", 1.0)))
	draw_set_transform_matrix(Transform2D.IDENTITY)

## A side's face slot: a portrait at its own size (frame included), or a head cut from full art in a drawn frame. The
## turn player's portrait glows in its side's colour (web .field-character.fx-turn, blue for you, red for them; never
## the focus frame's gold), and its rim mixes toward red as that side's LP drains (web --danger → #ff3a3a). A duelist
## without a face slot shows both on its sprite's box.
func _face(p: int, slot: Rect2, alpha: float = 1.0) -> void:
	var f: Dictionary = _faces[p]
	var tint := Color(1, 1, 1, alpha)
	if f.is_empty():
		# No Duel Links face: the game's sprite, head first, cropped (uniform scale) into the same slot and frame.
		var sprite := _own_sprite if p == 0 else _enemy_sprite
		draw_style_box(UIKit.box(Color("0b1d2b"), 8, Color("e9eef2")), slot)
		if sprite:
			var inner := slot.grow(-UIKit.PX)
			PixelArt.region(self, sprite, inner, UIKit.cover(sprite, inner.size, 0.0), tint)
	else:
		# The framed face at 1:1 (its region is the slot's 118x141), centred if a portrait is another size.
		var r := Rect2((slot.get_center() - f.region.size / 2.0).round(), f.region.size)
		PixelArt.region(self, f.tex, r, f.region, tint)
	_rims(p, slot)

## The name plate under a face (the cell the face column has left): the name on up to three lines, centred.
func _name_plate(r: Rect2, name: String) -> void:
	draw_style_box(UIKit.box(UIKit.PANEL_LO, 8, UIKit.EDGE), r)
	var tf := UIKit.font("name")
	var w := r.size.x - 4 * UIKit.PX
	var fit := UIKit.fit_lines(tf, name, w, UIKit.T_S, UIKit.T_S, 3)
	var lh := tf.get_height(fit[0])
	var n: int = fit[1].size()
	var base := r.get_center().y - lh * n / 2.0 + tf.get_ascent(fit[0])
	UIKit.draw_lines(self, tf, Vector2(r.position.x + 2 * UIKit.PX, roundf(base)), fit, w, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER)

const SIDE := [Color(119 / 255.0, 185 / 255.0, 214 / 255.0), Color(214 / 255.0, 120 / 255.0, 110 / 255.0)]

## The rims drawn over every face (framed Duel Links face, drawn frame or sprite box), so they show on opaque art too:
## the turn player's side-colour ring with one flat glow ring outside it, and the danger ring (red with the LP drain).
## Allocation-free block rings (PixelDraw).
func _rims(p: int, r: Rect2) -> void:
	r = PixelDraw.snap_rect(r)
	if p == turn_player:
		PixelDraw.ring(self, r.grow(2 * UIKit.PX), UIKit.PX, 2, Color(SIDE[p], 0.4))
		PixelDraw.ring(self, r.grow(UIKit.PX), UIKit.PX, 2, Color(SIDE[p], 0.9))
	if danger[p] > 0.01:
		PixelDraw.ring(self, r, UIKit.PX, 2, Color("ff3a3a", clampf(danger[p], 0.0, 1.0)))

## One Final Countdown chip: an hourglass and the turns left; `right_edge` grows it leftwards from x. Returns its width.
func _chip(x: float, left: int, right_edge: bool) -> float:
	var f := UIKit.font("display")
	var text := str(left)
	var w := 34.0 + f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x + 12.0
	var r := Rect2(x - w if right_edge else x, 10, w, 44)
	var urgent := left <= 3
	var sb := PixelBox.new()
	sb.set_corner_radius_all(10)
	sb.bg_color = Color("6b1020") if urgent else Color("0b1d2b")
	sb.set_border_width_all(2)
	sb.border_color = Color("ff5a5a") if urgent else UIKit.NAME
	if urgent:
		sb.shadow_color = Color("ff3434", 0.7)
		sb.shadow_size = 8
	draw_style_box(sb, r)
	var ink := Color("ffd0d0") if urgent else UIKit.NAME
	var hx := r.position.x + 18.0
	var top := r.position.y + 9.0
	var bottom := r.end.y - 9.0
	var mid := (top + bottom) / 2.0
	PixelDraw.polygon(self, PackedVector2Array([Vector2(hx - 9, top), Vector2(hx + 9, top), Vector2(hx, mid)]), ink)
	PixelDraw.polygon(self, PackedVector2Array([Vector2(hx, mid), Vector2(hx + 9, bottom), Vector2(hx - 9, bottom)]), ink)
	draw_string(f, Vector2(r.position.x + 34, r.position.y + 35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, ink)
	return w

## `reserve`: room kept free at the turn counter's side for Final Countdown chips.
func _life(r: Rect2, top: Color, bottom: Color, border: Color, name: String, lp_text: String, enemy: bool, reserve: float) -> void:
	# The half's gradient as four flat bands, a 1-block bottom edge.
	PixelDraw.bands(self, r, top, bottom, 4)
	draw_rect(PixelDraw.snap_rect(Rect2(r.position.x, r.end.y - UIKit.PX, r.size.x, UIKit.PX)), border)
	var big := UIKit.font("display")
	var lp_w := big.get_string_size(lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	var tf := UIKit.font("name")
	var room := r.size.x - lp_w - 60.0 - reserve
	# A name too long for its room even at the smallest step wraps to two lines (never drawn past the LP count).
	var nfit := UIKit.fit_lines(tf, name, room, 30, 18)
	var fs: int = nfit[0]
	var name_w := 0.0
	for l in nfit[1]:
		name_w = maxf(name_w, tf.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var lp_x := r.end.x - 20.0 - lp_w if enemy else r.position.x + 20.0
	var name_x := lp_x - 16.0 - name_w if enemy else lp_x + lp_w + 16.0
	# A lethal blow pulses the count (web lethal-hit: 1.13 x, brightened); a critical LP count is red (JuiceDanger).
	var p := 1 if enemy else 0
	var pulse := float(pose[p].get("lp", 1.0))
	if pulse != 1.0:
		var c := Vector2(lp_x + lp_w / 2.0, 34)
		draw_set_transform_matrix(Transform2D(0.0, Vector2.ONE * pulse, 0.0, c) * Transform2D(0.0, -c))
	var ink := Color("ff6b6b") if critical[p] else UIKit.TEXT
	if pulse > 1.0:
		ink = ink.lerp(Color.WHITE, (pulse - 1.0) / 0.13 * 0.5)
	UIKit.shadow_string(self, big, Vector2(lp_x, 51), lp_text, 56, ink)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var nl: int = nfit[1].size()
	UIKit.draw_lines(self, tf, Vector2(name_x, 43 - roundf(tf.get_height(fs) * (nl - 1) / 2.0)), nfit, name_w, UIKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT if enemy else HORIZONTAL_ALIGNMENT_LEFT)

func _centered(f: Font, text: String, x: float, baseline: float, fs: int, color: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(x - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
