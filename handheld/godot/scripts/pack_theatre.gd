class_name PackTheatre
extends Control
## The pack opening theatre (web pack-opening.js openPacks, reached from openDraftPack after a new run): one booster at
## a time. Closed: the pack over its rays with OPEN PACK and, while more packs wait, "Open all (n)". Opening tears the
## pack, deals its cards face down and turns them one by one with their rarity treatment; then "Next pack" (the last
## pack says "Continue"). "Open all" shows every remaining pack's cards at once. Presentation only: the cards were
## awarded and saved by `new`, so no campaign command is sent here.
## Pad: closed/opening A reveals (OPEN PACK, Open all, Reveal all), B closes; revealed A next pack, X inspects the focused
## card, D-pad moves between the cards and the button (left/right in card order).

signal done

const PULL_AREA := Rect2(160, 150, 1600, 740)
const COLS := 5
const GAP := 20.0
const NAME_H := 62.0
const PACK_SOUNDS := ["pack-rustle", "card-reveal", "rare-shimmer", "pack-rare"]

## [{id, cards}] in the web's reveal order.
var packs: Array = []
## Card ids held before these packs (Dictionary) marks NEW cards in the summary; null shows no markers (starting packs).
var owned = null
var index := 0
## closed, dealing, revealing, revealed, summary
var state := "closed"
var revealed := 0
var pulls: Array[PackPull] = []
## Focused item: "open", "all" (closed), "skip" (revealing), "card" (the card at `card`) or "next" (revealed, summary).
var focus := "open"
var card := 0
var opener: PackOpener
var open_all: GameButton
var close_button: GameButton
var action: GameButton
var summary: PackSummary
var fx: PackBurst
var legend: Legend
var modals: Array[Modal] = []
var _chrome: PackChrome
var _cards: Control
var _gen := 0
var _jackpot := false
var _closing := false
var _legend_now: Array = []
var _summary_count := 0
var _in := Spring.new(0.0, 150.0, 18.0)

func _init(list: Array, held = null) -> void:
	owned = held
	for p in list:
		packs.append({"id": str(p.id), "cards": Rarity.reveal_order(p.cards)})

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_chrome = PackChrome.new()
	add_child(_chrome)
	opener = PackOpener.new()
	opener.torn.connect(_on_torn)
	add_child(opener)
	open_all = GameButton.make("", Vector2(960 - 190, opener.strip_rect().end.y + 26), Vector2(380, 68))
	open_all.font_size = 34
	add_child(open_all)
	_cards = Control.new()
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cards)
	close_button = GameButton.make("Close", Vector2(1690, 34), Vector2(190, 70))
	close_button.font_size = 36
	add_child(close_button)
	action = GameButton.make("", Vector2(1560, 916), Vector2(320, 72))
	action.font_size = 38
	add_child(action)
	fx = PackBurst.new()
	add_child(fx)
	legend = Legend.new()
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.z_index = 60
	add_child(legend)
	_in.target = 1.0
	var settings = Game.state.get("settings")
	if settings is Dictionary and settings.get("skipPackAnimations", false):
		_open_all()
	else:
		_show()
		# Theatre entrance: the backdrop and header fade in first, then the first pack drops in.
		opener.enter.target = 0.0
		get_tree().create_timer(0.35).timeout.connect(func(): opener.enter.target = 1.0)

func _info() -> Dictionary:
	return Rarity.pack_info(packs[index].id)

## web show(): the next closed pack.
func _show() -> void:
	_gen += 1
	Sfx.stop(PACK_SOUNDS)
	state = "closed"
	revealed = 0
	_jackpot = false
	_clear_pulls()
	var info := _info()
	opener.show_pack(Backend.texture("assets/packs/%s.jpg" % info.id) if not info.is_empty() else null)
	var left := packs.size() - index
	open_all.visible = left > 1
	open_all.text = "Open all (%d)" % left
	action.visible = false
	focus = "open"
	_refresh()

## The dealt cards of the previous pack fade away while the next pack drops in.
func _clear_pulls() -> void:
	for p in pulls:
		p.appear.target = 0.0
		get_tree().create_timer(0.4).timeout.connect(p.queue_free)
	pulls.clear()

## web open(): tear the pack, then deal (instant: deal at once, Reveal all from the closed pack).
func _open(instant: bool = false) -> void:
	if state != "closed":
		return
	state = "dealing"
	opener.tear()
	open_all.visible = false
	fx.burst(opener.pack_rect().get_center())
	Sfx.play("pack-rustle")
	Pad.rumble(0.4, 0.3, 0.12)
	focus = "skip"
	_refresh()
	if instant:
		_deal(true)

