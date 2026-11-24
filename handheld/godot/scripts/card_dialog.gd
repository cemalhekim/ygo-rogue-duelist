class_name CardDialog
extends Modal
## The inspection window (web inspect(): a dialog titled with the card's name around the Card Details). X opens it on a
## focused card; B closes it and the screen restores the focus that opened it.

var view: CardView

func _init(id: int) -> void:
	super(Vector2(1440, 880), str(Game.card(id).get("name", "Card")))
	view = CardView.new()
	view.show_name = false
	view.position = Vector2(48, 104)
	view.size = card.size - Vector2(96, 140)
	card.add_child(view)
	view.show_card(id)
	legend_entries = [["b", "Close"]]
