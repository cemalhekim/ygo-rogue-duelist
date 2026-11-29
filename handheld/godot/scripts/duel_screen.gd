class_name DuelScreen
extends Control
## The duel (web screen "duel", renderDuel): the card panel on the left, the LP bar, the mat with both sides' zones
## and piles, the phase bar and both hands. It starts the run's duel (or resumes a saved one) through DuelSession and
## plays it through DuelFlow (CPU turns, automatic answers, cues) to the end.
## Pad while you hold your Main or Battle Phase prompt: D-pad moves (hand: left/right in card order, wrapping;
## elsewhere the nearest place in a 90° cone), A on a card opens its action menu (legal actions + Inspect), A on a
## public pile lists it, X inspects, Y (or B) takes the phase bar, RB jumps between hand and field, hold LT peeks at the
## Graveyards and banished piles (RT pages while held), Start opens Options (Save / Menu, Surrender). Any other prompt
## you hold opens its answer window (DuelPrompts); during the CPU's turn and while answers resolve nothing acts.

signal left
signal failed(message: String)
## The duel is over and recorded: `to` "title" (a secret challenge) or "next" (the run's next stage), `note` a toast
## for the next screen; `won` whether you won.
signal finished(to: String, note: String, won: bool)
## Desk mode: the run was restarted (RunRestart, hold R); main shows the fresh run.
signal restarted

var resume := false
var session := DuelSession.new()
var board: DuelBoard
var hand: DuelHand
var lp_bar: DuelLpBar
var detail: DuelDetail
var rail: DuelRail
var peek: DuelPeek
var fx: DuelFx
var ending: DuelEnd
var focus := DuelFocus.new()
var actions := DuelActions.new()
var flow: DuelFlow
var motion: DuelMotion
var places: DuelPlaces
var commands: DuelCommands
var chain: DuelChain
## Desk mode (DuelInput, DuelDrag): the hand and attack drags, the hold-R restart.
var drag: DuelDrag
var restart: RunRestart
var legend: Legend
var modals: Array[Modal] = []
var busy := true
var _has_focus := false
var _toast: Toast
var _bg: DuelBackdrop
var _frame: Control
var _loading: Control
var _in := Spring.new(0.0, 150.0, 19.0)
var _frame_pos := Spring.new(Vector2.ZERO, 420.0, 30.0)
var _frame_size := Spring.new(Vector2.ZERO, 420.0, 30.0)
var _legend_now: Array = []
var _t := 0.0
## The game is closing (drain): nothing waits any more.
var closing := false
var _timers: Array[Timer] = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_to_group("drain_on_close")
	_bg = DuelBackdrop.new()
	add_child(_bg)
	lp_bar = DuelLpBar.new()
	lp_bar.session = session
	board = DuelBoard.new()
	board.session = session
	hand = DuelHand.new()
	hand.session = session
	detail = DuelDetail.new()
	rail = DuelRail.new()
	fx = DuelFx.new()
	chain = DuelChain.new(self)
	for n in [lp_bar, board, chain, hand, detail, rail, fx]:
		add_child(n)
	focus.board = board
	focus.hand = hand
	focus.rail = rail
	actions.session = session
	places = DuelPlaces.new(self)
	commands = DuelCommands.new(self)
	motion = DuelMotion.new(self)
	flow = DuelFlow.new(self)
	drag = DuelDrag.new(self)
	add_child(drag)
	restart = RunRestart.new()
	restart.restarted.connect(restarted.emit)
	add_child(restart)
	_frame = Control.new()
	_frame.size = Vector2(1920, 1080)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.z_index = 20
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	peek = DuelPeek.new()
	peek.session = session
	add_child(peek)
	ending = DuelEnd.new()
	ending.session = session
	ending.done.connect(func(to: String, note: String): finished.emit(to, note, ending.winner == 0))
	add_child(ending)
	_loading = Control.new()
	_loading.size = Vector2(1920, 1080)
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.draw.connect(_draw_loading)
	add_child(_loading)
	_toast = Toast.new()
	add_child(_toast)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	_set_shown(0.0)
	session.changed.connect(_on_changed)
	session.save_failed.connect(toast)
	_start()

