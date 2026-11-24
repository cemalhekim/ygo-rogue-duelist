class_name DuelScreen
extends Control
## The duel (web screen "duel", renderDuel): the card panel on the left, the LP bar, the mat with both sides' zones
## and piles, the phase bar and both hands. It starts the run's duel (or resumes a saved one) through DuelSession.
## Pad: D-pad moves (hand: left/right in card order, wrapping; elsewhere the nearest place in a 90° cone), RB jumps
## between hand and field, hold LT peeks at the Graveyards and banished piles (RT pages while held), A on a public
## pile lists it, X inspects the focused card, B offers to leave (web Options → Save / Menu). A on a card and Y arrive
## with the action menu and phase bar (Task 5B).

signal left
signal failed(message: String)

const PILE_TITLES := {"extra": "Extra Deck", "grave": "Graveyard", "banished": "Banished cards"}

var resume := false
var session := DuelSession.new()
var board: DuelBoard
var hand: DuelHand
var lp_bar: DuelLpBar
var detail: DuelDetail
var peek: DuelPeek
var focus := DuelFocus.new()
var legend: Legend
var modals: Array[Modal] = []
var busy := true
var _toast: Toast
var _frame: Control
var _loading: Control
var _in := Spring.new(0.0, 150.0, 19.0)
var _frame_pos := Spring.new(Vector2.ZERO, 420.0, 30.0)
var _frame_size := Spring.new(Vector2.ZERO, 420.0, 30.0)
var _legend_now: Array = []
var _t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := Control.new()
	bg.size = Vector2(1920, 1080)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(_draw_background.bind(bg))
	add_child(bg)
	lp_bar = DuelLpBar.new()
	lp_bar.session = session
	board = DuelBoard.new()
	board.session = session
	hand = DuelHand.new()
	hand.session = session
	detail = DuelDetail.new()
	for n in [lp_bar, board, hand, detail]:
		add_child(n)
	focus.board = board
	focus.hand = hand
	_frame = Control.new()
	_frame.size = Vector2(1920, 1080)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.z_index = 20
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	peek = DuelPeek.new()
	peek.session = session
	add_child(peek)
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
	_start()

## web startDuel: the engine duel from the saved setup; one failure retries as a resume on a fresh engine, a second
## one returns to the map with the reason.
func _start() -> void:
	var ok := await session.start(resume)
	if not ok and not resume:
		ok = await session.start(true)
	if not ok:
		failed.emit("Duel could not start: " + (session.error if session.error != "" else "unknown error"))
		return
	_loading.visible = false
	lp_bar.refresh(true)
	board.refresh(true)
	hand.refresh(true)
	if not resume:
		toast("Coin toss: tails - opponent starts." if int(session.run().get("first_player", 0)) == 1 else "Coin toss: heads - you start.")
	focus.set_key("h:0" if not hand.own.is_empty() else "")
	if focus.key == "":
		focus.settle()
	_in.target = 1.0
	busy = false
	Pad.lock()
	_apply_focus(true)

func toast(text: String) -> void:
	_toast.show_text(text)

## The duel changed (a response): every part reads the new snapshot; the focus stays or moves to the nearest place.
func _on_changed() -> void:
	if busy and _loading.visible:
		return
	lp_bar.refresh()
	board.refresh()
	hand.refresh()
	focus.settle()
	_apply_focus()

func _set_shown(v: float) -> void:
	detail.position.x = lerpf(-DuelDetail.AREA.size.x - 20.0, 0.0, v)
	lp_bar.position.y = lerpf(-90.0, 0.0, v)
	board.modulate.a = clampf(v * 1.4, 0.0, 1.0)
	board.scale = Vector2.ONE * lerpf(0.92, 1.0, clampf(v, 0.0, 1.0))
	board.pivot_offset = Vector2(1171, 460)

func _process(dt: float) -> void:
	_t += dt
	if not _in.settled():
		_in.step(dt)
		_set_shown(_in.value)
	_frame_pos.step(dt)
	_frame_size.step(dt)
	_frame.queue_redraw()

## Puts the hand lift, the gliding frame and the panel on the focused place.
func _apply_focus(instant: bool = false) -> void:
	hand.focus = focus.hand_index()
	hand.layout()
	var it := focus.current()
	if it.is_empty():
		return
	var r: Rect2 = it.rect
	if focus.in_hand():
		r = r.grow(r.size.x * 0.025)
	_frame_pos.target = r.position
	_frame_size.target = r.size
	if instant:
		_frame_pos.value = r.position
		_frame_size.value = r.size
	detail.show_card(_describe(it))
	_update_legend()

## What the panel shows for a place (web previewMarkup / data-preview: hidden cards keep their secret).
func _describe(it: Dictionary) -> Dictionary:
	var p: int = it.p
	if str(it.key).begins_with("h:"):
		var c: Dictionary = session.hand(0)[it.seq]
		return {"code": int(c.get("code", 0)), "live": c}
	if str(it.key).begins_with("e:"):
		var e: Dictionary = session.hand(1)[it.seq]
		return {"code": int(e.get("code", 0)), "live": {}}
	if str(it.pile) != "":
		var top := board.pile_top(p, it.pile)
		if top > 0:
			return {"code": top, "live": {}}
		var count := session.pile_count(p, it.pile)
		return {"hidden": true, "title": DuelBoard.PILE_NAMES[it.pile], "note": "%d %s" % [count, "card" if count == 1 else "cards"], "back": DuelLook.back_for(p) if count > 0 else ""}
	var c2 := session.at(p, it.loc, it.seq)
	if p == 0 or DuelSession.face_up(c2):
		return {"code": int(c2.get("code", 0)), "live": c2 if DuelSession.face_up(c2) or it.loc == DuelSession.MZONE else {}}
	return {"hidden": true, "title": "Face-down card", "back": DuelLook.back_for(int(c2.get("owner", p)) if c2.get("owner") != null else p)}

