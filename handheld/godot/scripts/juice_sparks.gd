class_name JuiceSparks
extends JuiceFx
## A heal's sparkles (web juice.js heal, .fx-spark): green sparks rise from the healed player's LP bar, more for bigger
## heals (amount / 300, 4 to 16), one every 40 ms, each 0.7-1.2 s. The LP bars sit along the stage's top edge, so the
## sparks drift down into the field instead of up off the stage (the web's own bar sparks fly up from its bar).

var _sparks: Array = []

func _init(bar: Rect2, amount: int) -> void:
	var n := clampi(roundi(amount / 300.0), 4, 16)
	var longest := 0.0
	for i in n:
		var s := {"from": Vector2(bar.position.x + randf() * bar.size.x, bar.get_center().y), "move": Vector2((randf() - 0.5) * 30.0, 60.0 + randf() * 80.0), "wait": i * 0.04, "life": 0.7 + randf() * 0.5}
		_sparks.append(s)
		longest = maxf(longest, s.wait + s.life)
	super(longest)

func _draw() -> void:
	for s in _sparks:
		var t: float = (age - s.wait) / s.life
		if t < 0.0 or t > 1.0:
			continue
		var e := JuiceFx.ease_out(t)
		var a: float = JuiceFx.keys(e, [[0.0, 0.0], [0.2, 1.0], [1.0, 0.0]])
		var r := 4.5 * lerpf(0.6, 1.2, e)
		var at: Vector2 = s.from + s.move * e
		PixelDraw.disc(self, at, r * 1.8, Color(77 / 255.0, 1.0, 136 / 255.0, 0.35 * a))
		PixelDraw.disc(self, at, r, Color(234 / 255.0, 1.0, 239 / 255.0, a))
