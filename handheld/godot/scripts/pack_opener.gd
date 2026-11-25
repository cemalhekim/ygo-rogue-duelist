class_name PackOpener
extends Control
## The closed booster of the pack theatre (web .pack-open with .pack-tear-art, .pack-aura, .pack-sparks): the pack art
## floating over slowly turning rays with the OPEN PACK strip under it. Opening shakes the pack, flashes a seam, rips
## the top strip off up and to the right and drops the rest (web pack-tear-* keyframes), all on springs.
## Drawn on the full 1920x1080 stage; the theatre places the focus on open_rect().

signal torn

const CENTER_X := 960.0
const TOP := 190.0
const PACK_H := 460.0
const STRIP := Vector2(320, 64)
## The jagged tear line (web clip-path of .pack-tear-top / .pack-tear-body), in fractions of the pack.
const SEAM := [
	Vector2(1, 0.15), Vector2(0.94, 0.175), Vector2(0.88, 0.145), Vector2(0.81, 0.178), Vector2(0.74, 0.148),
	Vector2(0.67, 0.176), Vector2(0.60, 0.146), Vector2(0.53, 0.179), Vector2(0.46, 0.147), Vector2(0.39, 0.177),
	Vector2(0.32, 0.145), Vector2(0.25, 0.176), Vector2(0.18, 0.149), Vector2(0.11, 0.178), Vector2(0.05, 0.148),
	Vector2(0, 0.17),
]

var art: Texture2D
var focused := false:
	set(v):
		if v and not focused:
			_scl.kick(1.0)
		focused = v
var opening := false
## The pack drops in from above when it is shown (theatre entrance, next pack).
var enter := Spring.new(0.0, 120.0, 15.0)
var _scl := Spring.new(1.0, 300.0, 18.0)
var _shake := Spring.new(0.0, 1400.0, 9.0)
var _top := Spring.new(Vector2.ZERO, 150.0, 16.0)
var _drop := Spring.new(0.0, 110.0, 14.0)
var _seam := Spring.new(0.2, 260.0, 20.0)
var _strip := Spring.new(1.0, 260.0, 22.0)
var _since := 0.0
var _t := 0.0
var _emitted := false

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Shows a closed pack (art may be null: the card back stands in, like the web).
func show_pack(texture: Texture2D) -> void:
	art = texture if texture else Backend.texture("assets/card-back.jpg")
	opening = false
	_emitted = false
	_since = 0.0
	enter.value = 0.0
	enter.velocity = 0.0
	enter.target = 1.0
	_top.value = Vector2.ZERO
	_top.target = Vector2.ZERO
	_top.velocity = Vector2.ZERO
	_drop.value = 0.0
	_drop.target = 0.0
	_drop.velocity = 0.0
	_seam.value = 0.2
	_seam.target = 0.2
	_strip.value = 1.0
	_strip.target = 1.0
	visible = true

func pack_rect() -> Rect2:
	var ts := art.get_size() if art else Vector2(450, 900)
	var w := PACK_H * ts.x / ts.y
	return Rect2(CENTER_X - w / 2.0, TOP, w, PACK_H)

func strip_rect() -> Rect2:
	return Rect2(Vector2(CENTER_X - STRIP.x / 2.0, TOP + PACK_H + 22.0), STRIP)

## The focusable OPEN PACK control: the pack and its strip (where they are drawn now, during the entrance too).
func open_rect() -> Rect2:
	var r := pack_rect().merge(strip_rect()).grow(14)
	r.position.y += _enter_dy()
	return r

## The entrance offset: the pack and its strip drop in from above.
func _enter_dy() -> float:
	return -(1.0 - float(enter.value)) * 320.0

## Starts the tear (web open()): two shakes, then the seam, the strip and the drop.
func tear() -> void:
	if opening:
		return
	opening = true
	_since = 0.0
	_shake.kick(900.0)
	_strip.target = 0.0

func _process(dt: float) -> void:
	_t += dt
	enter.step(dt)
	_scl.target = 1.04 if focused and not opening else 1.0
	_scl.step(dt)
	_shake.step(dt)
	_top.step(dt)
	_drop.step(dt)
	_seam.step(dt)
	_strip.step(dt)
	if opening:
		var before := _since
		_since += dt
		if before < 0.14 and _since >= 0.14:
			_shake.kick(-900.0)
		if before < 0.2 and _since >= 0.2:
			_seam.target = 1.0
		if before < 0.26 and _since >= 0.26:
			_top.target = Vector2(260, -330)
		if before < 0.42 and _since >= 0.42:
			_drop.target = 620.0
		if _since >= 0.78 and not _emitted:
			_emitted = true
			torn.emit()
	queue_redraw()

