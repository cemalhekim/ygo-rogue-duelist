class_name NamePicker
extends SearchPicker
## Name Changer's choice (web choice-relics-ui.js namePickMarkup): "Choose an archetype. Your monsters are also treated
## as it for the rest of the run.", the search over archetype names ("Search archetypes"), each archetype with its
## monster count, and "Choose <archetype>" (name-change).

## The search stays for the next Name Changer (web namePick).
static var query := ""

func _init() -> void:
	super("Name Changer", "Choose an archetype. Your monsters are also treated as it for the rest of the run.", "Search archetypes")
	cols = 3
	rows = 8
	cell = Vector2(286, 72)
	keyboard.text = query
	ready_list()

func search() -> void:
	query = keyboard.text
	var q := query.to_lower()
	var list: Array = []
	for a in Game.content.get("archetypes", []):
		if q == "" or str(a.name).to_lower().contains(q):
			list.append(a)
	total = list.size()
	results = list
	if picked != null and not picked in results:
		picked = null

func confirm_label() -> String:
	return "Choose " + str(picked.name) if picked != null else "Choose an archetype"

func empty_text() -> String:
	return "No archetype matches."

func draw_result(i: int, r: Rect2, _t: float) -> void:
	var a: Dictionary = results[i]
	var on: bool = picked != null and picked == a
	card.draw_style_box(UIKit.panel(Color("1d4f5f") if on else UIKit.PANEL, 10, ShopItem.PICK if on else Color(1, 1, 1, 0.12)), r)
	UIKit.draw_block(card, UIKit.font("text"), Rect2(r.position.x + 12, r.position.y + 4, r.size.x - 24, 38), str(a.name), 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	card.draw_string(UIKit.font("text"), Vector2(r.position.x + 12, r.end.y - 10), "%d monsters" % int(a.get("monsters", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)

func send() -> void:
	await Game.command("name-change", int(picked.setcode), true)
	if Game.last_ok:
		query = ""
