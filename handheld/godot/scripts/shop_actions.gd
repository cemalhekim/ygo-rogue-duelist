class_name ShopActions
extends RefCounted
## What the shop's buttons do (web mobile.js action(): select-purchase, buy-selected → buy-many, shop-reroll,
## relic-lock, item-info, shopkeeper-secret, and the reference buttons); the windows that follow a purchase run through
## ShopFlow.

var s: ShopScreen
var _pokes := 0

func _init(screen: ShopScreen) -> void:
	s = screen

## A on the focused part.
func act() -> void:
	match str(s.focus.kind):
		"item":
			pick(int(s.focus.index))
		"keeper":
			poke()
		"tour":
			s.buttons.tour.punch()
			var tour := ShopTour.new(s)
			s.push(tour)
		"strip":
			Pad.rumble(0.3, 0.2, 0.08)
			s.push(BossPreviewDialog.new(RouteRules.next_boss(s.run()), ShopRules.level(s.run())))
		"scorecard":
			s.buttons.scorecard.punch()
			s.push(CoinScorecard.new())
		"relics":
			s.buttons.relics.punch()
			var ledger := RelicLedger.new(true)
			ledger.ask.connect(func(d: Modal): s.push(d))
			ledger.sold.connect(func(text: String):
				ShopScreen.picked = []
				s.build()
				s.toast(text))
			s.push(ledger)

## web select-purchase: tick or untick; Cursed Restock allows one item per stock; a pick you cannot pay is refused.
func pick(i: int) -> void:
	var r := s.run()
	var x: Dictionary = ShopRules.shop(r)[i]
	var item := s._item(i)
	if not i in ShopScreen.picked and (ShopRules.restock_locked(r, x) or (ShopRules.restock_one(r) and ShopScreen.picked.any(func(j): return not ShopRules.shop(r)[j].get("greed", false)) and not x.get("greed", false))):
		_refuse(item, "Cursed Restock: you can only buy one item per reroll.")
		return
	if not ShopRules.selectable(r, x):
		_refuse(item, "")
		return
	if i in ShopScreen.picked:
		ShopScreen.picked.erase(i)
	else:
		if not ShopRules.can_pay(r, ShopRules.total(r, ShopScreen.picked) + int(x.get("price", 0))):
			_refuse(item, "Not enough LP (Blood Toll keeps you at 1 or more)" if ShopRules.lp_pay(r) else "Not enough gold")
			return
		ShopScreen.picked.append(i)
	Sfx.play("assets/sfx/shop-select.wav", -6.0)
	Pad.rumble(0.3, 0.15, 0.06)
	if item:
		item.scl.kick(-2.0)
	s.refresh()

func _refuse(item: ShopItem, text: String) -> void:
	Sfx.play("assets/sfx/count-coins.wav", -8.0)
	Pad.rumble(0.2, 0.3, 0.12)
	if item:
		item.scl.kick(3.0)
	if text != "":
		s.toast(text)

