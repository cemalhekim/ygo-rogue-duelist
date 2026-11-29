class_name RelicLedger
extends Modal
## The "Run relics" window (web relic-ledger → relic-inspect.js relicLedger): the intro line, the run's challenge level
## (its LVL badge, "Challenge level" and the modifiers in effect, highest first), then a grid of the run's relic icons
## (×N for copies) beside one detail panel that shows the focused relic (RelicCard); at Challenge LVL 6 the permanent
## curses follow the relics. In the shop a relic that is not a shadow relic can be sold for half its price (web
## "Sell · N coins", Y here); a sale refreshes the window and toasts on the shop. Icons that do not fit a page are paged
## with LT/RT. D-pad moves, B closes.
## Desk mode: a click picks a relic (web relic-inspect.js: the detail and the sale follow the click), hover only shows the
## shared hover look and never changes the pick, so the "Sell · N coins" button under the detail panel (Y; web
## relicLedger's sell button) always sells the relic picked; the arrow keys pick as the D-pad does; the wheel and the
## page arrows turn the pages.

signal sold(text: String)
## A window to show over this one (the host pushes it): the sale's confirm when the Y key sells.
signal ask(dialog: Modal)

const LEVEL_TEXT := ["No modifiers", "All enemies start with 8000 LP", "Amplified Boss Curses", "Coin rewards reduced by 25%", "Start with 4000 LP; between-duel healing cap 4000 LP", "Opponents receive a thematic combat relic", "Start with a chosen curse; curses persist and each boss adds one"]
const COLS := 5
const ROWS := 5
const ICON := 118.0
const GAP := 14.0
## The relic focused last stays focused when the window opens again (relic-inspect.js lastPick).
static var last_pick := ""

var allow_sell := false
## [{key, curse (bool), count}]
var entries: Array = []
var sel := 0
var page := 0

func _init(selling: bool = false) -> void:
	super(Vector2(1640, 940), "Run relics")
	allow_sell = selling
	_load()
	for i in entries.size():
		if str(entries[i].key) == last_pick:
			sel = i
	page = sel / (COLS * ROWS)
	_update_legend()

func _load() -> void:
	var r := ShopRules.run()
	entries = []
	for x in DuelLook.own_relics():
		entries.append({"key": x.key, "curse": false, "count": x.count})
	if ShopRules.level(r) >= 6:
		for s in Curses.stacks(r.get("persistent_curses", []) if r.get("persistent_curses") is Array else []):
			entries.append({"key": s.key, "curse": true, "count": s.count})
	sel = clampi(sel, 0, maxi(0, entries.size() - 1))

func pages() -> int:
	return maxi(1, ceili(entries.size() / float(COLS * ROWS)))

func _can_sell() -> bool:
	if not allow_sell or entries.is_empty() or entries[sel].curse:
		return false
	var key := str(entries[sel].key)
	return not ShopRules.shadow(ShopRules.run(), key) and not key.begins_with("cursed_")

func _update_legend() -> void:
	var list: Array = []
	if not entries.is_empty():
		list.append(["dpad", "Browse"])
	if _can_sell():
		list.append(["y", "Sell · %d coins" % ShopRules.sell_price(str(entries[sel].key)), "hk:pad.y"])
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page", "mouse:wheel"])
	list.append(["b", "Close"])
	set_legend(list)

func _icon_rect(i: int) -> Rect2:
	var k := i - page * COLS * ROWS
	return Rect2(40 + (k % COLS) * (ICON + GAP), 230 + (k / COLS) * (ICON + GAP), ICON, ICON)

