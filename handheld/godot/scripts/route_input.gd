class_name RouteInput
## The route map's legend and its desk mode (keyboard and mouse plan; web renderRoutes click handlers, hotkeys in the
## "routes" scope). RouteMap forwards its pointer_* and hotkey calls here.
## Targets: every focusable part of the opponents ("<card>:<key>": Reveal, the guaranteed pack, a curse, View deck,
## Start duel; the boss reroll is card -1, the header's Relics / Back to shop card -2): hover focuses it, a click acts
## on it as A does. The header's Edit deck ("edit", as Select) and the VICTORIES strip while a next boss is known
## ("strip", as Y). While a cut-in plays the whole stage is one target ("reel"): a click skips it as A does.
## Hotkeys: choice-1..5 start the duel against opponent n (web routeChoice), shop.deck Edit deck, settings opens
## Settings, run.restart (hold R) restarts the run before the first duel ends.

## The legend (fixed order a x y lb rb lt rt start select b) with the desk prompts of each entry.
static func legend(m: RouteMap) -> Array:
	if not m.modals.is_empty():
		return m.modals[-1].legend_entries
	if m.reel:
		return [["a", "Skip"]]
	var list: Array = []
	var label := "" if m._dealing() or m.busy else action_label(m)
	if label != "":
		list.append(["a", label])
	# Desk mode: the strip is clicked (its own mouse prompt says so).
	if not RouteRules.next_boss(m.run()).is_empty():
		list.append(["y", "Next boss", "hk:pad.y"])
	if m.chrome.edit_deck:
		list.append(["select", "Edit deck", "hk:shop.deck"])
	list.append(["", "Settings", "hk:settings"])
	list += RunRestart.legend_entry(not (m._dealing() or m.busy))
	list.append(["b", m.back_label])
	return list

## The A prompt of the focused part; "" when it cannot act (a disabled action has no glyph).
static func action_label(m: RouteMap) -> String:
	match str(m.focus.key):
		"reveal":
			return "Reveal" if m.cards[m.focus.card].can_reveal() else ""
		"pack":
			return "View contents"
		"peek":
			return "View deck"
		"start":
			return "Challenge boss" if RouteRules.boss(m.run()) else "Start duel"
		"reroll":
			return "" if m.reroll.disabled else "Reroll"
		"relics":
			return "Relics"
		"shop":
			return "Back to shop"
	return "Details" if str(m.focus.key).begins_with("curse:") else ""

static func targets(m: RouteMap) -> Array:
	if m.reel:
		return [{"id": "reel", "rect": Rect2(0, 0, 1920, 1080)}]
	if not m.modals.is_empty() or m.busy or m._dealing():
		return []
	var list: Array = []
	if m.strip.preview:
		list.append({"id": "strip", "rect": Rect2(m.strip.position, m.strip.size), "hot": true})
	if m.chrome.edit_rect.size.x > 0.0:
		list.append({"id": "edit", "rect": m.chrome.edit_rect, "hot": true})
	for it in m._items():
		list.append({"id": "%d:%s" % [it.card, it.key], "rect": it.rect})
	return list

## A part takes the focus as a D-pad move onto it would.
static func focus(m: RouteMap, id: Variant) -> void:
	var s := str(id)
	if s in ["reel", "strip", "edit"]:
		return
	var at := s.find(":")
	var f := {"card": int(s.substr(0, at)), "key": s.substr(at + 1)}
	if f.card == m.focus.card and f.key == m.focus.key:
		return
	m.focus = f
	Sfx.play("tick")
	m._apply_focus()

static func click(m: RouteMap, id: Variant, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT or not str(id) in ["strip", "edit"]:
		return false
	m.pad_button("y" if str(id) == "strip" else "select")
	return true

## Hotkeys of the web's "routes" scope, onto the pad paths.
static func hotkey(m: RouteMap, action: String) -> bool:
	# Not once a duel is committed (its cut-in plays, the backend starts it) or while the opponents deal in.
	if not m.modals.is_empty() or m.reel or m.busy or m._dealing():
		return false
	match action:
		"run.restart":
			m.restart.press()
		"shop.deck":
			if not m.chrome.edit_deck:
				return false
			m.pad_button("select")
		"settings":
			Pad.rumble(0.3, 0.2, 0.08)
			m._push(SettingsWindow.new())
		_:
			# web routeChoice: the n-th opponent's Start duel, left to right.
			if not action.begins_with("choice-"):
				return false
			var n := int(action.substr(7)) - 1
			if n < 0 or n >= m.cards.size():
				return false
			m.focus = {"card": n, "key": "start"}
			m._apply_focus()
			m.pad_button("a")
	return true
