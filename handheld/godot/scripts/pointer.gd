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
##                                   begins and the click mapping is skipped), "move", "end" (stage coordinates)
##   pointer_pages() -> bool         true while the wheel pages the layer (wheel up = LT, down = RT)
##   panel_rect() -> Rect2           (Modal) the window's panel: a left click outside it is B
## Generic mapping: hover = pointer_focus on a change of target; left click = pointer_focus, then Pad.press("a");
## right click on an "inspect" target = pointer_focus, then "x", anywhere else "b"; wheel = "lt" / "rt" where the layer
## pages. Pad.locked() blocks the mouse too. Layers read `Pointer.pos` (stage coordinates) for positions inside a target.

## Mouse movement (stage px) that selects desk mode from pad mode.
const THRESHOLD := 4.0

## The pointer's position on the stage.
var pos := Vector2(960, 540)
var _drift := 0.0
var _hover_layer: Node = null
var _hover_id: Variant = null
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
		_hover_layer = null
		_hover_id = null
		_end_drag()
	_cursor.refresh()

## The target the pointer rests on in `layer` (null when none, or in pad mode).
func hovered(layer: Node) -> Variant:
	return _hover_id if Pad.desk() and layer != null and layer == _hover_layer else null

func handle(event: InputEventMouse) -> void:
	pos = event.position
	_cursor.refresh()
	if event is InputEventMouseMotion:
		if not Pad.desk():
			_drift += event.relative.length()
			if _drift <= THRESHOLD:
				return
			Pad.set_mode("desk")
		if not _drag.is_empty():
			if is_instance_valid(_drag[0]) and _drag[0] == Pad.top_layer():
				_drag[0].pointer_drag(_drag[1], "move", pos)
			else:
				_drag = []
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
	if Pad.locked():
		return
	var layer := Pad.top_layer()
	if layer == null:
		return
	var hit := _hit(layer)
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
			else:
				Pad.press("b")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not hit.is_empty() and layer.has_method("pointer_click") and layer.pointer_click(hit.id, b.button_index):
				return
			if layer.has_method("pointer_pages") and layer.pointer_pages():
				Pad.press("lt" if b.button_index == MOUSE_BUTTON_WHEEL_UP else "rt")

## Hover: a change of target moves the layer's focus there; leaving every target changes nothing.
func _hover() -> void:
	var layer := Pad.top_layer()
	if layer != _hover_layer:
		_hover_layer = layer
		_hover_id = null
	if layer == null:
		return
	var hit := _hit(layer)
	if hit.is_empty():
		_hover_id = null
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

func _end_drag() -> void:
	if _drag.is_empty():
		return
	var d := _drag
	_drag = []
	if is_instance_valid(d[0]):
		d[0].pointer_drag(d[1], "end", pos)