func _on_torn() -> void:
	if state == "dealing":
		_deal(false)

func _pull_rect(i: int, n: int) -> Rect2:
	var rows := ceili(n / float(COLS))
	var w := minf(240.0, (PULL_AREA.size.y - (rows - 1) * GAP) / rows - NAME_H - 12.0)
	w = minf(w / PackPull.RATIO, (PULL_AREA.size.x - (COLS - 1) * GAP) / COLS - 12.0)
	var tile := Vector2(w + 12.0, w * PackPull.RATIO + 12.0 + NAME_H)
	var block := Vector2(COLS * tile.x + (COLS - 1) * GAP, rows * tile.y + (rows - 1) * GAP)
	var origin := PULL_AREA.position + (PULL_AREA.size - block) / 2.0
	return Rect2(origin + Vector2((i % COLS) * (tile.x + GAP), (i / COLS) * (tile.y + GAP)), tile)

func _deal(instant: bool) -> void:
	state = "revealing"
	opener.visible = false
	var ids: Array = packs[index].cards
	var info := _info()
	for i in ids.size():
		var r := _pull_rect(i, ids.size())
		var pull := PackPull.new().setup(int(ids[i]), Rarity.tier(info, int(ids[i])), r.position, r.size.x - 12.0, NAME_H)
		pull.appear.target = 1.0
		pull.appear.velocity = 0.6 - i * 0.12
		pulls.append(pull)
		_cards.add_child(pull)
	action.text = "Reveal all"
	action.visible = true
	_refresh()
	if instant:
		_reveal_all()
		return
	for i in ids.size():
		_later(0.2 + i * 0.21, _reveal_one)

## web later(): a step that a newer pack, Open all, Reveal all or Close cancels.
func _later(seconds: float, fn: Callable) -> void:
	var gen := _gen
	await get_tree().create_timer(seconds * 1.2).timeout
	if gen == _gen and not _closing:
		fn.call()

func _reveal_one(quiet: bool = false) -> void:
	if revealed >= pulls.size():
		return
	var pull := pulls[revealed]
	revealed += 1
	pull.turn()
	if pull.tier == "ultra":
		fx.burst(pull.position + pull.size / 2.0, true)
		if not _jackpot:
			_jackpot = true
			Sfx.play("pack-rare")
			Pad.rumble(0.6, 0.6, 0.3)
	elif not quiet:
		Sfx.play("rare-shimmer" if pull.tier != "" else "card-reveal")
		Pad.rumble(0.2, 0.1, 0.05)
	if revealed == pulls.size():
		state = "revealed"
		action.text = "Next pack" if index + 1 < packs.size() else "Continue"
		focus = "next"
	_refresh()

## web revealAll(): every remaining card turns at once (one sound for the lot).
func _reveal_all() -> void:
	if state == "closed":
		_open(true)
		return
	_gen += 1
	if state == "dealing":
		_deal(true)
		return
	fx.clear()
	var rare := false
	for i in range(revealed, pulls.size()):
		rare = rare or pulls[i].tier != ""
	while revealed < pulls.size():
		_reveal_one(true)
	if not _jackpot:
		Sfx.play("rare-shimmer" if rare else "card-reveal")

## web openAll(): every remaining pack's cards in one view, grouped by pack.
func _open_all() -> void:
	_gen += 1
	Sfx.stop(PACK_SOUNDS)
	fx.clear()
	opener.visible = false
	open_all.visible = false
	_clear_pulls()
	summary = PackSummary.new()
	_cards.add_child(summary)
	summary.setup(PackSummary.groups_for(packs.slice(index), owned))
	var ultra := summary.has_tier(["ultra"])
	var rare := summary.has_tier(["rare", "super"])
	_summary_count = packs.size() - index
	index = packs.size() - 1
	state = "summary"
	action.text = "Continue"
	action.visible = true
	focus = "next"
	if ultra:
		fx.burst(Vector2(960, 520), true)
		Sfx.play("pack-rare")
		Pad.rumble(0.6, 0.6, 0.3)
	else:
		Sfx.play("rare-shimmer" if rare else "card-reveal")
	_refresh()

func _next() -> void:
	action.punch()
	Sfx.play("press")
	Pad.rumble(0.3, 0.2, 0.08)
	index += 1
	if index < packs.size():
		_show()
	else:
		_finish()

func _finish() -> void:
	if _closing:
		return
	_closing = true
	_gen += 1
	Sfx.stop(PACK_SOUNDS)
	done.emit()

## The cards the focus moves over now (pack pulls or the summary page).
func _tiles() -> Array:
	return summary.tiles if state == "summary" and summary else pulls

