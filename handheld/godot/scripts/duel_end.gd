class_name DuelEnd
extends Control
## The end of the duel (web completeDuel): a lost duel shows the DEFEAT overlay ("DUEL LOST" / "DEFEAT"), a won one
## holds a beat; then the run records it through the campaign "finish" command (winner, your LP, the end reason and the
## engine's summary events), exactly as the web sends it, and the engine duel is dropped. A minimal result line
## follows (the full result and reward screens arrive later): the coins a win earned (web victory receipt total), A to
## continue. Surrender (web "Confirm surrender") ends the duel the same way as a loss.

## The run moved on: `to_title` when the duel was a secret challenge (web: back to the title).
signal done(to_title: bool)

var session: DuelSession
var winner := -1
## "", "defeat" (overlay), "saving", "result"
var stage := ""
var result_text := ""
var _shown := Spring.new(0.0, 160.0, 18.0)
var _t := 0.0

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40
	visible = false

func active() -> bool:
	return stage != ""

func finish(who: int) -> void:
	if winner >= 0:
		return
	winner = who
	visible = true
	stage = "defeat" if who != 0 else "won"
	_shown.target = 1.0
	Sfx.play("open")
	Pad.rumble(0.5, 0.5, 0.2)
	# web: the DEFEAT overlay plays 1.4 s (+150 ms); a win waits 1150 ms.
	await get_tree().create_timer(1.55 if who != 0 else 1.15).timeout
	stage = "saving"
	var lp: Array = session.snap.get("lp", [0, 0])
	var fin = session.snap.get("finished")
	var events = await Backend.duel("summary")
	var secret := str(session.run().get("secret_challenge", "")) not in ["", "<null>"]
	await Game.command("finish", {"winner": who, "lp": int(lp[0]) if lp.size() > 0 else 0, "reason": int(fin.get("reason", 0)) if fin is Dictionary else 0, "events": events if events is Array else []})
	await Backend.duel("destroy")
	if not Game.last_ok:
		result_text = "The duel result could not be saved: " + Game.last_error
	elif who == 0:
		result_text = "+%s coins" % _thousands(int(session.run().get("last_gold", 0)))
	else:
		result_text = ""
	stage = "result"
	set_meta("secret", secret)

static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

func legend() -> Array:
	return [["a", "Continue"]] if stage == "result" else []

func pad_button(name: String) -> void:
	if stage == "result" and name == "a":
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		stage = "left"
		done.emit(bool(get_meta("secret", false)))

func _process(dt: float) -> void:
	_t += dt
	_shown.step(dt)
	if visible:
		queue_redraw()

func _draw() -> void:
	var a := clampf(_shown.value, 0.0, 1.0)
	var lost := winner != 0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.0, 0.02, 0.62 * a) if lost else Color(0.0, 0.04, 0.06, 0.45 * a))
	var f := UIKit.font("display")
	var cx := 1171.0
	if lost:
		UIKit.draw_outlined(self, f, "DUEL LOST", cx, 400, 1200, 46, Color(1.0, 0.75, 0.75, a), 46)
		draw_rect(Rect2(cx - 300, 430, 600, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
		UIKit.draw_outlined(self, f, "DEFEAT", cx, 540, 1200, 120, Color(1.0, 0.33, 0.3, a), 120)
		draw_rect(Rect2(cx - 300, 570, 600, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
	if stage == "result" and result_text != "":
		var box := Rect2(cx - 420, 640 if lost else 420, 840, 150)
		draw_style_box(UIKit.panel(Color(0.03, 0.08, 0.11, 0.95), 18, Color(1.0, 0.84, 0.3, 0.7)), box)
		UIKit.draw_block(self, f, box.grow(-24), result_text, 56, UIKit.GOLD if not lost else UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
