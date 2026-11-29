class_name SearchPickerDesk
## SearchPicker's desk mode (Card Picker, Name Changer; web choice-relics-ui.js cardPickMarkup / namePickMarkup: a
## search input typed on the keyboard): the field without the on-screen keyboard, typing through Pad's text_input, the
## results, chips, confirm button and page arrows as pointer targets, and the desk legend. Pad mode never reaches here.

## The field's box (on `card`): where the controller keyboard's field sits.
static func field_rect(p: SearchPicker) -> Rect2:
	return Rect2(p.keyboard.origin, Vector2(p.keyboard.width(), 70))

## The search field typed into from the keyboard (a blinking caret), and how to use it.
static func draw_field(p: SearchPicker, t: float) -> void:
	var c := p.card
	var tf := UIKit.font("text")
	var field := field_rect(p)
	c.draw_style_box(UIKit.box(Color("071a22"), 10, Color(UIKit.NAME, 0.6)), field)
	var text := p.keyboard.text
	var caret := "▏" if fmod(t, 1.0) < 0.6 else ""
	if text == "":
		c.draw_string(tf, field.position + Vector2(20, 46), p.placeholder, HORIZONTAL_ALIGNMENT_LEFT, field.size.x - 40, 33, UIKit.MUTED)
		c.draw_string(tf, field.position + Vector2(12, 46), caret, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UIKit.TEXT)
	else:
		var fs := UIKit.fit_line(tf, text + "▏", field.size.x - 40, 32, 18)
		c.draw_string(tf, field.position + Vector2(20, 46), text + caret, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
	var hint := "Type to search · Backspace deletes · Click a result to mark it, then click the button below."
	UIKit.draw_block(c, tf, Rect2(field.position.x, field.end.y + 20, field.size.x, 90), hint, 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

## A key typed into the field: printable characters (lower case, as the controller keyboard types) and Backspace. Enter
## and Escape are not typed (they stay A and B).
static func text_input(p: SearchPicker, e: InputEventKey) -> bool:
	if p.busy or p.is_closing() or not Pad.desk():
		return false
	var did := ""
	if e.keycode == KEY_BACKSPACE:
		did = p.keyboard.backspace()
	elif e.unicode >= 32 and e.unicode != 127:
		did = p.keyboard._put(String.chr(e.unicode).to_lower())
	else:
		return false
	if did == "edit":
		p._refilter()
		if not p.results.is_empty():
			p.in_results = true
	return true

## Results ("r:<i>", inspect for a card result), chips ("chip:<i>"), the confirm button and the page arrows.
static func targets(p: SearchPicker) -> Array:
	if p.busy or p.is_closing():
		return []
	var out: Array = []
	var first := p.page * p.per_page()
	for i in range(first, mini(p.results.size(), first + p.per_page())):
		out.append({"id": "r:%d" % i, "rect": p.to_stage(p.cell_rect(i - first)), "inspect": p.has_method("inspect_id")})
	for i in p.chips().size():
		out.append({"id": "chip:%d" % i, "rect": p.to_stage(p.chip_rect(i))})
	if p.picked != null:
		out.append({"id": "confirm", "rect": p.to_stage(p.confirm_rect())})
	return out + p.pager_targets()

static func focus(p: SearchPicker, id: Variant) -> void:
	if not str(id).begins_with("r:"):
		return
	var i := int(str(id).substr(2))
	if p.in_results and i == p.sel:
		return
	p.in_results = true
	p.sel = i
	Sfx.play("tick")
	p._update_legend()

static func click(p: SearchPicker, id: Variant, button: MouseButton) -> bool:
	if button != MOUSE_BUTTON_LEFT:
		return false
	var s := str(id)
	if s == "confirm":
		p.pad_button("start")
		return true
	if s.begins_with("chip:"):
		var i := int(s.substr(5))
		if i != p.chip():
			p.set_chip(i)
			Sfx.play("tick")
			p._refilter()
		return true
	if s.begins_with("r:"):
		# A click marks the result (never confirms: the button below does).
		focus(p, id)
		if p.sel < p.results.size() and p.picked != p.results[p.sel]:
			p.pad_button("a")
		return true
	return false

## The desk legend: Enter marks the focused result (or confirms the one marked), right click inspects, the wheel
## pages; the chips and the confirm button are clicked where they are.
static func legend(p: SearchPicker) -> Array:
	var list: Array = []
	if p.in_results and p.sel < p.results.size():
		var on_picked: bool = p.picked != null and p.picked == p.results[p.sel]
		list.append(["a", p.confirm_label() if on_picked else "Choose", "key:Enter"])
		if p.has_method("inspect_id"):
			list.append(["x", "Inspect", "mouse:right"])
	if p.pages() > 1:
		list.append([["lt", "rt"], "Page", "mouse:wheel"])
	return list
