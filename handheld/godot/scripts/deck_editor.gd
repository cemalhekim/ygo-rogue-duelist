class_name DeckEditor
extends Control
## The deck editor (web renderDraft, the draft stage of a run) in the web's wide layout: the header (deck counts,
## tabs, status line), the Next duel count button, and the Deck pane beside the Collection pane (splitDeckPanes).
## Pad: D-pad moves between the cards of both panes, A adds a Collection card / takes a Deck card out ("toggle"),
## X inspects, Y opens sort / filter, LB/RB switch the type tab, LT/RT page the focused pane, Start "Next duel"
## (refused below the minimum), B back to the title. Select (Settings) arrives with the settings screen.

signal back
signal next_duel

const DECK_AT := Vector2(43, 256)
const TILE_W := 106.0

## Sort and filters stay as the player left them while the game runs (web deck-sort-preference.js keeps the sort).
static var sort := "Newest"
static var filters := {}
var tab := "All"
var header: DeckHeader
var deck_pane: DeckPane
var coll_pane: DeckPane
var next_button: GameButton
var legend: Legend
var modals: Array[Modal] = []
## The pane holding the focus.
var pane: DeckPane
var busy := false
var _toast := ""
var _toast_t := 0.0
var _toast_layer: Control
var _was_short := true
var _in := Spring.new(0.0, 160.0, 19.0)
var _legend_now: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	header = DeckHeader.new()
	add_child(header)
	deck_pane = DeckPane.new("Deck", DECK_AT, 6, 4, TILE_W)
	deck_pane.empty_text = "Press A on a card in your collection to add it."
	add_child(deck_pane)
	coll_pane = DeckPane.new("Collection", Vector2(DECK_AT.x + deck_pane.size.x + 24, DECK_AT.y), 9, 4, TILE_W)
	add_child(coll_pane)
	next_button = GameButton.make("", Vector2(1592, 34), Vector2(280, 96))
	next_button.font_size = 52
	add_child(next_button)
	_toast_layer = Control.new()
	_toast_layer.size = Vector2(1920, 1080)
	_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_layer.z_index = 40
	_toast_layer.draw.connect(_draw_toast)
	add_child(_toast_layer)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	_in.target = 1.0
	pane = coll_pane
	_refresh(true)
	# Start on the first card of the Collection (where new cards wait), else the Deck.
	pane = coll_pane if not coll_pane.items.is_empty() else deck_pane
	_focus(pane, 0 if not pane.items.is_empty() else -1)

func _process(dt: float) -> void:
	_in.step(dt)
	var k := clampf(_in.value, 0.0, 1.0)
	header.modulate.a = k
	header.position.y = (1.0 - float(_in.value)) * -30.0
	next_button.modulate.a = k
	for p in [deck_pane, coll_pane]:
		p.modulate.a = k
	deck_pane.position.y = DECK_AT.y + (1.0 - float(_in.value)) * 60.0
	coll_pane.position.y = DECK_AT.y + (1.0 - float(_in.value)) * 90.0
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast_layer.queue_redraw()

## Rebuilds the panes from the run. `reset` goes back to the first pages (a tab, sort or filter change).
func _refresh(reset: bool = false, arrivals: Dictionary = {}) -> void:
	var r := DeckRules.run()
	var list := DeckRules.order(r, tab, sort, filters)
	var sides := DeckRules.split(r, list)
	deck_pane.set_items(sides[0], reset, arrivals)
	coll_pane.empty_text = "No Extra Deck cards to add." if tab == "Extra" else "Every card is in your deck."
	if tab == "Extra" and list.is_empty():
		coll_pane.empty_text = "No Extra Deck cards yet. Fusion Monsters you get will appear here."
	coll_pane.set_items(sides[1], reset, arrivals)
	var counts := DeckRules.counts(r)
	var minimum := DeckRules.minimum(r)
	header.counts = counts
	header.minimum = minimum
	header.limit_text = DeckRules.copy_limit_text(r)
	header.read_only = ""
	if DeckRules.fixed(r):
		var copycat := bool(Game.character(int(r.get("character", -1))).get("copycat", false))
		header.read_only = "Copycat’s borrowed deck is read-only." if copycat else "Dueling Engine’s fixed starter deck is read-only."
	header.tab = tab
	header.status = _status(list.size())
	next_button.text = "%d/%d+" % [counts[0], minimum]
	var short := _short()
	next_button.disabled = short or (not DeckRules.fixed(r) and counts[0] > 60)
	# web deckReadyFeedback: the count lights up the moment the deck reaches its minimum.
	if _was_short and not short and not reset:
		next_button.punch()
		Pad.rumble(0.3, 0.2, 0.1)
	_was_short = short
	_update_legend()

