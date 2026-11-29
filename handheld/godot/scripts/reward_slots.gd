class_name RewardSlots
extends Modal
## The victory reward screen after a won duel (web showRewardSlots → reward-slots.js, and engine-rewards.js's "Victory
## deck choice" for the Dueling Engine): the coins won and "LP before → after" on the left, the wallet on the right, one
## slot per reward card (five after a boss) that spins a reel onto the prize, each with "Reroll [coin] 15" once revealed
## (a new card from the defeated deck, reward-reroll), Confirm once every slot is revealed (reward-accept), and the
## shortcuts: Spin all, the run's relics, the coin breakdown and the deck editor. It cannot be closed.
## Pad: D-pad between the slots and the shortcut buttons; A spins the focused slot (a deck reward: selects the deck),
## X inspects the card (View Deck), Y spins all, LB rerolls the focused slot, Start confirms, Select opens the deck editor.
## Desk mode: hover focuses a slot or a shortcut, a click spins / selects it (A) or presses the shortcut, a right click
## (or the inspect key) inspects a revealed card; the Reroll buttons (LB on their slot) and Confirm (Start) are clicked.
## Keyboard alone (hotkeys of the shop scope the window lies over): R rerolls the focused slot (LB), N confirms (Start),
## D opens the deck editor (Select), Y spins all (Hotkeys "pad.y"); the arrows also reach Spin all and Deck editor.

signal deck_editor
signal relics
signal breakdown
signal inspect(id: int)
signal view_deck(deck: Dictionary)

const PRICE := 15
## Slots already revealed per duel, so the screen reopened after the deck editor shows them (web keeps its window).
static var revealed := {}

var slots: Array[RewardSlotView] = []
var shortcuts := {}
var confirm: GameButton
var deck := false
var selected := -1
## The focused part: a slot index, or a shortcut name.
var sel = 0
var _working := {}
var _rarity := {}
var _duel := ""

func _init() -> void:
	super(Vector2(1800, 960), "")
	card.position.y = 40
	var r := ShopRules.run()
	var offer: Dictionary = r.get("reward_slots") if r.get("reward_slots") is Dictionary else {}
	deck = str(offer.get("kind", "")) == "deck"
	_duel = str(offer.get("duel", ""))
	if not revealed.has(_duel):
		revealed = {_duel: {}}
	var n := _prizes().size()
	if deck and n == 1:
		selected = 0
	if not deck:
		_rarity = rarities(offer.get("source", r.get("last_reward_cards", [])))
	var area := Rect2(60, 190, card.size.x - 120, 560)
	var w := minf(420.0, (area.size.x - (n - 1) * 24.0) / maxi(1, n))
	var x := area.position.x + (area.size.x - (n * w + (n - 1) * 24.0)) / 2.0
	for i in n:
		var v := RewardSlotView.new().setup(i, Rect2(x + i * (w + 24.0), area.position.y, w, area.size.y - 90), deck)
		v.landed.connect(_on_landed)
		slots.append(v)
		card.add_child(v)
		var b := GameButton.make("Reroll", Vector2(v.position.x + 20, v.position.y + v.size.y + 22), Vector2(w - 40, 60))
		b.icon = Backend.texture("assets/ui/coins.png")
		b.suffix = str(PRICE)
		b.font_size = 30
		v.set_meta("reroll", b)
		card.add_child(b)
		if revealed[_duel].has(i):
			v.show_landed(_prizes()[i], _image(i), _name(i), _tier(i))
	confirm = GameButton.make("Confirm", Vector2(card.size.x / 2.0 - 180, 770), Vector2(360, 76))
	confirm.font_size = 40
	confirm.tint = UIKit.PRIMARY
	card.add_child(confirm)
	var bx := card.size.x - 60.0
	for e in [["deck", "Deck editor", 230.0], ["breakdown", "Coin breakdown", 260.0], ["relics", "View relics", 210.0]]:
		bx -= e[2]
		var b := GameButton.make(e[1], Vector2(bx, 870), Vector2(e[2], 64))
		b.font_size = 30
		shortcuts[e[0]] = b
		card.add_child(b)
		bx -= 16.0
	if n > 1:
		var all := GameButton.make("Spin all", Vector2(60, 870), Vector2(220, 64))
		all.font_size = 30
		shortcuts["all"] = all
		card.add_child(all)
	Sfx.play("assets/sfx/reward-ding.wav", -10.0)
	_refresh()

