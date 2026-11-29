class_name ShopFx
extends Control
## The shop's juice (web juice.js buy / reroll): coins that fly from a bought product to the balance (or from the
## balance into a reroll) along an arc, each driven by its own spring, and a flash where they land.

var _coins: Array = []
var _flash := 0.0
var _flash_at := Vector2.ZERO
var _tex: Texture2D
## Button prompts drawn above the shop's buttons: [[button name, rect, desk token]] (REROLL's LB; its key in desk mode).
var prompts: Array = []

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Above the shelves and buttons by tree order only: windows, the theatre and moments cover it.
	z_index = 0
	_tex = Backend.texture("assets/ui/coins.png")

## `n` coins from `from` to `to`, one after another.
func fly(from: Vector2, to: Vector2, n: int = 6) -> void:
	# web juice.js buy: no coin stream with Reduce Motion, Performance Mode (lite) or Coin & Shop Effects off.
	if GameSettings.still() or not GameSettings.effect_on("coins"):
		return
	for i in n:
		var s := Spring.new(0.0, 90.0, 14.0)
		s.target = 1.0
		_coins.append({"from": from + Vector2(randf_range(-30, 30), randf_range(-30, 30)), "to": to, "s": s, "delay": i * 0.05, "lift": randf_range(120, 220)})

func _process(dt: float) -> void:
	_flash = maxf(0.0, _flash - dt * 2.5)
	var keep: Array = []
	for c in _coins:
		if c.delay > 0.0:
			c.delay -= dt
			keep.append(c)
			continue
		c.s.step(dt)
		if c.s.value < 0.97:
			keep.append(c)
		else:
			_flash = 1.0
			_flash_at = c.to
	_coins = keep
	queue_redraw()

func _draw() -> void:
	for pr in prompts:
		UIKit.draw_binding(self, pr[0], pr[2], pr[1])
	for c in _coins:
		if c.delay > 0.0:
			continue
		var t := clampf(c.s.value, 0.0, 1.0)
		var p: Vector2 = (c.from as Vector2).lerp(c.to, t) - Vector2(0, sin(t * PI) * float(c.lift))
		if _tex:
			PixelArt.rect(self, _tex, Rect2(p - Vector2(18, 18), Vector2(36, 36)), Color(1, 1, 1, 1.0 - t * 0.3))
	if _flash > 0.0:
		PixelDraw.disc(self, _flash_at, 30.0 + (1.0 - _flash) * 40.0, Color(0.75, 1.0, 0.85, 0.35 * _flash))
