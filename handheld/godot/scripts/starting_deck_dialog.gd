class_name StartingDeckDialog
extends Modal
## "Starting deck" (web showStartingDeck): a run that starts from a preconstructed deck instead of packs (the Dueling
## Engine's variant) shows the deck's box art, its name and its size, centred. B closes it.

var deck: Dictionary = {}
var art: Texture2D

func _init(deck_id: String) -> void:
	super(Vector2(820, 720), "Starting deck")
	for d in Game.content.get("preconstructedDecks", []):
		if str(d.get("id", "")) == deck_id:
			deck = d
	art = Backend.texture("assets/decks/%s.jpg" % str(deck.get("art", ""))) if not deck.is_empty() else null
	legend_entries = [["b", "Close"]]

func draw_card(_time: float) -> void:
	var w := card.size.x
	if art:
		PixelArt.rect(card, art, UIKit.contain(art, Rect2(w / 2.0 - 180, 104, 360, 400)))
	var nf := UIKit.font("text")
	var title := str(deck.get("name", ""))
	var ns := UIKit.fit_line(nf, title, w - 80, 40, 24)
	var tw := nf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
	card.draw_string(nf, Vector2((w - tw) / 2.0, 560), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, UIKit.NAME)
	# Controller wording for the web's "Tap the cards to change your deck." (the deck editor adds and removes with A).
	# Desk mode names the mouse instead (web: "Tap the cards to change your deck.").
	var how := "Click the cards to change your deck." if Pad.desk() else "Press A on the cards to change your deck."
	var line := "%d cards. %s" % [deck.get("cards", []).size(), how]
	UIKit.draw_block(card, UIKit.font("text"), Rect2(40, 584, w - 80, 90), line, 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