func _process(dt: float) -> void:
	_in.step(dt)
	modulate.a = clampf(_in.value, 0.0, 1.0)
	# Open all (n) arrives with the pack it belongs to.
	open_all.modulate.a = clampf(opener.enter.value, 0.0, 1.0)
	_update_chrome()

## Header and footer text for the current state (web show() / openAll() / revealOne()).
func _update_chrome() -> void:
	var summing := state == "summary"
	_chrome.small = "ALL %d PACKS" % _summary_count if summing else "BOOSTER %d / %d" % [index + 1, packs.size()]
	_chrome.heading = "All your pulls" if summing else str(_info().get("name", "Your cards"))
	_chrome.gold = state in ["revealed", "summary"]
	if summing:
		var n := summary.counts()
		_chrome.progress = "%d cards · %d new" % n if owned is Dictionary else "%d cards" % n[0]
	elif state in ["revealing", "revealed"]:
		_chrome.progress = "%d / %d revealed" % [revealed, pulls.size()]
	else:
		_chrome.progress = "Your cards are already in your collection"
	_chrome.queue_redraw()

func _refresh() -> void:
	_update_chrome()
	var open := modals.is_empty()
	opener.focused = open and focus == "open" and state == "closed"
	open_all.focused = open and focus == "all" and state == "closed"
	action.focused = open and focus in ["skip", "next"] and action.visible
	var tiles := _tiles()
	for i in tiles.size():
		tiles[i].focused = open and focus == "card" and card == i
	if summary:
		summary.caption = tiles[card].title if focus == "card" and card < tiles.size() else ""
	if not open:
		_set_legend(modals[-1].legend_entries)
	elif state in ["revealed", "summary"]:
		var list: Array = [["a", action.text]]
		if focus == "card":
			list.append(["x", "Inspect"])
		list.append(["b", "Close"])
		_set_legend(list)
	else:
		_set_legend([["a", "Reveal"], ["b", "Close"]])

func _set_legend(list: Array) -> void:
	if list != _legend_now:
		_legend_now = list
		legend.set_entries(list)

func _move(next: String, next_card: int = 0) -> void:
	if next == "" or (next == focus and next_card == card):
		return
	focus = next
	card = next_card
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_refresh()

func pad_dir(d: Vector2i) -> void:
	if not modals.is_empty():
		modals[-1].pad_dir(d)
		return
	match state:
		"closed":
			if d.y > 0 and focus == "open" and open_all.visible:
				_move("all")
			elif d.y < 0 and focus == "all":
				_move("open")
		"revealed", "summary":
			_card_step(d)

## Cards: left/right in card order (on to the button after the last card), up/down by the 90° cone rule; down from
## the bottom row reaches the button, up from the button the nearest card.
func _card_step(d: Vector2i) -> void:
	var tiles := _tiles()
	if tiles.is_empty():
		return
	var rects: Array = []
	for t in tiles:
		rects.append(Rect2(t.position, t.size))
	if focus == "card":
		if d.x != 0:
			var n := card + d.x
			if n >= tiles.size():
				_move("next")
			elif n >= 0:
				_move("card", n)
			return
		var hit := FocusNav.nearest(rects, card, d)
		if hit >= 0:
			_move("card", hit)
		elif d.y > 0:
			_move("next")
	elif d.y < 0:
		_move("card", FocusNav.closest(rects, action.position + action.size / 2.0))
	elif d.x < 0:
		_move("card", tiles.size() - 1)

func pad_button(name: String) -> void:
	if not modals.is_empty():
		modals[-1].pad_button(name)
		return
	if _closing:
		return
	match name:
		"a":
			match state:
				"closed":
					if focus == "all":
						open_all.punch()
						Sfx.play("press")
						_open_all()
					else:
						_open()
				"dealing", "revealing":
					action.punch()
					Pad.rumble(0.3, 0.2, 0.08)
					_reveal_all()
				"revealed", "summary":
					_next()
		"x":
			var tiles := _tiles()
			if state in ["revealed", "summary"] and focus == "card" and card < tiles.size():
				tiles[card].scl.kick(-2.0)
				_push(CardDialog.new(tiles[card].id))
		"b":
			close_button.punch()
			Sfx.play("back")
			Pad.rumble(0.2, 0.1, 0.05)
			_finish()

func _push(m: Modal) -> void:
	modals.append(m)
	m.closed.connect(_pop.bind(m))
	add_child(m)
	move_child(legend, -1)
	Pad.lock()
	_refresh()

func _pop(m: Modal) -> void:
	modals.erase(m)
	_refresh()
