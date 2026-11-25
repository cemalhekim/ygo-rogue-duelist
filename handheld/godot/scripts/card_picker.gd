class_name CardPicker
extends SearchPicker
## Card Picker's choice (web choice-relics-ui.js cardPickMarkup): "Choose any card in the game to add to your card
## pool.", the search over card names and texts ("Search card name or text"), the type chips All / Monsters / Spells /
## Traps, up to 60 matches (name matches first, then A-Z; the 50-coin Ancient Treasure never), and "Add <name>"
## (card-pick). X inspects a result.

signal inspect(id: int)

const ANCIENT_TREASURE := 190000050
const TYPES := [["all", "All"], ["monster", "Monsters"], ["spell", "Spells"], ["trap", "Traps"]]
## The search and type stay for the next Card Picker (web cardPick).
static var query := ""
static var type := 0

var _tex := {}

func _init() -> void:
	super("Card Picker", "Choose any card in the game to add to your card pool.", "Search card name or text")
	keyboard.text = query
	ready_list()

func chips() -> Array:
	return TYPES.map(func(x): return x[1])

func chip() -> int:
	return type

func set_chip(i: int) -> void:
	type = i

func search() -> void:
	query = keyboard.text
	var words := query.to_lower().split(" ", false)
	var q := query.to_lower()
	var kind: String = TYPES[type][0]
	var list: Array = []
	for c in Game.content.get("cards", []):
		if int(c.id) == ANCIENT_TREASURE:
			continue
		var bits := int(c.get("data", {}).get("type", 0))
		var t := "monster" if bits & 1 else ("spell" if bits & 2 else "trap")
		if kind != "all" and t != kind:
			continue
		if not words.is_empty():
			var hay := (str(c.name) + " " + str(c.get("desc", ""))).to_lower()
			if not Array(words).all(func(w): return hay.contains(w)):
				continue
		list.append(c)
	list.sort_custom(func(a, b):
		var an := str(a.name).to_lower().contains(q)
		var bn := str(b.name).to_lower().contains(q)
		if an != bn:
			return an
		return str(a.name) < str(b.name))
	total = list.size()
	results = list.slice(0, RESULTS).map(func(c): return int(c.id))
	if picked != null and not picked in results:
		picked = null

func confirm_label() -> String:
	return "Add " + str(Game.card(int(picked)).get("name", "")) if picked != null else "Choose a card"

func empty_text() -> String:
	return "No card matches."

func draw_result(i: int, r: Rect2, _t: float) -> void:
	var id := int(results[i])
	if not _tex.has(id):
		_tex[id] = Backend.texture(Game.card_image(id))
	var tex: Texture2D = _tex[id]
	if tex:
		card.draw_texture_rect(tex, r, false)
	if picked != null and int(picked) == id:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(5)
		sb.border_color = ShopItem.PICK
		card.draw_style_box(sb, r.grow(3))

func inspect_id(i: int) -> void:
	Sfx.play("open")
	inspect.emit(int(results[i]))

func send() -> void:
	await Game.command("card-pick", int(picked), true)
	if Game.last_ok:
		query = ""
