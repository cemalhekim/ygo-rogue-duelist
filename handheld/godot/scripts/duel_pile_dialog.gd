class_name DuelPileDialog
extends CardGridDialog
## A pile listed in the duel (web showPile with its "pile-action" buttons): the card grid, where a card that has an
## action now (an effect to activate from the Graveyard, a Special Summon from the Extra Deck or the Deck) carries the
## "can act" rim; A on it opens the card's action menu (`act` with the entry's index and the tile's rect), X inspects,
## B closes.

signal act(index: int, rect: Rect2)

func _init(heading: String) -> void:
	super(heading)

func _entry(i: int) -> Dictionary:
	var k := page * per_page() + i
	return entries[k] if k >= 0 and k < entries.size() else {}

func _acting(i: int) -> bool:
	return not (_entry(i).get("actions", []) as Array).is_empty()

## The rims sit under the tiles (the tiles are the card's children).
func draw_header() -> void:
	for i in tiles.size():
		if not _acting(i):
			continue
		var r := Rect2(tiles[i].position, tiles[i].size).grow(5.0)
		var rim := PixelBox.new()
		rim.bg_color = Color(UIKit.CURRENT, 0.18)
		rim.set_corner_radius_all(10)
		rim.set_border_width_all(3)
		rim.border_color = UIKit.CURRENT_EDGE
		rim.shadow_color = Color(UIKit.CURRENT_EDGE, 0.7)
		rim.shadow_size = 10
		card.draw_style_box(rim, r)

func _update_legend() -> void:
	var list: Array = []
	if sel < tiles.size() and _acting(sel):
		list.append(["a", "Actions"])
	if sel < tiles.size() and tiles[sel].turned:
		list.append(["x", "Inspect"])
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page"])
	list.append(["b", "Close"])
	set_legend(list)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name == "a" and sel < tiles.size() and _acting(sel):
		tiles[sel].scl.kick(-2.0)
		Sfx.play("open")
		Pad.rumble(0.3, 0.2, 0.08)
		act.emit(page * per_page() + sel, Rect2(card.position + tiles[sel].position, tiles[sel].size))
		return
	super(name)
