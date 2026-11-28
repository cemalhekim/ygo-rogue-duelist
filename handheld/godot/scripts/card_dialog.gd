class_name CardDialog
extends Modal
## The inspection window (web inspect(): a dialog titled with the card's name around the Card Details). X opens it on a
## focused card; B closes it and the screen restores the focus that opened it.
## Desk mode (web card-nav.js card.prev / card.next): when the host sets `desk_steps` and listens to `step`, the
## left / right arrow keys and the wheel step to the previous / next card of the host's screen (the host moves its focus
## and calls show_id()). A click outside the window or a right click closes it. Pad mode does not step (unchanged).

var view: CardView
var desk_steps := false

func _init(id: int) -> void:
	super(Vector2(1440, 880), str(Game.card(id).get("name", "Card")))
	view = CardView.new()
	view.show_name = false
	view.position = Vector2(48, 104)
	view.size = card.size - Vector2(96, 140)
	card.add_child(view)
	view.show_card(id)
	legend_entries = [["b", "Close"]]

## Shows another card in the open window (a desk-mode step).
func show_id(id: int) -> void:
	title = str(Game.card(id).get("name", "Card"))
	view.show_card(id)

## The host steps through its cards: the window says so in desk mode (arrow keys and the wheel), before `b`.
func enable_desk_steps() -> void:
	desk_steps = true
	var list := legend_entries.duplicate()
	list.insert(list.size() - 1, ["", "Browse", ["keys:arrows", "mouse:wheel"]])
	legend_entries = list

func pad_dir(d: Vector2i) -> void:
	if desk_steps and Pad.desk() and d.x != 0 and not busy and not is_closing():
		step.emit(d.x)

func pointer_pages() -> bool:
	return desk_steps

func pad_button(name: String) -> void:
	if desk_steps and Pad.desk() and name in ["lt", "rt"] and not busy and not is_closing():
		step.emit(1 if name == "rt" else -1)
		return
	super(name)
