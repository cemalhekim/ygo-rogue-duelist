class_name CardGridDialog
extends Modal
## A dialog holding a grid of cards (web dialog() with a .cardgrid: the opponent's deck, a pack's contents). The cards
## are the pack theatre's PackPull tiles, face up, with the card's name or a caption under each; more cards than a page
## holds are paged with LT/RT ("Page n/m"), never scrolled. D-pad moves (left/right in card order), X asks the host
## screen to inspect the focused card (`inspect`), B closes.
## Desk mode: hover focuses a card, a left click or a right click (or the inspect key) inspects it (web: a click on a
## grid card inspects), the page arrows and the wheel turn the pages (LT / RT); a subclass whose A acts on the card
## (Golden Card Sleeve) sets `click_inspects` false, so a left click takes its A path instead.

signal inspect(id: int)

const COLS := 10
const ROWS := 2
const GAP := 14.0
## Between card rows: the focused card's corner brackets (UIKit.FOCUS_REACH, up to 15 px while breathing) stay clear
## of the card below.
const ROW_GAP := 26.0

## [{id, caption, tier}]
var entries: Array = []
var tiles: Array[PackPull] = []
var sel := 0
var page := 0
## Shown in the grid area when there are no cards ("Loading card odds…", an error).
var message := ""
## Top of the grid inside the card; subclasses with a header move it down.
var grid_top := 100.0
## Under every card: the name (true) or the entry's caption.
var names := true
## Desk mode: a left click on a card inspects it (false: the generic A path, for a grid whose A chooses the card).
var click_inspects := true

func _init(heading: String, card_size: Vector2 = Vector2(1800, 940)) -> void:
	super(card_size, heading)
	_update_legend()

func per_page() -> int:
	return COLS * ROWS

func pages() -> int:
	return maxi(1, ceili(entries.size() / float(per_page())))

func set_entries(list: Array) -> void:
	entries = list
	page = 0
	sel = 0
	show_page(0, false)

func grid_area() -> Rect2:
	return Rect2(40, grid_top, card.size.x - 80, card.size.y - grid_top - 76)

func show_page(p: int, animate: bool = true) -> void:
	page = clampi(p, 0, pages() - 1)
	for t in tiles:
		t.queue_free()
	tiles.clear()
	var shown := entries.slice(page * per_page(), (page + 1) * per_page())
	if shown.is_empty():
		_update_legend()
		return
	var area := grid_area()
	var name_h := 44.0
	var w := minf((area.size.x - (COLS - 1) * GAP) / COLS - 12.0, ((area.size.y - (ROWS - 1) * ROW_GAP) / ROWS - name_h - 12.0) / PackPull.RATIO)
	if names:
		var titles: Array = []
		for e in shown:
			titles.append(Game.card(int(e.id)).get("name", ""))
		name_h = PackPull.name_height(titles, w)
		w = minf((area.size.x - (COLS - 1) * GAP) / COLS - 12.0, ((area.size.y - (ROWS - 1) * ROW_GAP) / ROWS - name_h - 12.0) / PackPull.RATIO)
	var tile := Vector2(w + 12.0, w * PackPull.RATIO + 12.0 + name_h)
	var block := Vector2(COLS * tile.x + (COLS - 1) * GAP, ROWS * tile.y + (ROWS - 1) * ROW_GAP)
	var origin := area.position + Vector2((area.size.x - block.x) / 2.0, 0)
	for i in shown.size():
		var e: Dictionary = shown[i]
		var pull := PackPull.new().setup(int(e.id), str(e.get("tier", "")), origin + Vector2((i % COLS) * (tile.x + GAP), (i / COLS) * (tile.y + ROW_GAP)), w, name_h)
		pull.caption = str(e.get("caption", "")) if not names else ""
		# A hidden entry (a face-down banished card in a duel pile) stays face down and nameless.
		if e.get("hidden", false):
			pull.title = ""
			pull.appear.target = 1.0
			pull.appear.value = 1.0
			pull.modulate.a = 1.0
			pull.scale = Vector2.ONE
		else:
			pull.turn(true)
		if animate:
			pull.appear.value = 0.0
			pull.appear.velocity = 0.5 - i * 0.04
			pull.modulate.a = 0.0
		tiles.append(pull)
		card.add_child(pull)
	sel = mini(sel, tiles.size() - 1)
	_update_legend()

