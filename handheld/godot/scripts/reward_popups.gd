class_name RewardPopups
extends Control
## Coin reward pop-ups (web juice.js rewardText, Settings › Effects › Coin Reward Pop-ups): behind the victory's result
## window each reward pops up as "+value label", smallest first, one after another, sized by its share of the largest;
## they drift and fade. None with Reduce Motion or with Coin & Shop Effects or Coin Reward Pop-ups off; at most ten in
## Performance Mode (web lite), thirty otherwise.

var _rows: Array = []
var _live: Array = []
var _t := 0.0
var _step := 0.3
var _top := 1

static func wanted() -> bool:
	return not Spring.reduced and GameSettings.effect_on("coins") and GameSettings.effect_on("coinText")

func _init(rewards: Dictionary) -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label in rewards:
		var v = rewards[label]
		if (v is float or v is int) and v > 0:
			_rows.append([str(label), int(v)])
	_rows.sort_custom(func(a, b): return a[1] > b[1])
	_rows = _rows.slice(0, 10 if GameSettings.lite() else 30)
	_rows.reverse()
	if not _rows.is_empty():
		_top = _rows[-1][1]
		_step = clampf(3.6 / _rows.size(), 0.13, 0.42)

func _process(dt: float) -> void:
	_t += dt
	while not _rows.is_empty() and _t >= _step * _live.size():
		var row: Array = _rows.pop_front()
		var weight := clampf(float(row[1]) / float(maxi(1, _top)), 0.0, 1.0)
		# Around the window, never under it: left or right of the result panel (x 300-1620), anywhere down the stage.
		var x := randf_range(40, 260) if randf() < 0.5 else randf_range(1660, 1880)
		_live.append({"text": "+%s %s" % [_count(int(row[1])), row[0]], "at": Vector2(x, randf_range(160, 960)), "size": int(lerpf(20.0, 56.0, pow(weight, 1.5))), "life": 1.3 + 3.2 * weight, "age": 0.0})
	for p in _live:
		p.age += dt
	queue_redraw()

func _draw() -> void:
	var f := UIKit.font("display")
	for p in _live:
		var k: float = p.age / p.life
		if k >= 1.0:
			continue
		var a := clampf(minf(k / 0.12, (1.0 - k) / 0.3), 0.0, 1.0)
		var at: Vector2 = p.at - Vector2(0, 50.0 * k)
		var w := f.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size).x
		# Kept on the stage: a long label next to the right edge moves in.
		at.x = clampf(at.x - w / 2.0, 16.0, 1904.0 - w)
		draw_string_outline(f, at, p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size, 6, Color(0, 0, 0, 0.8 * a))
		draw_string(f, at, p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size, Color(UIKit.TEXT, a))

static func _count(n: int) -> String:
	var digits := str(n)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return digits + out
