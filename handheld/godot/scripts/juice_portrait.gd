class_name JuicePortrait
extends RefCounted
## Portrait Reactions (web juice.js portraitHit / heal / portraitKO; Settings › Effects › Portrait Reactions): a hit
## makes that duelist's figure flinch (2, 3, 5, 7 or 9 px and a third as many degrees by the damage's tier, 0.3-0.46 s),
## a heal makes it bob up 6 px (0.42 s), a lethal blow tips it over (after 0.24 s it leans back, then falls 14° to the
## side and dims to 55 %, and stays so). Reduce Motion: no flinch or bob, and the KO only dims it to 50 %. Also the LP
## count's pulse on a lethal hit (web lethal-hit, 1.13 x for 0.52 s). The poses go to DuelLpBar, which draws the portraits.

const FLINCH := [[0.0, Vector3.ZERO], [0.2, Vector3(-1.0, 1.0 / 3.0, -1.0 / 3.0)], [0.45, Vector3(0.8, -0.25, 0.25)], [0.7, Vector3(-1.0 / 3.0, 0.0, -0.125)], [1.0, Vector3.ZERO]]

var lp_bar: DuelLpBar
## Per side: [{kind, age, life, delay, s}]
var _anims: Array = [[], []]
## Per side: the KO pose once it played ({} standing).
var _down: Array = [{}, {}]

func _init(bar: DuelLpBar) -> void:
	lp_bar = bar

func hit(p: int, tier: int) -> void:
	if GameSettings.reduced_motion():
		return
	var s: float = [2.0, 3.0, 5.0, 7.0, 9.0][clampi(tier, 1, 5) - 1]
	print("juice: portrait flinch p%d" % p)
	_anims[p].append({"kind": "hit", "age": 0.0, "life": 0.26 + tier * 0.04, "delay": 0.0, "s": s})

func heal(p: int) -> void:
	if GameSettings.reduced_motion():
		return
	print("juice: portrait bob p%d" % p)
	_anims[p].append({"kind": "bob", "age": 0.0, "life": 0.42, "delay": 0.0, "s": 6.0})

func knock_out(p: int) -> void:
	print("juice: portrait ko p%d%s" % [p, " (dim only)" if GameSettings.reduced_motion() else ""])
	_anims[p].append({"kind": "ko", "age": 0.0, "life": 0.7, "delay": 0.24, "s": 0.0, "still": GameSettings.reduced_motion()})

func lp_pulse(p: int) -> void:
	_anims[p].append({"kind": "lp", "age": 0.0, "life": 0.52, "delay": 0.0, "s": 0.0})

## The figure stands again (a new duel).
func reset() -> void:
	_anims = [[], []]
	_down = [{}, {}]
	for p in 2:
		lp_bar.set_pose(p, {})

func step(dt: float) -> void:
	for p in 2:
		var off := Vector2.ZERO
		var rot := 0.0
		var alpha := 1.0
		var lp := 1.0
		if not _down[p].is_empty():
			off = _down[p].off
			rot = _down[p].rot
			alpha = _down[p].alpha
		var keep: Array = []
		for a in _anims[p]:
			a.age += dt
			var t: float = clampf((a.age - a.delay) / a.life, 0.0, 1.0)
			match str(a.kind):
				"hit":
					var v: Vector3 = JuiceFx.keys(JuiceFx.ease_out(t), FLINCH)
					off += Vector2(v.x, v.y) * a.s
					rot += deg_to_rad(v.z * a.s)
				"bob":
					off.y += JuiceFx.keys(JuiceFx.ease_out(t), [[0.0, 0.0], [0.35, -a.s], [1.0, 0.0]])
				"lp":
					lp = JuiceFx.keys(JuiceFx.ease_out(t), [[0.0, 1.0], [0.5, 1.13], [1.0, 1.0]])
				"ko":
					var e := JuiceFx.bezier(t, 0.5, 0.0, 0.75, 1.0)
					if a.still:
						alpha = lerpf(1.0, 0.5, e)
					else:
						rot = deg_to_rad(JuiceFx.keys(e, [[0.0, 0.0], [0.25, -4.0], [1.0, 14.0]]))
						off = JuiceFx.keys(e, [[0.0, Vector2.ZERO], [0.25, Vector2(0, -6)], [1.0, Vector2(4, 10)]])
						alpha = JuiceFx.keys(e, [[0.0, 1.0], [0.25, 1.0], [1.0, 0.55]])
					if t >= 1.0:
						_down[p] = {"off": off, "rot": rot, "alpha": alpha}
			if a.age < a.delay + a.life:
				keep.append(a)
		_anims[p] = keep
		var pose := {} if off == Vector2.ZERO and rot == 0.0 and alpha == 1.0 and lp == 1.0 else {"off": off, "rot": rot, "alpha": alpha, "lp": lp}
		lp_bar.set_pose(p, pose)
