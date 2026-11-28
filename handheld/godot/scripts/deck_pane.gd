class_name DeckPane
extends Control
## One side of the wide deck editor (web .deck-split-pane): a titled panel ("DECK 23", "COLLECTION 41") holding a
## fixed grid of card tiles. What does not fit is paged with LT/RT ("Page n/m" in the heading), never scrolled.
## Tiles are kept per pool index, so a card that stays on the page springs to its new place instead of popping.

const HEAD := 52.0
const PAD := 16.0
const GAP := 12.0

var title := ""
var count := 0
var cols := 6
var rows := 4
var tile_w := 104.0
## The text shown when the pane has no card (web splitDeckMarkup's empty line).
var empty_text := ""
## The same in desk mode ("" keeps empty_text).
var desk_empty_text := ""
var items: Array = []
## Stack Duplicate Cards: copies per shown representative (pool index → n); empty when stacks are off.
var copies := {}
## Stack Duplicate Cards: the pool indices each shown representative stands for (in the editor's order).
var members := {}
var page := 0
## The direction the pages were last turned (+1 forward): the next page that way is loaded ahead.
var _travel := 1
var tiles := {}
## The card area under the heading: it clips the tiles, so a page turn never draws over the panel edge or the other
## pane.
var grid: Control
## Slot (on the shown page) of the focused card, -1 when the focus is in the other pane. Kept while a dialog is open.
var focus := -1
## False while a dialog covers the editor: the focus frame hides, the slot is remembered.
var active := true

func _init(heading: String, at: Vector2, columns: int, row_count: int, card_w: float) -> void:
	title = heading
	cols = columns
	rows = row_count
	tile_w = card_w
	position = at
	size = Vector2(PAD * 2 + cols * tile_w + (cols - 1) * GAP, HEAD + PAD * 2 + rows * tile_w * DeckTile.RATIO + (rows - 1) * GAP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid = Control.new()
	grid.position = Vector2(0, HEAD)
	grid.size = size - Vector2(0, HEAD)
	grid.clip_contents = true
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grid)
	Pad.mode_changed.connect(_on_mode)

## The heading's prompts and the empty line follow the input mode.
func _on_mode(_mode: String) -> void:
	queue_redraw()

func per_page() -> int:
	return cols * rows

func pages() -> int:
	return maxi(1, ceili(items.size() / float(per_page())))

## New contents. The page is kept when it still exists (a card added or removed), else the last page is shown.
## `arrivals`: pool indices whose card is flying in from the other pane (the editor draws that flight); their tiles
## wait until it lands.
func set_items(list: Array, reset_page: bool = false, arrivals: Array = [], stacks: Dictionary = {}) -> void:
	items = list
	copies = stacks
	count = list.size()
	if not stacks.is_empty():
		count = 0
		for i in list:
			count += int(stacks.get(i, 1))
	page = 0 if reset_page else clampi(page, 0, pages() - 1)
	_layout(0, arrivals)

## Repaints the shown tiles (a mark changed) without moving any card (web paintMarks).
func repaint() -> void:
	_layout()

## Where pool index `i` sits on the shown page, in the parent's coordinates; an empty rect when it is not shown.
func slot_of(i: int) -> Rect2:
	var k := shown().find(i)
	# A copy inside a stack lands on its stack's tile.
	if k < 0:
		for rep in members:
			if i in members[rep]:
				k = shown().find(int(rep))
	if k < 0:
		return Rect2()
	var r := slot_rect(k)
	return Rect2(r.position + position, r.size)

func turn(d: int) -> bool:
	var next := clampi(page + d, 0, pages() - 1)
	if next == page:
		return false
	page = next
	_layout(d)
	return true

## Pool indices on the shown page.
func shown() -> Array:
	return items.slice(page * per_page(), (page + 1) * per_page())

func slot_rect(k: int) -> Rect2:
	var at := Vector2(PAD + (k % cols) * (tile_w + GAP), HEAD + PAD + (k / cols) * (tile_w * DeckTile.RATIO + GAP))
	return Rect2(at, Vector2(tile_w, tile_w * DeckTile.RATIO))

## Rects of the shown cards in the parent's coordinates (for focus moves across panes).
func rects() -> Array:
	var out: Array = []
	for k in shown().size():
		var r := slot_rect(k)
		out.append(Rect2(r.position + position, r.size))
	return out

