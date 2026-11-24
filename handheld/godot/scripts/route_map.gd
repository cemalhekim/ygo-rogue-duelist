class_name RouteMap
extends Control
## The run map between duels (web renderRoutes, the "routes" screen): the header with the run's LP and coins, the
## VICTORIES strip, and one EncounterCard per opponent; a boss round adds the Boss Duel banner, the boss reveal cut-in
## and the boss economy (wallet and reroll).
## Pad: D-pad moves between the opponents' parts (90° cone), A acts on the focused part (Reveal → "Confirm Reveal",
## View contents, a curse's details, View deck, Start duel / Challenge boss, Reroll), X inspects a card inside the
## grids, Y opens the next boss preview, Select Edit deck (web header button; not with a fixed deck), B back (to the
## deck editor it came from, else the title).

signal back
signal edit_deck
signal duel_started

const AREA := Rect2(48, 206, 1824, 784)
const BOSS_AREA := Rect2(48, 282, 1824, 596)
const GAP := 20.0
## The boss rounds whose cut-in already played (web seenBossReveals), so returning from the deck editor does not
## replay it.
static var seen := {}

var back_label := "Back"
var chrome: RouteChrome
var strip: RunStrip
var cards: Array[EncounterCard] = []
var reroll: GameButton
var legend: Legend
var modals: Array[Modal] = []
var reel: EncounterReel
var busy := false
## The focused part: {card (index or -1 for the reroll), key}.
var focus := {"card": 0, "key": "start"}
var _toast: Toast
var _legend_now: Array = []
var _layer: Control

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())
	chrome = RouteChrome.new()
	add_child(chrome)
	strip = RunStrip.new()
	strip.position = Vector2(48, 120)
	strip.size = Vector2(1824, 66)
	add_child(strip)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_toast = Toast.new()
	add_child(_toast)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	_build(true)

func run() -> Dictionary:
	return RouteRules.run()

## (Re)builds the opponents from the run: on entry, after a reveal or a boss reroll. A boss round not seen yet opens
## with its cut-in (web renderRoutes → playEncounterReveal).
func _build(entering: bool = false) -> void:
	var r := run()
	var boss := RouteRules.boss(r)
	chrome.run = r
	chrome.boss = boss
	chrome.edit_deck = not DeckRules.fixed(r)
	strip.setup(r)
	for c in cards:
		c.queue_free()
	cards.clear()
	if reroll:
		reroll.queue_free()
		reroll = null
	var routes: Array = r.get("routes") if r.get("routes") is Array else []
	var area := BOSS_AREA if boss else AREA
	var n := maxi(1, routes.size())
	var w := (area.size.x - (n - 1) * GAP) / n
	if boss:
		w = minf(w, 1200.0)
	var x := area.position.x + (area.size.x - (n * w + (n - 1) * GAP)) / 2.0
	for i in routes.size():
		var card := EncounterCard.new().setup(int(routes[i]), Vector2(x + i * (w + GAP), area.position.y), Vector2(w, area.size.y), boss)
		# The opponents deal in one after another on entry; a rebuild (reveal, reroll) shows them at once.
		if entering:
			get_tree().create_timer(0.05 + i * 0.07).timeout.connect(_deal_in.bind(card))
		else:
			card.appear.value = 1.0
			card.appear.target = 1.0
		cards.append(card)
		_layer.add_child(card)
	if boss:
		var price := RouteRules.boss_reroll_price(r)
		# web bossControls: "↻ REROLL [coin] 30".
		reroll = GameButton.make("REROLL", Vector2(RouteChrome.ECONOMY.get_center().x + 30, RouteChrome.ECONOMY.position.y + 14), Vector2(340, 72))
		reroll.refresh = true
		reroll.icon = Backend.texture("assets/ui/coins.png")
		reroll.suffix = str(price)
		reroll.font_size = 38
		reroll.tint = Color("6b3a1c")
		reroll.disabled = int(r.get("gold", 0)) < price
		_layer.add_child(reroll)
	var key := JSON.stringify([r.get("started_at"), r.get("character"), r.get("loop"), r.get("round"), r.get("boss_rerolls", 0), routes])
	if boss and not seen.has(key):
		seen[key] = true
		if seen.size() > 64:
			seen.erase(seen.keys()[0])
		var final: bool = int(r.get("round", 0)) == 8 and routes.size() == 1
		var reel_in := EncounterReel.new().setup("final" if final else "slot", routes, [], [8000, 8000], _collectors(routes))
		if not routes.is_empty():
			reel_in.voice = RouteRules.boss_voice(r, int(routes[0]), RouteRules.collector(r, int(routes[0])))
		_play_reel(reel_in)
	if not _has(focus):
		focus = {"card": 0, "key": "start"}
	_apply_focus()

