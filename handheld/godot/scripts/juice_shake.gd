class_name JuiceShake
extends RefCounted
## Screen Shake (web duel-motion.js shake, Settings › Effects › Screen Shake): the board layer jolts (-s, s/3),
## (s, -2s/3), (-2s/3, s/3) and settles over `duration`, easing out. Only the board moves (DuelJuice applies the
## offset to the mat, its cards and flames): the LP bar, hands, legend, prompts, detail panel and dialogs stay put.
## A newer shake replaces the running one (web: the later animation wins). Reduce Motion and Performance Mode never
## shake (callers check, as the web's do).

const FRAMES := [[0.0, Vector2.ZERO], [0.25, Vector2(-1.0, 1.0 / 3.0)], [0.5, Vector2(1.0, -2.0 / 3.0)], [0.75, Vector2(-2.0 / 3.0, 1.0 / 3.0)], [1.0, Vector2.ZERO]]

var strength := 0.0
var duration := 0.0
var age := 0.0
## Waits before it starts (the finisher's 120 ms freeze-frame).
var delay := 0.0

## `always`: a legendary summon's own jolt, which the web plays without the Screen Shake check.
func start(px: float, seconds: float, wait: float = 0.0, always: bool = false) -> void:
	if not always and not GameSettings.effect_on("shake"):
		return
	strength = px
	print("juice: shake %.0f px %.2f s" % [px, seconds])
	duration = maxf(seconds, 0.01)
	age = 0.0
	delay = wait

## The board's offset this frame.
func step(dt: float) -> Vector2:
	if duration <= 0.0:
		return Vector2.ZERO
	if delay > 0.0:
		delay -= dt
		return Vector2.ZERO
	age += dt
	if age >= duration:
		duration = 0.0
		return Vector2.ZERO
	return (JuiceFx.keys(JuiceFx.ease_out(age / duration), FRAMES) as Vector2) * strength

func active() -> bool:
	return duration > 0.0
