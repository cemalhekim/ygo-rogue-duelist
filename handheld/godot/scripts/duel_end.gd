class_name DuelEnd
extends Control
## The end of the duel (web completeDuel): a lost duel shows the DEFEAT overlay ("DUEL LOST" / "DEFEAT"), a won one
## holds a beat; then the run records it through the campaign "finish" command (winner, your LP, the end reason and the
## engine's summary events), exactly as the web sends it, and the engine duel is dropped. The result screen follows
## (DuelResult: who won and why, turn, LP, a win's coins and reward lines), A continues to the run's next stage.
## Surrender (web "Confirm surrender") ends the duel the same way as a loss.

## The run moved on (web completeDuel's routing after "finish"): `to` is "title" (a secret challenge) or "next" (the
## run's next stage); `note` a toast for the next screen (a beaten relicless challenge).
signal done(to: String, note: String)

## The phase row's pills (DP to EP) with a 6-px margin, so none shows beside the band; the pile labels in columns 2
## and 8 stay clear.
static var BAND := Rect2(DuelBoard.phase_rect(0).position.x - 6.0, 340, DuelBoard.phase_rect(5).end.x - DuelBoard.phase_rect(0).position.x + 12.0, 260)

var session: DuelSession
var winner := -1
## "", "defeat" / "won" (overlay), "saving", "failed" (A tries again), "result"
var stage := ""
var result_text := ""
var result: DuelResult
var _names: Array = ["", ""]
var _route := "next"
var _note := ""
var _shown := Spring.new(0.0, 160.0, 18.0)
## When the result window opened: A is taken only after MIN_UP s (an A mashed for the finishing blow never continues).
var _shown_at := 0
const MIN_UP := 0.4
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
	# The run moves on once the result is recorded (its opponent is the next one then): the names are taken now.
	_names = [DisplayNames.of(str(DuelLook.own().get("name", "You"))), DisplayNames.of(DuelLook.opponent_name())]
	visible = true
	stage = "defeat" if who != 0 else "won"
	_shown.target = 1.0
	Sfx.play("open")
	Pad.rumble(0.5, 0.5, 0.2)
	# web duelFinish → defeatVoice: a lost duel's voice line, 0.2 s in.
	if who != 0:
		get_parent().after(0.2, DuelJuice.defeat_voice)
	# web: the DEFEAT overlay plays 1.4 s (+150 ms); a win waits 1150 ms.
	await get_parent().wait(1.55 if who != 0 else 1.15)
	await _record()

## web completeDuel: the summary events, then "finish". The routing reads the run after the command, with the
## relicless flag taken before it (a won relicless challenge hands the run back: shop, with its toast). Rewards depend
## on the summary, so a failed read is retried once, then reported and offered again with A — never sent empty.
func _record() -> void:
	stage = "saving"
	if result:
		result.queue_free()
		result = null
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
		_show("failed", {"failed": result_text})
		return
	if session.unsaved:
		# A debug duel (probe duel:custom) is not the run's duel: nothing is recorded.
		result_text = "Debug duel: nothing recorded."
		_route = "title"
		_show("result", {"debug": result_text})
		return
	_relicless = str(session.run().get("secret_challenge", "")) == "relicless"
	await Game.command("finish", {"winner": winner, "lp": int(lp[0]) if lp.size() > 0 else 0, "reason": int(fin.get("reason", 0)) if fin is Dictionary else 0, "events": events})
	if _quitting():
		return
	if not Game.last_ok:
		push_error("Duel result could not be recorded: " + Game.last_error)
		result_text = "The duel result could not be recorded: " + Game.last_error
		_show("failed", {"failed": result_text})
		return
	await _recorded(_relicless)

## Whether the duel being recorded was the relicless challenge, taken before "finish" clears it; kept for a retry
## that finds the result already processed.
var _relicless := false