func _deal_in(card: EncounterCard) -> void:
	if is_instance_valid(card):
		card.appear.target = 1.0

func _collectors(ids: Array) -> Dictionary:
	var out := {}
	for i in ids:
		out[int(i)] = RouteRules.collector(run(), int(i))
	return out

## Every focusable part: [{card, key, rect}].
func _items() -> Array:
	var out: Array = []
	for ci in cards.size():
		for it in cards[ci].items():
			out.append({"card": ci, "key": it.key, "rect": it.rect})
	if reroll:
		out.append({"card": -1, "key": "reroll", "rect": Rect2(reroll.position, reroll.size)})
	return out

func _has(f: Dictionary) -> bool:
	for it in _items():
		if it.card == f.card and it.key == f.key:
			return true
	return false

## True while the opponents are still dealing in: focus and input wait for them (handheld §3: focus is suppressed
## during animations).
func _dealing() -> bool:
	for c in cards:
		if c.appear.target < 1.0 or c.appear.value < 0.9:
			return true
	return false

func _apply_focus() -> void:
	var live := modals.is_empty() and reel == null and not busy and not _dealing()
	for ci in cards.size():
		cards[ci].set_focus(focus.key if live and focus.card == ci else "")
	if reroll:
		reroll.focused = live and focus.card == -1
	_update_legend()

func _process(_dt: float) -> void:
	_apply_focus()

func _update_legend() -> void:
	var list: Array
	if not modals.is_empty():
		list = modals[-1].legend_entries
	elif reel:
		list = [["a", "Skip"]]
	else:
		list = []
		var label := "" if _dealing() or busy else _action_label()
		if label != "":
			list.append(["a", label])
		if not RouteRules.next_boss(run()).is_empty():
			list.append(["y", "Next boss"])
		if chrome.edit_deck:
			list.append(["select", "Edit deck"])
		list.append(["b", back_label])
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

## The A prompt of the focused part; "" when it cannot act (a disabled action has no glyph).
func _action_label() -> String:
	match str(focus.key):
		"reveal":
			return "Reveal" if cards[focus.card].can_reveal() else ""
		"pack":
			return "View contents"
		"peek":
			return "View deck"
		"start":
			return "Challenge boss" if RouteRules.boss(run()) else "Start duel"
		"reroll":
			return "" if reroll.disabled else "Reroll"
	return "Details" if str(focus.key).begins_with("curse:") else ""

func toast(text: String) -> void:
	_toast.show_text(text)

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	if reel or busy or _dealing():
		return
	var items := _items()
	var rects: Array = []
	var from := -1
	for i in items.size():
		rects.append(items[i].rect)
		if items[i].card == focus.card and items[i].key == focus.key:
			from = i
	var to := FocusNav.nearest(rects, from, d)
	if to < 0:
		return
	focus = {"card": items[to].card, "key": items[to].key}
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_apply_focus()

func pad_button(name: String) -> void:
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if reel:
		if name == "a":
			reel.skip()
		return
	if busy or (_dealing() and name != "b"):
		return
	match name:
		"a":
			_act()
		"y":
			var next := RouteRules.next_boss(run())
			if not next.is_empty():
				Sfx.play("open")
				_push(BossPreviewDialog.new(next, int(RouteRules.num(run().get("challenge_level")))))
		"select":
			if chrome.edit_deck:
				Sfx.play("open")
				Pad.rumble(0.3, 0.2, 0.08)
				edit_deck.emit()
		"b":
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			back.emit()

func _act() -> void:
	var key := str(focus.key)
	if key == "reroll":
		_reroll()
		return
	var card := cards[focus.card]
	match key:
		"reveal":
			_ask_reveal(card)
		"pack":
			Pad.rumble(0.3, 0.2, 0.08)
			var view := PackContents.new(card.pack_id())
			view.inspect.connect(_inspect)
			view.favourite_changed.connect(toast)
			_push(view)
		"peek":
			card.peek_button.punch()
			_peek(card)
		"start":
			card.start_button.punch()
			_start(card.opponent)
		_:
			var s := card.curse(int(key.substr(6)))
			Pad.rumble(0.2, 0.1, 0.05)
			_push(InfoDialog.new(Curses.name(s.key), Curses.description(s.key, int(RouteRules.num(run().get("challenge_level")))), "×%d" % s.count if int(s.count) > 1 else ""))

