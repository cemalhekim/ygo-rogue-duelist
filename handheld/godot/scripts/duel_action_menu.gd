class_name DuelActionMenu
extends Modal
## The short menu beside a card (web .action-pop, showCardActions): one button per action the engine allows for the
## card now, in the web's wording and order, then Inspect. It opens above the card (below it when there is no room) and
## leaves the board undimmed. Up/down move, A chooses (`chosen` with the entry's index), B closes.

signal chosen(index: int)

const BUTTON := Vector2(300, 62)
const GAP := 10.0

## [{label, response}] plus a last {label: "Inspect"}.
var entries: Array = []
var buttons: Array[GameButton] = []
var sel := 0

func _init(list: Array, anchor: Rect2) -> void:
	entries = list
	var h := entries.size() * (BUTTON.y + GAP) + GAP
	super(Vector2(BUTTON.x + 2 * GAP, h), "")
	var at := Vector2(anchor.get_center().x - card.size.x / 2.0, anchor.position.y - h - 12.0)
	if at.y < 70.0:
		at.y = anchor.end.y + 12.0
	at.x = clampf(at.x, 420.0, 1920.0 - card.size.x - 10.0)
	at.y = clampf(at.y, 70.0, 1000.0 - h)
	card.position = at
	for i in entries.size():
		var b := GameButton.make(str(entries[i].label), Vector2(GAP, GAP + i * (BUTTON.y + GAP)), BUTTON)
		b.font_size = 32
		buttons.append(b)
		card.add_child(b)
	legend_entries = [["a", "Choose"], ["b", "Back"]]

func _process(dt: float) -> void:
	super(dt)
	for i in buttons.size():
		buttons[i].focused = i == sel and not covered and not is_closing()

## The board stays visible: no dimming behind the menu.
func _draw() -> void:
	pass

func _draw_card_frame() -> void:
	card.draw_style_box(UIKit.panel(Color(0.03, 0.08, 0.11, 0.94), 14, Color(1, 1, 1, 0.16)), Rect2(Vector2.ZERO, card.size))

func pad_dir(d: Vector2i) -> void:
	if is_closing() or d.y == 0:
		return
	var next := clampi(sel + d.y, 0, buttons.size() - 1)
	if next != sel:
		sel = next
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if is_closing():
		return
	if name == "a":
		buttons[sel].punch()
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		chosen.emit(sel)
		return
	super(name)