## web buy-selected → buy-many: coins fly, the purchases are stamped SOLD, fusions and choices follow, bought packs open
## in the theatre (NEW marks cards not owned before), then "Your purchases" lists the cards; the shopkeeper comments.
func buy() -> void:
	var r := s.run()
	if not s.counter.buy_on:
		return
	var bought: Array = ShopScreen.picked.duplicate()
	bought.sort()
	var items: Array = bought.map(func(i): var x: Dictionary = ShopRules.shop(r)[i].duplicate(); x["ultra"] = ShopRules.ultra(x); return x)
	var owned_before := {}
	for id in r.get("pool", []):
		owned_before[int(id)] = true
	s.counter.punch("buy")
	Pad.rumble(0.5, 0.4, 0.15)
	s.busy = true
	s._apply_focus()
	var results = await Game.command("buy-many", bought, true)
	if not is_instance_valid(s) or s.gone:
		return
	if not Game.last_ok:
		s.busy = false
		s.toast(Game.last_error if Game.last_error != "" else "The purchase could not be made.")
		s.refresh()
		return
	ShopScreen.picked = []
	Sfx.play("assets/sfx/purchase.mp3", -6.0)
	for i in bought:
		var it := s._item(i)
		if it:
			it.stamp = 0.6
			s.fx.fly(it.position + it.size / 2.0, s.counter.area.position + Vector2(s.counter.area.size.x - 80, 50), 5)
	s.refresh()
	await s.get_tree().create_timer(0.7).timeout
	if not is_instance_valid(s) or s.gone:
		return
	await s.flow.fusions()
	if not is_instance_valid(s) or s.gone:
		return
	await s.flow.choices()
	if not is_instance_valid(s) or s.gone:
		return
	var list: Array = results if results is Array else []
	var packs: Array = list.filter(func(x): return str(x.get("kind", "")) == "pack")
	if not packs.is_empty():
		await s.flow.theatre(packs.map(func(x): return {"id": str(x.id), "cards": x.get("cards", [])}), owned_before)
		if not is_instance_valid(s) or s.gone:
			return
	var pulls: Array = []
	for x in list:
		pulls += x.get("cards", []) if x.get("cards") is Array else []
	var mis: Array = s.run().get("last_misprints") if s.run().get("last_misprints") is Array else []
	if not pulls.is_empty() or not mis.is_empty():
		var d := DeckItemDialog.new("Your purchases", DeckItemDialog.misprints(mis), pulls)
		d.inspect.connect(func(id: int): s.push(CardDialog.new(id)))
		s.push(d)
		await d.closed
		if not is_instance_valid(s) or s.gone:
			return
	await s.flow.notices()
	if not is_instance_valid(s) or s.gone:
		return
	s.counter.say(ShopTalk.pick(ShopTalk.purchase_kind(items)))
	await s.flow.choices()
	if not is_instance_valid(s) or s.gone:
		return
	s.busy = false
	s.build()

## web shop-reroll: new stock, the picks cleared, the shopkeeper's reroll line.
func reroll() -> void:
	if not s.reroll_on():
		if s.buttons.reroll.visible:
			_refuse(null, "")
		return
	s.buttons.reroll.punch()
	Sfx.play("press")
	Pad.rumble(0.4, 0.3, 0.12)
	s.busy = true
	s._apply_focus()
	var price := ShopRules.reroll_price(s.run())
	await Game.command("shop-reroll", null, true)
	if not is_instance_valid(s) or s.gone:
		return
	s.busy = false
	if not Game.last_ok:
		s.toast(Game.last_error if Game.last_error != "" else "The shop could not be rerolled.")
		s.refresh()
		return
	if price > 0:
		s.fx.fly(s.counter.area.position + Vector2(s.counter.area.size.x - 80, 50), s.buttons.reroll.position + s.buttons.reroll.size / 2.0, 4)
	Sfx.play("assets/sfx/reward-reel.wav", -10.0)
	ShopScreen.picked = []
	s.page = 0
	s.build(true)
	s.counter.say(ShopTalk.pick("reroll"))

## web relic-lock (Y): toggles the lock on a relic in stock.
func lock(i: int) -> void:
	var x: Dictionary = ShopRules.shop(s.run())[i]
	if str(x.kind) != "artifact" or x.get("sold", false):
		return
	s.busy = true
	await Game.command("relic-lock", i, true)
	if not is_instance_valid(s) or s.gone:
		return
	s.busy = false
	if not Game.last_ok:
		s.toast(ShopFlow.error_text("The relic could not be locked."))
		return
	Sfx.play("press")
	Pad.rumble(0.3, 0.2, 0.08)
	var it := s._item(i)
	if it:
		it.scl.kick(4.0)
	s.refresh()

