class_name JuiceEdge
extends JuiceFx
## A heal's green edge (web .fx-edge): the healed player's side of the field (yours from the bottom, theirs from the
## top, 38 % of the height) glows green and fades in 0.9 s, brighter for bigger heals. It sits under the mat, so it
## never tints a card or its numbers.

const FIELD := Rect2(460, 0, 1460, 1080)
const STOPS := [[0.0, Color(60 / 255.0, 1.0, 140 / 255.0, 0.55)], [1.0, Color(60 / 255.0, 1.0, 140 / 255.0, 0.0)]]

var own := true
var peak := 0.35

func _init(player: int, amount: int) -> void:
	super(0.9)
	own = player == 0
	peak = clampf(amount / 3000.0, 0.35, 1.0)

func _draw() -> void:
	var a: float = JuiceFx.keys(JuiceFx.ease_out(k()), [[0.0, 0.0], [0.25, peak], [1.0, 0.0]])
	var h := FIELD.size.y * 0.38
	var r := Rect2(FIELD.position.x, FIELD.end.y - h if own else FIELD.position.y, FIELD.size.x, h)
	JuiceFx.band(self, r, STOPS, own, a)