func _draw() -> void:
	if art == null:
		return
	var k := clampf(enter.value, 0.0, 1.0)
	var pr := pack_rect()
	var bob := 0.0 if opening or GameSettings.reduced_motion() else sin(_t * PI) * 5.0
	pr.position.y += bob + _enter_dy()
	pr.position.x += _shake.value
	var gone := clampf(_drop.value / 620.0, 0.0, 1.0)
	_draw_aura(pr.get_center(), k * (1.0 - gone))
	_draw_sparks(pr, k * (1.0 - gone))
	var s: float = _scl.value
	var c := pr.get_center()
	draw_set_transform(c, 0.0, Vector2(s, s))
	var local := Rect2(pr.position - c, pr.size)
	# Still glow behind the pack (web .pack-tear-art::before), gone once the tear starts.
	if not opening:
		for i in 4:
			draw_style_box(_glow(Color(1.0, 0.91, 0.63, 0.12 * k - i * 0.025 * k), 8 + i * 7), local.grow(6 + i * 7))
	# Body below the tear line, dropping away.
	var body := PackedVector2Array()
	var body_uv := PackedVector2Array()
	for p in SEAM:
		body_uv.append(p)
	body_uv.append(Vector2(0, 1))
	body_uv.append(Vector2(1, 1))
	var drop := Vector2(0, _drop.value)
	for uv in body_uv:
		body.append(local.position + uv * local.size + drop)
	PixelArt.polygon(self, body, Color(1, 1, 1, k * (1.0 - gone)), body_uv, art)
	# Top strip, ripped up and to the right with a twist.
	var lift: Vector2 = _top.value
	var off := clampf(lift.length() / 420.0, 0.0, 1.0)
	var top := PackedVector2Array()
	var top_uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0)])
	for p in SEAM:
		top_uv.append(p)
	var pivot := local.position + Vector2(local.size.x, local.size.y * 0.16)
	var rot := Transform2D(lift.x / 260.0 * 0.45, Vector2.ZERO)
	for uv in top_uv:
		var at := local.position + uv * local.size
		top.append(pivot + rot * (at - pivot) + lift)
	PixelArt.polygon(self, top, Color(1, 1, 1, k * (1.0 - off)), top_uv, art)
	# The seam flash along the tear (web .pack-tear-seam).
	if opening and _since < 0.6:
		var flash := sin(clampf((_since - 0.2) / 0.32, 0.0, 1.0) * PI)
		var w := local.size.x * 1.08 * clampf(_seam.value, 0.0, 1.2)
		var y := local.position.y + local.size.y * 0.155
		for i in 3:
			draw_rect(Rect2(-w / 2.0, y - 2 - i * 3, w, 4 + i * 6), Color(1.0, 0.83, 0.42, flash * (0.7 - i * 0.22)))
		draw_rect(Rect2(-w / 2.0, y - 1.5, w, 3), Color(1.0, 0.97, 0.82, flash))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_strip(k * clampf(_strip.value, 0.0, 1.0))
	# The frame joins the pack once it has mostly arrived (it has no fade of its own).
	if focused and not opening and k > 0.7:
		UIKit.draw_focus(self, open_rect(), 18, _t)

func _glow(c: Color, radius: int) -> PixelBox:
	var sb := PixelBox.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb

## Slowly turning rays (web .pack-aura repeating-conic-gradient).
func _draw_aura(c: Vector2, a: float) -> void:
	# web .performance-mode .pack-aura {display:none}; Reduce Motion stops the turn.
	if a <= 0.0 or GameSettings.lite():
		return
	var r := 300.0
	var turn := 0.0 if GameSettings.reduced_motion() else _t * TAU / 20.0
	for i in 15:
		var a0 := turn + i * TAU / 15.0
		var pts := PackedVector2Array([c])
		for j in 5:
			pts.append(c + Vector2.from_angle(a0 + j * (TAU / 30.0) / 4.0) * r)
		draw_colored_polygon(pts, Color(0.8, 0.9, 1.0, 0.11 * a))

## Small web-gold (a non-gold role here, Task 8F) motes rising around the pack (web .pack-sparks).
func _draw_sparks(pr: Rect2, a: float) -> void:
	if a <= 0.0 or GameSettings.still():
		return
	for i in 16:
		var p := fmod(_t / 3.2 + i * 0.137, 1.0)
		var x := pr.get_center().x + (float(i % 8) - 3.5) * 62.0 + sin(_t * 1.3 + i) * 10.0
		var y := pr.end.y - p * (pr.size.y + 60.0)
		PixelDraw.disc(self, Vector2(x, y), 2.5 + float(i % 3), Color(0.9, 0.95, 1.0, a * sin(p * PI) * 0.8))

func _draw_strip(a: float) -> void:
	if a <= 0.01:
		return
	var r := strip_rect()
	r.position.y += _enter_dy()
	var sb := PixelBox.new()
	sb.bg_color = Color(UIKit.PRIMARY, a)
	sb.border_color = Color(UIKit.PRIMARY_EDGE, a)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.anti_aliasing = true
	draw_style_box(sb, r)
	var f := UIKit.spaced("display", 5)
	var text := "OPEN PACK"
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(f, Vector2(r.get_center().x - w / 2.0, r.position.y + 47), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(Color.WHITE, a))
