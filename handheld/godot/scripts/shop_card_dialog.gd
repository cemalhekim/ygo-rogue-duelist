class_name ShopCardDialog
extends CardDialog
## A shop single's card window (web item-info → inspect, with card-nav.js stepping): LB / RB show the previous / next
## single on the shelves, and the line under the card says how many copies you own and how many are in your deck (web
## "n owned · m in deck").

var ids: Array = []
var index := 0

func _init(list: Array, at: int) -> void:
	super(int(list[at]))
	ids = list
	index = at
	view.size.y -= 40.0
	_update_legend()

func _update_legend() -> void:
	var list: Array = []
	if index > 0:
		list.append(["lb", "Previous"])
	if index < ids.size() - 1:
		list.append(["rb", "Next"])
	list.append(["b", "Close"])
	set_legend(list)

func draw_card(_time: float) -> void:
	var r := ShopRules.run()
	var id := int(ids[index])
	var owned := 0
	for x in DeckRules.pool(r):
		if int(x) == id:
			owned += 1
	var in_deck := 0
	for i in DeckRules.selected(r):
		if int(DeckRules.pool(r)[i]) == id:
			in_deck += 1
	UIKit.draw_block(card, UIKit.font("text"), Rect2(48, card.size.y - 60, card.size.x - 96, 40), "%d owned · %d in deck" % [owned, in_deck], 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

func pad_button(name: String) -> void:
	if name in ["lb", "rb"]:
		var to := index + (1 if name == "rb" else -1)
		if to >= 0 and to < ids.size():
			index = to
			view.show_card(int(ids[index]))
			title = str(Game.card(int(ids[index])).get("name", "Card"))
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			_update_legend()
		return
	super(name)
