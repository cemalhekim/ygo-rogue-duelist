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
	return not GameSettings.reduced_motion() and GameSettings.effect_on("coins") and GameSettings.effect_on("coinText")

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

## The column right of the result window (it spans x 300-1620), a dark panel over the board: one row per pop-up, top
## to bottom, so none overlaps another, the window, the board's labels or the card text on the left.
const COLUMN := Rect2(1636, 120, 268, 860)
const ROW := 86.0

func _process(dt: float) -> void:
	_t += dt
	while not _rows.is_empty() and _t >= _step * _live.size():
		var row: Array = _rows.pop_front()
		var weight := clampf(float(row[1]) / float(maxi(1, _top)), 0.0, 1.0)
		var slot := _live.size() % int(COLUMN.size.y / ROW)
		_live.append({"text": "+%s %s" % [_count(int(row[1])), row[0]], "at": Vector2(COLUMN.position.x, COLUMN.position.y + slot * ROW), "size": int(lerpf(22.0, 40.0, pow(weight, 1.5))), "life": 1.3 + 3.2 * weight, "age": 0.0})
	for p in _live:
		p.age += dt
	queue_redraw()

func _draw() -> void:
	var f := UIKit.font("display")
	# The column is a dark panel (faded in over 0.25 s, kept while the result is up): it lies over the board's pile
	# labels (Extra, Graveyard, Banished), which would otherwise show through the fading labels.
	draw_rect(COLUMN.grow(8), Color(UIKit.INK, 0.94 * clampf(_t / 0.25, 0.0, 1.0)))
	for p in _live:
		var k: float = p.age / p.life
		if k >= 1.0:
			continue
		var a := clampf(minf(k / 0.12, (1.0 - k) / 0.3), 0.0, 1.0)
		# The whole label in its row: wrapped and shrunk to fit (never below 18 px), drifting up a little as it fades.
		var box := Rect2(p.at - Vector2(0, 14.0 * k), Vector2(COLUMN.size.x, ROW - 8.0))
		UIKit.draw_block(self, f, box, p.text, p.size, Color(UIKit.TEXT, a), HORIZONTAL_ALIGNMENT_LEFT, false, 18)

static func _count(n: int) -> String:
	var digits := str(n)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return digits + out
