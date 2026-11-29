class_name ConfirmDialog
extends Modal
## A yes/no question (web dialog() with one primary button, plus Cancel for the pad). The confirming button is focused
## first; left/right moves, A acts, B cancels.

signal confirmed
## The second button was chosen with A (B only closes the window).
signal declined

var message := ""
var buttons: Array[GameButton] = []
var sel := 0
var _swapped := false

func _init(heading: String, text: String, yes: String, no: String = "Cancel") -> void:
	# Without a message (web dialogs that hold only their buttons, e.g. Confirm Reveal) the card is just tall enough.
	super(Vector2(860, 420 if text != "" else 260), heading)
	message = text
	for i in 2:
		var b := GameButton.make([yes, no][i], Vector2(70 + i * 380, 260 if text != "" else 120), Vector2(340, 80))
		b.font_size = 40
		buttons.append(b)
		card.add_child(b)
	buttons[0].focused = true
	legend_entries = [["a", "Choose"], ["b", "Back"]]

## The focus frame is hidden while the dialog waits for the backend (like the slot dialog).
func _process(dt: float) -> void:
	super(dt)
	for i in buttons.size():
		buttons[i].focused = i == sel and not busy and not covered

## An irreversible choice (Surrender) takes a deliberate step (handheld design §1.7, web order): the safe button sits
## first and holds the focus, the confirming one second.
func cancel_first() -> void:
	var left := buttons[0].position
	buttons[0].position = buttons[1].position
	buttons[1].position = left
	_swapped = true
	sel = 1

## Desk mode (Pointer): a cancel-first window takes a deliberate step from the mouse too. A click and the resting
## pointer act on it only after the pointer really moved since it opened.
func pointer_deliberate() -> bool:
	return _swapped

## The primary (confirming) button: the screen styles it (tint, price icon) like the web's primary button.
func primary() -> GameButton:
	return buttons[0]

func draw_card(_time: float) -> void:
	if message == "":
		return
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, 100, card.size.x - 120, 130), message, 28, UIKit.TEXT)

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing() or d.x == 0:
		return
	var next := clampi(sel + (-d.x if _swapped else d.x), 0, 1)
	if next != sel:
		buttons[sel].focused = false
		sel = next
		buttons[sel].focused = true
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

## Desk mode: the two buttons (id = index into `buttons`, as `sel`).
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	return [{"id": 0, "rect": buttons[0].stage_rect()}, {"id": 1, "rect": buttons[1].stage_rect()}]

func pointer_focus(id: Variant) -> void:
	if busy or is_closing() or id == sel:
		return
	buttons[sel].focused = false
	sel = id
	buttons[sel].focused = true
	Sfx.play("tick")

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "a":
		buttons[sel].punch()
		if sel == 0:
			Sfx.play("press")
			Pad.rumble(0.35, 0.25, 0.1)
			confirmed.emit()
		else:
			Sfx.play("back")
			declined.emit()
			close()
		return
	super(name)
