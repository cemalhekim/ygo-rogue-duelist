class_name CardDialog
extends Modal
## The inspection window (web inspect(): a dialog titled with the card's name around the Card Details). X opens it on a
## focused card; B closes it and the screen restores the focus that opened it.
## Desk mode (web card-nav.js card.prev / card.next): a host that calls set_steps(index, count) and listens to `step`
## lets the left / right arrow keys and the wheel step to the previous / next card of its screen, through the Modal
## sequence (step_text "n / m", step_prev / step_next, try_step); the host moves its focus, then calls show_id() and
## set_steps() again. Only in desk mode: in pad mode the window has no sequence (unchanged). A click outside the window
## or a right click on empty space closes it.

var view: CardView
var _steps := false
var _index := 0
var _count := 0
var _own_legend: Array = []
var _desk := false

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

## The card shown is `index` of the host's `count` cards (desk mode steps through them).
func set_steps(index: int, count: int) -> void:
	if not _steps:
		_steps = true
		_own_legend = legend_entries.duplicate()
	_index = index
	_count = count
	_apply_steps()

func _apply_steps() -> void:
	_desk = Pad.desk()
	var on := _steps and _desk and _count > 1
	step_text = "%d / %d" % [_index + 1, _count] if on else ""
	step_prev = on and _index > 0
	step_next = on and _index < _count - 1
	# The window's own entries, the steps toward a card that exists, then Close (fixed order).
	set_legend(_own_legend.slice(0, -1) + step_legend() + _own_legend.slice(-1))

func _process(dt: float) -> void:
	super(dt)
	if _steps and _desk != Pad.desk():
		_apply_steps()

func hotkey_scope() -> String:
	return "card"

## The host's steps are desk mode only: a pad press (mode pad from that press on) never steps, even in the frame before
## _process hides them.
func try_step(name: String) -> bool:
	if _steps and not Pad.desk():
		return false
	return super(name)
