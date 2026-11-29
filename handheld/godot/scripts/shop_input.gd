class_name ShopInput
## The shop's desk mode (keyboard and mouse plan; web renderShop click handlers and shop-gestures.js, hotkeys in the
## "shop" scope). ShopScreen forwards its pointer_* and hotkey calls here.
## Targets: the products ("i:<index>", inspect: hover focuses, a click ticks / unticks it for the basket as the web's tap
## does (select-purchase, the A path), a right click or the inspect key reads it as the web's hold / context menu does
## (item-info, the X path)), a relic's lock ("lock:<index>", as Y), the shopkeeper and the reference buttons (?, Coin
## scorecard, Relics: hover focuses, a click presses), REROLL (LB), the counter's BUY (RB), Edit deck (Select) and Next
## duel (Start), the VICTORIES strip, the shelf page arrows. While a moment plays (a fusion, the secret duel's cut-in)
## the whole stage is one target: a click is A. The shadow relic choice lists its own (ShadowRelics).
## Hotkeys: shop.buy, shop.reroll, shop.next, shop.deck (Edit deck), settings (Settings).

## Focusable kinds (the pad's focus can rest on them).
const KINDS := ["keeper", "tour", "scorecard", "relics", "strip"]

static func targets(s: ShopScreen) -> Array:
	if s.reel:
		return [{"id": "reel", "rect": Rect2(0, 0, 1920, 1080)}]
	if s.shadow:
		return s.shadow.pointer_targets() if not s.busy else []
	if not s.live():
		return []
	var list: Array = []
	for f in s.focusables():
		if f.kind != "item":
			list.append({"id": str(f.kind), "rect": f.rect})
	var rb: GameButton = s.buttons.reroll
	list.append({"id": "reroll", "rect": Rect2(rb.position, rb.size), "hot": true})
	# The hover look only on a BUY that can act (an empty basket greys it out).
	list.append({"id": "buy", "rect": s.counter.buy_rect, "hot": s.counter.buy_on})
	if s.counter.edit_on:
		list.append({"id": "edit", "rect": s.counter.edit_rect, "hot": true})
	list.append({"id": "next", "rect": s.counter.next_rect, "hot": true})
	for dir in s.chrome.pagers:
		list.append({"id": "pg:%d" % dir, "rect": s.chrome.pagers[dir], "hot": true})
	for it in s.items:
		# As drawn now (the item's scale springs: focus kick, dealing in).
		var t := it.get_global_transform()
		list.append({"id": "i:%d" % it.index, "rect": t * Rect2(Vector2.ZERO, it.size), "inspect": true})
		if str(it.item.get("kind", "")) == "artifact" and not it.item.get("sold", false):
			list.append({"id": "lock:%d" % it.index, "rect": t * it.lock_rect(), "hot": true})
	return list

## A product (or its lock), the shopkeeper or a reference button takes the focus as a D-pad move onto it would.
static func focus(s: ShopScreen, id: Variant) -> void:
	if s.shadow:
		s.shadow.pointer_focus(id)
		return
	var parts := str(id).split(":")
	var f := {}
	if parts[0] in ["i", "lock"]:
		f = {"kind": "item", "index": int(parts[1])}
	elif parts[0] in KINDS:
		f = {"kind": parts[0], "index": -1}
	if f.is_empty() or (f.kind == s.focus.kind and f.index == s.focus.index):
		return
	s.focus = f
	Sfx.play("tick")
	s._apply_focus()

static func click(s: ShopScreen, id: Variant, button: MouseButton) -> bool:
	if s.shadow:
		return s.shadow.pointer_click(id, button)
	if button != MOUSE_BUTTON_LEFT:
		return false
	var parts := str(id).split(":")
	var pad := {"reroll": "lb", "buy": "rb", "edit": "select", "next": "start", "lock": "y"}
	if parts[0] == "pg":
		s.pad_button("lt" if parts[1] == "-1" else "rt")
		return true
	if not pad.has(parts[0]):
		return false
	if parts[0] == "lock":
		focus(s, id)
	s.pad_button(pad[parts[0]])
	return true

## The wheel turns the shelves' pages while there is more than one.
static func pages(s: ShopScreen) -> bool:
	return s.live() and s.pages() > 1

## Hotkeys of the web's "shop" scope, onto the pad paths (web pressVisible: only while the button shows).
static func hotkey(s: ShopScreen, action: String) -> bool:
	if not s.modals.is_empty() or s.reel or s.theatre or s.busy:
		return false
	if action == "settings":
		Pad.rumble(0.3, 0.2, 0.08)
		s.push(SettingsWindow.new())
		return true
	if s.shadow:
		# The shadow relic screen keeps Edit deck (web: its top bar) and its own Reroll (R, as LB).
		if action == "inspect" and not Pointer.active:
			return s.shadow.inspect_focused()
		if action == "shop.reroll" and int(RouteRules.num(s.shadow.offer.get("rerolls_left"))) > 0:
			s.shadow.pad_button("lb")
			return true
		if action != "shop.deck" or DeckRules.fixed(ShopRules.run()):
			return false
		s.shadow.pad_button("select")
		return true
	match action:
		"shop.buy":
			if not s.counter.buy_on:
				return false
			s.pad_button("rb")
		"shop.reroll":
			if not s.buttons.reroll.visible:
				return false
			s.pad_button("lb")
		"shop.next":
			s.pad_button("start")
		"shop.deck":
			if not s.counter.edit_on:
				return false
			s.pad_button("select")
		_:
			return false
	return true
