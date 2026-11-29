class_name DeckInput
## The deck editor's legend, its windows (inspection, sort / filter) and its desk mode (keyboard and mouse plan; web
## renderDraft / deck-editor-view.js click, contextmenu and wheel handlers, hotkeys in the "draft" scope). DeckEditor
## forwards its pointer_* and hotkey calls here.
## Targets: the cards of both panes ("c:deck:<slot>" / "c:coll:<slot>", inspect: hover focuses, a click adds / removes,
## a right click or the inspect key inspects, the wheel turns that pane), each pane behind its cards ("pane:deck" /
## "pane:coll": the wheel turns it, clicks do nothing), the panes' page arrows ("pg:deck:-1", …), the type tabs
## ("tab:<i>"), the status line ("menu": Sort / filter, as Y) and the Next duel count ("next", as Start).

## The legend (fixed order a x y lb rb lt rt start select b), with the desk prompts of each entry.
static func legend(e: DeckEditor) -> Array:
	if not e.modals.is_empty():
		return e.modals[-1].legend_entries
	var list: Array = []
	if e._focused_index() >= 0:
		list += [["a", "Add / remove"], ["x", "Inspect", "mouse:right"]]
	list += [["y", "Sort / filter", "hk:deck.search"], [["lb", "rb"], "Tabs", ["hk:tab.prev", "hk:tab.next"]]]
	# Only toward a page that exists (like the pane heading's prompts).
	var paging: Array = []
	if e.pane.page > 0:
		paging.append("lt")
	if e.pane.page < e.pane.pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page", "mouse:wheel"])
	# A disabled action shows no glyph: Start does nothing over 60 cards (below the minimum it tells why).
	if not e._too_many():
		list.append(["start", "Next duel", "hk:shop.next"])
	list.append(["select", "Settings", "hk:settings"])
	list += RunRestart.legend_entry()
	list.append(["b", e.back_label])
	return list

## X: the focused card's inspection window; in desk mode the arrow keys and the wheel step through the cards of the
## focused pane's page (the focus follows).
static func inspect(e: DeckEditor) -> void:
	var i := e._focused_index()
	if i < 0:
		return
	e.pane.focused_tile().punch()
	var dialog := DeckCardDialog.new(int(DeckRules.pool(DeckRules.run())[i]))
	dialog.mark_requested.connect(func(id: int) -> void: cycle_mark(e, id))
	dialog.set_steps(e.pane.focus, e.pane.shown().size())
	dialog.step.connect(func(dir: int) -> void:
		var k: int = e.pane.focus + dir
		if k >= 0 and k < e.pane.shown().size():
			e._focus(e.pane, k)
			dialog.show_id(int(DeckRules.pool(DeckRules.run())[e._focused_index()]))
			dialog.set_steps(k, e.pane.shown().size()))
	e._push(dialog)

## Y in the inspection: the card's mark cycles Maybe → Yes → No (web cycleMark → command('mark', [id, next])); the
## grid repaints without reordering, and the character keeps it when "Save marks from runs" is on (keepRunMark).
static func cycle_mark(e: DeckEditor, id: int) -> void:
	if e.busy:
		return
	var r := DeckRules.run()
	var next := DeckRules.next_mark(DeckRules.mark(r, id))
	e.busy = true
	await Game.command("mark", [id, next], true)
	# The editor may be gone after each wait (the game quit, a run restart swapped the screen).
	if not is_instance_valid(e):
		return
	e.busy = false
	if not Game.last_ok:
		e.toast(Game.last_error if Game.last_error != "" else "The mark could not be changed.")
		return
	var settings = DeckRules.keep_run_mark(Game.state.get("settings"), int(DeckRules.run().get("character", -1)), id, next)
	if settings != null:
		await Game.command("settings", settings)
		if not is_instance_valid(e):
			return
	e.deck_pane.repaint()
	e.coll_pane.repaint()

## Y (and the deck.search hotkey, `typing`: the search field takes the keyboard at once).
static func open_menu(e: DeckEditor, typing: bool = false) -> void:
	var r := DeckRules.run()
	var has_random := DeckRules.pool(r).any(func(id): return DeckGenres.random_id(int(id)))
	var menu := DeckMenu.new(e.sort, e.filters, DeckRules.races(r), e._count, DeckRules.fixed(r), has_random)
	menu.changed.connect(e._on_menu_changed)
	menu.reset.connect(e._on_reset)
	menu.deselect.connect(e._ask_deselect)
	if typing:
		menu.start_typing()
	e._push(menu)