func draw_card(t: float) -> void:
	var r := ShopRules.run()
	var f := UIKit.font("text")
	var d := UIKit.font("display")
	# Between duels no Relic Seal is active, so the intro always reads the web's second form.
	var intro := "Permanent run relics · Effects apply when their listed conditions are met."
	UIKit.draw_block(card, f, Rect2(40, 92, card.size.x - 80, 36), intro, 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	_draw_level(Rect2(40, 136, card.size.x - 80, 76), ShopRules.level(r), t)
	if entries.is_empty():
		UIKit.draw_block(card, f, Rect2(40, 240, card.size.x - 80, 400), "No relics yet.", 30, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		return
	var first := page * COLS * ROWS
	for i in range(first, mini(entries.size(), first + COLS * ROWS)):
		var e: Dictionary = entries[i]
		var box := _icon_rect(i)
		var cursed := bool(e.curse) or ShopRules.relic_kind(str(e.key)) == "cursed"
		card.draw_style_box(UIKit.box(Color("102632"), 10, Color("c06bd8", 0.7) if cursed else Color("8fb3c4", 0.6)), box)
		var tex := Backend.texture(Curses.icon(str(e.key)) if e.curse else DuelLook.relic_art(str(e.key)))
		if tex:
			if e.curse:
				PixelArt.rect(card, tex, UIKit.contain(tex, box.grow(-16)))
			else:
				PixelArt.region(card, tex, box.grow(-4), UIKit.cover(tex, box.size))
		if int(e.count) > 1:
			var c := "×%d" % int(e.count)
			var w := f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 10.0
			card.draw_rect(Rect2(box.end.x - w, box.position.y - 4, w, 28), Color("102632eb"))
			card.draw_string(f, Vector2(box.end.x - w + 5, box.position.y + 18), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.COIN)
		if i == sel and not covered and not busy:
			UIKit.draw_focus(card, box, 10, t)
	if pages() > 1:
		page_line(Vector2(40, card.size.y - 34), page, pages())
	var detail := _detail_rect()
	if _sell_rect().size.x > 0.0:
		var b := _sell_rect()
		card.draw_style_box(UIKit.box(UIKit.ACT, 12, UIKit.ACT_EDGE), b)
		UIKit.draw_outlined(card, d, "Sell · %d coins" % ShopRules.sell_price(str(entries[sel].key)), b.get_center().x, b.position.y + 44, b.size.x - 30, 34, UIKit.TEXT, 18)
	card.draw_style_box(UIKit.box(Color("0b1c26"), 14, Color(1, 1, 1, 0.1)), detail)
	var e2: Dictionary = entries[sel]
	var inner := detail.grow(-24)
	if e2.curse:
		var level := ShopRules.level(r)
		var tex := Backend.texture(Curses.icon(str(e2.key)))
		var art := Rect2(inner.get_center().x - 90, inner.position.y, 180, 180)
		if tex:
			PixelArt.rect(card, tex, UIKit.contain(tex, art))
		UIKit.draw_outlined(card, d, Curses.name(str(e2.key)), inner.get_center().x, art.end.y + 50, inner.size.x, 40, UIKit.TEXT, 22)
		UIKit.draw_block(card, d, Rect2(inner.position.x, art.end.y + 60, inner.size.x, 30), "PERMANENT CURSE", 26, Color("ff9a9a"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		UIKit.draw_block(card, f, Rect2(inner.position.x, art.end.y + 100, inner.size.x, inner.end.y - art.end.y - 100), Curses.description(str(e2.key), level), 28, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true, 18)
	else:
		var key := str(e2.key)
		var status := ""
		if key == "magic_mirror" and r.get("mirror_copy") != null:
			status = "Current copy: " + DuelLook.relic_name(str(r.mirror_copy))
		RelicCard.draw(card, inner, key, {"count": int(e2.count), "status": status, "art": 200.0, "owned": RouteRules.artifacts(r)})

## relic-inspect.js challengeLevelStrip: the level's badge and "Challenge level", then what the levels in effect do.
func _draw_level(box: Rect2, level: int, t: float) -> void:
	if level < -1 or level >= LEVEL_TEXT.size():
		return
	var cols := UIKit.level_colors(level, t)
	var badge := Rect2(box.position.x, box.position.y + 8, 120, 60)
	card.draw_style_box(UIKit.box(cols[0], 10, cols[1]), badge)
	var d := UIKit.font("display")
	card.draw_string(UIKit.font("text"), Vector2(badge.position.x + 12, badge.position.y + 42), "LVL", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.TEXT)
	card.draw_string(d, Vector2(badge.position.x + 64, badge.position.y + 46), str(level), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	card.draw_string(d, Vector2(badge.end.x + 16, badge.position.y + 30), "Challenge level", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
	var rows: Array = []
	if level > 0:
		for n in range(level, 0, -1):
			rows.append("%d: %s" % [n, LEVEL_TEXT[n]])
	else:
		rows.append("Disable all relics or curses" if level == -1 else LEVEL_TEXT[0])
	UIKit.draw_block(card, UIKit.font("text"), Rect2(badge.end.x + 16, badge.position.y + 34, box.size.x - badge.size.x - 16, 40), " · ".join(rows), 22, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

func pad_dir(dv: Vector2i) -> void:
	if busy or is_closing() or entries.is_empty():
		return
	var first := page * COLS * ROWS
	var k := sel - first
	var to := sel
	if dv.x != 0 and (k % COLS + dv.x) >= 0 and (k % COLS + dv.x) < COLS:
		to = sel + dv.x
	elif dv.y != 0:
		to = sel + dv.y * COLS
	if to < first or to >= mini(entries.size(), first + COLS * ROWS) or to == sel:
		return
	sel = to
	last_pick = str(entries[sel].key)
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_update_legend()

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	match name:
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				sel = page * COLS * ROWS
				Sfx.play("tick")
				_update_legend()
			return
		"y":
			if _can_sell():
				_sell()
			return
	super(name)

## The Y key (Hotkeys "pad.y") in desk mode: a sale by key takes a deliberate step, a cancel-first confirm ("Keep"
## focused). The pad's Y and a click on the Sell button (after picking the relic by click) sell as before.
func hotkey(action: String) -> bool:
	if action != "pad.y" or busy or is_closing() or not _can_sell():
		return false
	var key := str(entries[sel].key)
	var sure := ConfirmDialog.new("Sell relic?", "Sell %s for %d coins?" % [DuelLook.relic_name(key), ShopRules.sell_price(key)], "Sell", "Keep")
	sure.cancel_first()
	sure.confirmed.connect(func():
		sure.close()
		if is_instance_valid(self) and not is_closing() and _can_sell() and str(entries[sel].key) == key:
			_sell())
	ask.emit(sure)
	return true

## web sell-relic: "Sold <name> for <coins> coins."
func _sell() -> void:
	var key := str(entries[sel].key)
	busy = true
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	var result = await Game.command("sell-relic", key, true)
	busy = false
	if not Game.last_ok:
		status = Game.last_error if Game.last_error != "" else "The relic could not be sold."
		return
	status = ""
	Sfx.play("assets/sfx/purchase-coins.wav", -8.0)
	var coins := int(result.get("coins", 0)) if result is Dictionary else ShopRules.sell_price(key)
	_load()
	page = mini(page, pages() - 1)
	_update_legend()
	sold.emit("Sold %s for %d coins." % [DuelLook.relic_name(key), coins])

## The detail panel; in desk mode it gives the Sell button room under it.
func _detail_rect() -> Rect2:
	var r := Rect2(40 + COLS * (ICON + GAP) + 20, 230, card.size.x - (80 + COLS * (ICON + GAP) + 20), card.size.y - 270)
	if _sell_rect().size.x > 0.0:
		r.size.y -= 76.0
	return r

## Desk mode: the "Sell · N coins" button (Y) while the focused relic can be sold; empty otherwise.
func _sell_rect() -> Rect2:
	if not Pad.desk() or not _can_sell():
		return Rect2()
	var x := 40 + COLS * (ICON + GAP) + 20
	return Rect2(x, card.size.y - 104, card.size.x - 40 - x, 64)

func pointer_targets() -> Array:
	if busy or is_closing() or entries.is_empty():
		return []
	var out: Array = []
	for i in range(page * COLS * ROWS, mini(entries.size(), (page + 1) * COLS * ROWS)):
		out.append({"id": i, "rect": to_stage(_icon_rect(i)), "hot": i != sel})
	if _sell_rect().size.x > 0.0:
		out.append({"id": "sell", "rect": to_stage(_sell_rect()), "hot": true})
	return out + pager_targets()

## Hover never picks (the sale must name the relic clicked, not the last one crossed on the way to the button).
func pointer_focus(_id: Variant) -> void:
	pass

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT:
		return super(id, button)
	if id is int:
		if id != sel:
			sel = id
			last_pick = str(entries[sel].key)
			Sfx.play("tick")
			_update_legend()
		return true
	if str(id) == "sell":
		pad_button("y")
		return true
	return super(id, button)
