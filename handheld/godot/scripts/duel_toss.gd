class_name DuelToss
extends Modal
## A coin toss or dice roll (web toss-3d.js play3DToss and duel-presentation.js waitForTossStart): presentation only,
## the engine already rolled. Your own card's toss waits for A ("Press A to start", the web's "Press to start"); a
## relic's toss and the opponent's start at once. The coins flip / the dice tumble for 0.65-1.15 s, land on their
## results in 0.5-0.75 s, and the results show under them (HEADS / TAILS, the number) for 0.85 s (dice 1.1 s). A skips
## ahead: during the roll straight to the landed results, on the results to the end. Nothing else shows meanwhile.
## Time Wizard's coin (cue `wheel`) is its roulette instead (DuelWheel): "Press A to start the wheel spin", the arrow
## spins and stops in the result's half, the result's icon grows and shows for 1.2 s.

signal done

const SIZE := 150.0
static var FIELD := Rect2(DuelBoard.FIELD.position.x, 64, DuelBoard.FIELD.size.x, 950)
## Over the opponent's two rows (the mat's top half), so your monsters and their stat labels stay in view.
const CENTER := Vector2(1188, 283)
const PIPS := [[5], [1, 9], [1, 5, 9], [1, 3, 7, 9], [1, 3, 5, 7, 9], [1, 3, 4, 6, 7, 9]]
## web toss-3d.js coin faces (SVG paths in an 80 x 80 box): the bust on heads, the star on tails.
const HEADS := [Vector2(25, 59), Vector2(54, 59), Vector2(47, 52), Vector2(47, 46), Vector2(52, 43), Vector2(52, 38), Vector2(57, 36), Vector2(52, 29), Vector2(50, 20), Vector2(42, 17), Vector2(33, 19), Vector2(27, 26), Vector2(25, 33), Vector2(27, 40), Vector2(32, 47), Vector2(32, 52)]
const STAR := [Vector2(40, 18), Vector2(46, 33), Vector2(63, 34), Vector2(50, 45), Vector2(54, 62), Vector2(40, 53), Vector2(26, 62), Vector2(30, 45), Vector2(17, 34), Vector2(34, 33)]

var screen: DuelScreen
var coin := true
var results: Array = []
## "start" (waits for A), "rolling", "landing", "result", "over"
var phase := "rolling"
var _age := 0.0
var _rolling := 0.0
var _landing := 0.0
## Per object: {angle (coin turn / die tilt), speed, face (die face shown while rolling)}
var _objects: Array = []
## Time Wizard's roulette, null for an ordinary toss.
var wheel: DuelWheel

static func play(owner: DuelScreen, cue: Dictionary) -> void:
	if owner.closing:
		return
	var t := DuelToss.new(owner, cue)
	owner.push(t)
	print("duel: toss ", cue.get("kind"), " ", t.results, " ", t.phase)
	await t.done
	t.close()

func _init(owner: DuelScreen, cue: Dictionary) -> void:
	screen = owner
	coin = str(cue.get("kind", "")) == "coin"
	for r in cue.get("results", []):
		results.append(1 if coin and int(r) != 0 else 0 if coin else clampi(int(r), 1, 6))
	if results.is_empty():
		results = [1 if coin else 1]
	if coin and cue.get("wheel", false) == true:
		wheel = DuelWheel.new(results[0] == 1)
	var w := maxf(results.size() * (SIZE + 40.0) + 80.0, 480.0)
	# The coins / dice sit between the opponent's hand and the phase row, so every phase pill stays visible; the taller
	# wheel keeps its place below the hand.
	var top := DuelHand.ENEMY_CENTER.y + DuelHand.ENEMY_H / 2.0 + UIKit.PX
	super(DuelWheel.panel_size() + Vector2(60, 0) if wheel else Vector2(w, minf(SIZE + 150.0, DuelBoard.ROW_Y[2] - 8.0 - top)), "")
	card.position = (Vector2(DuelBoard.CENTER.x, CENTER.y) - card.size / 2.0).round()
	card.position.y = maxf(card.position.y, top) if wheel else top
	_rolling = 0.65 + randf() * 0.5
	_landing = 0.52 + randf() * 0.24
	for r in results:
		_objects.append({"angle": randf() * TAU, "speed": (TAU / (0.48 + randf() * 0.36)) * (1.0 if randf() < 0.5 else -1.0), "face": 1 + randi() % 6, "tilt": randf() * TAU})
	phase = "start" if int(cue.get("player", 0)) == 0 and not cue.get("relic") else "rolling"
	if phase == "rolling":
		_begin()
	_legend()