static func targets(e: DeckEditor) -> Array:
	if not e.modals.is_empty():
		return []
	var list: Array = []
	var rects := e.header.tab_rects()
	for i in rects.size():
		list.append({"id": "tab:%d" % i, "rect": _header(e, rects[i])})
	list.append({"id": "menu", "rect": _header(e, e.header.status_rect())})
	list.append({"id": "next", "rect": e.next_button.stage_rect()})
	for p in [e.deck_pane, e.coll_pane]:
		var key := _key(e, p)
		list.append({"id": "pane:" + key, "rect": Rect2(p.position, p.size)})
		if p.pages() > 1:
			var pager: Array = p.pager_rects()
			if p.page > 0:
				list.append({"id": "pg:%s:-1" % key, "rect": Rect2(p.position + pager[0].position, pager[0].size)})
			if p.page < p.pages() - 1:
				list.append({"id": "pg:%s:1" % key, "rect": Rect2(p.position + pager[1].position, pager[1].size)})
		var cards: Array = p.rects()
		for k in cards.size():
			list.append({"id": "c:%s:%d" % [key, k], "rect": cards[k], "inspect": true})
	return list

static func _header(e: DeckEditor, r: Rect2) -> Rect2:
	return Rect2(e.header.position + r.position, r.size)

static func _key(e: DeckEditor, p: DeckPane) -> String:
	return "deck" if p == e.deck_pane else "coll"

static func _pane(e: DeckEditor, key: String) -> DeckPane:
	return e.deck_pane if key == "deck" else e.coll_pane

## A card takes the focus as a D-pad move onto it would; nothing else is a focus target.
static func focus(e: DeckEditor, id: Variant) -> void:
	var parts := str(id).split(":")
	if parts[0] != "c" or e.busy:
		return
	var p := _pane(e, parts[1])
	var k := int(parts[2])
	if p == e.pane and p.focus == k:
		return
	e._focus(p, k)
	Sfx.play("tick")

static func click(e: DeckEditor, id: Variant, button: MouseButton) -> bool:
	var parts := str(id).split(":")
	var wheel := button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	match parts[0]:
		"c", "pane":
			if wheel:
				turn(e, _pane(e, parts[1]), -1 if button == MOUSE_BUTTON_WHEEL_UP else 1)
				return true
			# A click between the cards of a pane does nothing.
			return parts[0] == "pane"
		"pg":
			if button == MOUSE_BUTTON_LEFT:
				turn(e, _pane(e, parts[1]), int(parts[2]))
				return true
		"tab":
			if button == MOUSE_BUTTON_LEFT:
				var t: String = DeckRules.TABS[int(parts[1])]
				if t != e.tab:
					e.tab = t
					e.header.kick_tab()
					Sfx.play("tick")
					e._refresh(true)
					e._settle_focus()
				return true
		"menu", "next":
			if button == MOUSE_BUTTON_LEFT:
				e.pad_button("y" if parts[0] == "menu" else "start")
				return true
	return false

## The wheel or a page arrow on a pane: the focused pane turns as LT / RT do; the other one turns on its own (the focus
## stays; the pointer resting on a card of it takes the focus as hover does).
static func turn(e: DeckEditor, p: DeckPane, dir: int) -> void:
	if p == e.pane:
		e.pad_button("rt" if dir > 0 else "lt")
	elif p.turn(dir):
		Sfx.play("tick")
		e._update_legend()

## Hotkeys in the web's "draft" scope, onto the pad paths.
static func hotkey(e: DeckEditor, action: String) -> bool:
	if not e.modals.is_empty():
		return false
	match action:
		"shop.next":
			e.pad_button("start")
		"settings":
			e.pad_button("select")
		"deck.search":
			Sfx.play("open")
			open_menu(e, true)
		"tab.prev", "tab.next":
			e.pad_button("lb" if action == "tab.prev" else "rb")
		"run.restart":
			e.restart.press()
		"shop.deck":
			# web "Edit deck / Back to shop": between duels the editor's way back to the shop or the rewards (B).
			if not e.back_label.begins_with("Back to"):
				return false
			e.pad_button("b")
		_:
			return false
	return true
