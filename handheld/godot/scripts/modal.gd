class_name Modal
extends Control
## A dialog layer (web dialog()): dims the screen and springs a centred card in. The screen that opens it forwards the
## pad to the top modal; B (back()) closes it, and the screen restores the focus that opened it when `closed` fires.
## Subclasses add their content as children of `card` or draw on it in draw_card().

signal closed
## The legend entries changed while the dialog is open (the focus moved to a row with other buttons).
signal legend_changed
## LT / RT past the window's own pages: the host shows the previous (-1) / next (+1) item (the shop's info windows,
## web card-nav.js). Only sent when the host set `step_text`.
signal step(dir: int)

var title := ""
var card: Control
var legend_entries: Array = []
## True while another dialog lies on top: a covered layer shows no live focus frame.
var covered := false
## Input is ignored while the modal waits for the backend.
var busy := false
## One line at the bottom of the card ("Starting run…", an error).
var status := ""
## "i / n" of the item this window shows in a sequence the host steps through (top right of the card); "" for none.
var step_text := ""
var step_prev := false
var step_next := false
var _shown := Spring.new(0.0, 220.0, 22.0)
## Desk mode: the page arrows drawn this frame (page_arrow), {dir: rect on `card`}.
var _pagers := {}
var _closing := false
var _close_age := 0.0
var _t := 0.0

func _init(card_size: Vector2, heading: String) -> void:
	title = heading
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	card = Control.new()
	card.size = card_size
	card.position = (Vector2(1920, 1080) - card_size) / 2.0 - Vector2(0, 30)
	card.pivot_offset = card_size / 2.0
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_card_frame)
	add_child(card)
	_shown.target = 1.0
	Sfx.play("open")

## Replaces the legend entries and tells the host screen to show them.
func set_legend(list: Array) -> void:
	if list == legend_entries:
		return
	legend_entries = list
	legend_changed.emit()

func close() -> void:
	if _closing:
		return
	_closing = true
	_shown.target = 0.0
	Pad.lock()
	closed.emit()

func _process(dt: float) -> void:
	_t += dt
	_shown.step(dt)
	# A closing dialog frees itself once it has faded (no SceneTree timer is left waiting if the game quits meanwhile).
	if _closing:
		_close_age += dt
		if _close_age >= 0.22:
			queue_free()
			return
	var k := clampf(_shown.value, 0.0, 1.2)
	# web .performance-mode #modal {--modal-in-scale:none}: a window only fades in Performance Mode.
	card.scale = Vector2.ONE * (1.0 if GameSettings.lite() else lerpf(0.86, 1.0, k))
	card.modulate.a = clampf(_shown.value * 1.4, 0.0, 1.0)
	queue_redraw()
	card.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.03, 0.05, 0.72 * clampf(_shown.value, 0.0, 1.0)))

