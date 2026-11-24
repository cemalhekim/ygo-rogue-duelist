class_name DuelPromptParts
## What the generic answer window lists (split from DuelPromptDialog): the tiles of a card pick or a Type/Attribute
## announce and the rows of a list prompt, both keeping hidden cards hidden (web targetKnown: a card you do not know
## shows as a face-down / hidden card with its place, never by name), and the drawing of the tiles.

const RACES := ["Warrior", "Spellcaster", "Fairy", "Fiend", "Zombie", "Machine", "Aqua", "Pyro", "Rock", "Winged Beast", "Plant", "Insect", "Thunder", "Dragon", "Beast", "Beast-Warrior", "Dinosaur", "Fish", "Sea Serpent", "Reptile", "Psychic", "Divine-Beast", "Creator God", "Wyrm", "Cyberse"]
const ATTRIBUTES := ["EARTH", "WATER", "FIRE", "WIND", "LIGHT", "DARK", "DIVINE"]

## web placeBadge (selection-feedback.js cardPlace): "Hand", "Your GY", "Opp Field"…
static func place(c: Dictionary) -> String:
	var loc := int(c.get("location", 0))
	var own := int(c.get("controller", c.get("player", 0))) == 0
	var private: String = {DuelSession.DECK: "Deck", DuelSession.HAND: "Hand", DuelSession.EXTRA: "Extra"}.get(loc, "")
	var shared: String = "Material" if loc & 0x80 else {DuelSession.MZONE: "Field", DuelSession.SZONE: "Field", DuelSession.GRAVE: "GY", DuelSession.REMOVED: "Banished"}.get(loc, "")
	var name := private if private != "" else shared
	if name == "":
		return ""
	return ("Opp " + name) if not own else (name if private != "" else "Your " + name)

static func _known(info: Dictionary, i: int) -> bool:
	var known: Array = info.get("known", []) if info.get("known") is Array else []
	return i < known.size() and known[i] == true

## Tiles of a card pick (cards, tributes, materials) or of a Type / Attribute announce.
static func tiles_for(kind: int, m: Dictionary, info: Dictionary) -> Array:
	var out: Array = []
	if kind == DuelActions.M_RACE or kind == DuelActions.M_ATTRIB:
		var names: Array = RACES if kind == DuelActions.M_RACE else ATTRIBUTES
		var available := int(m.get("available", 0))
		for b in names.size():
			if available & (1 << b):
				out.append({"code": 0, "label": names[b], "badge": "", "value": 1 << b, "text_only": true})
		return out
	var list: Array = m.get("selects", [])
	for i in list.size():
		var c: Dictionary = list[i]
		var k := _known(info, i)
		var label: String = str(Game.card(int(c.get("code", 0))).get("name", "")) if k else "Face-down card"
		if kind == DuelActions.M_SUM:
			var amount := int(c.get("amount", 0))
			label += "\nValue %d%s" % [amount & 65535, (" / %d" % (amount >> 16)) if amount >> 16 else ""]
		out.append({"code": int(c.get("code", 0)) if k else 0, "label": label, "badge": place(c), "p": int(c.get("controller", 0))})
	return out

## Rows of a list prompt: the engine's labelled choices; a Select / Unselect card prompt names its cards the web way
## ("Select · <name>", "Remove · <name>", "Hidden card" when you do not know it) with their place.
static func rows_for(kind: int, m: Dictionary, info: Dictionary, choices: Array) -> Array:
	var out: Array = []
	var cards: Array = []
	if kind == DuelActions.M_UNSELECT:
		cards = (m.get("select_cards", []) as Array) + (m.get("unselect_cards", []) as Array)
	var n_select: int = (m.get("select_cards", []) as Array).size() if kind == DuelActions.M_UNSELECT else 0
	for c in choices:
		if not c is Dictionary:
			continue
		var label := str(c.get("label", ""))
		var r: Dictionary = c.get("response", {}) if c.get("response") is Dictionary else {}
		if kind == DuelActions.M_UNSELECT and r.get("index") != null and int(r.index) < cards.size():
			var i := int(r.index)
			var card: Dictionary = cards[i]
			var name := str(Game.card(int(card.get("code", 0))).get("name", "")) if _known(info, i) else "Hidden card"
			var where := place(card)
			label = ("Select" if i < n_select else "Remove") + " · " + name + ((" (" + where + ")") if where != "" else "")
		out.append({"label": label, "response": r})
	return out

## The tiles of one page on the window's card, with the marks and the focus frame.
static func draw_tiles(ci: Control, tiles: Array, picked: Dictionary, first: int, count: int, rect_of: Callable, tile: Vector2, textures: Dictionary, focus: Rect2, t: float) -> void:
	var tf := UIKit.font("text")
	for slot in range(0, mini(count, tiles.size() - first)):
		var i := first + slot
		var e: Dictionary = tiles[i]
		var r: Rect2 = rect_of.call(slot)
		var pic := Rect2(r.position, tile)
		if e.get("text_only", false):
			ci.draw_style_box(UIKit.panel(UIKit.PANEL_HI if picked.has(i) else UIKit.PANEL, 10, Color(1, 1, 1, 0.16)), pic)
			UIKit.draw_block(ci, UIKit.font("display"), pic.grow(-12), str(e.label), 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		else:
			var path: String = Game.card_image(int(e.code)) if int(e.code) > 0 else DuelLook.back_for(int(e.p))
			if not textures.has(path):
				textures[path] = Backend.texture(path)
			if textures[path]:
				ci.draw_texture_rect(textures[path], pic, false, Color(1, 1, 1, 1) if picked.has(i) or picked.is_empty() else Color(0.8, 0.8, 0.8))
			if str(e.badge) != "":
				var bw := tf.get_string_size(str(e.badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 12
				ci.draw_style_box(UIKit.panel(Color("172330eb"), 5, Color("9ac2b4")), Rect2(pic.position + Vector2(4, 4), Vector2(bw, 26)))
				ci.draw_string(tf, pic.position + Vector2(10, 23), str(e.badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UIKit.TEXT)
			UIKit.draw_block(ci, tf, Rect2(r.position.x - 6, pic.end.y + 4, r.size.x + 12, 50), str(e.label), 20, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		if picked.has(i):
			ci.draw_style_box(UIKit.panel(Color(0, 0, 0, 0), 8, UIKit.GOLD), pic.grow(3))
			ci.draw_circle(pic.position + Vector2(pic.size.x - 20, 20), 16, UIKit.GOLD)
			ci.draw_polyline(PackedVector2Array([pic.position + Vector2(pic.size.x - 29, 20), pic.position + Vector2(pic.size.x - 22, 28), pic.position + Vector2(pic.size.x - 10, 12)]), UIKit.INK, 4.0, true)
	if focus.size != Vector2.ZERO:
		UIKit.draw_focus(ci, focus.grow(6), 10, t)
