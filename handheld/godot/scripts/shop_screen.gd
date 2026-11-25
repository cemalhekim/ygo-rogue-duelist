class_name ShopScreen
extends Control
## The shop between duels (web renderShop, landscape .shop-compact): the VICTORIES strip and the run's LP on top; left
## the stock — the featured singles (the encounter's label, "General stock" after a reroll), the general singles, the
## booster packs and decks (favourites first, "Favourites in stock: n"); right the counter (ShopCounter: shopkeeper,
## coins, BUY, Edit deck, Next duel), the relics for sale and the reference buttons (?, Coin scorecard, Relics, REROLL).
## A won boss duel first shows the shadow relic choice (ShadowRelics) in the shop's place.
## Pad: D-pad moves over the products, the shopkeeper and the reference buttons; A ticks / unticks a product (web tap:
## select-purchase) or presses the focused button; X reads the product (web hold: item-info); Y locks / unlocks a relic;
## LB rerolls the stock, RB buys everything ticked; LT/RT page shelves that overflow; Start Next duel; Select Edit deck;
## B back to the title (web header Menu).

signal next_duel
signal edit_deck
signal back
signal secret_duel
## The reward slots' deck editor shortcut (web reward-deck): the deck editor, whose Back to rewards returns here.
signal rewards_deck
## A run that reached its end while here (the final boss's rewards): its next stage's screen takes over.
signal ended

const STOCK_X := 48.0
const STOCK_W := 1150.0
const SHELF_H := 250.0
const SHELF_Y := [142.0, 432.0, 722.0]
const RELIC_ROW := Rect2(1236, 590, 636, 250)
const GAP := 22.0
## Items per shelf page (more are paged with LT/RT).
const CAP := {"featured": 5, "general": 6, "packs": 7, "relics": 3}
## The visit whose welcome was said (web shopVisitKey) and its picked items (web shopSelection, kept across renders).
static var visit_key := ""
static var picked: Array = []
static var _inventory_key := ""

var counter: ShopCounter
var strip: RunStrip
var items: Array[ShopItem] = []
var buttons := {}
var shadow: ShadowRelics
var legend: Legend
var modals: Array = []
var flow: ShopFlow
var actions: ShopActions
var busy := false
## Set as the screen leaves: the flow's waiting steps are released and stop (no coroutine outlives the screen).
var gone := false
## The pack theatre over the shop while one is open.
var theatre: PackTheatre
## A full-screen moment over the shop that A skips or continues (a relic fusion, the secret duel's versus cut-in).
var reel: Control
var page := 0
var focus := {"kind": "item", "index": -1}
var toast_box: Toast
var fx: ShopFx
var shown_gold := Spring.new(0.0, 120.0, 20.0)
var _layer: Control
var _legend_now: Array = []
var _t := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	add_child(ShopChrome.new(self))
	strip = RunStrip.new()
	strip.position = Vector2(48, 24)
	strip.size = Vector2(1150, 66)
	strip.prompt = ""
	add_child(strip)
	counter = ShopCounter.new()
	add_child(counter)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	for e in [["tour", "?", 64.0], ["scorecard", "Coin scorecard", 196.0], ["relics", "Relics", 132.0], ["reroll", "REROLL", 202.0]]:
		var x := 1236.0
		for k in buttons.values():
			x = maxf(x, k.position.x + k.size.x + 14.0)
		var b := GameButton.make(e[1], Vector2(x, 870), Vector2(e[2], 72))
		b.font_size = 32
		buttons[e[0]] = b
		add_child(b)
	buttons.reroll.tint = Color("8f3343")
	buttons.reroll.icon = Backend.texture(ShopRules.COIN_ICON)
	fx = ShopFx.new()
	add_child(fx)
	toast_box = Toast.new()
	add_child(toast_box)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	flow = ShopFlow.new(self)
	actions = ShopActions.new(self)
	shown_gold.value = float(run().get("gold", 0))
	build(true)
	flow.enter()

## Leaving (another screen, or quitting): every window, moment and theatre the flow waits on is released.
func _exit_tree() -> void:
	gone = true
	for m in modals.duplicate():
		m.closed.emit()
	if reel and reel.has_signal("finished"):
		reel.finished.emit()
	if theatre:
		theatre.done.emit()

func run() -> Dictionary:
	return ShopRules.run()

