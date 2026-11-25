class_name NotBuiltDialog
extends Modal
## The one panel every title entry without a screen in this client opens (Online, Cosmetics, Collection, Stats, …):
## the feature's name and one line. B closes it.

const LINE := "Not in the handheld build yet."

func _init(feature: String) -> void:
	super(Vector2(820, 300), feature)
	legend_entries = [["b", "Back"]]

func draw_card(_time: float) -> void:
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, 120, card.size.x - 120, 110), LINE, 32, UIKit.MUTED)