## web reveal-opponent: "Confirm Reveal" with the price on its primary button, then the portrait flashes white, the
## opponent is revealed (command 'reveal-opponent') and the flash fades from the new portrait.
func _ask_reveal(card: EncounterCard) -> void:
	if not card.can_reveal():
		Sfx.play("back")
		Pad.rumble(0.2, 0.3, 0.12)
		return
	# web: dialog('Confirm Reveal') holding only the primary "Reveal · [coin] 15" (LP icon under Blood Toll, "Free")
	# and Cancel.
	var cost := RouteRules.reveal_cost(run())
	var dialog := ConfirmDialog.new("Confirm Reveal", "", "Reveal · ")
	var yes := dialog.primary()
	yes.tint = EncounterCard.PRIMARY
	if int(cost.amount) == 0:
		yes.text = "Reveal · Free"
	else:
		yes.icon = Backend.texture("assets/icons/yugipedia/genres-reduce-life-points.png" if cost.unit == "LP" else "assets/ui/coins.png")
		yes.suffix = str(cost.amount)
	dialog.confirmed.connect(_reveal.bind(card, dialog))
	_push(dialog)

func _reveal(card: EncounterCard, dialog: ConfirmDialog) -> void:
	dialog.close()
	busy = true
	var tw := create_tween()
	tw.tween_property(card, "flash", 1.0, 0.1)
	await tw.finished
	var opponent := card.opponent
	await Game.command("reveal-opponent", opponent, true)
	if not Game.last_ok:
		busy = false
		card.flash = 0.0
		toast(Game.last_error if Game.last_error != "" else "The opponent could not be revealed.")
		return
	_build()
	busy = false
	# The focus stays on the same opponent, now on its next part.
	var ci := 0
	for k in cards.size():
		if cards[k].opponent == opponent:
			ci = k
	focus = {"card": ci, "key": str(cards[ci].items()[0].key)}
	cards[ci].flash = 1.0
	Sfx.play("specialsummon")
	Pad.rumble(0.4, 0.3, 0.12)
	var out := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	out.tween_property(cards[ci], "flash", 0.0, 0.3)
	_apply_focus()

## web peek-deck (Deck Spyglass): the opponent's deck in a card grid.
func _peek(card: EncounterCard) -> void:
	busy = true
	var ids = await Game.command("peek-deck", card.opponent, true)
	busy = false
	if not ids is Array:
		toast(Game.last_error if Game.last_error != "" else "The deck could not be shown.")
		return
	var grid := CardGridDialog.new("Opponent deck")
	var list: Array = []
	for id in ids:
		list.append({"id": int(id)})
	grid.inspect.connect(_inspect)
	_push(grid)
	grid.set_entries(list)

## web boss-reroll: new bosses, and their cut-in.
func _reroll() -> void:
	if reroll.disabled:
		Sfx.play("back")
		Pad.rumble(0.2, 0.3, 0.12)
		return
	reroll.punch()
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	busy = true
	await Game.command("boss-reroll", null, true)
	busy = false
	if not Game.last_ok:
		toast(Game.last_error if Game.last_error != "" else "The boss could not be rerolled.")
		return
	focus = {"card": -1, "key": "reroll"}
	_build()

## web startDuel: choose the opponent, begin the duel, play IT'S TIME TO DUEL, then the duel screen.
func _start(opponent: int) -> void:
	Sfx.play("press")
	Pad.rumble(0.4, 0.3, 0.12)
	busy = true
	await Game.command("choose", opponent, true)
	if Game.last_ok:
		await Game.command("begin", null, true)
	if not Game.last_ok:
		busy = false
		toast("Duel could not start: " + (Game.last_error if Game.last_error != "" else "no reply"))
		return
	var r := run()
	var duel: Dictionary = r.get("mobile_duel") if r.get("mobile_duel") is Dictionary else {}
	var who := int(r.get("opponent", opponent))
	var v := EncounterReel.new().setup("versus", [who], [int(r.get("character", 0))], [int(duel.get("lp", 8000)), int(duel.get("enemyLP", 8000))], _collectors([who]))
	v.finished.connect(func(): duel_started.emit())
	_play_reel(v)

func _play_reel(v: EncounterReel) -> void:
	reel = v
	v.finished.connect(func():
		reel = null
		Pad.lock()
		_apply_focus())
	add_child(v)
	move_child(legend, -1)
	Pad.lock()
	_apply_focus()

func _inspect(id: int) -> void:
	_push(CardDialog.new(id))

## A dialog over the map: it takes the pad and the legend; closing it restores the focus that opened it. A dialog under
## another one shows no focus frame.
func _push(m: Modal) -> void:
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
