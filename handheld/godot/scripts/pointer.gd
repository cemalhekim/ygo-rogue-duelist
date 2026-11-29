extends Node
## The mouse in desk mode (keyboard and mouse plan): one contract for every screen and dialog. Pad hands it every real
## mouse event (probe runs feed theirs through Pad too); it hit-tests the top layer only (Pad.top_layer(), the layer
## Pad's buttons reach) and turns the mouse into that layer's own pad paths.
##
## A layer that can be pointed at implements
##   pointer_targets() -> Array      [{"id": Variant, "rect": Rect2, "inspect": bool (optional)}] in stage coordinates,
##                                   front-most last, only what is live on this layer
##   pointer_focus(id) -> void       moves the layer's focus to the item exactly as a D-pad move would (same state
##                                   change, Sfx "tick"; nothing when it already has the focus); rumble is off in desk mode
## and may implement
##   pointer_click(id, button: MouseButton) -> bool   LEFT / RIGHT / WHEEL_UP / WHEEL_DOWN on a target, for what the
##                                   generic mapping cannot express (tabs, a choice cell, a slider step); true = done
##   pointer_drag(id, phase: String, pos: Vector2) -> bool   phase "start" (left press on the target; true = a drag
##                                   begins and the click mapping is skipped), "move", "end" (stage coordinates).
##                                   After a true "start" the layer gets exactly one "end": on the release, on a pad
##                                   input (mode back to pad), or as soon as it is no longer the top layer (a dialog
##                                   opened over it) — then while it still exists, possibly busy or closing; "move"
##                                   only comes while it is the top layer. The return value of "move" / "end" is unused.
##   pointer_pages() -> bool         true while the wheel pages the layer (wheel up = LT, down = RT)
##   panel_rect() -> Rect2           (Modal) the window's panel: a left click outside it is B
## A target may carry "hot": true (a click-only control that never takes the focus: a pager arrow, BUY, Confirm): while
## the pointer rests on it, Pointer draws the shared hover look (UIKit.draw_hot, on the cursor's layer) around its rect.
##   pointer_right_back() -> bool    false: a right click on empty space does nothing either (a screen where leaving
##                                   by a slip would lose the player's place, e.g. the deck editor; Escape still leaves)
## Generic mapping: hover = pointer_focus on a change of target; left click = pointer_focus, then Pad.press("a");
## right click on an "inspect" target = pointer_focus, then "x"; on any other target nothing; on empty space "b" (unless
## pointer_right_back() is false); wheel = "lt" / "rt" where the layer
## pages (one step per notch or whole trackpad step, at most one per 150 ms). Pad.locked() blocks the mouse too.
## Hover is evaluated on motion and again, without motion, after a click and after Pad.lock() (layers call it when they
## open or close), so a resting pointer focuses what now lies under it. Layers read `Pointer.pos` (stage coordinates) for positions inside a target.
##
## The mouse counts only while it was the last desk input (`active`): before the first real mouse event there is no
## pointer, and a key press puts it away (cursor hidden, no hover, no re-hover) until the mouse moves over THRESHOLD or
## clicks again, so a keyboard-only player's focus never jumps to where the mouse happens to rest.
## After the top layer changes (a window opened or closed) mouse presses wait until the pointer has moved over
## THRESHOLD or SETTLE_MS have passed, whichever comes first; on a layer whose pointer_deliberate() is true (a
## cancel-first confirm: Surrender, Quit game) both are needed, and its focus is never moved by a resting pointer until
## the pointer really moves. A fast double click therefore never lands its second click on a window it just opened.

## Mouse movement (stage px) that selects desk mode from pad mode, within one movement (motion events no more than
## MOVE_GAP_MS apart: small nudges minutes apart never add up).
const THRESHOLD := 4.0
const MOVE_GAP_MS := 300
## The wheel: factor (one notch = 1.0; a trackpad gesture sends fractions) adds up to whole steps, at most one step
## per WHEEL_GAP_MS (a smooth-scroll gesture does not page several times at once).
const WHEEL_GAP_MS := 150
const WHEEL_IDLE_MS := 400

## After a change of the top layer, mouse presses wait this long (or for real motion, see above).
const SETTLE_MS := 350

## The pointer's position on the stage (meaningful only while `active`).
var pos := Vector2(960, 540)
## The mouse was the last desk input (it moved over THRESHOLD or clicked since the last key press).
var active := false
## The top layer as last seen, when it changed and how far the pointer moved since.
var _layer_seen: Node = null
var _layer_at := 0
var _layer_moved := 0.0
## The settle (its _layer_at) whose dropped press already sounded.
var _denied_at := -1
var _drift := 0.0
var _last_motion := 0
var _wheel := 0.0
var _wheel_ready_at := 0
var _wheel_last := 0
## Hover is evaluated again on the next frame that Pad is not locked (after a click, a layer opening or closing).
var _recheck := false
var _hover_layer: Node = null
var _hover_id: Variant = null
## The hovered "hot" target's rect (stage), empty for none; drawn by PointerCursor.
var hot_rect := Rect2()
## A drag in progress: [layer, id], empty for none.
var _drag: Array = []
var _cursor: PointerCursor