## The shop's items in the web's info order (card-nav.js SHOP_GROUP): singles, then packs and decks (favourites first),
## then relics, across every shelf page; a relic-only shop steps through its relics.
func info_order() -> Array:
	var r := s.run()
	var stock := ShopRules.shop(r)
	var groups := [[], [], []]
	for i in stock.size():
		var k := str(stock[i].kind)
		if ShopRules.relic_only(r) and k != "artifact":
			continue
		groups[{"single": 0, "pack": 1, "deck": 1, "artifact": 2}.get(k, 2)].append(i)
	var fav: Array = groups[1].filter(func(i): return str(stock[i].kind) == "pack" and PackFacts.favourite(str(stock[i].id)))
	return groups[0] + fav + groups[1].filter(func(i): return not i in fav) + groups[2]

## web item-info (a hold on a product): a single's card window, a pack's contents, a deck's cards, a relic's card.
## Every window shows "i / n" and LT / RT step to the previous / next item (past a window's own pages).
func info(i: int) -> void:
	var x: Dictionary = ShopRules.shop(s.run())[i]
	Sfx.play("open")
	var w: Modal
	match str(x.kind):
		"single":
			w = ShopCardDialog.new(int(x.id))
		"pack":
			var view := PackContents.new(str(x.id))
			view.inspect.connect(func(id: int): s.push(CardDialog.new(id)))
			view.favourite_changed.connect(func(text: String):
				s.toast(text)
				s.refresh())
			w = view
		"deck":
			var cards: Array = x.get("cards", [])
			var d := DeckItemDialog.new(str(x.get("name", "Deck")), "%d coins. Adds these %d cards to your collection. Your equipped deck stays the same." % [int(x.get("price", 0)), cards.size()], cards)
			d.inspect.connect(func(id: int): s.push(CardDialog.new(id)))
			w = d
		_:
			w = RelicInfoDialog.new(str(x.id), "" if x.get("sold", false) else "%d %s" % [ShopRules.pay_cost(s.run(), int(x.get("price", 0))), "LP" if ShopRules.lp_pay(s.run()) else "coins"])
	var order := info_order()
	var at := order.find(i)
	# An item outside the stepping order (none today) opens without stepping.
	if at >= 0:
		w.step_text = "%d / %d" % [at + 1, order.size()]
		w.step_prev = at > 0
		w.step_next = at < order.size() - 1
		w.step.connect(func(dir: int):
			w.close()
			var next := int(order[at + dir])
			# The shop's focus (and shelf page) follows the item last viewed, so closing returns to it.
			show_item(next)
			info(next))
	if w.has_method("refresh_legend"):
		w.refresh_legend()
	elif w.has_method("_update_legend"):
		w.call("_update_legend")
	s.push(w)

## web shopkeeperSecret: every poke gets a complaint; the tenth opens the secret duel against Angry Grandpa (the meerkats,
## sleeve-mark "solomon", secret-relicless, then the duel against opponent 0 with its versus cut-in).
func poke() -> void:
	s.counter.punch("keeper")
	Pad.rumble(0.3, 0.3, 0.1)
	_pokes += 1
	if _pokes < 10:
		Sfx.play("press")
		s.counter.say(ShopTalk.pick("poke"))
		return
	_pokes = 0
	s.counter.bubble = ""
	s.busy = true
	s._apply_focus()
	var meerkats := MeerkatSecret.new()
	s.reel = meerkats
	s.add_child(meerkats)
	s.move_child(s.legend, -1)
	s._update_legend()
	await meerkats.finished
	if not is_instance_valid(s) or s.gone:
		return
	s.reel = null
	s._update_legend()
	meerkats.queue_free()
	await Game.command("sleeve-mark", "solomon", true)
	if not is_instance_valid(s) or s.gone:
		return
	if not Game.last_ok:
		s.busy = false
		s.toast(ShopFlow.error_text("The secret duel could not start."))
		s.build()
		return
	await Game.command("secret-relicless", null, true)
	if not is_instance_valid(s) or s.gone:
		return
	if Game.last_ok:
		await Game.command("choose", 0, true)
		if not is_instance_valid(s) or s.gone:
			return
	if Game.last_ok:
		await Game.command("begin", null, true)
		if not is_instance_valid(s) or s.gone:
			return
	if not Game.last_ok:
		s.busy = false
		s.toast(Game.last_error if Game.last_error != "" else "The secret duel could not start.")
		s.build()
		return
	var r := s.run()
	var duel: Dictionary = r.get("mobile_duel") if r.get("mobile_duel") is Dictionary else {}
	var who := int(r.get("opponent", 0))
	var v := EncounterReel.new().setup("versus", [who], [int(r.get("character", 0))], [int(duel.get("lp", 8000)), int(duel.get("enemyLP", 8000))], {who: RouteRules.collector(r, who)})
	# Controller ruling: the cut-in shows Solomon Muto's art named "Angry Grandpa", as the duel's LP bar does.
	v.overrides[who] = DuelLook.opponent()
	s.reel = v
	s.add_child(v)
	s.move_child(s.legend, -1)
	s._update_legend()
	Pad.lock()
	await v.finished
	if not is_instance_valid(s) or s.gone:
		return
	s.secret_duel.emit()

