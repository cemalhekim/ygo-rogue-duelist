class_name Spring
## Damped spring toward a target (handheld design §4, the Balatro movement model): logic sets `target`, the visible
## value eases to it with velocity, overshooting slightly. Works on float, Vector2 or Color values.

var value
var target
var velocity
var stiffness := 260.0
var damping := 20.0
## Reduce Motion (Settings › Display, handheld design §4): every spring sits on its target and kicks do nothing, so
## no movement, tilt or juice plays.
static var reduced := false

func _init(start, k: float = 260.0, d: float = 20.0) -> void:
	value = start
	target = start
	velocity = start * 0
	stiffness = k
	damping = d

func step(dt: float) -> void:
	if reduced:
		value = target
		velocity = target * 0
		return
	dt = minf(dt, 1.0 / 30.0)
	var force = (target - value) * stiffness - velocity * damping
	velocity += force * dt
	value += velocity * dt

## A kick on top of the current motion ("juice"): the value jumps away and springs back.
func kick(amount) -> void:
	if reduced:
		return
	velocity += amount

func settled() -> bool:
	return (target - value).length() < 0.001 if value is Vector2 else absf(target - value) < 0.001
