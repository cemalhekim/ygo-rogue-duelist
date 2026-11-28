class_name PackPointer
## The pack theatre's focus rule among the cards (the D-pad, card_step) and its desk mode (Pointer contract; web
## pack-opening.js click / contextmenu handlers): PackTheatre forwards its pointer_* calls here.
## Targets: Close ("close"), the closed pack ("open") and "Open all" ("all"), the face-down cards while they are dealt
## and turned ("pull:<i>": a click turns the cards up to that one, in the reveal order), the turned cards once every card
## is up or in the summary ("card:<i>", inspect: a left or right click inspects, as the web's click on a turned card),
## Reveal all / Next pack / Continue ("skip" / "next") and the summary's page arrows ("page:-1" / "page:1").

## Cards: left/right in card order (on to the button after the last card), up/down by the 90° cone rule; down from
## the bottom row reaches the button, up from the button the nearest card.
static func card_step(t: PackTheatre, d: Vector2i) -> void:
	var tiles := t._tiles()
	if tiles.is_empty():
		return
	var rects: Array = []
	for p in tiles:
		rects.append(Rect2(p.position, p.size))
	if t.focus == "card":
		if d.x != 0:
			var n := t.card + d.x
			if n >= tiles.size():
				t._move("next")
			elif n >= 0:
				t._move("card", n)
			return
		var hit := FocusNav.nearest(rects, t.card, d)
		if hit >= 0:
			t._move("card", hit)
		elif d.y > 0:
			t._move("next")
	elif d.y < 0:
		t._move("card", FocusNav.closest(rects, t.action.position + t.action.size / 2.0))
	elif d.x < 0:
		t._move("card", tiles.size() - 1)

static func targets(t: PackTheatre) -> Array:
	if t._closing or not t.modals.is_empty():
		return []
	var list: Array = []
	match t.state:
		"closed":
			if t.opener.enter.target > 0.0:
				list.append({"id": "open", "rect": t.opener.open_rect()})
				if t.open_all.visible:
					list.append({"id": "all", "rect": t.open_all.stage_rect()})
		"dealing", "revealing":
			# A face-down card is a target once it has been dealt in (at rest), not while it still flies in.
			for i in range(t.revealed, t.pulls.size()):
				if t.pulls[i].appear.value >= 0.95:
					list.append({"id": "pull:%d" % i, "rect": _rect(t.pulls[i])})
		"revealed", "summary":
			var tiles := t._tiles()
			for i in tiles.size():
				list.append({"id": "card:%d" % i, "rect": _rect(tiles[i]), "inspect": true})
			if t.state == "summary" and t.summary.pages > 1:
				var pager: Array = t.summary.pager_rects()
				if t.summary.page > 0:
					list.append({"id": "page:-1", "rect": pager[0]})
				if t.summary.page < t.summary.pages - 1:
					list.append({"id": "page:1", "rect": pager[1]})
	if t.action.visible:
		list.append({"id": "next" if t.state in ["revealed", "summary"] else "skip", "rect": t.action.stage_rect()})
	list.append({"id": "close", "rect": t.close_button.stage_rect()})
	return list

## A card as drawn now (its springs scale it about its pivot).
static func _rect(p: PackPull) -> Rect2:
	return p.get_global_transform() * Rect2(Vector2.ZERO, p.size)

## The focus goes where a D-pad move would put it; the close button, the page arrows and face-down cards take none.
static func focus(t: PackTheatre, id: Variant) -> void:
	var key := str(id)
	if key in ["open", "all"] and t.state == "closed":
		t._move(key)
	elif key in ["skip", "next"]:
		t._move(key)
	elif key.begins_with("card:") and t.state in ["revealed", "summary"]:
		t._move("card", int(key.substr(5)))

static func click(t: PackTheatre, id: Variant, button: MouseButton) -> bool:
	var key := str(id)
	if key == "close":
		if button != MOUSE_BUTTON_LEFT:
			return false
		t.pad_button("b")
		return true
	if key.begins_with("page:"):
		if button == MOUSE_BUTTON_LEFT:
			t.pad_button("rt" if key == "page:1" else "lt")
			return true
		return false
	if key.begins_with("pull:"):
		if button != MOUSE_BUTTON_LEFT:
			return false
		# One sound for the lot, as one card's turn.
		var count := maxi(0, int(key.substr(5)) - t.revealed + 1)
		for n in count:
			t._reveal_one(n < count - 1)
		return true
	if key.begins_with("card:") and button == MOUSE_BUTTON_LEFT:
		focus(t, id)
		t.pad_button("x")
		return true
	return false

## X on a turned card (pad and desk): its inspection window; in desk mode the arrow keys and the wheel step through the
## turned cards in it (the theatre's focus follows).
static func inspect(t: PackTheatre) -> void:
	var tiles := t._tiles()
	if not (t.state in ["revealed", "summary"] and t.focus == "card" and t.card < tiles.size()):
		return
	tiles[t.card].scl.kick(-2.0)
	var dialog := CardDialog.new(tiles[t.card].id)
	dialog.set_steps(t.card, tiles.size())
	dialog.step.connect(func(dir: int) -> void:
		var n := t.card + dir
		if n >= 0 and n < t._tiles().size():
			t.card = n
			dialog.show_id(t._tiles()[n].id)
			dialog.set_steps(n, t._tiles().size())
			t._refresh())
	t._push(dialog)