func _begin() -> void:
	phase = "rolling"
	_age = 0.0
	Sfx.play("coinflip" if coin and wheel == null else "diceroll")
	_legend()

func _legend() -> void:
	set_legend([["a", "Start"]] if phase == "start" else [["a", "Skip"]] if phase != "over" else [])

func pad_button(name: String) -> void:
	if name != "a" or is_closing():
		return
	match phase:
		"start":
			Sfx.play("press")
			Pad.rumble(0.3, 0.2, 0.08)
			_begin()
		"rolling", "landing":
			_settle_now()
			phase = "result"
			# The landed result still shows for 0.6 s (A again ends it at once).
			_age = _hold() - 0.6
		"result":
			_finish()

## How long the landed result shows (web: coins 0.85 s, dice 1.1 s, the wheel 1.2 s).
func _hold() -> float:
	return 1.2 if wheel else 0.85 if coin else 1.1

func _settle_now() -> void:
	if wheel:
		wheel.land()
	for i in _objects.size():
		_objects[i].angle = _rest(i)

## The resting angle of object i: the coin with its result face to you, the die square.
func _rest(i: int) -> float:
	return (0.0 if results[i] == 1 else PI) if coin else 0.0

func _finish() -> void:
	if phase == "over":
		return
	phase = "over"
	_legend()
	done.emit()

func _process(dt: float) -> void:
	super(dt)
	if phase == "over":
		return
	if screen.closing:
		_finish()
		return
	_age += dt
	if wheel and phase == "rolling":
		wheel.step(_age)
		if _age >= wheel.duration:
			wheel.land()
			phase = "result"
			_age = 0.0
			Pad.rumble(0.3, 0.2, 0.08)
		return
	match phase:
		"rolling":
			for o in _objects:
				o.angle += o.speed * dt
				o.tilt += dt * 5.0
				if not coin and fmod(_age, 0.09) < dt:
					o.face = 1 + randi() % 6
			if _age >= _rolling:
				phase = "landing"
				_age = 0.0
				for i in _objects.size():
					var o: Dictionary = _objects[i]
					o["from"] = o.angle
					# The shortest way round to the resting angle, at least one more half turn for a coin.
					var to := _rest(i) + TAU * roundf((o.angle - _rest(i)) / TAU)
					if coin and absf(to - o.angle) < PI:
						to += TAU * signf(o.speed)
					o["to"] = to
		"landing":
			var k := clampf(_age / _landing, 0.0, 1.0)
			var ease := 1.0 - pow(1.0 - k, 3.0)
			for i in _objects.size():
				var o: Dictionary = _objects[i]
				o.angle = lerpf(o.from, o.to, ease)
				o.tilt = lerpf(o.tilt, 0.0, 0.2)
				if not coin and k > 0.5:
					o.face = results[i]
			if k >= 1.0:
				_settle_now()
				phase = "result"
				_age = 0.0
				Pad.rumble(0.3, 0.2, 0.08)
		"result":
			if _age >= _hold():
				_finish()

## web .toss-start / the toss overlay: the field dims behind the panel; the rail, the card panel and the bar stay.
func _draw() -> void:
	draw_rect(FIELD, Color("071822", 0.6 * clampf(_shown.value, 0.0, 1.0)))

