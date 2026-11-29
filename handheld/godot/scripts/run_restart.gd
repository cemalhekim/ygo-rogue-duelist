class_name RunRestart
extends Control
## The hidden run restart for keyboards (web mobile.js run.restart, user 2026-11-15): hold the run.restart key (R) for
## 3 seconds to start the run again with the same duelist, variant and level in the same slot (campaign "restart-run").
## Only until the first duel ends (web canRestartRun / backend restartable: first loop, round 0, not game over or
## complete, no secret challenge, not a tag run). Desk mode only. Releasing the key, a pad input or the window losing
## the focus cancels. While held, a panel above the legend fills a bar, so the restart never fires unseen.
## A screen of the web's scopes (draft, routes, duel) adds one, calls press() from hotkey("run.restart") and release()
## from hotkey_release("run.restart"), shows legend_entry() while allowed(), and listens to `restarted` (main routes
## the fresh run as after "new"). While "restart-run" is awaited (`busy`) Pad stays locked, so the host screen takes
## no other input. Holding is cancelled once the host commits to something (its `busy`, a `reel` playing).

signal restarted

const HOLD := 3.0
const PANEL := Rect2(660, 838, 600, 132)
## The input lock while "restart-run" is awaited: the request watchdog's reply limit (Backend.REPLY_S) and a margin.
const LOCK_MS := 25000

var holding := false
var busy := false
var _t := 0.0
## The physical key that started the hold (Pad.last_key): the hold ends as soon as it is no longer down, even if its
## release never reached the screen. 0 = not known (the hold then ends only by release()).
var _code := 0

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 70

## web canRestartRun() for the run in hand.
static func allowed() -> bool:
	var r = Game.state.get("run")
	if not r is Dictionary:
		return false
	return not r.get("loop") and int(r.get("round") if r.get("round") != null else 0) == 0 \
		and not str(r.get("stage", "")) in ["gameover", "complete"] and not r.get("secret_challenge") \
		and r.get("history_mode") != "tag"

## The desk-only legend entry: empty when the run cannot be restarted, or when the host refuses the press now (`ok`
## false: the route map while a duel is committed or the opponents deal in, the duel while it is not live).
static func legend_entry(ok: bool = true) -> Array:
	return [["", "Hold: restart run", "hk:run.restart"]] if ok and allowed() else []

func press() -> void:
	if holding or busy or not Pad.desk() or not allowed():
		return
	holding = true
	_t = 0.0
	_code = Pad.last_key.physical_keycode if Pad.last_key != null else 0
	queue_redraw()

func release() -> void:
	if holding:
		holding = false
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release()
	# Freed while waiting (the game quit, the screen swapped): the lock is not left behind.
	elif what == NOTIFICATION_PREDELETE and busy:
		Pad.unlock()

func _process(dt: float) -> void:
	if not holding:
		return
	# A pad input, a window opening over the screen (its key release would not reach the screen), the key no longer
	# held, or the screen committing to something (a duel starting: its cut-in, a command in flight) cancels.
	var host := get_parent()
	if not Pad.desk() or Pad.top_layer() != host or host.get("busy") == true or host.get("reel") != null \
			or (_code != 0 and not Pad.key_held(_code)):
		release()
		return
	_t += dt
	queue_redraw()
	if _t >= HOLD:
		holding = false
		_restart()

func _restart() -> void:
	if not allowed():
		queue_redraw()
		return
	# While the backend restarts the run the host screen takes no input (pad, keys, mouse): one lock for the wait (as
	# long as the request watchdog lets a reply take), released when the command returns, success or failure.
	busy = true
	Pad.lock(LOCK_MS)
	queue_redraw()
	await Game.command("restart-run", null, true)
	busy = false
	Pad.unlock()
	queue_redraw()
	if not Game.last_ok:
		Game.notice.emit(Game.last_error if Game.last_error != "" else "The run could not be restarted.")
		return
	Game.notice.emit("Run restarted.")
	restarted.emit()

func _draw() -> void:
	if not holding and not busy:
		return
	draw_style_box(UIKit.box(Color("0d2029"), 18, Color(1, 1, 1, 0.14)), PANEL)
	var d := UIKit.font("display")
	var head := "Restarting the run…" if busy else "Restart the run"
	var hw := d.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.D_S).x
	draw_string(d, Vector2(PANEL.get_center().x - hw / 2.0, PANEL.position.y + 48), head, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.D_S, UIKit.TEXT)
	var bar := Rect2(PANEL.position.x + 40, PANEL.position.y + 66, PANEL.size.x - 80, 18)
	PixelDraw.bar(self, bar, 1.0 if busy else clampf(_t / HOLD, 0.0, 1.0), UIKit.PRIMARY)
	var line := "Same duelist, variant and level" if busy else "Hold %s for 3 seconds · let go to cancel" % Wording.desk_name("hk:run.restart")
	UIKit.draw_block(self, UIKit.font("text"), Rect2(PANEL.position.x + 30, PANEL.position.y + 92, PANEL.size.x - 60, 32), line, UIKit.T_S, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
