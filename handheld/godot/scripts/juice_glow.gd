class_name JuiceGlow
extends JuiceFx
## A duelist's signature monster landing (web signature-summon cue; Settings › Effects › Summon Cut-ins): its zone
## flares cyan (#75e7ff, a 24 px glow) and settles in 0.62 s. The glow rings the zone, so the card stays readable.

var zone := Rect2()
var _sb := StyleBoxFlat.new()

func _init(rect: Rect2) -> void:
	super(0.62)
	zone = rect

func _draw() -> void:
	var a: float = JuiceFx.keys(JuiceFx.ease_out(k()), [[0.0, 0.0], [0.5, 1.0], [1.0, 0.0]])
	if a <= 0.0:
		return
	_sb.bg_color = Color(0, 0, 0, 0)
	_sb.set_corner_radius_all(6)
	_sb.set_border_width_all(3)
	_sb.border_color = Color(117 / 255.0, 231 / 255.0, 1.0, a)
	_sb.shadow_color = Color(117 / 255.0, 231 / 255.0, 1.0, 0.8 * a)
	_sb.shadow_size = 24
	draw_style_box(_sb, zone.grow(5.0))