func _draw_card_frame() -> void:
	_pagers = {}
	draw_card_background()
	var f := UIKit.font("display")
	# Display face stepped down, then the body face, then a visible "…": never wider than the card.
	var one := TextFit.fit_one(f, title, card.size.x - 80, 54)
	var w: float = one[0].get_string_size(one[2], HORIZONTAL_ALIGNMENT_LEFT, -1, one[1]).x
	card.draw_string(one[0], Vector2(roundf((card.size.x - w) / 2.0), 66), one[2], HORIZONTAL_ALIGNMENT_LEFT, -1, one[1], UIKit.TEXT)
	draw_card(_t)
	if step_text != "":
		var sw := f.get_string_size(step_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		card.draw_string(f, Vector2(card.size.x - 36 - sw, 56), step_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.MUTED)
	if status != "":
		UIKit.draw_block(card, UIKit.font("text"), Rect2(40, card.size.y - 50, card.size.x - 80, 36), status, 24, UIKit.NAME)

func draw_card_background() -> void:
	card.draw_style_box(UIKit.box(Color("0d2029"), 22, Color(1, 1, 1, 0.12)), Rect2(Vector2.ZERO, card.size))

## Content drawing on `card` (subclasses).
func draw_card(_time: float) -> void:
	pass

## A page arrow beside a window's "Page n/m" (`dir` -1 / +1, `rect` on `card`): in pad mode the LT / RT prompt (none when
## `pad_prompt` is false: windows that only print the page), in desk mode a clickable key-cap arrow (UIKit.draw_pager)
## whose click is LT / RT. Called from draw_card only toward a page that exists.
func page_arrow(dir: int, rect: Rect2, pad_prompt: bool = true) -> void:
	if Pad.desk():
		UIKit.draw_pager(card, dir, rect)
		_pagers[dir] = rect
	elif pad_prompt:
		UIKit.draw_prompt(card, "lt" if dir < 0 else "rt", rect)

## "Page n/m" (display face 40) with its baseline's left end at `at`, as windows that only print their page draw it. In
## desk mode the clickable arrows go beside it (only toward a page that exists); the line moves inside the card when an
## arrow would leave it. Pad mode draws the line exactly at `at`, without arrows.
func page_line(at: Vector2, current: int, count: int) -> void:
	var d := UIKit.font("display")
	var text := "Page %d/%d" % [current + 1, count]
	var w := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var x := at.x
	if Pad.desk():
		x = clampf(x, 96.0, card.size.x - 92.0 - w)
		if current > 0:
			page_arrow(-1, Rect2(x - 56.0, at.y - 31, 36, 36), false)
		if current < count - 1:
			page_arrow(1, Rect2(x + w + 16.0, at.y - 31, 36, 36), false)
	card.draw_string(d, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)

## The page arrows as pointer targets ("pg:-1" / "pg:1"); subclasses with targets of their own add these.
func pager_targets() -> Array:
	if busy or _closing:
		return []
	var out: Array = []
	for dir in _pagers:
		out.append({"id": "pg:%d" % dir, "rect": to_stage(_pagers[dir]), "hot": true})
	return out

## The legend entries for stepping between items (LT previous, RT next, only toward an item that exists).
func step_legend() -> Array:
	var list: Array = []
	if step_text == "":
		return list
	# Desk mode: the arrow key or the wheel (the wheel steps where the window pages, see pointer_pages).
	if step_prev:
		list.append(["lt", "Previous", ["key:ArrowLeft", "mouse:wheel"]])
	if step_next:
		list.append(["rt", "Next", ["key:ArrowRight", "mouse:wheel"]])
	return list

## LT / RT step to the previous / next item when this window is part of a sequence. True when it did.
func try_step(name: String) -> bool:
	if step_text == "" or not name in ["lt", "rt"]:
		return false
	var dir := 1 if name == "rt" else -1
	if (dir < 0 and not step_prev) or (dir > 0 and not step_next):
		return false
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	step.emit(dir)
	return true

## Default B: close the dialog; LT / RT step through a sequence.
func pad_button(name: String) -> void:
	if busy or _closing:
		return
	if try_step(name):
		return
	if name == "b":
		Sfx.play("back")
		Pad.rumble(0.2, 0.1, 0.05)
		close()

## Desk mode: the left / right arrow keys step through a sequence as LT / RT do (web card-nav.js card.prev / card.next;
## the arrows are the D-pad path here). Pad mode: nothing (unchanged).
func pad_dir(d: Vector2i) -> void:
	if Pad.desk() and d.x != 0 and not busy and not _closing:
		try_step("rt" if d.x > 0 else "lt")

func is_closing() -> bool:
	return _closing

## Desk mode (Pointer contract). A window without targets still closes on a click outside its panel (Pointer) and on
## right click; subclasses list their items and move their focus like their pad_dir does.
func pointer_targets() -> Array:
	return pager_targets()

func pointer_focus(_id: Variant) -> void:
	pass

## A page arrow's click is LT / RT. Subclasses with clicks of their own call this first (super).
func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_LEFT and str(id).begins_with("pg:"):
		pad_button("lt" if str(id) == "pg:-1" else "rt")
		return true
	return false

## The wheel steps through a sequence (LT / RT) while the window is part of one, and turns its pages while it shows
## page arrows.
func pointer_pages() -> bool:
	return step_text != "" or not _pagers.is_empty()

## The window's panel on the stage: a left click outside it is B.
func panel_rect() -> Rect2:
	return to_stage(Rect2(Vector2.ZERO, card.size))

## A rect on `card` (card coordinates) on the stage, as drawn now (the card springs in scaled).
func to_stage(r: Rect2) -> Rect2:
	return card.get_global_transform() * r

## The pointer on `card` (card coordinates).
func pointer_on_card() -> Vector2:
	return card.get_global_transform().affine_inverse() * Pointer.pos

## Hotkeys scope of an open window (web: "card" for the card window, "dialog" for any other).
func hotkey_scope() -> String:
	return "dialog"

## A hotkey in this window's scope; true when it acted (subclasses map actions to their pad paths).
func hotkey(_action: String) -> bool:
	return false