## web startDuel: the engine duel from the saved setup; a failure (new or resumed duel) retries once as a resume on a
## fresh engine, a second one returns to the map with the reason. Then the loop plays (the CPU may open).
func _start() -> void:
	var ok := await session.start(resume)
	if not ok:
		print("Duel start failed, retrying as a resume on a fresh engine: ", session.error)
		ok = await session.start(true, true)
	if not ok:
		failed.emit("Duel could not start: " + (session.error if session.error != "" else "unknown error"))
		return
	_loading.visible = false
	_bg.show_scene()
	rail.refresh()
	lp_bar.refresh(true)
	board.refresh(true)
	hand.refresh(true)
	if not resume:
		toast("Coin toss: tails - opponent starts." if int(session.run().get("first_player", 0)) == 1 else "Coin toss: heads - you start.")
	focus.set_key("h:0" if not hand.own.is_empty() else "")
	if focus.key == "":
		focus.settle()
	_in.target = 1.0
	Pad.lock()
	_apply_focus(true)
	flow.begin()

## Waits on a Timer child (tracked), never a SceneTree timer: when the game closes, drain() fires them all.
func wait(seconds: float) -> void:
	if closing:
		return
	var t := _timer(seconds)
	await t.timeout
	t.queue_free()

## Calls `callback` after `seconds` (a tracked Timer child; at once once the game is closing).
func after(seconds: float, callback: Callable) -> void:
	if closing:
		callback.call()
		return
	var t := _timer(seconds)
	t.timeout.connect(func():
		callback.call()
		t.queue_free())

func _timer(seconds: float) -> Timer:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = maxf(seconds, 0.001)
	t.timeout.connect(func(): _timers.erase(t))
	_timers.append(t)
	add_child(t)
	t.start()
	return t

## The game is closing (Backend.shutdown calls this after answering every request still on its way): the waits fire
## at once and later ones do not wait, so the duel's loop and cue player run to their end instead of being left
## suspended at exit.
func drain() -> void:
	closing = true
	for i in 100:
		if _timers.is_empty():
			break
		for t in _timers.duplicate():
			_timers.erase(t)
			if is_instance_valid(t):
				t.stop()
				t.timeout.emit()

func toast(text: String) -> void:
	_toast.show_text(text)

## A change outside the loop (a resume, a debug redeal): every part reads the snapshot. The loop reads it itself.
func _on_changed() -> void:
	if (busy and _loading.visible) or flow.running:
		return
	sync()

## Every part reads the snapshot; the focus stays or moves to the nearest place.
func sync() -> void:
	places.forget()
	rail.refresh()
	lp_bar.refresh()
	board.refresh()
	hand.refresh()
	focus.settle()
	commands.glow()
	_apply_focus()

func stalled() -> void:
	_update_legend()
	commands.stalled()

## The loop sent an answer: menus close, the focus and the legend go quiet until the next prompt is yours.
func answered() -> void:
	busy = true
	for m in modals.duplicate():
		if m is DuelActionMenu or m is DuelPhaseBar or m is DuelPromptUI or m is DuelPileDialog or m is CardDialog:
			m.close()
	commands.glow()
	hand.focus = -1
	hand.layout()
	_update_legend()

## The duel ended (or you surrendered): the result, then the run records it.
func finish(winner: int) -> void:
	flow.ended = true
	busy = true
	commands.glow()
	hand.focus = -1
	hand.layout()
	for m in modals.duplicate():
		m.close()
	_update_legend()
	await ending.finish(winner)
	_update_legend()

func _set_shown(v: float) -> void:
	detail.position.x = lerpf(-DuelDetail.AREA.size.x - 20.0, 0.0, v)
	rail.position.x = lerpf(-DuelRail.AREA.end.x - 20.0, 0.0, v)
	lp_bar.position.y = lerpf(-90.0, 0.0, v)
	board.modulate.a = clampf(v * 1.4, 0.0, 1.0)
	board.scale = Vector2.ONE * lerpf(0.92, 1.0, clampf(v, 0.0, 1.0))
	board.pivot_offset = DuelBoard.CENTER

func _process(dt: float) -> void:
	_t += dt
	if not _in.settled():
		_in.step(dt)
		_set_shown(_in.value)
	_frame_pos.step(dt)
	_frame_size.step(dt)
	_frame.queue_redraw()
	# A release swallowed by the input lock still closes the peek.
	if peek.open and not Pad.held("lt"):
		pad_release("lt")

