class_name DuelEnd
extends Control
## The end of the duel (web completeDuel): a lost duel shows the DEFEAT overlay ("DUEL LOST" / "DEFEAT"), a won one
## holds a beat; then the run records it through the campaign "finish" command (winner, your LP, the end reason and the
## engine's summary events), exactly as the web sends it, and the engine duel is dropped. A minimal result line
## follows (the full result and reward screens arrive later): the coins a win earned (web victory receipt total), A to
## continue. Surrender (web "Confirm surrender") ends the duel the same way as a loss.

## The run moved on (web completeDuel's routing after "finish"): `to` is "title" (a secret challenge) or "next" (the
## run's next stage); `note` a toast for the next screen (a beaten relicless challenge).
signal done(to: String, note: String)

## Columns 3 to 7 of the mat with a margin: the phase row's full width.
const BAND := Rect2(845, 340, 690, 260)

var session: DuelSession
var winner := -1
## "", "defeat" / "won" (overlay), "saving", "failed" (A tries again), "result"
var stage := ""
var result_text := ""
var _route := "next"
var _note := ""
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
	await get_parent().wait(1.55 if who != 0 else 1.15)
	await _record()

## web completeDuel: the summary events, then "finish". The routing reads the run after the command, with the
## relicless flag taken before it (a won relicless challenge hands the run back: shop, with its toast). Rewards depend
## on the summary, so a failed read is retried once, then reported and offered again with A — never sent empty.
func _record() -> void:
	stage = "saving"
	var lp: Array = session.snap.get("lp", [0, 0])
	var fin = session.snap.get("finished")
	var events = await Backend.duel("summary")
	if not events is Array and not _quitting():
		events = await Backend.duel("summary")
	# The game is closing (the host already left): nothing more is asked or reported; the run resumes the duel.
	if _quitting():
		return
	if not events is Array:
		push_error("Duel summary could not be read: " + Backend.last_error)
		result_text = "The duel summary could not be read, so the result is not recorded yet: " + Backend.last_error
		stage = "failed"
		return
	if session.unsaved:
		# A debug duel (probe duel:custom) is not the run's duel: nothing is recorded.
		result_text = "Debug duel: nothing recorded."
		_route = "title"
		stage = "result"
		return
	var relicless := str(session.run().get("secret_challenge", "")) == "relicless"
	await Game.command("finish", {"winner": winner, "lp": int(lp[0]) if lp.size() > 0 else 0, "reason": int(fin.get("reason", 0)) if fin is Dictionary else 0, "events": events})
	if _quitting():
		return
	if not Game.last_ok:
		push_error("Duel result could not be recorded: " + Game.last_error)
		result_text = "The duel result could not be recorded: " + Game.last_error
		stage = "failed"
		return
	await Backend.duel("destroy")
	var secret := str(session.run().get("secret_challenge", "")) not in ["", "<null>"]
	_route = "title" if secret else "next"
	_note = "Angry Grandpa is beaten! Your run continues with your relics." if relicless and not secret else ""
	result_text = "+%s coins" % _thousands(int(session.run().get("last_gold", 0))) if winner == 0 else ""
	stage = "result"

## The game is closing: the host answers nothing more (Backend.shutdown), so a failed read is no error.
func _quitting() -> bool:
	var screen = get_parent()
	return Backend._stopping or not is_instance_valid(screen) or screen.get("closing") == true

static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out

func legend() -> Array:
	if stage == "failed":
		return [["a", "Try again"]]
	return [["a", "Continue"]] if stage == "result" else []

func pad_button(name: String) -> void:
	if name != "a":
		return
	if stage == "failed":
		Sfx.play("press")
		_record()
	elif stage == "result":
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		stage = "left"
		done.emit(_route, _note)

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
	var cx := BAND.get_center().x
	if lost:
		# An opaque band behind the title over the whole phase row (columns 3 to 7, 850-1530), so no phase pill shows
		# through or beside it; the piles' labels in columns 2 and 8 stay whole.
		draw_rect(BAND, Color(0.06, 0.0, 0.02, 0.96 * a))
		UIKit.draw_outlined(self, f, "DUEL LOST", cx, 400, 1200, 46, Color(1.0, 0.75, 0.75, a), 46)
		draw_rect(Rect2(cx - 280, 430, 560, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
		UIKit.draw_outlined(self, f, "DEFEAT", cx, 540, 1200, 120, Color(1.0, 0.33, 0.3, a), 120)
		draw_rect(Rect2(cx - 280, 570, 560, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
	if stage in ["result", "failed"] and result_text != "":
		# Between the Graveyard columns (2 and 8) so no pile label is cut; a win's box spans the whole phase row so no
		# pill is left beside it.
		var box := Rect2(BAND.position.x, 640 if lost else 400, BAND.size.x, 130)
		draw_style_box(UIKit.panel(Color(0.03, 0.08, 0.11, 0.95), 18, Color(1.0, 0.84, 0.3, 0.7)), box)
		UIKit.draw_block(self, f, box.grow(-24), result_text, 56, UIKit.GOLD if not lost else UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