## `slide`: a page turn (cards come in from that side); 0 keeps cards in place.
func _layout(slide: int = 0, arrivals: Array = []) -> void:
	var list := shown()
	var keep := {}
	for k in list.size():
		keep[int(list[k])] = k
	for i in tiles.keys():
		if not keep.has(i) or slide != 0:
			var t: DeckTile = tiles[i]
			if slide != 0:
				t.pos.target = t.pos.value - Vector2(slide * 160.0, 0)
			t.leave()
			tiles.erase(i)
	var r := DeckRules.run()
	var p := DeckRules.pool(r)
	var deck := {}
	for i in DeckRules.selected(r):
		deck[i] = true
	var fresh_from := int(r.get("new_cards_from")) if r.get("new_cards_from") != null else p.size()
	var golden: Array = (r.get("golden_cards") if r.get("golden_cards") is Array else []) + [r.get("golden_card")]
	for k in list.size():
		var i := int(list[k])
		var at := slot_rect(k).position - grid.position
		var t: DeckTile = tiles.get(i)
		if t == null:
			t = DeckTile.new().setup(i, int(p[i]), at + Vector2(slide * 160.0, 0), tile_w)
			t.appear.velocity = 0.6 - k * 0.04 if slide != 0 else 0.0
			if i in arrivals:
				t.hold = 0.3
			tiles[i] = t
			grid.add_child(t)
		t.pos.target = at
		t.in_deck = deck.has(i)
		t.fresh = i >= fresh_from
		t.golden = int(p[i]) in golden.map(func(v): return int(v) if v != null else -1)
		var c := Game.card(int(p[i]))
		var atk := DeckRules.stat(r, i, "atk")
		var def := DeckRules.stat(r, i, "defense")
		t.stats = "%s / %s" % ["?" if int(c.get("atk", 0)) < 0 else str(atk), "?" if int(c.get("defense", 0)) < 0 else str(def)] if DeckRules.type_bits(c) & 1 else ""
		t.mark = DeckRules.mark(r, int(p[i]))
		t.copies = int(copies.get(i, 1))
		t.focused = k == focus and active
	# The next page in the direction of travel loads ahead (a page turn shows it at once; both neighbours would not fit
	# beside this page in the card cache's budget).
	if slide != 0:
		_travel = signi(slide)
	var n := page + _travel
	if n >= 0 and n < pages():
		Game.prefetch_cards(items.slice(n * per_page(), (n + 1) * per_page()).map(func(i): return p[int(i)]))
	queue_redraw()

func set_focus(k: int, visible_frame: bool = true) -> void:
	focus = k
	active = visible_frame
	queue_redraw()
	var list := shown()
	for n in list.size():
		var t: DeckTile = tiles.get(int(list[n]))
		if t:
			t.focused = n == k and active

func focused_tile() -> DeckTile:
	var list := shown()
	return tiles.get(int(list[focus])) if focus >= 0 and focus < list.size() else null

func _draw() -> void:
	draw_style_box(UIKit.box(Color("0b1d26b3"), 12, Color("53798477")), Rect2(Vector2.ZERO, size))
	PixelDraw.line(self, Vector2(2, HEAD), Vector2(size.x - 2, HEAD), Color("53798455"), 1)
	var f := UIKit.spaced("display", 2)
	var head := title.to_upper()
	draw_string(f, Vector2(PAD + 4, 38), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.NAME)
	var hw := f.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(UIKit.font("display"), Vector2(PAD + 4 + hw + 12, 38), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("cfe0e6"))
	if pages() > 1:
		var text := _page_text()
		var d := UIKit.font("display")
		var w := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var x := size.x - PAD - 40.0 - w
		var pager := pager_rects()
		# A prompt only toward a page that exists, and only on the pane LT/RT page (the one holding the focus); desk mode:
		# clickable arrows on every paged pane (the wheel pages the pane under the pointer).
		for k in 2:
			if (page > 0) if k == 0 else (page < pages() - 1):
				if Pad.desk():
					PixelGlyphs.icon(self, ["play_left", "play_right"][k], pager[k].get_center(), UIKit.TEXT)
				elif focus >= 0:
					UIKit.draw_prompt(self, ["lt", "rt"][k], pager[k])
		draw_string(d, Vector2(x, 37), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	var empty := desk_empty_text if Pad.desk() and desk_empty_text != "" else empty_text
	if items.is_empty() and empty != "":
		UIKit.draw_block(self, UIKit.font("text"), Rect2(PAD + 20, HEAD + 40, size.x - PAD * 2 - 40, 120), empty, 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)

func _page_text() -> String:
	return "Page %d/%d" % [page + 1, pages()]

## The LT / RT prompts beside "Page n/m" (desk mode: the clickable arrows), in the pane's coordinates.
func pager_rects() -> Array:
	var w := UIKit.font("display").get_string_size(_page_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var x := size.x - PAD - 40.0 - w
	return [Rect2(x - 48.0, 9, 32, 32), Rect2(x + w + 10.0, 9, 32, 32)]