## Focuses stock item `index`, turning the shelves to the page that shows it.
func show_item(index: int) -> void:
	if s._item(index) == null:
		for p in s.pages():
			s.page = p
			s.build()
			if s._item(index):
				break
	s.focus = {"kind": "item", "index": index}
	s._apply_focus()

## The shop's legend now: a moment's, the top window's, the shadow relic choice's, none while busy, else the shelves'.
func current_legend() -> Array:
	if s.reel:
		return s.reel.legend() if s.reel.has_method("legend") else [["a", "Skip"]]
	if not s.modals.is_empty():
		return s.modals[-1].legend_entries
	if s.shadow:
		return s.shadow.legend()
	return [] if s.busy else legend()

## The legend of the shelves (fixed order a, x, y, lb, rb, lt/rt, start, select, b); a disabled action has no glyph.
func legend() -> Array:
	var list: Array = []
	var a := a_label()
	if a != "":
		list.append(["a", a])
	if s.focus.kind == "item":
		list.append(["x", "Info", "mouse:right"])
		var x: Dictionary = ShopRules.shop(s.run())[s.focus.index]
		# Desk mode: the lock on the relic's art is clicked.
		if str(x.kind) == "artifact" and not x.get("sold", false):
			list.append(["y", "Unlock relic" if ShopRules.relic_locked(s.run(), x) else "Lock relic", "hk:pad.y"])
	if s.reroll_on():
		list.append(["lb", "Reroll", "hk:shop.reroll"])
	if s.counter.buy_on:
		list.append(["rb", "Buy", "hk:shop.buy"])
	var paging: Array = []
	if s.page > 0:
		paging.append("lt")
	if s.page < s.pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page", "mouse:wheel"])
	list.append(["start", "Next duel", "hk:shop.next"])
	if s.counter.edit_on:
		list.append(["select", "Edit deck", "hk:shop.deck"])
	list.append(["", "Settings", "hk:settings"])
	list.append(["b", "Menu"])
	return list

## The A prompt of the focused part ("" when it cannot act: a disabled action has no glyph).
func a_label() -> String:
	match str(s.focus.kind):
		"item":
			var x: Dictionary = ShopRules.shop(s.run())[s.focus.index]
			if not ShopRules.selectable(s.run(), x):
				return ""
			if s.focus.index in ShopScreen.picked:
				return "Unselect"
			# Controller ruling: an item you cannot pay for (with what is already picked) shows no A glyph.
			return "Select" if ShopRules.can_pay(s.run(), ShopRules.total(s.run(), ShopScreen.picked) + int(x.get("price", 0))) else ""
		"keeper":
			return "Poke"
		"tour":
			return "Shop tour"
		"scorecard":
			return "Coin scorecard"
		"relics":
			return "Relics"
		"strip":
			return "Next boss"
	return ""
