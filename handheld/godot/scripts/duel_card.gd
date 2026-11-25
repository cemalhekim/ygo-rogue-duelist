class_name DuelCard
extends Node2D
## One card on the duel screen (web .zone img / .hand button): a node that springs to wherever the board puts it, so a
## card can travel between the hand, a zone and a pile. Its `node.position` is the card's centre; `box` is the slot it
## fills (a zone cell or a hand card), the picture fits inside it at the card's shape. Face down shows the back (your
## sleeve or the normal back); defence position turns it sideways (web .zone.defense img: rotate 90°, scale .85). A
## monster on the field shows its ATK / DEF strip; counters sit at its top left.

const RATIO := 86.0 / 59.0
const STAT_UP := Color("8dff9c")
const STAT_DOWN := Color("ff8f8f")

var code := 0
var face_up := true
var sideways := false
## {attack, defense, base_attack} for a field monster whose stats are shown, else {}.
var stats: Dictionary = {}
## Counter chips: ["◷ 2", "✦ 1"].
var chips: Array = []
## A Level that differs from the printed one (web levelChangeMarkup), 0 when unchanged.
var level_note := 0
## The monster can attack now (web .zone .sword).
var sword := false
var back_path := "assets/card-back.jpg"
var focused := false
## Monster Flames (JuiceFlames): the ATK warms with the flame, 1-5 (0: plain).
var power := 0:
	set(v):
		if v != power:
			power = v
			_dirty = true
## Hand & Deck Warnings (JuiceWarnings): a hand card over the limit gets a red rim; the hand row sways by `sway`
## radians about `sway_at`.
var excess := false:
	set(v):
		if v != excess:
			excess = v
			_dirty = true
var sway := 0.0
var sway_at := Vector2.ZERO
const POWER := [Color.WHITE, Color("9fffcf"), Color("ff9de2"), Color("ff6a6a"), Color("9fdcff"), Color("e6f7ff")]
## The card has a legal action now (web .zone.selectable rim: a pale web-gold (a non-gold role here, Task 8F) glow).
var glow := false:
	set(v):
		if v != glow:
			glow = v
			_dirty = true
## A hand card leans with the fan; the board sets these every layout.
var pos := Spring.new(Vector2.ZERO, 240.0, 22.0)
var dims := Spring.new(Vector2(100, 146), 240.0, 22.0)
var rot := Spring.new(0.0, 240.0, 22.0)
var turn := Spring.new(0.0, 200.0, 20.0)
var scl := Spring.new(1.0, 320.0, 18.0)
var fade := Spring.new(1.0, 200.0, 20.0)
## A turn-over (draw landing face up, flip summon, a card revealed or Set again): -1 shows the old side edge-on and
## springs through 0 (where the new side takes over) to 1.
var flip := Spring.new(1.0, 260.0, 26.0)
var _face: Texture2D
var _back: Texture2D
var _old: Texture2D
var _dressed := false
var _vanishing := false
var _dirty := true

func setup(card_code: int, up: bool, back: String) -> DuelCard:
	set_face(card_code, up, back)
	return self

func set_face(card_code: int, up: bool, back: String) -> void:
	if card_code == code and up == face_up and back == back_path and _face != null:
		return
	# A card already on screen turns over to its new side instead of swapping pictures.
	var shown_before: Texture2D = (_face if face_up else _back) if _dressed else null
	# Which side shows, by picture path (textures are loaded afresh, so they cannot be compared).
	var side_before := _side_path()
	code = card_code
	face_up = up
	back_path = back
	_back = Backend.texture(back)
	_face = Game.card_texture(code) if code > 0 else null
	if _face == null:
		_face = _back
	if shown_before != null and side_before != _side_path():
		_old = shown_before
		flip.value = -1.0
		flip.velocity = 0.0
	_dressed = true
	_dirty = true

func _side_path() -> String:
	return (Game.card_image(code) if code > 0 else back_path) if face_up else back_path

## Places the card at once (no travel): a card that first appears.
func snap_to(center: Vector2, box: Vector2, angle: float = 0.0) -> void:
	pos.value = center
	pos.target = center
	dims.value = box
	dims.target = box
	rot.value = angle
	rot.target = angle
	_dirty = true

func move_to(center: Vector2, box: Vector2, angle: float = 0.0) -> void:
	if pos.target != center or dims.target != box or rot.target != angle:
		pos.target = center
		dims.target = box
		rot.target = angle
		_dirty = true

func set_sideways(v: bool, instant: bool = false) -> void:
	sideways = v
	turn.target = 1.0 if v else 0.0
	if instant:
		turn.value = turn.target
	_dirty = true

func set_focused(v: bool) -> void:
	if v == focused:
		return
	if v:
		scl.kick(1.4)
	focused = v
	scl.target = 1.0  # rest at 1.0 (Task 8F: on the PX grid); the focus kick still bounces
	_dirty = true

## Fades out and frees itself once invisible (no timer is left waiting if the game closes meanwhile).
func vanish() -> void:
	fade.target = 0.0
	_vanishing = true

func mark_dirty() -> void:
	_dirty = true

func set_sway(angle: float, pivot: Vector2) -> void:
	if angle != sway or pivot != sway_at:
		sway = angle
		sway_at = pivot
		_dirty = true

func moving() -> bool:
	return not (pos.settled() and dims.settled() and rot.settled() and turn.settled() and scl.settled() and fade.settled() and flip.settled())

## The picture's rect around the centre, at the card's shape inside the box (not turned).
func picture_size() -> Vector2:
	var b: Vector2 = dims.value
	var w := minf(b.x, b.y / RATIO)
	var k := lerpf(1.0, 0.85, turn.value)
	return Vector2(w, w * RATIO) * k