func _short() -> bool:
	var r := DeckRules.run()
	return not DeckRules.fixed(r) and DeckRules.counts(r)[0] < DeckRules.minimum(r)

func _status(n: int) -> String:
	var parts: Array = ["Sort: " + sort]
	if filters.has("race"):
		parts.append(filters.race)
	if filters.has("attribute"):
		parts.append(filters.attribute)
	if filters.has("level"):
		for l in DeckRules.LEVELS:
			if l[0] == filters.level:
				parts.append(l[1])
	parts.append("%d cards" % n)
	return " · ".join(parts)

func _focus(p: DeckPane, k: int) -> void:
	for other in [deck_pane, coll_pane]:
		if other != p:
			other.set_focus(-1)
	pane = p
	p.set_focus(k, modals.is_empty())
	_update_legend()

## After the contents change: the focus stays on the same slot of its pane, or the nearest card that is left.
func _settle_focus() -> void:
	var k := mini(maxi(pane.focus, 0), pane.shown().size() - 1)
	if k < 0:
		var other := coll_pane if pane == deck_pane else deck_pane
		if not other.shown().is_empty():
			_focus(other, 0)
			return
	_focus(pane, k)

func _focused_index() -> int:
	var list := pane.shown()
	return int(list[pane.focus]) if pane.focus >= 0 and pane.focus < list.size() else -1

func _update_legend() -> void:
	var list: Array
	if not modals.is_empty():
		list = modals[-1].legend_entries
	else:
		list = []
		if _focused_index() >= 0:
			list += [["a", "Add / remove"], ["x", "Inspect"]]
		list += [["y", "Sort / filter"], [["lb", "rb"], "Tabs"]]
		# Only toward a page that exists (like the pane heading's prompts).
		var paging: Array = []
		if pane.page > 0:
			paging.append("lt")
		if pane.page < pane.pages() - 1:
			paging.append("rt")
		if not paging.is_empty():
			list.append([paging, "Page"])
		list += [["start", "Next duel"], ["b", "Back"]]
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func toast(text: String) -> void:
	_toast = text
	_toast_t = 2.4
	_toast_layer.queue_redraw()

## A short message over the grid (web toast()).
func _draw_toast() -> void:
	if _toast_t <= 0.0:
		return
	var a := clampf(_toast_t / 0.3, 0.0, 1.0) * clampf((2.4 - _toast_t) / 0.15, 0.0, 1.0)
	var f := UIKit.font("text")
	var fs := UIKit.fit_line(f, _toast, 1200, 32, 18)
	var w := f.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(960 - w / 2.0 - 36, 560 + (1.0 - a) * 16.0, w + 72, 72)
	_toast_layer.draw_style_box(UIKit.panel(Color(Color("0d2029"), 0.96 * a), 20, Color(Color("ffe09b"), 0.6 * a)), r)
	_toast_layer.draw_string(f, Vector2(r.position.x + 36, r.position.y + 47), _toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIKit.TEXT, a))

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	var rects: Array = deck_pane.rects() + coll_pane.rects()
	var split := deck_pane.shown().size()
	var from := pane.focus + (0 if pane == deck_pane else split)
	if pane.focus < 0:
		return
	var to := FocusNav.nearest(rects, from, d)
	if to < 0:
		return
	if to < split:
		_focus(deck_pane, to)
	else:
		_focus(coll_pane, to - split)
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	match name:
		"a":
			_toggle()
		"x":
			var i := _focused_index()
			if i >= 0:
				pane.focused_tile().punch()
				_push(CardDialog.new(int(DeckRules.pool(DeckRules.run())[i])))
		"y":
			var menu := DeckMenu.new(sort, filters, DeckRules.races(DeckRules.run()), _count, DeckRules.fixed(DeckRules.run()))
			menu.changed.connect(_on_menu_changed)
			menu.reset.connect(_on_reset)
			menu.deselect.connect(_ask_deselect)
			_push(menu)
		"lb", "rb":
			var n := DeckRules.TABS.size()
			tab = DeckRules.TABS[(DeckRules.TABS.find(tab) + (1 if name == "rb" else -1) + n) % n]
			header.kick_tab()
			Sfx.play("tick")
			Pad.rumble(0.2, 0.1, 0.05)
			_refresh(true)
			_settle_focus()
		"lt", "rt":
			if pane.turn(1 if name == "rt" else -1):
				Sfx.play("tick")
				Pad.rumble(0.2, 0.1, 0.05)
				_settle_focus()
			else:
				Pad.rumble(0.1, 0.0, 0.03)
		"start":
			_next_duel()
		"b":
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