## Puts the hand lift, the gliding frame and the panel on the focused place (no lift while the duel runs).
func _apply_focus(instant: bool = false) -> void:
	hand.focus = focus.hand_index() if not busy else -1
	hand.layout()
	var it := focus.current()
	# The frame draws from this every frame (no rebuilding of the focus list while idle).
	_has_focus = not it.is_empty()
	if it.is_empty():
		_update_legend()
		return
	var r: Rect2 = it.rect
	if focus.in_hand():
		r = r.grow(r.size.x * 0.025)
	_frame_pos.target = r.position
	_frame_size.target = r.size
	if instant:
		_frame_pos.value = r.position
		_frame_size.value = r.size
	var what := places.describe(it)
	if modals.is_empty() or not modals[-1] is DuelPromptUI or modals[-1].dim: detail.show_card(what); places.ask_forecast(it, what)
	_update_legend()

func _live() -> bool:
	return modals.is_empty() and not busy and not peek.open and not ending.active() and not commands.saving

func _update_legend() -> void:
	var list := commands.legend()
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	if not _live():
		return
	var to := focus.step(d)
	if to == "":
		return
	_move_focus(to)

func _move_focus(to: String) -> void:
	focus.set_key(to)
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_apply_focus()

func pad_button(name: String) -> void:
	if commands.saving:
		return
	if chain.pad_button(name):
		return
	if ending.active():
		ending.pad_button(name)
		return
	if name == "start" and commands.options_ok():
		commands.options()
		return
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if flow.stalled and name == "a":
		flow.retry()
		return
	if busy:
		return
	if peek.open:
		if name == "rt" and peek.next_page():
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
		return
	var it := focus.current()
	match name:
		"a":
			if places.listable(it):
				busy = true
				await places.list_pile(int(it.p), str(it.pile))
				busy = false
			elif str(it.get("pile", "")) != "":
				Sfx.play("back")
				toast("This pile is hidden.")
			else:
				commands.open_menu(it)
		"x":
			var id := places.inspectable(it)
			if id > 0:
				Sfx.play("open")
				Pad.rumble(0.3, 0.2, 0.08)
				push(CardDialog.new(id))
		"y", "b":
			var bar := commands.phase_bar() if actions.command_prompt() else null
			if bar:
				Pad.rumble(0.3, 0.2, 0.08)
				bar.chosen.connect(func(r): flow.answer(r))
				push(bar)
		"rb":
			var to := focus.jump()
			if to != "":
				_move_focus(to)
		"lt":
			Sfx.play("open")
			Pad.rumble(0.25, 0.1, 0.06)
			peek.show_peek()
			Pad.lock()
			_update_legend()

func pad_release(name: String) -> void:
	chain.pad_release(name)
	if name == "lt" and peek.open:
		Sfx.play("back")
		peek.hide_peek()
		Pad.lock()
		_update_legend()

## A dialog over the duel takes the pad and the legend; closing it restores the focus that opened it.
func push(m: Modal) -> void:
	if not modals.is_empty():
		modals[-1].covered = true
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	m.legend_changed.connect(_update_legend)
	add_child(m)
	move_child(legend, -1)
	Pad.lock()
	_update_legend()

func _pop(m: Modal) -> void:
	modals.erase(m)
	if not modals.is_empty():
		modals[-1].covered = false
	_update_legend()

func _draw_frame() -> void:
	if not _live() or not _has_focus or _in.value < 0.6 or drag.active:
		return
	UIKit.draw_focus(_frame, Rect2(_frame_pos.value, _frame_size.value), 8.0, _t)

func _draw_loading() -> void:
	var f := UIKit.font("display")
	UIKit.draw_outlined(_loading, f, "ENTERING THE DUEL", 960, 520, 1200, 80, UIKit.TEXT, 40)
	UIKit.draw_block(_loading, UIKit.font("text"), Rect2(460, 560, 1000, 50), "Loading the offline EDOPro core…", 30, UIKit.MUTED)

# Desk mode (keyboard and mouse plan): the pointer and the hotkeys of the "duel" scope (DuelInput, DuelDrag).
func pointer_targets() -> Array: return DuelInput.targets(self)
func pointer_focus(id: Variant) -> void: DuelInput.focus(self, id)
func pointer_click(id: Variant, button: MouseButton) -> bool: return DuelInput.click(self, id, button)
func pointer_drag(id: Variant, phase: String, pos: Vector2) -> bool: return drag.pointer(id, phase, pos)
func pointer_pages() -> bool: return DuelInput.pages(self)
## A right click on empty space never acts on the board (B would open the phase bar).
func pointer_right_back() -> bool: return false
func hotkey_scope() -> String: return "duel"
func hotkey(action: String) -> bool: return DuelInput.hotkey(self, action)
func hotkey_release(action: String) -> void: DuelInput.hotkey_release(self, action)