## The slot the card fills now, for the focus frame.
func slot_rect() -> Rect2:
	var b: Vector2 = dims.target
	return Rect2(pos.target - b / 2.0, b)

func _process(dt: float) -> void:
	if _vanishing and fade.value < 0.03:
		queue_free()
		return
	var was := moving()
	for s in [pos, dims, rot, turn, scl, fade, flip]:
		s.step(dt)
	if was or _dirty:
		position = pos.value if sway == 0.0 else sway_at + (pos.value - sway_at).rotated(sway)
		rotation = rot.value + sway
		scale = Vector2.ONE * scl.value
		modulate.a = clampf(fade.value, 0.0, 1.0)
		queue_redraw()
		_dirty = false

func _draw() -> void:
	var b: Vector2 = dims.value
	var pic := picture_size()
	var squash := clampf(absf(flip.value), 0.03, 1.0)
	draw_set_transform(Vector2.ZERO, turn.value * PI / 2.0, Vector2(squash, 1.0))
	var r := Rect2(-pic / 2.0, pic)
	r = PixelDraw.snap_rect(r)
	if glow:
		# Selectable: a light ring of blocks two blocks out (never gold: gold is the focus frame).
		PixelDraw.ring(self, r.grow(3 * UIKit.PX), 2 * UIKit.PX, 1, Color(UIKit.CURRENT_EDGE, 0.9))
	var tex := _face if face_up else _back
	if flip.value < 0.0 and _old != null:
		tex = _old
	PixelDraw.card(self, tex, r, clampf((scl.value - 1.0) * 6.0, 0.0, 1.0))
	if excess:
		# web .hand.fx-overflow > .fx-excess > img: a red outline just inside the card (one block).
		PixelDraw.ring(self, r, UIKit.PX, 0, Color("ff4a4a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not stats.is_empty():
		_draw_stats(Rect2(-b / 2.0, b))
	var y := -b.y / 2.0 + 0.44 * b.y + 3.0
	for chip in chips:
		y += _draw_chip(str(chip), Vector2(-b.x / 2.0 + 3.0, y)) + 4.0
	if level_note > 0:
		_draw_level(Vector2(-b.x / 2.0 + 4.0, -b.y / 2.0 + 4.0))
	if sword:
		var sword_tex := Backend.texture("textures/attack.png")
		if sword_tex:
			PixelArt.rect(self, sword_tex, Rect2(Vector2(b.x / 2.0 - 38.0, -b.y / 2.0 + 2.0), Vector2(36, 36)))

## web .level-change: a star and the new Level at the top left.
func _draw_level(at: Vector2) -> void:
	var star := Backend.texture("assets/icons/level-star.png")
	if star:
		PixelArt.rect(self, star, Rect2(at, Vector2(20, 20)))
	var f := UIKit.font("text")
	var text := str(level_note)
	UIKit.outline_string(self, f, at + Vector2(23, 18), text, UIKit.T_S, UIKit.NAME, Color(0, 0, 0, 0.9), HORIZONTAL_ALIGNMENT_LEFT, -1)

## web .zone .power: "ATK / DEF" on a dark strip at the zone's foot; a raised ATK green, a lowered one red.
func _draw_stats(box: Rect2) -> void:
	var f := UIKit.font("text")
	var atk := str(int(stats.attack)) if int(stats.attack) >= 0 else "?"
	var def := str(int(stats.defense)) if int(stats.defense) >= 0 else "?"
	# "ATK / DEF" on one line; tighter "ATK/DEF" when that is too wide; ATK over DEF on two lines when even that is.
	var fs := UIKit.T_S
	var room := box.size.x - 6
	var sep := " / "
	if f.get_string_size(atk + sep + def, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		sep = "/"
	var two := f.get_string_size(atk + sep + def, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room
	var lh := roundf(f.get_height(fs))
	var h: float = (2.0 * lh if two else float(fs)) + 6.0
	var strip := Rect2(box.position.x, box.end.y - h, box.size.x, h)
	draw_rect(PixelDraw.snap_rect(strip), Color("071011d9"))
	var ac := UIKit.TEXT
	# web: a burning monster's ATK takes its flame's colour (.zone[data-fx-power] outranks .stat-up / .stat-down).
	if power > 0:
		ac = POWER[power]
	elif stats.has("base_attack") and int(stats.attack) > int(stats.base_attack):
		ac = STAT_UP
	elif stats.has("base_attack") and int(stats.attack) < int(stats.base_attack):
		ac = STAT_DOWN
	if two:
		var y0 := roundf(strip.position.y + 3.0 + f.get_ascent(fs))
		draw_string(f, Vector2(strip.position.x, y0), atk, HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, fs, ac)
		draw_string(f, Vector2(strip.position.x, y0 + lh), def, HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, fs, UIKit.TEXT)
		return
	var w := f.get_string_size(atk + sep + def, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := roundf(strip.get_center().x - w / 2.0)
	var base_y := roundf(strip.position.y + (h + fs * 0.7) / 2.0)
	draw_string(f, Vector2(x, base_y), atk, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ac)
	x += f.get_string_size(atk, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(x, base_y), sep + def, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

## web .card-counter: a web-gold (a non-gold role here, Task 8F)-bordered chip.
func _draw_chip(text: String, at: Vector2) -> float:
	var f := UIKit.font("text")
	var fs := UIKit.T_S
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0
	var r := Rect2(at, Vector2(w, fs + 8.0))
	draw_style_box(UIKit.box(Color("172330eb"), 5, UIKit.NAME), r)
	draw_string(f, at + Vector2(6, fs + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME)
	return r.size.y