## A: the focused card goes into the Deck or back to the Collection (web tapDraft → command('toggle', index)).
func _toggle() -> void:
	var i := _focused_index()
	if i < 0 or busy:
		return
	var r := DeckRules.run()
	var tile := pane.focused_tile()
	if DeckRules.fixed(r):
		_refuse(tile, "Copycat uses the borrowed deck plus one Copycat." if Game.character(int(r.get("character", -1))).get("copycat", false) else "The Dueling Engine uses a fixed deck chosen after victories.")
		return
	if pane == coll_pane and DeckRules.over_limit(r, i):
		_refuse(tile, DeckRules.limit_message(r))
		return
	tile.punch()
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	busy = true
	var from := tile.position + pane.position
	await Game.command("toggle", i)
	busy = false
	if not Game.last_ok:
		toast("The deck could not be changed.")
		return
	_refresh(false, {i: from})
	_settle_focus()

func _refuse(tile: DeckTile, text: String) -> void:
	if tile:
		tile.pos.velocity += Vector2(260, 0)
	Sfx.play("back")
	Pad.rumble(0.2, 0.3, 0.12)
	toast(text)

## Start: "Next duel" with a deck at its minimum (web .draft-next[data-do="routes"] → go('routes'), no command);
## below the minimum it is refused with the web's deck-fill heading.
func _next_duel() -> void:
	if busy:
		return
	if next_button.disabled:
		next_button.scl.kick(-2.0)
		var r := DeckRules.run()
		var need: int = DeckRules.minimum(r) - int(DeckRules.counts(r)[0])
		if need > 0:
			_refuse(null, "Your deck needs 1 more card" if need == 1 else "Your deck needs %d more cards" % need)
		else:
			_refuse(null, "Your Main Deck holds more than 60 cards.")
		return
	next_button.punch()
	Sfx.play("open")
	Pad.rumble(0.35, 0.25, 0.1)
	next_duel.emit()

func _count(s: String, f: Dictionary) -> int:
	return DeckRules.order(DeckRules.run(), tab, s, f).size()

func _on_menu_changed(s: String, f: Dictionary) -> void:
	sort = s
	filters = f
	_refresh(true)
	_settle_focus()

func _on_reset() -> void:
	sort = "Newest"
	filters = {}
	tab = "All"
	_refresh(true)
	_settle_focus()

func _ask_deselect() -> void:
	var confirm := ConfirmDialog.new("Deselect all?", "Take every card out of your deck?", "Deselect all")
	confirm.confirmed.connect(_deselect.bind(confirm))
	_push(confirm)

func _deselect(confirm: ConfirmDialog) -> void:
	confirm.busy = true
	await Game.command("deselect-all")
	confirm.busy = false
	confirm.close()
	_refresh(false)
	_settle_focus()

## A dialog over the editor (Starting deck, inspection, sort / filter): it takes the pad and the legend; closing it
## restores the focus that opened it.
func open_dialog(m: Modal) -> void:
	_push(m)

func _push(m: Modal) -> void:
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	add_child(m)
	move_child(legend, -1)
	pane.set_focus(pane.focus, false)
	Pad.lock()
	_update_legend()

func _pop(m: Modal) -> void:
	modals.erase(m)
	if modals.is_empty():
		_settle_focus()
	_update_legend()
