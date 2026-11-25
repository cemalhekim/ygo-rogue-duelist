class_name JuiceFlash
extends JuiceFx
## A hit flash (web .fx-hit-flash): a red-hot radial glow over the field, centred at `y` (15 % for the opponent, 85 %
## for you, 50 % for a finisher, 55 % for a huge summon) that flashes and fades; the white one (.fx-white) is
## PERFECT's. Kept to the field (x 460 on), so the card panel on the left stays readable.

const FIELD := Rect2(460, 0, 1460, 1080)

static var _red: GradientTexture2D
static var _white: GradientTexture2D

var y := 0.7
var white := false
## [[offset, opacity], …]
var frames: Array = []

func _init(at_y: float, opacity_frames: Array, seconds: float, is_white: bool = false, wait: float = 0.0) -> void:
	super(seconds, wait)
	y = at_y
	frames = opacity_frames
	white = is_white

static func texture(is_white: bool) -> GradientTexture2D:
	if is_white:
		if _white == null:
			_white = JuiceFx.glow(Color(1, 1, 1, 0.9), Color(170 / 255.0, 230 / 255.0, 1.0, 0.35), 0.45 / 0.75)
		return _white
	if _red == null:
		_red = JuiceFx.glow(Color(1.0, 230 / 255.0, 220 / 255.0, 0.9), Color(1.0, 40 / 255.0, 40 / 255.0, 0.55), 0.4 / 0.75)
	return _red

func _draw() -> void:
	if not started():
		return
	var a: float = JuiceFx.keys(k(), frames)
	if a <= 0.0:
		return
	# web: an ellipse reaching the farthest corner, transparent from 75 % of it.
	var c := Vector2(FIELD.get_center().x, FIELD.size.y * y)
	var half := Vector2(FIELD.size.x / 2.0, maxf(c.y, FIELD.size.y - c.y)) * sqrt(2.0) * 0.75
	UIKit.draw_clipped(self, texture(white), Rect2(c - half, half * 2.0), FIELD, Color(1, 1, 1, a))
