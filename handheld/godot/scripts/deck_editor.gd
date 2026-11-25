class_name DeckEditor
extends Control
## The deck editor (web renderDraft, the draft stage of a run) in the web's wide layout: the header (deck counts,
## tabs, status line), the Next duel count button, and the Deck pane beside the Collection pane (splitDeckPanes).
## Pad: D-pad moves between the cards of both panes, A adds a Collection card / takes a Deck card out ("toggle"),
## X inspects, Y opens sort / filter, LB/RB switch the type tab, LT/RT page the focused pane, Start "Next duel"
## (refused below the minimum), Select opens Settings (web header Settings), B back to the title (between duels: "Back
## to shop" / "Back to rewards").

signal back
signal next_duel

## B's label: "Back" (to the title), or between duels "Back to shop" / "Back to rewards" (web draft header button).
var back_label := "Back"

const DECK_AT := Vector2(43, 256)
const TILE_W := 106.0

## The type tab, sort and filters live in Game.deck_view: kept across the run's screens, reset after a duel and for a
## new run (Game.command), like the web's draftTab / draftSort / deckSearches.draft.
var tab: String:
	get: return Game.deck_view.tab
	set(v): Game.deck_view.tab = v
var sort: String:
	get: return Game.deck_view.sort
	set(v): Game.deck_view.sort = v
var filters: Dictionary:
	get: return Game.deck_view.filters
	set(v): Game.deck_view.filters = v
var header: DeckHeader
var deck_pane: DeckPane
var coll_pane: DeckPane
var next_button: GameButton
var legend: Legend
var modals: Array[Modal] = []
## The pane holding the focus.
var pane: DeckPane
var busy := false
var _toast: Toast
## Cards flying between the panes draw here, above both panes (each pane clips its own grid).
var _fly: Control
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
	_fly = Control.new()
	_fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly.z_index = 10
	add_child(_fly)
	_toast = Toast.new()
	add_child(_toast)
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

## Rebuilds the panes from the run. `reset` goes back to the first pages (a tab, sort or filter change).
func _refresh(reset: bool = false, arrivals: Array = []) -> void:
	var r := DeckRules.run()
	var list := DeckRules.order_marked(r, tab, sort, filters)
	var sides := DeckRules.split(r, list)
	# Stack Duplicate Cards (web deck-stacks.js, split view): each pane collapses its own copies into one tile; A on a
	# Deck stack takes one copy out, A on a Collection stack puts one in.
	var stacks := [{}, {}]
	var members := [{}, {}]
	if GameSettings.stacks():
		for k in 2:
			var g := DeckRules.stacked(r, sides[k])
			sides[k] = g[0]
			stacks[k] = g[1]
			members[k] = g[2]
	deck_pane.members = members[0]
	coll_pane.members = members[1]
	deck_pane.set_items(sides[0], reset, arrivals, stacks[0])
	coll_pane.empty_text = "No Extra Deck cards to add." if tab == "Extra" else "Every card is in your deck."
	if tab == "Extra" and list.is_empty():
		coll_pane.empty_text = "No Extra Deck cards yet. Fusion Monsters you get will appear here."
	coll_pane.set_items(sides[1], reset, arrivals, stacks[1])
	var counts := DeckRules.counts(r)
	var minimum := DeckRules.minimum(r)
	header.counts = counts
	header.minimum = minimum
	header.limit_text = DeckRules.copy_limit_text(r)
	header.read_only = ""
	if DeckRules.fixed(r):
		var copycat := bool(Game.run_character(r).get("copycat", false))
		header.read_only = "Copycat’s borrowed deck is read-only." if copycat else "Dueling Engine’s fixed starter deck is read-only."
	header.tab = tab
	header.paged = deck_pane.pages() > 1 or coll_pane.pages() > 1
	header.status = DeckHeader.status_line(sort, filters, list.size())
	next_button.text = "%d/%d+" % [counts[0], minimum]
	var short := _short()
	next_button.disabled = short or _too_many()
	# web deckReadyFeedback: the count lights up the moment the deck reaches its minimum.
	if _was_short and not short and not reset:
		next_button.punch()
		Pad.rumble(0.3, 0.2, 0.1)
	_was_short = short
	_update_legend()

func _short() -> bool:
	var r := DeckRules.run()
	return not DeckRules.fixed(r) and DeckRules.counts(r)[0] < DeckRules.minimum(r)