## (Re)builds the screen from the run: the shadow relic choice while one is offered, else the shelves.
func build(entering: bool = false) -> void:
	var r := run()
	strip.setup(r)
	if r.get("cursed_offer") is Dictionary:
		for it in items:
			it.queue_free()
		items.clear()
		if shadow == null:
			shadow = ShadowRelics.new(self)
			_layer.add_child(shadow)
		shadow.refresh()
		_set_shop_visible(false)
		_update_legend()
		return
	if shadow:
		shadow.queue_free()
		shadow = null
	_set_shop_visible(true)
	var key := JSON.stringify([r.get("started_at"), r.get("round"), ShopRules.shop(r).map(func(x): return [x.kind, x.id, x.price])])
	if key != _inventory_key:
		picked = []
		_inventory_key = key
	picked = picked.filter(func(i): return i < ShopRules.shop(r).size() and ShopRules.selectable(r, ShopRules.shop(r)[i]))
	for it in items:
		it.queue_free()
	items.clear()
	var stock := ShopRules.shop(r)
	var singles: Array = []
	var packs: Array = []
	var relics: Array = []
	for i in stock.size():
		match str(stock[i].kind):
			"single":
				singles.append(i)
			"pack", "deck":
				packs.append(i)
			"artifact":
				relics.append(i)
	# Favourite packs first (web favouritesFirst); decks keep their place after them.
	var fav := packs.filter(func(i): return str(stock[i].kind) == "pack" and PackFacts.favourite(str(stock[i].id)))
	packs = fav + packs.filter(func(i): return not i in fav)
	var shelves := {}
	if not ShopRules.relic_only(r):
		shelves = {"featured": singles.slice(0, 5), "general": singles.slice(5), "packs": packs}
	if ShopRules.level(r) != -1:
		shelves["relics"] = relics
	var owned := ShopRules.owned_counts(r)
	var n := 0
	page = clampi(page, 0, pages() - 1)
	for shelf in shelves:
		var list: Array = shelves[shelf]
		var cap: int = CAP[shelf]
		var shown := list.slice(page * cap, (page + 1) * cap) if list.size() > cap else list
		for k in shown.size():
			var it := ShopItem.new().setup(int(shown[k]), stock[shown[k]], _slot(shelf, k, stock[shown[k]]))
			it.refresh(r, owned, int(shown[k]) in picked)
			if entering:
				get_tree().create_timer(0.04 + n * 0.035).timeout.connect(func(): if is_instance_valid(it): it.appear.target = 1.0)
			else:
				it.appear.value = 1.0
				it.appear.target = 1.0
			items.append(it)
			_layer.add_child(it)
			n += 1
	if focus.kind == "item" and _item(focus.index) == null:
		focus = {"kind": "item", "index": items[0].index} if not items.is_empty() else {"kind": "keeper", "index": -1}
	refresh()

func _set_shop_visible(on: bool) -> void:
	counter.visible = on
	for b in buttons.values():
		b.visible = on

## The product's box on its shelf (singles and packs on the left, relics under the counter).
func _slot(shelf: String, k: int, x: Dictionary) -> Rect2:
	if shelf == "relics":
		var w := (RELIC_ROW.size.x - 2 * 18.0) / 3.0
		return Rect2(RELIC_ROW.position.x + k * (w + 18.0), RELIC_ROW.position.y, w, RELIC_ROW.size.y)
	var y: float = SHELF_Y[["featured", "general", "packs"].find(shelf)]
	var art_h := SHELF_H - 12.0
	var w := art_h / (420.0 / 288.0) + 12.0
	if str(x.kind) == "pack":
		w = art_h * 390.0 / 798.0 + 12.0
	elif str(x.kind) == "deck":
		w = art_h * 0.72 + 12.0
	return Rect2(STOCK_X + k * (w + GAP), y, w, SHELF_H)

func pages() -> int:
	var r := run()
	var most := 1
	var stock := ShopRules.shop(r)
	var counts := {"general": maxi(0, stock.filter(func(x): return str(x.kind) == "single").size() - 5), "packs": stock.filter(func(x): return str(x.kind) in ["pack", "deck"]).size(), "relics": stock.filter(func(x): return str(x.kind) == "artifact").size()}
	for k in counts:
		most = maxi(most, ceili(counts[k] / float(CAP[k])))
	return most

## Redraws the parts that follow the run without rebuilding the shelves (a pick, a lock, the wallet).
func refresh() -> void:
	var r := run()
	var owned := ShopRules.owned_counts(r)
	for it in items:
		it.refresh(r, owned, it.index in picked)
	var total := ShopRules.total(r, picked)
	shown_gold.target = float(r.get("gold", 0))
	counter.currency = Backend.texture(ShopRules.currency_icon(r))
	counter.buy_price = ShopRules.pay_cost(r, total)
	counter.buy_on = not picked.is_empty() and ShopRules.can_pay(r, total)
	counter.edit_on = not DeckRules.fixed(r)
	var price := ShopRules.reroll_price(r)
	buttons.reroll.suffix = str(ShopRules.pay_cost(r, price))
	buttons.reroll.icon = Backend.texture(ShopRules.currency_icon(r))
	buttons.reroll.disabled = not reroll_on()
	var rb: GameButton = buttons.reroll
	fx.prompts = [["lb", Rect2(rb.position.x - 16, rb.position.y - 20, 52, 52)]] if rb.visible and not rb.disabled else []
	_apply_focus()

