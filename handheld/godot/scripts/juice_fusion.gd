class_name JuiceFusion
extends JuiceFx
## A Fusion Summon (web mobile.js playFusionSummonAnimation; Settings › Effects › Summon Cut-ins): over the middle of the
## field the material monsters (up to five) appear on a ring, circle it once, gather in the middle and shrink away;
## a white flash, and the Fusion Monster's card turns in where they met. 2 s; under Reduce Motion 0.72 s with no
## circling or turning (the materials fade, the flash, the result fades in). The duel waits for it, as the web's does.
## The card edges are pale (the web's are gold; gold is the focus frame's here).

const FIELD := Rect2(460, 64, 1460, 716)
const EDGE := Color("e8eef2")

var code := 0
var reduced := false
var _materials: Array[Texture2D] = []
var _result: Texture2D
var _radius := 165.0
var _w := 112.0
var _sb := PixelBox.new()

func _init(cue: Dictionary, is_reduced: bool) -> void:
	reduced = is_reduced
	super(0.72 if reduced else 2.0)
	code = int(cue.get("code", 0))
	var list: Array = cue.get("materials", []) if cue.get("materials") is Array and not (cue.get("materials") as Array).is_empty() else (cue.get("materialCards", []) as Array).map(func(c): return c.get("code", 0) if c is Dictionary else 0)
	for m in list:
		# Only monster materials show (web: type & 1), five at most.
		var data = Game.card(int(m)).get("data")
		var monster := int(data.get("type", 1)) & 1 != 0 if data is Dictionary else true
		if int(m) > 0 and monster and _materials.size() < 5:
			var tex := Game.card_texture(int(m))
			if tex:
				_materials.append(tex)
	_result = Game.card_texture(code)
	_radius = minf(minf(FIELD.size.x * 0.2, FIELD.size.y * 0.3), 165.0)
	_w = minf(112.0, maxf(54.0, FIELD.size.x * 0.11))

func material_count() -> int:
	return _materials.size()

func _card(tex: Texture2D, at: Vector2, w: float, a: float, squash: float = 1.0, glow: bool = false) -> void:
	if a <= 0.0 or w <= 0.5:
		return
	var size := Vector2(w * squash, w * 614.0 / 421.0)
	var r := Rect2(at - size / 2.0, size)
	_sb.bg_color = Color(0, 0, 0, 0)
	_sb.set_corner_radius_all(5)
	_sb.set_border_width_all(2)
	_sb.border_color = Color(EDGE, a)
	_sb.shadow_color = Color(131 / 255.0, 237 / 255.0, 1.0, 0.8 * a) if glow else Color(0, 0, 0, 0.7 * a)
	_sb.shadow_size = 38 if glow else 22
	draw_style_box(_sb, r)
	PixelArt.rect(self, tex, r, Color(1, 1, 1, a))
	PixelDraw.ring(self, PixelDraw.snap_rect(r), UIKit.PX, 0, Color(EDGE, a))

func _draw() -> void:
	var t := k()
	var c := FIELD.get_center()
	var n := _materials.size()
	for i in n:
		var angle := 360.0 * i / n - 90.0
		var a := 0.0
		var s := 1.0
		var spin := 0.0
		var pull := 1.0
		if reduced:
			a = JuiceFx.keys(t, [[0.0, 0.0], [0.12, 1.0], [0.48, 1.0], [0.56, 0.0]])
			s = JuiceFx.keys(t, [[0.0, 1.0], [0.48, 1.0], [0.56, 0.8], [1.0, 0.8]])
			pull = 1.0 if t < 0.48 else 0.0
		else:
			var e := JuiceFx.bezier(t, 0.45, 0.05, 0.55, 0.95)
			a = JuiceFx.keys(e, [[0.0, 0.0], [0.08, 1.0], [0.78, 1.0], [0.95, 0.0]])
			s = JuiceFx.keys(e, [[0.0, 0.76], [0.08, 1.0], [0.68, 1.0], [0.78, 0.82], [0.95, 0.04]])
			spin = JuiceFx.keys(e, [[0.0, 0.0], [0.08, 0.0], [0.68, 360.0], [1.0, 360.0]])
			pull = JuiceFx.keys(e, [[0.0, 1.0], [0.68, 1.0], [0.78, 0.0], [1.0, 0.0]])
		var at := c + Vector2.RIGHT.rotated(deg_to_rad(angle + spin)) * _radius * pull
		_card(_materials[i], at, _w * s, a)
	var flash: float = JuiceFx.keys(t, [[0.0, 0.0], [0.48, 0.0], [0.55, 1.0], [0.63, 0.35], [1.0, 0.0]]) if reduced else JuiceFx.keys(JuiceFx.ease_out(t), [[0.0, 0.0], [0.77, 0.0], [0.8, 1.0], [0.84, 0.42], [1.0, 0.0]])
	if flash > 0.0:
		var half := Vector2(FIELD.size.x, FIELD.size.y) * 0.62
		UIKit.draw_clipped(self, _flash(), Rect2(c - half, half * 2.0), FIELD, Color(1, 1, 1, flash))
	if _result:
		var w := minf(_w * 1.28, 145.0)
		if reduced:
			var ra: float = JuiceFx.keys(t, [[0.0, 0.0], [0.9, 0.0], [0.98, 1.0], [1.0, 1.0]])
			_card(_result, c, w * lerpf(0.92, 1.0, ra), ra, 1.0, true)
		else:
			var ra: float = JuiceFx.keys(t, [[0.0, 0.0], [0.95, 0.0], [0.99, 1.0], [1.0, 1.0]])
			var turn: float = JuiceFx.keys(t, [[0.0, 0.0], [0.95, 0.0], [0.99, 1.0], [1.0, 1.0]])
			_card(_result, c, w * lerpf(0.78, 1.0, ra), ra, maxf(0.05, sin(turn * PI / 2.0)), true)

static var _flash_tex: GradientTexture2D

static func _flash() -> GradientTexture2D:
	if _flash_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(185 / 255.0, 244 / 255.0, 1.0, 0.0))
		g.add_point(0.09 / 0.62, Color(233 / 255.0, 253 / 255.0, 1.0, 0.87))
		g.add_point(0.24 / 0.62, Color(185 / 255.0, 244 / 255.0, 1.0, 0.47))
		_flash_tex = GradientTexture2D.new()
		_flash_tex.gradient = g
		_flash_tex.fill = GradientTexture2D.FILL_RADIAL
		_flash_tex.fill_from = Vector2(0.5, 0.5)
		_flash_tex.fill_to = Vector2(1.0, 0.5)
	return _flash_tex