## web: the Next duel arrow is disabled with more than 60 Main Deck cards (no message).
func _too_many() -> bool:
	var r := DeckRules.run()
	return not DeckRules.fixed(r) and DeckRules.counts(r)[0] > 60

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
		# A disabled action shows no glyph: Start does nothing over 60 cards (below the minimum it tells why).
		if not _too_many():
			list.append(["start", "Next duel"])
		list.append(["select", "Settings"])
		list.append(["b", back_label])
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func toast(text: String) -> void:
	_toast.show_text(text)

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
				var dialog := DeckCardDialog.new(int(DeckRules.pool(DeckRules.run())[i]))
				dialog.mark_requested.connect(_cycle_mark)
				_push(dialog)
		"y":
			var r := DeckRules.run()
			var has_random := DeckRules.pool(r).any(func(id): return DeckGenres.random_id(int(id)))
			var menu := DeckMenu.new(sort, filters, DeckRules.races(r), _count, DeckRules.fixed(r), has_random)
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
		"select":
			Sfx.play("open")
			Pad.rumble(0.3, 0.2, 0.08)
			_push(SettingsWindow.new())
		"b":
			# Not while a toggle waits for the backend (its coroutine would resume on a freed editor).
			if busy:
				return
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

## A: the focused card goes into the Deck or back to the Collection (web tapDraft → command('toggle', index)).
func _toggle() -> void:
	var i := _focused_index()
	if i < 0 or busy:
		return
	# web deck-stacks.js: a Deck stack gives up its last copy in (g.in[last]); a Collection stack its first.
	if pane == deck_pane and pane.members.has(i):
		i = int(pane.members[i][-1])
	var r := DeckRules.run()
	var tile := pane.focused_tile()
	if DeckRules.fixed(r):
		_refuse(tile, "Copycat uses the borrowed deck plus one Copycat." if Game.run_character(r).get("copycat", false) else "The Dueling Engine uses a fixed deck chosen after victories.")
		return
	if pane == coll_pane and DeckRules.over_limit(r, i):
		_refuse(tile, DeckRules.limit_message(r))
		return
	tile.punch()
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	busy = true
	var from := pane.slot_of(i)
	var to_pane := deck_pane if pane == coll_pane else coll_pane
	await Game.command("toggle", i, true)
	busy = false
	if not Game.last_ok:
		_refuse(tile, Game.last_error if Game.last_error != "" else "The deck could not be changed.")
		return
	_refresh(false, [i])
	_settle_focus()
	_fly_card(i, from, to_pane)

## The toggled card flies from its old slot to its new one (or toward the other pane when it lands on another page).
func _fly_card(i: int, from: Rect2, to_pane: DeckPane) -> void:
	if from.size == Vector2.ZERO:
		return
	var ghost := DeckTile.new().setup(i, int(DeckRules.pool(DeckRules.run())[i]), from.position, TILE_W)
	ghost.appear.value = 1.0
	ghost.in_deck = to_pane == deck_pane
	var to := to_pane.slot_of(i)
	ghost.pos.target = to.position if to.size != Vector2.ZERO else to_pane.position + Vector2(to_pane.size.x / 2.0 - TILE_W / 2.0, 0)
	_fly.add_child(ghost)
	ghost.mark = DeckRules.mark(DeckRules.run(), ghost.card_id)
	get_tree().create_timer(0.3).timeout.connect(ghost.leave)

## Y in the inspection: the card's mark cycles Maybe → Yes → No (web cycleMark → command('mark', [id, next])); the
## grid repaints without reordering, and the character keeps it when "Save marks from runs" is on (keepRunMark).
func _cycle_mark(id: int) -> void:
	if busy:
		return
	var r := DeckRules.run()
	var next := DeckRules.next_mark(DeckRules.mark(r, id))
	busy = true
	await Game.command("mark", [id, next], true)
	busy = false
	if not Game.last_ok:
		toast(Game.last_error if Game.last_error != "" else "The mark could not be changed.")
		return
	var settings = DeckRules.keep_run_mark(Game.state.get("settings"), int(DeckRules.run().get("character", -1)), id, next)
	if settings != null:
		await Game.command("settings", settings)
	deck_pane.repaint()
	coll_pane.repaint()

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
		var r := DeckRules.run()
		var need: int = DeckRules.minimum(r) - int(DeckRules.counts(r)[0])
		# Over 60 the web's arrow is simply disabled: nothing happens.
		if need > 0:
			next_button.scl.kick(-2.0)
			_refuse(null, "Your deck needs 1 more card" if need == 1 else "Your deck needs %d more cards" % need)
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
## restores the focus that opened it. A dialog under another one shows no focus frame.
func open_dialog(m: Modal) -> void:
	_push(m)

func _push(m: Modal) -> void:
	if not modals.is_empty():
		modals[-1].covered = true
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	m.legend_changed.connect(_update_legend)
	add_child(m)
	move_child(legend, -1)
	pane.set_focus(pane.focus, false)
	Pad.lock()
	_update_legend()

func _pop(m: Modal) -> void:
	modals.erase(m)
	# Stack Duplicate Cards may have changed in Settings: the panes are laid out again at once.
	if m is SettingsWindow:
		_refresh(false)
	if not modals.is_empty():
		modals[-1].covered = false
	if modals.is_empty():
		_settle_focus()
	_update_legend()
