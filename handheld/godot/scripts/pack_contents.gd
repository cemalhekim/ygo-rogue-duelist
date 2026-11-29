class_name PackContents
extends CardGridDialog
## A booster's details window (web inspectPack, the guaranteed pack's "View contents"): the pack's name, the favourite
## toggle, the summary (types, archetypes, support, the number of cards), the sort, "n / m cards unregistered · Odds
## per 9-card pack, rounded" and every card with its pull chance ("Locked" for a card not unlocked yet), paged on the
## pack theatre's tiles. LB/RB pick a summary term (Type, Attribute, archetype, Support theme) to show only its cards
## (web "Summary links": the "Showing only …" chip with the count and ✕); past either end no term is picked. Y changes
## the sort, or clears the term while one is picked; Select stars the pack for the run's duelist; X inspects; B closes.
## Desk mode: the favourite toggle, the sort line and the chip are clicked (Select / Y), Q / E (tab.prev / tab.next)
## pick the summary term as LB / RB do; the cards and pages as in every card grid.

signal favourite_changed(text: String)

const SORTS := [["rarity", "Rarity (rarest pulls first)"], ["frame", "Card frame"], ["unregistered", "Unregistered first"]]

var pack_id := ""
var sort := 0
var _rows: Array = []
var _summary := ""
var _random := false
var _terms: Array = []
## The picked summary term (index into _terms), -1 for none.
var term := -1
var _matching := 0
## Desk mode click targets drawn this frame (on `card`): the favourite toggle, the sort line, the term chip.
var _clicks := {}

func _init(pid: String) -> void:
	pack_id = pid
	var info := Rarity.pack_info(pid)
	_random = bool(info.get("randomized", false))
	super(str(info.get("name", "Pack")))
	names = false
	_summary = PackFacts.summary(pid)
	_terms = PackFacts.terms(pid)
	grid_top = 384.0
	message = PackFacts.RANDOM_PACK_TEXT if _random else "Loading card odds…"
	_update_legend()

## cpu-deck-model.js cardFrame: Normal, Effect, Ritual, Fusion monsters, then Spells, then Traps.
static func frame_rank(c: Dictionary) -> int:
	var t := int(c.get("data", {}).get("type", 0))
	if t & 1:
		return 3 if t & 64 else (2 if t & 128 else (0 if t & 16 else 1))
	return 4 if t & 2 else 5

func _ready() -> void:
	if _random:
		return
	busy = true
	var rows = await Game.command("pack-inspect", pack_id)
	busy = false
	if rows is Array:
		_rows = rows
		_apply()
	else:
		message = "Could not load pack details: " + Game.last_error

func _registered(id: int) -> bool:
	for v in Game.state.get("registeredCards", []):
		if int(v) == id:
			return true
	return false

## pack-inspection.js sortPackCards: the chosen order, then name, then id.
func _apply() -> void:
	var key: String = SORTS[sort][0]
	var list := _rows.duplicate()
	list.sort_custom(func(a, b):
		var x := Game.card(int(a.id))
		var y := Game.card(int(b.id))
		var pa: float
		var pb: float
		match key:
			"frame":
				pa = frame_rank(x)
				pb = frame_rank(y)
			"unregistered":
				pa = 1.0 if _registered(int(a.id)) else 0.0
				pb = 1.0 if _registered(int(b.id)) else 0.0
			_:
				pa = INF if a.get("locked", false) else float(a.chance)
				pb = INF if b.get("locked", false) else float(b.chance)
		if pa != pb:
			return pa < pb
		if str(x.get("name", "")) != str(y.get("name", "")):
			return str(x.get("name", "")) < str(y.get("name", ""))
		return int(a.id) < int(b.id))
	var info := Rarity.pack_info(pack_id)
	var out: Array = []
	for r in list:
		if term >= 0 and not PackFacts.matches(_terms[term], Game.card(int(r.id))):
			continue
		out.append({"id": int(r.id), "caption": "Locked" if r.get("locked", false) else PackFacts.chance(r.get("chance")), "tier": Rarity.tier(info, int(r.id))})
	message = "" if not out.is_empty() else "No cards in this pack match."
	_matching = out.size()
	set_entries(out)

