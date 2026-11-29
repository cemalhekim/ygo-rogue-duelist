class_name GoldenSleeveDialog
extends CardGridDialog
## Golden Card Sleeve's choice (web offerGoldenCards): the sleeve's art and "Choose a permanent golden card. N
## choice(s) remaining." over the cards of your deck that are not golden yet. A designates the focused card
## (golden-card), X inspects it, LT/RT page; it cannot be closed while a choice is owed.

func _init() -> void:
	super("Golden Card Sleeve")
	# Desk mode: a click on a card chooses it (A); a right click inspects it.
	click_inspects = false
	grid_top = 260.0
	var list: Array = []
	for id in candidates(ShopRules.run()):
		list.append({"id": id})
	set_entries(list)

## The deck's distinct cards that are not golden yet (web: new Set(selected ids) minus the chosen).
static func candidates(r: Dictionary) -> Array:
	var chosen: Array = ShopRules.golden_chosen(r).map(func(x): return int(x))
	var out: Array = []
	for i in DeckRules.selected(r):
		var id := int(DeckRules.pool(r)[i])
		if not id in out and not id in chosen:
			out.append(id)
	return out

func draw_header() -> void:
	var tex := Backend.texture(DuelLook.relic_art("golden_sleeve"))
	if tex:
		PixelArt.rect(card, tex, UIKit.contain(tex, Rect2(card.size.x / 2.0 - 70, 84, 140, 120)))
	var n := ShopRules.golden_pending(ShopRules.run())
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, 208, card.size.x - 120, 44), "Choose a permanent golden card. %d choice(s) remaining." % n, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)

func extra_legend() -> Array:
	return []

func _update_legend() -> void:
	super()
	var list: Array = legend_entries.duplicate()
	list = list.filter(func(e): return e[0] != "b")
	if sel < tiles.size():
		list.insert(0, ["a", "Choose"])
	set_legend(list)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "b":
		return
	if name == "a" and sel < tiles.size():
		Sfx.play("press")
		Pad.rumble(0.5, 0.4, 0.15)
		busy = true
		await Game.command("golden-card", tiles[sel].id, true)
		busy = false
		if not Game.last_ok:
			status = Game.last_error
			return
		close()
		return
	super(name)
