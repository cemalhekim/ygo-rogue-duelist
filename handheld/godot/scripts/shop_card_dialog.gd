class_name ShopCardDialog
extends CardDialog
## A shop single's card window (web item-info → inspect): the card, and under it how many copies you own and how many
## are in your deck (web "n owned · m in deck"). The shop steps through its stock with LT / RT ("i / n").

var id := 0

func _init(card_id: int) -> void:
	super(card_id)
	id = card_id
	view.size.y -= 40.0

func refresh_legend() -> void:
	set_legend(step_legend() + [["b", "Close"]])

func draw_card(_time: float) -> void:
	var r := ShopRules.run()
	var owned := 0
	for x in DeckRules.pool(r):
		if int(x) == id:
			owned += 1
	var in_deck := 0
	for i in DeckRules.selected(r):
		if int(DeckRules.pool(r)[i]) == id:
			in_deck += 1
	UIKit.draw_block(card, UIKit.font("text"), Rect2(48, card.size.y - 60, card.size.x - 96, 40), "%d owned · %d in deck" % [owned, in_deck], 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
