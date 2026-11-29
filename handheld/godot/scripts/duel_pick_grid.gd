class_name DuelPickGrid
extends DuelPromptUI
## A card pick whose candidates are not all on the visible board (web promptMarkup: "A window opens only when some
## choices are elsewhere (GY, Deck, banished, the opponent's hand), and then it lists every choice with a badge saying
## where it is"). A panel over the mat with the request on top, the candidates as tiles (paged with LT/RT, 16 a page),
## the web's status line under them; the card panel beside it shows the focused card. Hidden cards show their back
## and "Face-down card", never their name. Same buttons as the pick on the board.

const SIZE := Vector2(1480, 790)
const AT := Vector2(424, 96)
const TILE := Vector2(140, 204)
const COLS := 8
const ROWS := 2
const GAP := 34.0

var pick: DuelPick
var tiles: Array = []
var sel := 0
var page := 0
var _textures := {}

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	pick = DuelPick.new(prompt, prompt_info)
	super(owner, prompt, prompt_info, SIZE, pick.label(str(prompt_info.get("notice", ""))))
	card.position = AT
	tiles = DuelPromptParts.tiles_for(kind if kind != DuelActions.M_UNSELECT else DuelActions.M_CARD, _as_selects(prompt), prompt_info)
	if kind == DuelActions.M_UNSELECT:
		var n := (prompt.get("select_cards", []) as Array).size()
		for i in tiles.size():
			tiles[i].label = ("Select" if i < n else "Remove") + " · " + str(tiles[i].label)
	pick.changed.connect(_refresh)
	pick.check()
	_moved()

## A select/unselect prompt lists its two lists as one (web selectionEntries).
static func _as_selects(prompt: Dictionary) -> Dictionary:
	if int(prompt.get("type", 0)) != DuelActions.M_UNSELECT:
		return prompt
	return {"selects": (prompt.get("select_cards", []) as Array) + (prompt.get("unselect_cards", []) as Array)}

func per_page() -> int:
	return COLS * ROWS

func pages() -> int:
	return maxi(1, ceili(tiles.size() / float(per_page())))

func _tile_rect(slot: int) -> Rect2:
	var col := slot % COLS
	var row := slot / COLS
	var w := COLS * TILE.x + (COLS - 1) * GAP
	return Rect2((SIZE.x - w) / 2.0 + col * (TILE.x + GAP), 150 + row * (TILE.y + 70.0), TILE.x, TILE.y + 52.0)

func _rects() -> Array:
	var out: Array = []
	for slot in range(0, mini(per_page(), tiles.size() - page * per_page())):
		out.append(_tile_rect(slot))
	return out

func _index() -> int:
	return page * per_page() + sel

func _moved() -> void:
	var i := _index()
	if i < pick.entries.size():
		show_detail(pick.entries[i].c, pick.entries[i].known)
	_refresh()

func _refresh() -> void:
	var i := _index()
	var list: Array = [["a", ("Remove" if pick.picked.has(i) else "Select") if kind == DuelActions.M_UNSELECT else ("Unmark" if pick.picked.has(i) else "Choose" if pick.single() else "Mark")]]
	if i < pick.entries.size() and int(pick.entries[i].code) > 0:
		list.append(["x", "Inspect"])
	if pages() > 1:
		list.append([["lt", "rt"], "Page"])
	if _confirmable():
		list.append(["start", "Confirm materials" if kind == DuelActions.M_UNSELECT else ("Confirm selection · none" if pick.picked.is_empty() else "Confirm selection")])
	if pick.can_cancel():
		list.append(["b", "Cancel"])
	set_legend(list)

func _confirmable() -> bool:
	if kind == DuelActions.M_UNSELECT:
		return pick.can_finish()
	# A one-card pick answers on A; Start still sends the empty answer where the engine allows none (min 0, web
	# "Confirm selection" with nothing selected).
	return pick.valid and (not pick.single() or pick.picked.is_empty())

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	var to := FocusNav.nearest(_rects(), sel, d)
	if to < 0:
		return
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	var i := _index()
	match name:
		"a":
			if i >= pick.entries.size():
				return
			if kind == DuelActions.M_UNSELECT:
				_go(pick.unselect_response(i))
				return
			var r := pick.toggle(i)
			if r == "full":
				Sfx.play("back")
				screen.toast("Maximum selected — deselect a card first.")
				return
			Sfx.play("tick")
			Pad.rumble(0.25, 0.1, 0.05)
			if pick.single() and r == "picked" and pick.valid:
				_go(pick.response())
		"lt", "rt":
			var next := clampi(page + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != page:
				page = next
				sel = mini(sel, _rects().size() - 1)
				Sfx.play("tick")
				_moved()
		"start":
			if _confirmable():
				_go(pick.response())
		"x":
			if i < pick.entries.size() and int(pick.entries[i].code) > 0:
				Sfx.play("open")
				screen.push(CardDialog.new(int(pick.entries[i].code)))
		"b":
			if pick.can_cancel():
				Sfx.play("back")
				cancelled = true
				send(pick.cancel_response())

func _go(response: Dictionary) -> void:
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send(response)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	var count := pick.count_text()
	if count != "":
		UIKit.draw_block(card, tf, Rect2(60, 84, SIZE.x - 120, 40), count, 26, UIKit.NAME)
	var focus := Rect2()
	if live() and sel < _rects().size():
		focus = _rects()[sel]
	var marks := {}
	for i in pick.picked:
		marks[i] = true
	DuelPromptParts.draw_tiles(card, tiles, marks, page * per_page(), per_page(), _tile_rect, TILE, _textures, focus, _t)
	if pick.status != "" and not pick.single():
		UIKit.draw_block(card, tf, Rect2(60, SIZE.y - 86, SIZE.x - 120, 36), pick.status, 24, UIKit.TEXT if pick.valid else UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(SIZE.x - 60 - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, SIZE.y - 30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
		desk_pager(text, SIZE.x - 60, SIZE.y - 30, page, pages())

# Desk mode: the page's tiles ("c:<slot>"); hover focuses, a click marks / answers, a right click inspects.
func desk_targets() -> Array:
	var out: Array = []
	var rects := _rects()
	for slot in rects.size():
		var i := page * per_page() + slot
		out.append({"id": "c:%d" % slot, "rect": to_stage(rects[slot]), "inspect": i < pick.entries.size() and int(pick.entries[i].code) > 0})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= _rects().size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_moved()
