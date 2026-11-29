class_name DuelAnnounce
extends DuelPromptUI
## Declaring a Type, an Attribute or a number (web advancedMarkup's icon grid, "Choose 1 Type.", "Confirm announcement";
## ANNOUNCE_NUMBER's numbers as the engine lists them). The values are no cards on the board, so they sit as a grid on a
## panel over the mat: Types and Attributes with the web's icons (type-attribute-icons.js iconChoices, read by the
## host: only values some card has, within what the engine allows), numbers as plain tiles. A marks a value (one
## declaration: A replaces the mark), Start confirms once as many are marked as the engine asks; a number answers at
## once with A. LT/RT page when the values do not fit.

const TILE := Vector2(168, 150)
const COLS := 7
const ROWS := 3
const GAP := 20.0

## [{label, icon (path or ""), value (race / attribute bit, or the engine's response for a number)}]
var values: Array = []
var picked := {}
var sel := 0
var page := 0
var need := 1
var _textures := {}
var _top := 200.0

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	var t := int(prompt.get("type", 0))
	need = maxi(1, int(prompt.get("count", 1)))
	if t == DuelActions.M_ANN_NUMBER:
		for c in prompt_info.get("choices", []) if prompt_info.get("choices") is Array else []:
			if c is Dictionary and c.get("response") is Dictionary:
				values.append({"label": str(c.get("label", "")), "icon": "", "value": c.response})
	else:
		for x in prompt_info.get("icons", []) if prompt_info.get("icons") is Array else []:
			values.append({"label": str(x.get("name", "")), "icon": str(x.get("icon", "")), "value": int(x.get("bit", 0))})
	var cols := mini(COLS, maxi(values.size(), 4))
	var rows := mini(ROWS, ceili(values.size() / float(cols)))
	var w := cols * (TILE.x + GAP) - GAP + 120.0
	# A number prompt the web shows without a line of text starts its grid right under the heading.
	_top = 104.0 if t == DuelActions.M_ANN_NUMBER and str(prompt_info.get("notice", "")) == "" else 200.0
	super(owner, prompt, prompt_info, Vector2(maxf(w, 700.0), _top + 30 + rows * (TILE.y + GAP) + 40), "Resolve effect")
	card.position = Vector2(clampf(DuelBoard.CENTER.x - card.size.x / 2.0, 410.0, 1910.0 - card.size.x), clampf(DuelBoard.CENTER.y - card.size.y / 2.0, 70.0, 990.0 - card.size.y))
	show_effect()
	_refresh()

func _number() -> bool:
	return kind == DuelActions.M_ANN_NUMBER

func _cols() -> int:
	return mini(COLS, maxi(values.size(), 4))

func per_page() -> int:
	return _cols() * ROWS

func pages() -> int:
	return maxi(1, ceili(values.size() / float(per_page())))

func _rect(slot: int) -> Rect2:
	var cols := _cols()
	var w := cols * (TILE.x + GAP) - GAP
	return Rect2((card.size.x - w) / 2.0 + (slot % cols) * (TILE.x + GAP), _top + (slot / cols) * (TILE.y + GAP), TILE.x, TILE.y)

func _rects() -> Array:
	var out: Array = []
	for slot in range(0, mini(per_page(), values.size() - page * per_page())):
		out.append(_rect(slot))
	return out

func _line() -> String:
	if _number():
		return str(info.get("notice", ""))
	return "Choose %d %s%s." % [need, "Type" if kind == DuelActions.M_RACE else "Attribute", "s" if need > 1 else ""]

func _refresh() -> void:
	var i := page * per_page() + sel
	var list: Array = [["a", "Choose" if _number() else ("Unmark" if picked.has(i) else "Mark")]]
	if pages() > 1:
		list.append([["lt", "rt"], "Page"])
	if not _number() and picked.size() == need:
		list.append(["start", "Confirm announcement"])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	var to := FocusNav.nearest(_rects(), sel, d)
	if to < 0:
		return
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_refresh()

