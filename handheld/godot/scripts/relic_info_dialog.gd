class_name RelicInfoDialog
extends Modal
## A relic's card in a window (web item-info for a relic in stock: relicCard with its price, no title bar text): the
## art, name, price, text and fusion hints (RelicCard). B closes.

var key := ""
var price := ""

func _init(relic: String, price_text: String = "") -> void:
	super(Vector2(760, 900), "")
	key = relic
	price = price_text
	legend_entries = [["b", "Close"]]

func refresh_legend() -> void:
	set_legend(step_legend() + [["b", "Close"]])

func draw_card(_time: float) -> void:
	RelicCard.draw(card, Rect2(40, 40, card.size.x - 80, card.size.y - 80), key, {"price": price, "art": 260.0, "owned": RouteRules.artifacts(ShopRules.run())})