## The run has the result: the engine duel goes, the result screen shows the rewards and where A leads.
func _recorded(relicless: bool) -> void:
	# web completeDuel: track('defeat') as soon as the loss is recorded.
	if winner != 0:
		Music.play("defeat")
	await Backend.duel("destroy")
	var secret := str(session.run().get("secret_challenge", "")) not in ["", "<null>"]
	_route = "title" if secret else "next"
	_note = "Angry Grandpa is beaten! Your run continues with your relics." if relicless and not secret else ""
	result_text = "+%s coins" % _thousands(int(session.run().get("last_gold", 0))) if winner == 0 else ""
	var run := session.run()
	_show("result", {"ends": str(run.get("stage", "")) == "gameover", "gold": int(run.get("last_gold", 0)), "deck_min": int(run.get("last_deck_minimum_increase", 0)) if run.get("last_deck_minimum_increase") != null else 0, "bests": run.get("personal_bests", []) if run.get("personal_bests") is Array else [], "rows": DuelResult.reward_rows(run) if winner == 0 else []})

## Try again after a failed "finish": the run is read again first (select-slot), so a result the campaign already
## processed before failing routes onward instead of being refused as "Result already processed". A slot left without a
## run means the result ended the run (its history is written): the title follows.
func _retry() -> void:
	stage = "saving"
	await Game.command("select-slot", int(RouteRules.num(Game.state.get("activeSlot"))), true)
	if _quitting():
		return
	if not Game.last_ok or not Game.state.get("run") is Dictionary:
		stage = "left"
		done.emit("title", "")
	elif str(session.run().get("stage", "")) != "duel":
		await _recorded(_relicless)
	else:
		await _record()

## The result screen with the duel's head (who won, why, turn, LP) and `extra` (rewards, or a failure / debug note).
func _show(to: String, extra: Dictionary) -> void:
	if result:
		result.queue_free()
	var lp: Array = session.snap.get("lp", [0, 0])
	var data := {"won": winner == 0, "reason": DuelResult.reason_text(winner, session.snap.get("finished")), "turn": session.display_turn(), "lp": [int(lp[0]) if lp.size() > 0 else 0, int(lp[1]) if lp.size() > 1 else 0], "names": _names}
	data.merge(extra, true)
	# The coin reward pop-ups play behind a won duel's result window (web showVictoryReceipt → rewardText).
	if to == "result" and data.get("won", false) and RewardPopups.wanted() and session.run().get("last_rewards") is Dictionary:
		add_child(RewardPopups.new(session.run().last_rewards))
	result = DuelResult.new(data)
	add_child(result)
	Sfx.play("open")
	Pad.lock()
	_shown_at = Time.get_ticks_msec()
	stage = to
	get_parent()._update_legend()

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
	var list: Array = []
	if stage == "failed":
		list = [["a", "Try again"], ["b", "Main menu"]]
	elif stage == "result":
		list = [["a", "Continue"]]
	if result and result.pages() > 1 and stage in ["failed", "result"]:
		var paging: Array = []
		if result.page > 0:
			paging.append("lt")
		if result.page < result.pages() - 1:
			paging.append("rt")
		if not paging.is_empty():
			list.append([paging, "Page"])
	return list

func pad_button(name: String) -> void:
	if name in ["lt", "rt"] and result and stage in ["failed", "result"]:
		if result.turn(1 if name == "rt" else -1):
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			get_parent()._update_legend()
		return
	if stage in ["failed", "result"] and Time.get_ticks_msec() - _shown_at < MIN_UP * 1000:
		return
	if name == "b" and stage == "failed":
		# The run keeps the duel: Continue resumes it (and records the result then).
		Sfx.play("back")
		stage = "left"
		done.emit("title", "")
		return
	if name != "a":
		return
	if stage == "failed":
		Sfx.play("press")
		result.press()
		_retry()
	elif stage == "result":
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		result.press()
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
		# An opaque band behind the title over the whole phase row (every pill, columns 3 to 7), so no phase pill shows
		# through or beside it; the piles' labels in columns 2 and 8 stay whole.
		draw_rect(BAND, Color(0.06, 0.0, 0.02, 0.96 * a))
		UIKit.draw_outlined(self, f, "DUEL LOST", cx, 400, 1200, 46, Color(1.0, 0.75, 0.75, a), 46)
		draw_rect(Rect2(cx - 280, 430, 560, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
		UIKit.draw_outlined(self, f, "DEFEAT", cx, 540, 1200, 120, Color(1.0, 0.33, 0.3, a), 120)
		draw_rect(Rect2(cx - 280, 570, 560, 3), Color(1.0, 0.4, 0.4, 0.8 * a))