func _ready() -> void:
	_cursor = PointerCursor.new()
	add_child(_cursor)
	Pad.mode_changed.connect(_on_mode)

func _on_mode(mode: String) -> void:
	_drift = 0.0
	if mode == "pad":
		active = false
		_set_hot(Rect2())
		_hover_layer = null
		_hover_id = null
		_end_drag()
	_cursor.refresh()

## A key was pressed (Pad): the keyboard is the desk input now. The cursor goes, the hover is forgotten and nothing is
## re-hovered until the mouse is really used again. Not during a drag (the mouse is in use: the drag goes on).
func keyboard_used() -> void:
	if not active or not _drag.is_empty():
		return
	active = false
	_drift = 0.0
	_recheck = false
	_hover_layer = null
	_hover_id = null
	_set_hot(Rect2())
	_cursor.refresh()

## The top layer changed since last seen: note when, so presses wait (SETTLE_MS / motion).
func _track_layer() -> void:
	var top := Pad.top_layer()
	if top != _layer_seen:
		_layer_seen = top
		_layer_at = Time.get_ticks_msec()
		_layer_moved = 0.0

## A layer that wants a deliberate step (ConfirmDialog.cancel_first): presses and re-hover wait for real motion.
static func _deliberate(layer: Node) -> bool:
	return layer != null and layer.has_method("pointer_deliberate") and layer.pointer_deliberate()

## True while a press on the current top layer must still be ignored (it opened or closed a moment ago).
func _settling() -> bool:
	_track_layer()
	var moved := _layer_moved > THRESHOLD
	var waited := Time.get_ticks_msec() - _layer_at >= SETTLE_MS
	if _deliberate(_layer_seen):
		return not (moved and waited)
	return not (moved or waited)

## What lies under a resting pointer may have changed (a click acted, a layer opened or closed; Pad.lock() calls this):
## hover is evaluated again once Pad is unlocked, in desk mode only.
func request_hover() -> void:
	_recheck = true
	# What the hover look framed may be gone or covered; it comes back with the next evaluation.
	_set_hot(Rect2())

func _set_hot(r: Rect2) -> void:
	if r != hot_rect:
		hot_rect = r
		if _cursor:
			_cursor.refresh()

func _process(_dt: float) -> void:
	_track_layer()
	if not _recheck or Pad.locked():
		return
	_recheck = false
	if not Pad.desk() or not active:
		return
	if not _drag.is_empty() and not (is_instance_valid(_drag[0]) and _drag[0] == Pad.top_layer()):
		_end_drag()
	if _drag.is_empty():
		_hover()

## The target the pointer rests on in `layer` (null when none, or in pad mode).
func hovered(layer: Node) -> Variant:
	return _hover_id if Pad.desk() and active and layer != null and layer == _hover_layer else null

func handle(event: InputEventMouse) -> void:
	pos = event.position
	_track_layer()
	if event is InputEventMouseMotion:
		_layer_moved += event.relative.length()
		var now := Time.get_ticks_msec()
		if now - _last_motion > MOVE_GAP_MS:
			_drift = 0.0
		_last_motion = now
		if not Pad.desk() or not active:
			_drift += event.relative.length()
			if _drift <= THRESHOLD:
				return
			Pad.set_mode("desk")
			active = true
		_cursor.refresh()
		if not _drag.is_empty():
			if is_instance_valid(_drag[0]) and _drag[0] == Pad.top_layer():
				_drag[0].pointer_drag(_drag[1], "move", pos)
			else:
				_end_drag()
			return
		if not Pad.locked():
			_hover()
		return
	var b := event as InputEventMouseButton
	if b == null:
		return
	if not b.pressed:
		if b.button_index == MOUSE_BUTTON_LEFT:
			_end_drag()
		return
	Pad.set_mode("desk")
	active = true
	_cursor.refresh()
	# A drag takes only its own button's release: other buttons (a second left press, right, the wheel) do nothing.
	if not _drag.is_empty():
		return
	if Pad.locked():
		return
	if _settling():
		# The press is dropped while the window settles: the soft refusal sound says so (once per settle).
		if _denied_at != _layer_at:
			_denied_at = _layer_at
			Sfx.play("back")
		return
	var layer := Pad.top_layer()
	if layer == null:
		return
	if b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _wheel_step(b):
		return
	_click(b, layer, _hit(layer))
	_track_layer()
	if _drag.is_empty():
		request_hover()

