class_name DuelOptionsDialog
extends Modal
## The duel's Options window on Start (web duel-options dialog): the entries that work in this client so far, in the
## web's wording and order ("Settings", "Save / Menu", "Surrender"); Relics, Curses, Log, Coin bonuses and Flag
## behaviour arrive with their screens. Up/down move, A chooses (`chosen` with the label), B closes.

signal chosen(label: String)

const ENTRIES := ["Settings", "Save / Menu", "Surrender"]

var buttons: Array[GameButton] = []
var sel := 0

func _init() -> void:
	super(Vector2(620, 120 + ENTRIES.size() * 96 + 30), "Options")
	for i in ENTRIES.size():
		var b := GameButton.make(ENTRIES[i], Vector2(60, 110 + i * 96), Vector2(500, 80))
		b.font_size = 38
		buttons.append(b)
		card.add_child(b)
	legend_entries = [["a", "Choose"], ["b", "Back"]]

func _process(dt: float) -> void:
	super(dt)
	for i in buttons.size():
		buttons[i].focused = i == sel and not covered and not busy and not is_closing()

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing() or d.y == 0:
		return
	var next := clampi(sel + d.y, 0, buttons.size() - 1)
	if next != sel:
		sel = next
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "a":
		buttons[sel].punch()
		Sfx.play("press")
		Pad.rumble(0.35, 0.25, 0.1)
		chosen.emit(ENTRIES[sel])
		return
	super(name)

# Desk mode: the entries ("o:<i>"; hover focuses, a click chooses; Surrender still asks to confirm).
func pointer_targets() -> Array:
	if busy or is_closing() or covered:
		return []
	var out: Array = []
	for i in buttons.size():
		out.append({"id": "o:%d" % i, "rect": buttons[i].stage_rect()})
	return out

func pointer_focus(id: Variant) -> void:
	var i := int(str(id).substr(2))
	if busy or is_closing() or i == sel or i < 0 or i >= buttons.size():
		return
	sel = i
	Sfx.play("tick")