func _draw_card_frame() -> void:
	card.draw_style_box(UIKit.box(Color("102732", 0.96), 14, Color(1, 1, 1, 0.16)), Rect2(Vector2.ZERO, card.size))
	if wheel:
		wheel.draw(card, card.size.x / 2.0, 24.0, phase in ["result", "over"])
		if phase == "start":
			UIKit.draw_block(card, UIKit.font("text"), Rect2(20, card.size.y - 58, card.size.x - 40, 48), "Click to start the wheel spin" if Pad.desk() else "Press A to start the wheel spin", 28, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		return
	var f := UIKit.font("display")
	for i in results.size():
		var c := Vector2(card.size.x / 2.0 + (i - (results.size() - 1) / 2.0) * (SIZE + 40.0), 30.0 + SIZE / 2.0)
		if coin:
			_draw_coin(c, _objects[i].angle)
		else:
			_draw_die(c, _objects[i])
		var label := ""
		if phase == "start":
			label = ""
		elif phase == "result" or phase == "over":
			label = ("HEADS" if results[i] == 1 else "TAILS") if coin else str(results[i])
		if label != "":
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
			card.draw_string(f, Vector2(c.x - w / 2.0, c.y + SIZE / 2.0 + 58.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.NAME)
	if phase == "start":
		var text := ("Click to start the %s" if Pad.desk() else "Press A to start the %s") % ("coin toss" if coin else "dice roll")
		UIKit.draw_block(card, UIKit.font("text"), Rect2(20, card.size.y - 72, card.size.x - 40, 60), text, 28, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)

## A coin turning about its vertical axis: squeezed by cos(angle), the face you see swaps when it passes edge-on.
func _draw_coin(c: Vector2, angle: float) -> void:
	var sx := cos(angle)
	var s := SIZE / 80.0
	var ink := UIKit.TEXT
	card.draw_set_transform(c, 0.0, Vector2(maxf(absf(sx), 0.06), 1.0))
	PixelDraw.disc(card, Vector2.ZERO, 40.0 * s, Color("8d99a3"))
	PixelDraw.disc(card, Vector2.ZERO, 38.0 * s, Color("26303a"))
	PixelDraw.circle_ring(card, Vector2.ZERO, 38.0 * s, 1, Color("e6eef2"))
	PixelDraw.circle_ring(card, Vector2.ZERO, 33.0 * s, 1, ink)
	var pts := PackedVector2Array()
	for p in (HEADS if sx >= 0.0 else STAR):
		pts.append((p - Vector2(40, 40)) * s * Vector2(1.0 if sx >= 0.0 else -1.0, 1.0))
	pts.append(pts[0])
	PixelDraw.polyline(card, pts, ink, 1)
	card.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## A die tumbling: tilted and squashed while it rolls (its shown face changing), square on its result once landed.
func _draw_die(c: Vector2, o: Dictionary) -> void:
	var squash := Vector2(0.78 + 0.22 * absf(cos(o.angle)), 0.78 + 0.22 * absf(sin(o.angle + 0.7)))
	if phase in ["start", "result", "over"]:
		squash = Vector2.ONE
	card.draw_set_transform(c, o.angle * 0.35 if phase in ["rolling", "landing"] else 0.0, squash)
	var half := SIZE * 0.42
	var box := Rect2(-half, -half, half * 2.0, half * 2.0)
	var sb := UIKit.panel(Color("0c2832", 0.92), 14, Color("a6e5ef"))
	sb.set_border_width_all(3)
	card.draw_style_box(sb, box)
	var face: int = 5 if phase == "start" else int(o.face)
	for n: int in PIPS[face - 1]:
		var col: int = (n - 1) % 3
		var row: int = (n - 1) / 3
		var p := Vector2(-half * 0.55 + col * half * 0.55, -half * 0.55 + row * half * 0.55)
		PixelDraw.disc(card, p, half * 0.15, Color("71d4df", 0.25))
		PixelDraw.circle_ring(card, p, half * 0.15, 1, Color("bceef3"))
	card.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# Desk mode: the whole stage is the toss (a click is A: start the roll, skip to the result, close it).
func pointer_targets() -> Array:
	return [{"id": "toss", "rect": Rect2(0, 0, 1920, 1080)}] if phase != "over" and not is_closing() else []
