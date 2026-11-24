class_name DuelLpBar
extends Control
## The bar over the field (web .lpbar): your Life Points and name on the blue left half, the turn counter in the
## middle, the opponent's name and Life Points on the red right half. Under it, on the field, the two duelists'
## portraits (web .field-character): the opponent at the top right, you at the bottom left. The LP count springs to a
## new value; the bar only redraws while something changes.

const BAR := Rect2(422, 0, 1498, 64)
const TURN_W := 150.0
const OWN_PORTRAIT := Rect2(428, 560, 122, 212)
const ENEMY_PORTRAIT := Rect2(1792, 150, 122, 212)

var session: DuelSession
var lp: Array[Spring] = [Spring.new(0.0, 120.0, 18.0), Spring.new(0.0, 120.0, 18.0)]
var _own_name := ""
var _enemy_name := ""
var _own_sprite: Texture2D
var _enemy_sprite: Texture2D
var _turn := 0
var _dirty := true

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Reads the duelists and the snapshot; `instant` sets the LP without counting (entering, resuming).
func refresh(instant: bool = false) -> void:
	var own := DuelLook.own()
	var opp := DuelLook.opponent()
	_own_name = str(own.get("name", ""))
	_enemy_name = DuelLook.opponent_name()
	_own_sprite = Backend.texture("assets/" + str(own.get("sprite", ""))) if own.get("sprite") else null
	_enemy_sprite = Backend.texture("assets/" + str(opp.get("sprite", ""))) if opp.get("sprite") else null
	var values: Array = session.snap.get("lp", [0, 0])
	for p in 2:
		lp[p].target = float(values[p]) if p < values.size() else 0.0
		if instant:
			lp[p].value = lp[p].target
	_turn = session.display_turn()
	_dirty = true

func _process(dt: float) -> void:
	var moving := false
	for s in lp:
		if not s.settled():
			s.step(dt)
			moving = true
	if moving or _dirty:
		_dirty = false
		queue_redraw()

func _draw() -> void:
	if session == null:
		return
	if _enemy_sprite:
		draw_texture_rect(_enemy_sprite, UIKit.contain(_enemy_sprite, ENEMY_PORTRAIT, 0.0), false, Color(1, 1, 1, 0.92))
	if _own_sprite:
		draw_texture_rect(_own_sprite, UIKit.contain(_own_sprite, OWN_PORTRAIT, 1.0), false, Color(1, 1, 1, 0.92))
	var half := (BAR.size.x - TURN_W) / 2.0
	var own_r := Rect2(BAR.position, Vector2(half, BAR.size.y))
	var turn_r := Rect2(BAR.position.x + half, 0, TURN_W, BAR.size.y)
	var enemy_r := Rect2(turn_r.end.x, 0, half, BAR.size.y)
	_life(own_r, Color("568ee5"), Color("1b3d7c"), Color("80b2e4"), _own_name, DuelLook.lp_text(roundi(lp[0].value)), false)
	_life(enemy_r, Color("bc4f65"), Color("60112d"), Color("c96777"), _enemy_name, DuelLook.lp_text(roundi(lp[1].value)), true)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("16375c")
	sb.set_border_width_all(3)
	sb.border_color = Color("aed1e0")
	draw_style_box(sb, turn_r)
	var f := UIKit.font("display")
	_centered(f, "TURN", turn_r.get_center().x, 24, 22, UIKit.TEXT)
	_centered(f, str(_turn), turn_r.get_center().x, 58, 38, UIKit.TEXT)

func _life(r: Rect2, top: Color, bottom: Color, border: Color, name: String, lp_text: String, enemy: bool) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))
	draw_rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), border)
	var big := UIKit.font("display")
	var lp_w := big.get_string_size(lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
	var tf := UIKit.font("name")
	var room := r.size.x - lp_w - 60.0
	var fs := UIKit.fit_line(tf, name, room, 30, 18)
	var name_w := tf.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lp_x := r.end.x - 20.0 - lp_w if enemy else r.position.x + 20.0
	var name_x := lp_x - 16.0 - name_w if enemy else lp_x + lp_w + 16.0
	draw_string(big, Vector2(lp_x + 2, 53), lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color("263516"))
	draw_string(big, Vector2(lp_x, 51), lp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color("fff761"))
	draw_string(tf, Vector2(name_x, 43), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

func _centered(f: Font, text: String, x: float, baseline: float, fs: int, color: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(x - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