## The prizes: reward card ids, or the offered decks.
func _prizes() -> Array:
	var r := ShopRules.run()
	if deck:
		return r.reward_slots.get("choices", [])
	if r.get("last_reward_cards") is Array:
		return r.last_reward_cards
	return [r.last_reward_card] if r.get("last_reward_card") != null else []

func _image(i: int) -> String:
	var p = _prizes()[i]
	return "assets/" + str(p.get("sprite", "")) if deck else Game.card_image(int(p))

## web: opponent decks stay anonymous; starter and structure decks print their name.
func _name(i: int) -> String:
	var p = _prizes()[i]
	if deck:
		return str(p.get("name", "")) if p.get("id") != null else ""
	return str(Game.card(int(p)).get("name", "Card"))

func _tier(i: int) -> String:
	return "common" if deck else str(_rarity.get(int(_prizes()[i]), "common"))

## reward-rarity.js deckRewardRarities: about an eighth of the deck's copies Ultra Rare, a quarter Rare, picked by score.
static func rarities(source: Array) -> Dictionary:
	var counts := {}
	for id in source:
		counts[int(id)] = int(counts.get(int(id), 0)) + 1
	var entries: Array = []
	for id in counts:
		var c := Game.card(id)
		var sets: Array = c.get("sets", []) if c.get("sets") is Array else []
		var score := (1000000 if Rarity.ultra(id) else 0) + (100000 if sets.any(func(s): return str(s.get("rarity", "")) == "Ultra Rare") else 0) \
			+ (10000 if sets.any(func(s): return str(s.get("rarity", "")) in ["Rare", "Super Rare"]) else 0) \
			+ maxi(0, int(c.get("data", {}).get("attack", 0))) + maxi(0, int(c.get("level", 0))) * 100
		entries.append({"id": id, "count": counts[id], "score": score})
	entries.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.id < b.id))
	var n := source.size()
	var ultras := _pick(entries, roundi(n / 8.0))
	var rares := _pick(entries.filter(func(e): return not ultras.has(e.id)), roundi(n / 4.0))
	var out := {}
	for e in entries:
		out[e.id] = "ultra" if ultras.has(e.id) else ("rare" if rares.has(e.id) else "common")
	return out

## The subset of entries whose copies come closest to `target`, best score first (the web's knapsack).
static func _pick(pool: Array, target: int) -> Dictionary:
	var dp := {0: {"score": 0, "ids": []}}
	for e in pool:
		for k in dp.keys():
			var v: Dictionary = dp[k]
			var next: int = k + int(e.count)
			var score: int = int(v.score) + int(e.score) * int(e.count)
			if not dp.has(next) or score > int(dp[next].score):
				dp[next] = {"score": score, "ids": (v.ids as Array) + [e.id]}
	var keys := dp.keys()
	keys.sort_custom(func(a, b): return absi(a - target) < absi(b - target) or (absi(a - target) == absi(b - target) and a < b))
	var out := {}
	for id in dp[keys[0]].ids:
		out[id] = true
	return out

func _unrevealed() -> Array:
	return range(slots.size()).filter(func(i): return slots[i].state != "landed")

func _can_confirm() -> bool:
	return _working.is_empty() and _unrevealed().is_empty() and (not deck or selected >= 0)

func _can_reroll(i: int) -> bool:
	var r := ShopRules.run()
	return slots[i].state == "landed" and not _working.has(i) and r.get("reward_slots", {}).get("pending", false) and int(r.get("gold", 0)) >= PRICE

func _refresh() -> void:
	for i in slots.size():
		var b: GameButton = slots[i].get_meta("reroll")
		b.disabled = not _can_reroll(i)
		slots[i].focused = sel is int and sel == i and not covered
		slots[i].chosen = deck and selected == i
	confirm.disabled = not _can_confirm()
	if shortcuts.has("all"):
		shortcuts.all.disabled = _unrevealed().filter(func(i): return not _working.has(i)).is_empty()
		# web: Spin all hides once every slot has been revealed (a reroll's new reel does not bring it back).
		shortcuts.all.visible = revealed.get(_duel, {}).size() < slots.size()
	for k in shortcuts:
		shortcuts[k].focused = sel is String and sel == k and not covered
	var list: Array = []
	if sel is int:
		if slots[sel].state == "waiting" and not _working.has(sel):
			list.append(["a", "Spin"])
		elif slots[sel].state == "landed":
			if deck and slots.size() > 1:
				list.append(["a", "Select deck"])
			list.append(["x", "View Deck" if deck else "Inspect", "mouse:right"])
	elif sel is String and not shortcuts[sel].disabled:
		list.append(["a", shortcuts[sel].text])
	# Desk mode: Spin all, Reroll, Confirm and Deck editor are buttons on the screen (clicked where they are) and keys.
	if shortcuts.has("all") and shortcuts.all.visible and not shortcuts.all.disabled:
		list.append(["y", "Spin all", "hk:pad.y"])
	if sel is int and _can_reroll(sel):
		list.append(["lb", "Reroll", "hk:shop.reroll"])
	if _can_confirm():
		list.append(["start", "Confirm", "hk:shop.next"])
	list.append(["select", "Deck editor", "hk:shop.deck"])
	set_legend(list)

