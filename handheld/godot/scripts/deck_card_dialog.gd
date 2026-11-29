class_name DeckCardDialog
extends CardDialog
## The inspection window in the deck editor (web inspect() with fillInspectDeck): the card details, and under them
## the card's mark (card-marks.js MARKS: "Mark this card", "Marked Yes", "Marked No") with "n owned · m in deck".
## Y cycles the mark (the web's mark button, controller ruling), B closes. Desk mode: a click on the mark line cycles it.

signal mark_requested(id: int)

var card_id := 0

func _init(id: int) -> void:
	super(id)
	card_id = id
	view.size.y -= 60
	legend_entries = [["y", "Mark", ["mouse:left", "hk:pad.y"]], ["b", "Close"]]

func show_id(id: int) -> void:
	super(id)
	card_id = id

## The mark line's centre line, 56 px above the window's foot (the disc at x 66, the text after it).
func _mark_y() -> float:
	return card.size.y - 56.0

## The mark line as a click target (desk mode): the line's height around _mark_y().
func _mark_rect() -> Rect2:
	return Rect2(40, _mark_y() - 30, card.size.x - 80, 60)

func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	return [{"id": "mark", "rect": to_stage(_mark_rect())}]

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if str(id) == "mark" and button == MOUSE_BUTTON_LEFT:
		pad_button("y")
		return true
	return false

func draw_card(_time: float) -> void:
	var r := DeckRules.run()
	var m := DeckRules.mark(r, card_id)
	var label: String = ["Marked No", "Mark this card", "Marked Yes"][m + 1]
	var p := DeckRules.pool(r)
	var owned := 0
	for id in p:
		owned += 1 if int(id) == card_id else 0
	var in_deck := 0
	for i in DeckRules.selected(r):
		in_deck += 1 if int(p[i]) == card_id else 0
	var y := _mark_y()
	var colors: Array = DeckTile.MARK_COLORS[m]
	var c := Vector2(66, y)
	PixelDraw.disc(card, c, 20.0, colors[0])
	PixelDraw.circle_ring(card, c, 20.0, 1, colors[1])
	DeckTile.draw_mark_symbol(card, c, 12.0, m, colors[1])
	var text := "%s · %d owned · %d in deck" % [label, owned, in_deck]
	var f := UIKit.font("text")
	var fs := UIKit.fit_line(f, text, card.size.x - 200, 28, 18)
	card.draw_string(f, Vector2(100, y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "y":
		Sfx.play("press")
		Pad.rumble(0.3, 0.2, 0.08)
		mark_requested.emit(card_id)
		return
	super(name)