func _process(dt: float) -> void:
	super(dt)
	for i in tiles.size():
		tiles[i].focused = i == sel and not covered and not busy and not focus_elsewhere()

## True while the window's focus sits on something other than a card (a subclass's header control).
func focus_elsewhere() -> bool:
	return false

func draw_card(_time: float) -> void:
	draw_header()
	if tiles.is_empty() and message != "":
		UIKit.draw_block(card, UIKit.font("text"), grid_area(), message, 30, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		var d := UIKit.font("display")
		var w := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var x := card.size.x - 60.0 - 52.0 - w
		var y := card.size.y - 30.0
		if page > 0:
			page_arrow(-1, Rect2(x - 56.0, y - 31, 36, 36))
		card.draw_string(d, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		if page < pages() - 1:
			page_arrow(1, Rect2(x + w + 16.0, y - 31, 36, 36))

## Content above the grid (subclasses).
func draw_header() -> void:
	pass

## Legend entries of the subclass before the paging (x, y, lb/rb in the fixed order) and after it (start, select).
func extra_legend() -> Array:
	return []

func late_legend() -> Array:
	return []

func _update_legend() -> void:
	var list: Array = []
	if sel < tiles.size() and tiles[sel].turned:
		list.append(["x", "Inspect", "mouse:left" if click_inspects else "mouse:right"])
	list += extra_legend()
	# LT / RT turn the pages; past the first / last page they step to the previous / next item of a sequence.
	if page > 0 and page < pages() - 1:
		list.append([["lt", "rt"], "Page", "mouse:wheel"])
	else:
		if page > 0:
			list.append(["lt", "Page", "mouse:wheel"])
		elif step_text != "" and step_prev:
			list.append(["lt", "Previous", "mouse:wheel"])
		if page < pages() - 1:
			list.append(["rt", "Page", "mouse:wheel"])
		elif step_text != "" and step_next:
			list.append(["rt", "Next", "mouse:wheel"])
	list += late_legend()
	list.append(["b", "Close"])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing() or tiles.is_empty():
		return
	var to := -1
	if d.x != 0:
		to = sel + d.x
		if to < 0 or to >= tiles.size():
			to = -1
	else:
		var rects: Array = []
		for t in tiles:
			rects.append(Rect2(t.position, t.size))
		to = FocusNav.nearest(rects, sel, d)
	if to >= 0:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_update_legend()

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	match name:
		"x":
			if sel < tiles.size() and tiles[sel].turned:
				tiles[sel].scl.kick(-2.0)
				Sfx.play("open")
				inspect.emit(tiles[sel].id)
			return
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				show_page(p)
				Sfx.play("tick")
				Pad.rumble(0.15, 0.0, 0.04)
			else:
				try_step(name)
			return
	super(name)

## Desk mode: the cards ("t:<i>", inspect) and the page arrows.
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var out: Array = []
	for i in tiles.size():
		out.append({"id": "t:%d" % i, "rect": tiles[i].get_global_transform() * Rect2(Vector2.ZERO, tiles[i].size), "inspect": tiles[i].turned})
	return out + pager_targets()

func pointer_focus(id: Variant) -> void:
	var i := int(str(id).substr(2)) if str(id).begins_with("t:") else -1
	if i < 0 or i >= tiles.size() or i == sel:
		return
	sel = i
	Sfx.play("tick")
	_update_legend()

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if super(id, button):
		return true
	if button == MOUSE_BUTTON_LEFT and click_inspects and str(id).begins_with("t:"):
		pointer_focus(id)
		pad_button("x")
		return true
	return false

## The wheel turns the pages (and past the ends steps through the host's sequence).
func pointer_pages() -> bool:
	return pages() > 1 or step_text != ""