func _click(b: InputEventMouseButton, layer: Node, hit: Dictionary) -> void:
	match b.button_index:
		MOUSE_BUTTON_LEFT:
			if not hit.is_empty():
				if layer.has_method("pointer_drag") and layer.pointer_drag(hit.id, "start", pos):
					_drag = [layer, hit.id]
					return
				if layer.has_method("pointer_click") and layer.pointer_click(hit.id, MOUSE_BUTTON_LEFT):
					return
				_focus(layer, hit.id)
				Pad.press("a")
			elif layer is Modal and not layer.panel_rect().has_point(pos):
				Pad.press("b")
		MOUSE_BUTTON_RIGHT:
			if not hit.is_empty() and layer.has_method("pointer_click") and layer.pointer_click(hit.id, MOUSE_BUTTON_RIGHT):
				return
			if not hit.is_empty() and hit.get("inspect", false):
				_focus(layer, hit.id)
				Pad.press("x")
			elif hit.is_empty() and not (layer.has_method("pointer_right_back") and not layer.pointer_right_back()):
				Pad.press("b")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not hit.is_empty() and layer.has_method("pointer_click") and layer.pointer_click(hit.id, b.button_index):
				return
			if layer.has_method("pointer_pages") and layer.pointer_pages():
				Pad.press("lt" if b.button_index == MOUSE_BUTTON_WHEEL_UP else "rt")

## The inspect hotkey (web "inspect": the card under the mouse): what a right click on the target under the pointer
## does, when that target is a card ("inspect": true). False when the pointer is on no card (or in pad mode).
func inspect_under(layer: Node) -> bool:
	if not Pad.desk() or not active or layer == null:
		return false
	var hit := _hit(layer)
	if hit.is_empty() or not hit.get("inspect", false):
		return false
	if not (layer.has_method("pointer_click") and layer.pointer_click(hit.id, MOUSE_BUTTON_RIGHT)):
		_focus(layer, hit.id)
		Pad.press("x")
	request_hover()
	return true

## One wheel event: true when it completes a step (see WHEEL_GAP_MS).
## Events inside the gap after a step are dropped (not saved up), and fractions left over from a gesture that ended
## (WHEEL_IDLE_MS without wheel events) are forgotten, so one burst never turns into a step later.
func _wheel_step(b: InputEventMouseButton) -> bool:
	var now := Time.get_ticks_msec()
	var dir := 1.0 if b.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
	if _wheel * dir < 0.0 or now - _wheel_last > WHEEL_IDLE_MS:
		_wheel = 0.0
	_wheel_last = now
	if now < _wheel_ready_at:
		return false
	_wheel += dir * (b.factor if b.factor > 0.0 else 1.0)
	if absf(_wheel) < 1.0:
		return false
	_wheel = 0.0
	_wheel_ready_at = now + WHEEL_GAP_MS
	return true

## Hover: a change of target moves the layer's focus there; leaving every target changes nothing.
func _hover() -> void:
	var layer := Pad.top_layer()
	if layer != _hover_layer:
		_hover_layer = layer
		_hover_id = null
	if layer == null:
		_set_hot(Rect2())
		return
	var hit := _hit(layer)
	_set_hot(hit.rect if hit.get("hot", false) else Rect2())
	if hit.is_empty():
		_hover_id = null
		return
	# A cancel-first window keeps its safe focus until the pointer really moves after it opened.
	if _deliberate(layer) and _layer_moved <= THRESHOLD:
		return
	if not same(hit.id, _hover_id):
		_focus(layer, hit.id)

## Target ids of different types never match (GDScript cannot compare an int with a String).
static func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b

func _focus(layer: Node, id: Variant) -> void:
	_hover_layer = layer
	_hover_id = id
	if layer.has_method("pointer_focus"):
		layer.pointer_focus(id)

## The front-most target under the pointer ({} for none).
func _hit(layer: Node) -> Dictionary:
	if not layer.has_method("pointer_targets"):
		return {}
	var list: Array = layer.pointer_targets()
	for i in range(list.size() - 1, -1, -1):
		var t: Dictionary = list[i]
		if (t.rect as Rect2).has_point(pos):
			return t
	return {}

## Ends a drag: "end" goes to the layer that started it while it still exists, even when it is no longer on top.
func _end_drag() -> void:
	if _drag.is_empty():
		return
	var d := _drag
	_drag = []
	if is_instance_valid(d[0]):
		d[0].pointer_drag(d[1], "end", pos)
		if OS.has_environment("YGO_PROBE"):
			print("pointer: drag end sent to ", d[0].get_script().get_global_name(), " (top layer: ", d[0] == Pad.top_layer(), ")")
	request_hover()