## The code X inspects, 0 when the focused place shows no card.
func _inspectable() -> int:
	var it := focus.current()
	if it.is_empty():
		return 0
	var d := _describe(it)
	return 0 if d.get("hidden", false) else int(d.get("code", 0))

## A pile A can list (web showPile): Graveyards, banished piles and your Extra Deck; the Deck and their Extra Deck
## are hidden.
func _listable(it: Dictionary) -> bool:
	return str(it.get("pile", "")) in ["grave", "banished"] or (it.get("pile", "") == "extra" and int(it.p) == 0)

func _live() -> bool:
	return modals.is_empty() and not busy and not peek.open

func _update_legend() -> void:
	var list: Array = []
	if not modals.is_empty():
		list = modals[-1].legend_entries
	elif peek.open:
		list = [["lt", "Release to close"]]
		if peek.pages() > 1:
			list.append(["rt", "Page"])
	elif not busy:
		var it := focus.current()
		if _listable(it):
			list.append(["a", "Open"])
		if _inspectable() > 0:
			list.append(["x", "Inspect"])
		if focus.jump() != "":
			list.append(["rb", "Field" if focus.in_hand() else "Hand"])
		list.append(["lt", "Peek"])
		list.append(["b", "Leave duel"])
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
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if busy:
		return
	if peek.open:
		if name == "rt" and peek.next_page():
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
		return
	match name:
		"a":
			var it := focus.current()
			if _listable(it):
				_list_pile(int(it.p), str(it.pile))
			elif str(it.get("pile", "")) != "":
				Sfx.play("back")
				toast("This pile is hidden.")
		"x":
			var id := _inspectable()
			if id > 0:
				Sfx.play("open")
				Pad.rumble(0.3, 0.2, 0.08)
				_push(CardDialog.new(id))
		"rb":
			var to := focus.jump()
			if to != "":
				_move_focus(to)
		"lt":
			Sfx.play("open")
			Pad.rumble(0.25, 0.1, 0.06)
			peek.show_peek()
			_update_legend()
		"b":
			Sfx.play("open")
			var dialog := ConfirmDialog.new("Leave duel?", "Your complete duel is saved and can be resumed from Continue.", "Main menu", "Return to duel")
			dialog.confirmed.connect(_leave.bind(dialog))
			_push(dialog)

func pad_release(name: String) -> void:
	if name == "lt" and peek.open:
		Sfx.play("back")
		peek.hide_peek()
		Pad.lock()
		_update_legend()

## web pause → Main menu: the run is saved with the whole duel so far (duel-checkpoint), then the title.
func _leave(dialog: ConfirmDialog) -> void:
	dialog.busy = true
	dialog.status = "Saving the duel…"
	await session.checkpoint()
	if not Game.last_ok:
		dialog.busy = false
		dialog.status = "The duel could not be saved."
		return
	left.emit()

## web showPile: the pile's cards in a grid; a face-down banished card of the opponent shows only its back.
func _list_pile(p: int, kind: String) -> void:
	Sfx.play("open")
	Pad.rumble(0.3, 0.2, 0.08)
	var cards: Array
	if kind == "extra":
		busy = true
		_update_legend()
		cards = await session.extra_cards()
		busy = false
	else:
		cards = session.pile_cards(p, kind)
	var grid := CardGridDialog.new(("Opponent’s " if p == 1 else "Your ") + PILE_TITLES[kind])
	var list: Array = []
	for c in cards:
		var public: bool = p == 0 or kind == "grave" or DuelSession.face_up(c)
		list.append({"id": int(c.get("code", 0)), "hidden": not public})
	grid.inspect.connect(func(id): _push(CardDialog.new(id)))
	_push(grid)
	grid.message = "This pile is empty."
	grid.set_entries(list)

## A dialog over the duel takes the pad and the legend; closing it restores the focus that opened it.
func _push(m: Modal) -> void:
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

func _draw_background(bg: Control) -> void:
	var tex := Backend.texture("textures/bg.png")
	if tex:
		bg.draw_texture_rect_region(tex, Rect2(0, 0, 1920, 1080), UIKit.cover(tex, Vector2(1920, 1080)))
	UIKit.draw_fade(bg, Rect2(0, 0, 1920, 1080), Color("031017aa"))
	bg.draw_rect(Rect2(0, 0, 1920, 1080), Color("04171988"))
	# web .hand: the strip under your hand darkens toward the bottom.
	UIKit.draw_fade(bg, Rect2(422, 780, 1498, 300), Color("06121ed9"))

func _draw_frame() -> void:
	if not _live() or focus.current().is_empty() or _in.value < 0.6:
		return
	UIKit.draw_focus(_frame, Rect2(_frame_pos.value, _frame_size.value), 8.0, _t)

func _draw_loading() -> void:
	var f := UIKit.font("display")
	UIKit.draw_outlined(_loading, f, "ENTERING THE DUEL", 960, 520, 1200, 80, UIKit.TEXT, 40)
	UIKit.draw_block(_loading, UIKit.font("text"), Rect2(460, 560, 1000, 50), "Loading the offline EDOPro core…", 30, UIKit.MUTED)