func reroll_on() -> bool:
	var r := run()
	return ShopRules.can_pay(r, ShopRules.reroll_price(r)) and not (ShopRules.relic_only(r) and ShopRules.level(r) == -1)

func _item(index: int) -> ShopItem:
	for it in items:
		if it.index == index:
			return it
	return null

## Every focusable part: [{kind, index, rect}].
func focusables() -> Array:
	var out: Array = []
	for it in items:
		out.append({"kind": "item", "index": it.index, "rect": Rect2(it.position, it.size)})
	if ShopRules.level(run()) != -1:
		out.append({"kind": "keeper", "index": -1, "rect": ShopCounter.KEEPER})
	for k in ["tour", "scorecard", "relics"]:
		out.append({"kind": k, "index": -1, "rect": Rect2(buttons[k].position, buttons[k].size)})
	if strip.preview:
		out.append({"kind": "strip", "index": -1, "rect": Rect2(strip.position, strip.size)})
	return out

func live() -> bool:
	return modals.is_empty() and not busy and shadow == null and reel == null

## web reward-deck: the rewards close and the deck editor opens; its Back to rewards opens them again.
func edit_deck_from_rewards() -> void:
	Sfx.play("open")
	rewards_deck.emit()

func _apply_focus() -> void:
	var on := live()
	for it in items:
		it.focused = on and focus.kind == "item" and focus.index == it.index
	counter.keeper_focused = on and focus.kind == "keeper"
	for k in ["tour", "scorecard", "relics"]:
		buttons[k].focused = on and focus.kind == k
	strip.focused = on and focus.kind == "strip"
	_update_legend()

func _process(dt: float) -> void:
	_t += dt
	shown_gold.step(dt)
	counter.gold_text = RouteRules.coin_label(roundi(shown_gold.value))

func _update_legend() -> void:
	var list: Array
	if reel:
		list = reel.legend() if reel.has_method("legend") else [["a", "Skip"]]
	elif not modals.is_empty():
		list = modals[-1].legend_entries
	elif shadow:
		list = shadow.legend()
	elif busy:
		list = []
	else:
		list = actions.legend()
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func toast(text: String) -> void:
	toast_box.show_text(text)

func pad_dir(d: Vector2i) -> void:
	if reel:
		return
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	if shadow:
		shadow.pad_dir(d)
		return
	if busy:
		return
	var list := focusables()
	var rects: Array = []
	var from := -1
	for i in list.size():
		rects.append(list[i].rect)
		if list[i].kind == focus.kind and list[i].index == focus.index:
			from = i
	var to := FocusNav.nearest(rects, from, d)
	# A wide part outside the cone (the VICTORIES strip above the shelves) is still reached by the nearest part that way.
	if to < 0 and from >= 0:
		var c: Vector2 = (rects[from] as Rect2).get_center()
		var best := INF
		for i in rects.size():
			var r: Rect2 = rects[i]
			var along := (r.get_center() - c).dot(Vector2(d))
			var gap := (r.position.y - (rects[from] as Rect2).end.y) if d.y > 0 else ((rects[from] as Rect2).position.y - r.end.y) if d.y < 0 else along
			if i != from and along > 0.0 and gap > 0.0 and r.get_center().distance_to(c) < best:
				best = r.get_center().distance_to(c)
				to = i
	if to < 0:
		return
	focus = {"kind": list[to].kind, "index": list[to].index}
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_apply_focus()

func pad_button(name: String) -> void:
	if reel:
		if name == "a":
			reel.skip()
		return
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if shadow:
		shadow.pad_button(name)
		return
	if busy:
		return
	match name:
		"a":
			actions.act()
		"x":
			if focus.kind == "item":
				actions.info(focus.index)
		"y":
			if focus.kind == "item":
				actions.lock(focus.index)
		"lb":
			actions.reroll()
		"rb":
			actions.buy()
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				Sfx.play("tick")
				build(true)
		"start":
			counter.punch("next")
			Sfx.play("press")
			Pad.rumble(0.4, 0.3, 0.12)
			next_duel.emit()
		"select":
			if counter.edit_on:
				counter.punch("edit")
				Sfx.play("open")
				Pad.rumble(0.3, 0.2, 0.08)
				edit_deck.emit()
		"b":
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

## A dialog over the shop: it takes the pad and the legend; closing it restores the focus that opened it. A dialog
## under another one shows no focus frame.
func push(m: Modal) -> void:
	if not modals.is_empty():
		modals[-1].covered = true
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	m.legend_changed.connect(_update_legend)
	add_child(m)
	move_child(legend, -1)
	Pad.lock()
	_apply_focus()

func _pop(m: Modal) -> void:
	modals.erase(m)
	if not modals.is_empty():
		modals[-1].covered = false
	_apply_focus()