func pad_button(name: String) -> void:
	if not live():
		return
	var i := page * per_page() + sel
	match name:
		"a":
			if i >= values.size():
				return
			if _number():
				Sfx.play("press")
				Pad.rumble(0.35, 0.25, 0.1)
				send(values[i].value)
				return
			# web announce-pick: one declaration replaces its mark; more add up to the count.
			if picked.has(i):
				picked.erase(i)
			else:
				if need == 1:
					picked.clear()
				if picked.size() >= need:
					Sfx.play("back")
					return
				picked[i] = true
			Sfx.play("tick")
			Pad.rumble(0.25, 0.1, 0.05)
			_refresh()
		"lt", "rt":
			var next := clampi(page + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != page:
				page = next
				sel = mini(sel, _rects().size() - 1)
				Sfx.play("tick")
				_refresh()
		"start":
			if _number() or picked.size() != need:
				return
			Sfx.play("press")
			Pad.rumble(0.35, 0.25, 0.1)
			send(_response())

## web announce: Types as BigInt values ("123n", the host turns them back), Attributes as plain numbers.
func _response() -> Dictionary:
	var keys: Array = picked.keys()
	keys.sort()
	var bits: Array = keys.map(func(i): return 1 << int(values[i].value))
	if kind == DuelActions.M_RACE:
		return {"type": DuelActions.R_RACE, "races": bits.map(func(b): return "%dn" % b)}
	return {"type": DuelActions.R_ATTRIB, "attributes": bits}

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	if str(info.get("notice", "")) != "" and not _number():
		UIKit.draw_block(card, tf, Rect2(40, 84, card.size.x - 80, 40), str(info.notice), 24, UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if _line() != "":
		UIKit.draw_block(card, tf, Rect2(40, 128, card.size.x - 80, 50), _line(), 26, UIKit.TEXT if not _number() else UIKit.NAME, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var rects := _rects()
	for slot in rects.size():
		var i := page * per_page() + slot
		var r: Rect2 = rects[slot]
		var e: Dictionary = values[i]
		var frame := UIKit.panel(UIKit.PANEL_HI if picked.has(i) else UIKit.PANEL, 12, Color(1, 1, 1, 0.14))
		if picked.has(i):
			frame.set_border_width_all(4)
			frame.border_color = DuelPromptUI.PICKED
		card.draw_style_box(frame, r)
		if str(e.icon) != "":
			if not _textures.has(e.icon):
				_textures[e.icon] = Backend.texture(str(e.icon))
			var tex: Texture2D = _textures[e.icon]
			if tex:
				PixelArt.rect(card, tex, UIKit.contain(tex, Rect2(r.position + Vector2(r.size.x / 2.0 - 42, 12), Vector2(84, 84))))
			UIKit.draw_block(card, tf, Rect2(r.position.x + 6, r.end.y - 48, r.size.x - 12, 42), str(e.label), 22, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		else:
			UIKit.draw_block(card, UIKit.font("display"), r.grow(-12), str(e.label), 40, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		if picked.has(i):
			DuelPromptUI.draw_badge(card, r)
		if slot == sel and live():
			UIKit.draw_focus(card, r, 12.0, _t)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(card.size.x - 40 - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, card.size.y - 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
		desk_pager(text, card.size.x - 40, card.size.y - 16, page, pages())

# Desk mode: the page's values ("v:<slot>"); hover focuses, a click marks (a number: declares), 1-5 choose a number.
func desk_targets() -> Array:
	var out: Array = []
	var rects := _rects()
	for slot in rects.size():
		out.append({"id": "v:%d" % slot, "rect": to_stage(rects[slot])})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= _rects().size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_refresh()

func choose_nth(n: int) -> bool:
	if not _number() or n < 1 or n > _rects().size():
		return false
	sel = n - 1
	pad_button("a")
	return true
