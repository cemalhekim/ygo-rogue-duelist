class_name DuelActionMenu
extends Modal
## The short menu beside a card (web .action-pop, showCardActions): one button per action the engine allows for the
## card now, in the web's wording and order, then Inspect. It opens above the card (below it when there is no room) and
## leaves the board undimmed. Up/down move, A chooses (`chosen` with the entry's index), B closes. An entry with a
## `reason` is the web's greyed action ("Why can't I?", activation-reasons.js): a greyed row with its reason written
## under it; it can be focused (to read it) but not chosen, and shows no A in the legend.

signal chosen(index: int)

const BUTTON := Vector2(300, 62)
const GAP := 10.0

## [{label, response}] plus a last {label: "Inspect"}; a greyed entry is {label, reason}.
var entries: Array = []
var buttons: Array[GameButton] = []
var sel := 0
## Reason text boxes under greyed rows (index -> Rect2 in the card).
var _notes := {}
const NOTE_W := 300.0

func _init(list: Array, anchor: Rect2) -> void:
	entries = list
	var tf := UIKit.font("text")
	var heights: Array = []
	var h := GAP
	for e in entries:
		var note := 0.0
		if e.has("reason"):
			note = tf.get_multiline_string_size(str(e.reason), HORIZONTAL_ALIGNMENT_LEFT, NOTE_W, 22, -1, UIKit.WRAP).y + 8.0
		heights.append(note)
		h += BUTTON.y + GAP + note
	super(Vector2(BUTTON.x + 2 * GAP, h), "")
	var at := Vector2(anchor.get_center().x - card.size.x / 2.0, anchor.position.y - h - 12.0)
	if at.y < 70.0:
		at.y = anchor.end.y + 12.0
	at.x = clampf(at.x, 420.0, 1920.0 - card.size.x - 10.0)
	at.y = clampf(at.y, 70.0, 1000.0 - h)
	card.position = at
	var y := GAP
	for i in entries.size():
		var b := GameButton.make(str(entries[i].label), Vector2(GAP, y), BUTTON)
		b.font_size = 32
		b.disabled = entries[i].has("reason")
		buttons.append(b)
		card.add_child(b)
		y += BUTTON.y + GAP
		if heights[i] > 0.0:
			_notes[i] = Rect2(GAP, y - GAP + 2.0, NOTE_W, heights[i])
			y += heights[i]
	# The focus starts on the first action that can be chosen (the greyed Activate leads the list, as on the web).
	for i in buttons.size():
		if not buttons[i].disabled:
			sel = i
			break
	_legend()

func _legend() -> void:
	set_legend([["b", "Back"]] if buttons[sel].disabled else [["a", "Choose"], ["b", "Back"]])

func _process(dt: float) -> void:
	super(dt)
	for i in buttons.size():
		buttons[i].focused = i == sel and not covered and not is_closing()

## The board stays visible: no dimming behind the menu.
func _draw() -> void:
	pass

func _draw_card_frame() -> void:
	card.draw_style_box(UIKit.box(Color(0.03, 0.08, 0.11, 0.94), 14, Color(1, 1, 1, 0.16)), Rect2(Vector2.ZERO, card.size))
	for i in _notes:
		UIKit.draw_block(card, UIKit.font("text"), _notes[i], str(entries[i].reason), 20, UIKit.NOTICE, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

func pad_dir(d: Vector2i) -> void:
	if is_closing() or d.y == 0:
		return
	var next := clampi(sel + d.y, 0, buttons.size() - 1)
	if next != sel:
		sel = next
		_legend()
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if is_closing():
		return
	if name == "a":
		if buttons[sel].disabled:
			Sfx.play("back")
			return
		buttons[sel].punch()
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		chosen.emit(sel)
		return
	super(name)

# Desk mode: the rows ("m:<i>"; hover focuses, a click chooses), the number keys choose the n-th action that can be
# chosen (web choiceButtons on .action-pop), X closes (duel.cancel), keys of the duel's scope.
func pointer_targets() -> Array:
	if is_closing() or covered:
		return []
	var out: Array = []
	for i in buttons.size():
		out.append({"id": "m:%d" % i, "rect": buttons[i].stage_rect()})
	return out

func pointer_focus(id: Variant) -> void:
	var i := int(str(id).substr(2))
	if is_closing() or i == sel or i < 0 or i >= buttons.size():
		return
	sel = i
	_legend()
	Sfx.play("tick")

func hotkey_scope() -> String:
	return "duel"

func hotkey(action: String) -> bool:
	if is_closing():
		return false
	if action == "duel.cancel":
		pad_button("b")
		return true
	if action.begins_with("choice-"):
		var usable: Array = []
		for i in buttons.size():
			if not buttons[i].disabled:
				usable.append(i)
		var n := int(action.substr(7))
		if n < 1 or n > usable.size():
			return false
		sel = usable[n - 1]
		_legend()
		pad_button("a")
		return true
	return false