func _process(dt: float) -> void:
	super(dt)
	_refresh()

func draw_card(_time: float) -> void:
	var r := ShopRules.run()
	var d := UIKit.font("display")
	var coin := Backend.texture("assets/ui/coins.png")
	var total := "+" + RouteRules.thousands(int(r.get("last_gold", 0)))
	card.draw_string(d, Vector2(60, 100), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, UIKit.COIN)
	var tw := d.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 80).x
	if coin:
		PixelArt.rect(card, coin, Rect2(72 + tw, 46, 56, 56))
	var heal = r.get("last_healing")
	var before := int(heal.get("before", r.get("lp", 0))) if heal is Dictionary else int(r.get("lp", 0))
	card.draw_string(UIKit.font("text"), Vector2(64, 146), "LP %s → %s" % [RouteRules.thousands(before), RouteRules.thousands(int(r.get("lp", 0)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 33, UIKit.MUTED)
	var wallet := RouteRules.coin_label(r.get("gold", 0))
	var ww := d.get_string_size(wallet, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
	var box := Rect2(card.size.x - 60 - ww - 84, 44, ww + 84, 76)
	card.draw_style_box(UIKit.box(Color("10232c"), 12, Color(1, 1, 1, 0.12)), box)
	if coin:
		PixelArt.rect(card, coin, Rect2(box.position.x + 14, box.position.y + 14, 48, 48))
	card.draw_string(d, Vector2(box.position.x + 70, box.position.y + 60), wallet, HORIZONTAL_ALIGNMENT_LEFT, -1, 60, UIKit.COIN)
	if deck:
		UIKit.draw_block(card, d, Rect2(0, 50, card.size.x, 60), "Victory deck choice", 54, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 24)

func _on_landed(i: int) -> void:
	revealed[_duel][i] = true
	_working.erase(i)
	if slots[i].tier == "ultra" and not deck:
		Sfx.play("pack-rare")
		Sfx.play("rare-shimmer")
		Pad.rumble(0.7, 0.6, 0.3)
		# web .performance-mode: the ultra screen's beams and confetti are not drawn.
		if not GameSettings.lite():
			add_child(RewardShine.new())
	else:
		Sfx.play("sound/coin-pickup.wav", -10.0)
		Pad.rumble(0.3, 0.2, 0.08)

func _pool() -> Array:
	var r := ShopRules.run()
	if deck:
		var src: Array = r.reward_slots.get("source", r.reward_slots.get("choices", []))
		return src.map(func(x): return "assets/" + str(x.get("sprite", "")))
	var ids: Array = r.reward_slots.get("source", _prizes())
	var seen := {}
	for id in ids:
		seen[Game.card_image(int(id))] = true
	return seen.keys()

func _spin(i: int) -> void:
	if _working.has(i) or slots[i].state != "waiting":
		return
	if _working.is_empty():
		Sfx.play("assets/sfx/reward-reel.wav", -12.0)
	_working[i] = true
	slots[i].spin(_prizes()[i], _image(i), _name(i), _tier(i), _pool(), GameSettings.spin_off())

## web reroll: 15 coins, a new card from the defeated deck in this slot, spun again.
func _reroll(i: int) -> void:
	if not _can_reroll(i):
		return
	var b: GameButton = slots[i].get_meta("reroll")
	b.punch()
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	_working[i] = true
	var was_title: String = slots[i].title
	slots[i].state = "spinning"
	slots[i].title = "Rolling…"
	busy = true
	await Game.command("reward-reroll", i, true)
	busy = false
	if not Game.last_ok:
		# Refused (not enough coins, …): the slot keeps the card it landed on; no new spin.
		status = Game.last_error if Game.last_error != "" else "Unable to reroll."
		_working.erase(i)
		slots[i].state = "landed"
		slots[i].title = was_title
		_refresh()
		return
	Sfx.play("assets/sfx/reward-reel.wav", -12.0)
	slots[i].spin(_prizes()[i], _image(i), _name(i), _tier(i), _pool(), GameSettings.spin_off())

func _accept() -> void:
	if not _can_confirm() or busy:
		return
	confirm.punch()
	Sfx.play("press")
	Pad.rumble(0.5, 0.4, 0.15)
	busy = true
	await Game.command("reward-accept", selected if deck else null, true)
	busy = false
	if not Game.last_ok:
		status = Game.last_error if Game.last_error != "" else "The reward could not be taken."
		return
	revealed.erase(_duel)
	close()

func _items() -> Array:
	var out: Array = []
	for i in slots.size():
		out.append({"id": i, "rect": Rect2(slots[i].position, slots[i].size)})
	for k in shortcuts:
		if shortcuts[k].visible:
			out.append({"id": k, "rect": Rect2(shortcuts[k].position, shortcuts[k].size)})
	return out

func pad_dir(dv: Vector2i) -> void:
	if is_closing():
		return
	var list := _items()
	var rects: Array = list.map(func(e): return e.rect)
	var from := -1
	for i in list.size():
		if typeof(list[i].id) == typeof(sel) and list[i].id == sel:
			from = i
	var to := FocusNav.toward(rects, from, dv)
	if to >= 0:
		sel = list[to].id
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if is_closing() or busy:
		return
	match name:
		"a":
			if sel is int:
				if slots[sel].state == "waiting":
					_spin(sel)
				elif deck and slots[sel].state == "landed" and slots.size() > 1:
					selected = sel
					Sfx.play("assets/sfx/shop-select.wav", -6.0)
					slots[sel].scl.kick(-2.0)
			elif not shortcuts[sel].disabled:
				shortcuts[sel].punch()
				Sfx.play("open")
				match str(sel):
					"all":
						for i in _unrevealed():
							_spin(i)
					"relics":
						relics.emit()
					"breakdown":
						breakdown.emit()
					"deck":
						deck_editor.emit()
		"x":
			if sel is int and slots[sel].state == "landed":
				Sfx.play("open")
				if deck:
					view_deck.emit(_prizes()[sel])
				else:
					inspect.emit(int(_prizes()[sel]))
		"y":
			if shortcuts.has("all") and shortcuts.all.visible and not shortcuts.all.disabled:
				shortcuts.all.punch()
				for i in _unrevealed():
					_spin(i)
		"lb":
			if sel is int:
				_reroll(sel)
		"start":
			_accept()
		"select":
			shortcuts.deck.punch()
			deck_editor.emit()

## The window lies over the shop: the shop's keys reach its buttons (R Reroll, N Confirm, D Deck editor).
func hotkey_scope() -> String:
	return "shop"

func hotkey_owns(action: String) -> bool:
	return action in ["shop.reroll", "shop.next", "shop.deck"]

func hotkey(action: String) -> bool:
	if busy or is_closing():
		return false
	match action:
		"shop.reroll":
			if not (sel is int and _can_reroll(sel)):
				return false
			pad_button("lb")
		"shop.next":
			if not _can_confirm():
				return false
			pad_button("start")
		"shop.deck":
			pad_button("select")
		_:
			return false
	return true

## Desk mode: the slots (int, inspect once revealed), the shortcut buttons, each slot's Reroll ("r:<i>") and Confirm.
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var out: Array = []
	for i in slots.size():
		out.append({"id": i, "rect": slots[i].get_global_transform() * Rect2(Vector2.ZERO, slots[i].size), "inspect": slots[i].state == "landed"})
		out.append({"id": "r:%d" % i, "rect": (slots[i].get_meta("reroll") as GameButton).stage_rect(), "hot": true})
	for k in shortcuts:
		if shortcuts[k].visible:
			out.append({"id": k, "rect": shortcuts[k].stage_rect()})
	out.append({"id": "confirm", "rect": confirm.stage_rect(), "hot": true})
	return out

## A slot or a shortcut takes the focus (a Reroll button focuses its slot); Confirm leaves it where it is.
func pointer_focus(id: Variant) -> void:
	var to = id
	if str(id).begins_with("r:"):
		to = int(str(id).substr(2))
	elif str(id) == "confirm":
		return
	if Pointer.same(to, sel):
		return
	sel = to
	Sfx.play("tick")

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT:
		return false
	if str(id).begins_with("r:"):
		pointer_focus(id)
		pad_button("lb")
		return true
	if str(id) == "confirm":
		pad_button("start")
		return true
	return false
