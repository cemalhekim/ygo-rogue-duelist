class_name JuiceDanger
extends Control
## Low LP Warning (web juice.js lpDanger, .fx-danger; Settings › Effects › Low LP Warning): each side of the field
## reddens as that player's LP drains against the most LP they have had this duel — a red gradient from their edge
## (yours from the bottom, theirs from the top) whose strength is lost^1.6 and whose reach grows from 55 % to 100 % of
## 58 % of the height; both ease over 0.9 s when the LP changes. At 1000 LP or less (and at most 15 % of the start) the
## side beats like a heartbeat every 1.14 s (held at .35 under Reduce Motion or Performance Mode) and that LP count
## turns red (DuelLpBar.critical). It sits under the mat,
## under the hands and the LP bar, so it never tints a card or a number.

const FIELD := Rect2(460, 0, 1460, 1080)
const STOPS := [[0.0, Color(225 / 255.0, 10 / 255.0, 32 / 255.0, 0.9)], [0.3, Color(190 / 255.0, 0.0, 28 / 255.0, 0.42)], [0.58, Color(150 / 255.0, 0.0, 22 / 255.0, 0.14)], [1.0, Color(120 / 255.0, 0.0, 20 / 255.0, 0.0)]]
## web @keyframes fx-heartbeat, sampled every 60 ms (steps(1)).
const BEAT := [0.0, 0.409, 0.748, 0.482, 0.187, 0.293, 0.565, 0.583, 0.457, 0.242, 0.062, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

var lp_bar: DuelLpBar
## The most LP each side has had this duel.
var top: Array = [0.0, 0.0]
var _opacity: Array = [0.0, 0.0]
var _reach: Array = [0.55, 0.55]
var critical: Array = [false, false]
var _t := 0.0

func _init(bar: DuelLpBar) -> void:
	lp_bar = bar
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## A new duel (a debug redeal): the highs start again.
func reset() -> void:
	top = [0.0, 0.0]

func _process(dt: float) -> void:
	_t += dt
	var on := GameSettings.effect_on("lp")
	var moving := false
	for p in 2:
		var lp := float(lp_bar.lp[p].target)
		top[p] = maxf(top[p], lp)
		# Before the duel's LP are read there is nothing to warn about.
		var start := maxf(1.0, top[p])
		var lost := clampf(1.0 - lp / start, 0.0, 1.0) if top[p] > 0.0 else 0.0
		var want := pow(lost, 1.6) * 0.9 if on else 0.0
		var reach := 0.55 + 0.45 * lost
		# web transition: opacity .9s ease, transform .9s ease.
		var k := 1.0 - exp(-dt * 4.0)
		if absf(_opacity[p] - want) > 0.002 or absf(_reach[p] - reach) > 0.002:
			_opacity[p] = lerpf(_opacity[p], want, k)
			_reach[p] = lerpf(_reach[p], reach, k)
			moving = true
		var crit: bool = on and top[p] > 0.0 and lp > 0.0 and lp <= minf(1000.0, start * 0.15)
		if crit != critical[p]:
			critical[p] = crit
			moving = true
		lp_bar.set_critical(p, crit)
		# The portrait's rim reddens with the field (web --danger).
		lp_bar.set_danger(p, _opacity[p])
	# Static between LP changes: redrawn while easing and on each heartbeat step (none under Reduce Motion or
	# Performance Mode, where the beat holds still).
	var beat := -1 if GameSettings.still() or not (critical[0] or critical[1]) else int(_t / 0.06) % BEAT.size()
	if moving or beat != _beat:
		_beat = beat
		queue_redraw()

var _beat := -2

func _draw() -> void:
	# Reduce Motion and Performance Mode: no loop, the beat holds at .35 (mobile.css).
	var beat: float = 0.35 if GameSettings.still() else BEAT[int(_t / 0.06) % BEAT.size()]
	for p in 2:
		if _opacity[p] <= 0.002 and not critical[p]:
			continue
		var own := p == 0
		var h: float = FIELD.size.y * 0.58 * _reach[p]
		var r := Rect2(FIELD.position.x, FIELD.end.y - h if own else FIELD.position.y, FIELD.size.x, h)
		JuiceFx.band(self, r, STOPS, own, _opacity[p])
		# The heartbeat: the same gradient over it (web ::after), pulsing.
		if critical[p] and beat > 0.0:
			JuiceFx.band(self, r, STOPS, own, _opacity[p] * beat)
