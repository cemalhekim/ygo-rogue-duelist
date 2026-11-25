class_name DeckItemDialog
extends CardGridDialog
## A card grid with a line of text above it: a shop deck's contents (web item-info for a deck: "<price> coins. Adds
## these <n> cards to your collection. Your equipped deck stays the same."), "Your purchases" after a buy (with the
## Faulty Printer misprints above the cards), a reward deck's cards (View Deck). X inspects, LT/RT page, B closes.

var note := ""

func _init(heading: String, text: String, ids: Array) -> void:
	super(heading)
	note = text
	if note != "":
		grid_top = 100.0 + minf(160.0, 40.0 + 34.0 * note.count("\n"))
	var list: Array = []
	for id in ids:
		list.append({"id": int(id)})
	set_entries(list)

func draw_header() -> void:
	if note == "":
		return
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, 92, card.size.x - 120, grid_top - 100), note, 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

## feedback-ui.js misprintNoticeLine, one line per misprinted monster after "Faulty Printer misprints:".
static func misprints(list: Array) -> String:
	if list.is_empty():
		return ""
	var lines: Array = ["Faulty Printer misprints:"]
	for m in list:
		var parts: Array = ["ATK %d→%d" % [int(m.atk), int(m.atk) + int(m.datk)], "DEF %d→%d" % [int(m.defense), int(m.defense) + int(m.ddef)]]
		if m.get("new_race") and m.new_race != m.get("race"):
			parts.append("Type %s→%s" % [str(m.race), str(m.new_race)])
		if m.get("new_attribute") and m.new_attribute != m.get("attribute"):
			parts.append("Attribute %s→%s" % [str(m.attribute), str(m.new_attribute)])
		lines.append("%s: %s (misprint)" % [str(m.name), ", ".join(parts)])
	return "\n".join(lines)