func draw_header() -> void:
	var tf := UIKit.font("text")
	var x := 60.0
	var w := card.size.x - 120.0
	_clicks = {}
	if _random:
		return
	# Favourite toggle (web .pack-fav-toggle) with its Select prompt.
	var on := PackFacts.favourite(pack_id)
	var fav := ("★ Favourite pack" if on else "☆ Add to favourites")
	var fw := tf.get_string_size(fav, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var fx := (card.size.x - fw - 48.0) / 2.0
	UIKit.draw_binding(card, "select", "mouse:left", Rect2(fx, 88, 34, 34))
	_clicks["fav"] = Rect2(fx - 8, 82, fw + 64, 46)
	if fav_focus and not covered and not busy:
		UIKit.draw_focus(card, _clicks["fav"], 10, Time.get_ticks_msec() / 1000.0)
	card.draw_string(tf, Vector2(fx + 48, 114), fav, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.BOOST if on else UIKit.TEXT)
	UIKit.draw_block(card, tf, Rect2(x, 134, w, 96), _summary, 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	# Sort (web <select data-pack-sort>) and the registration count.
	var label: String = "Sort by: " + SORTS[sort][1]
	var lw := tf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var lx := (card.size.x - lw - 48.0) / 2.0
	UIKit.draw_binding(card, "y", "mouse:left", Rect2(lx, 238, 34, 34))
	if not _rows.is_empty():
		_clicks["sort"] = Rect2(lx - 8, 232, lw + 64, 46)
	card.draw_string(tf, Vector2(lx + 48, 264), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.TEXT)
	if not _rows.is_empty():
		var unregistered := 0
		for r in _rows:
			unregistered += 0 if _registered(int(r.id)) else 1
		var line := "%d / %d cards unregistered · Odds per 9-card pack, rounded" % [unregistered, _rows.size()]
		var lf := UIKit.fit_line(tf, line, w, 22, 18)
		var sw := tf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, lf).x
		card.draw_string(tf, Vector2((card.size.x - sw) / 2.0, 306), line, HORIZONTAL_ALIGNMENT_LEFT, -1, lf, UIKit.MUTED)
	if term >= 0:
		_draw_chip(tf)

## web .pack-term-filter: "Showing only <term>  n / m" and ✕ in a highlight-coloured (gold on the web) pill, with the Y prompt that clears it.
func _draw_chip(tf: Font) -> void:
	var lead := "Showing only "
	var value := str(_terms[term].value)
	var count := "  %d / %d" % [_matching, _rows.size()]
	var b := UIKit.font("text")
	var w := tf.get_string_size(lead + count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + b.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var r := Rect2((card.size.x - w - 110.0) / 2.0, 318, w + 110.0, 44)
	card.draw_style_box(UIKit.box(Color("2b2410d9"), 22, UIKit.NAME), r)
	var x := r.position.x + 18.0
	card.draw_string(tf, Vector2(x, r.position.y + 30), lead, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.TEXT)
	x += tf.get_string_size(lead, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	card.draw_string(b, Vector2(x, r.position.y + 30), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.NAME)
	x += b.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	card.draw_string(tf, Vector2(x, r.position.y + 30), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
	# ✕ (drawn: the game fonts have no such glyph) on its round button, the Y prompt beside it.
	var c := Vector2(r.end.x - 66.0, r.get_center().y)
	PixelDraw.disc(card, c, 15.0, Color("183f50"))
	PixelDraw.line(card, c - Vector2(6, 6), c + Vector2(6, 6), UIKit.TEXT, 1)
	PixelDraw.line(card, c + Vector2(-6, 6), c + Vector2(6, -6), UIKit.TEXT, 1)
	UIKit.draw_binding(card, "y", "", Rect2(r.end.x - 44.0, r.position.y + 5, 34, 34))
	_clicks["clear"] = r

func extra_legend() -> Array:
	if _random:
		return []
	var list: Array = []
	if not _rows.is_empty():
		# Desk mode: the sort line and the chip are clicked where they are drawn (their mouse prompt is beside them).
		list.append(["y", "Clear" if term >= 0 else "Sort", "hk:pad.y"])
		if not _terms.is_empty():
			list.append([["lb", "rb"], "Filter", ["hk:tab.prev", "hk:tab.next"]])
	return list

## Desk mode, keyboard alone: Up from the cards' first row focuses the favourite toggle (Enter toggles, Down goes back).
var fav_focus := false

func late_legend() -> Array:
	return [] if _random else [["select", "Favourite", "key:ArrowUp"]]

func _update_legend() -> void:
	if fav_focus:
		set_legend([["a", "Remove favourite" if PackFacts.favourite(pack_id) else "Add to favourites"], ["", "Back to the cards", "key:ArrowDown"], ["b", "Close"]])
		return
	super()

func _process(dt: float) -> void:
	super(dt)
	if fav_focus and not Pad.desk():
		fav_focus = false
		_update_legend()

func focus_elsewhere() -> bool:
	return fav_focus

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing():
		return
	if fav_focus:
		if d.y > 0:
			fav_focus = false
			Sfx.play("tick")
			_update_legend()
		return
	var was := sel
	super(d)
	if sel == was and d.y < 0 and Pad.desk() and not _random:
		fav_focus = true
		Sfx.play("tick")
		_update_legend()

func pointer_focus(id: Variant) -> void:
	if fav_focus:
		fav_focus = false
		_update_legend()
	super(id)

func pointer_targets() -> Array:
	var out := super()
	if busy or is_closing():
		return out
	for k in _clicks:
		out.append({"id": k, "rect": to_stage(_clicks[k]), "hot": true})
	return out

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_LEFT and str(id) in ["fav", "sort", "clear"]:
		pad_button("select" if str(id) == "fav" else "y")
		return true
	return super(id, button)

## Q / E pick the summary term (LB / RB).
func hotkey(action: String) -> bool:
	if action in ["tab.prev", "tab.next"] and not _rows.is_empty() and not _terms.is_empty():
		pad_button("lb" if action == "tab.prev" else "rb")
		return true
	return false

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	if name in ["lb", "rb"] and not _rows.is_empty() and not _terms.is_empty():
		# Cycles none → first … last → none (LB backwards).
		var n := _terms.size() + 1
		term = (term + 1 + (1 if name == "rb" else -1) + n) % n - 1
		sel = 0
		Sfx.play("tick")
		Pad.rumble(0.2, 0.1, 0.05)
		_apply()
		return
	if name == "y" and not _rows.is_empty():
		if term >= 0:
			term = -1
		else:
			sort = (sort + 1) % SORTS.size()
		sel = 0
		Sfx.play("tick")
		Pad.rumble(0.2, 0.1, 0.05)
		_apply()
		return
	if (name == "select" or (name == "a" and fav_focus)) and not _random:
		_toggle_favourite()
		return
	if fav_focus and name == "x":
		return
	super(name)

## web togglePackFavourite: the pack is starred for the run's duelist and saved with the settings.
func _toggle_favourite() -> void:
	var on := not PackFacts.favourite(pack_id)
	busy = true
	Sfx.play("press")
	Pad.rumble(0.3, 0.2, 0.08)
	await Game.command("settings", PackFacts.with_favourite(pack_id, on))
	busy = false
	_update_legend()
	var name := str(Rarity.pack_info(pack_id).get("name", ""))
	if Game.last_ok:
		favourite_changed.emit("★ %s added to favourites" % name if on else "%s removed from favourites" % name)
