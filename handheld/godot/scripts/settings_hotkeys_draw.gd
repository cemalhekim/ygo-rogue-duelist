class_name SettingsHotkeysDraw
## Settings > Hotkeys drawn on the window's card (moved out of SettingsHotkeys to keep it under 400 lines): the intro
## line, Reset All Hotkeys, the page's group headings, action rows (label, hint / clash / fixed-key note, two key slots,
## the reset) and the read-only fixed-key rows, and the focus frame on the focused cell.

static func draw(h: SettingsHotkeys, card: Control, t: float, live: bool) -> void:
	var text := UIKit.font("text")
	var display := UIKit.font("display")
	UIKit.draw_block(card, text, Rect2(SettingsHotkeys.X0, 196, 1050, 76), Wording.fill(SettingsHotkeys.INTRO), 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	var changed := SettingsHotkeys.changed()
	var all := SettingsHotkeys.ALL_RECT
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if changed else UIKit.DISABLED, 12, Color(1, 1, 1, 0.14) if changed else UIKit.DISABLED_EDGE), all)
	_centred(card, display, "Reset All Hotkeys", all, 30, UIKit.TEXT if changed else UIKit.MUTED)
	var map := Hotkeys.current()
	var clashes := SettingsHotkeys.clashes()
	for e in h.page_lines():
		var r := h.line_rect(e)
		match e.line.kind:
			"head":
				card.draw_string(display, Vector2(r.position.x + 4, r.position.y + 29), e.line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UIKit.NAME)
			"fixed":
				_draw_fixed(card, e.line, r)
			_:
				_draw_action(h, card, e.line.id, r, map, clashes)
	if live and not h.cur_id.is_empty():
		UIKit.draw_focus(card, h.cell_rect(h.cur_id, h.cur_col), 10, t)

static func _draw_action(h: SettingsHotkeys, card: Control, id: String, r: Rect2, map: Dictionary, clashes: Array) -> void:
	var a := Hotkeys.action(id)
	var others: Array = []
	for c in clashes:
		if c.a == id or c.b == id:
			others.append(Hotkeys.action(c.b if c.a == id else c.a).label)
	var note := ("Same key as: " + ", ".join(others)) if not others.is_empty() else str(Hotkeys.HINTS.get(id, ""))
	var fixed: Dictionary = SettingsHotkeys.FIXED_DEFAULTS
	if note == "" and fixed.has(id) and not fixed[id][0] in map[id]:
		note = fixed[id][1]
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if id == h.cur_id else UIKit.PANEL, 12, UIKit.BAD if not others.is_empty() else Color(1, 1, 1, 0.08)), r)
	var c := SettingsHotkeys.cells(r)
	var display := UIKit.font("display")
	var text_w: float = c[0].position.x - r.position.x - 28
	if note == "":
		var fs := UIKit.fit_line(display, a.label, text_w, 28, 18)
		card.draw_string(display, Vector2(r.position.x + 24, r.get_center().y + fs * 0.36), a.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
	else:
		var fs := UIKit.fit_line(display, a.label, text_w, 26, 18)
		card.draw_string(display, Vector2(r.position.x + 24, r.position.y + 26), a.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		var tf := UIKit.font("text")
		var ns := UIKit.fit_line(tf, note, text_w, 20, 18)
		card.draw_string(tf, Vector2(r.position.x + 24, r.position.y + 51), note, HORIZONTAL_ALIGNMENT_LEFT, text_w, ns, UIKit.BAD if not others.is_empty() else UIKit.MUTED)
	var keys: Array = map[id]
	for i in 2:
		var waiting: bool = h.listen.get("id", "") == id and h.listen.get("slot", -1) == i
		var on := SettingsHotkeys.enabled(id, i)
		var fill := UIKit.CURRENT if waiting else (UIKit.PANEL_LO if on else UIKit.DISABLED)
		card.draw_style_box(UIKit.box(fill, 10, UIKit.CURRENT_EDGE if waiting else (UIKit.EDGE if on else UIKit.DISABLED_EDGE)), c[i])
		if waiting:
			_centred(card, UIKit.font("text"), "Press a key…", c[i], 24, UIKit.TEXT)
		elif str(keys[i]) != "":
			var token := "key:" + str(keys[i])
			var kw := DeskGlyphs.width(token, 40)
			DeskGlyphs.draw(card, token, Rect2(c[i].get_center().x - kw / 2.0, c[i].get_center().y - 20, kw, 40))
		else:
			_centred(card, UIKit.font("text"), "—", c[i], 26, UIKit.MUTED)
	var plain := SettingsHotkeys.is_default(id)
	card.draw_style_box(UIKit.box(UIKit.PANEL_LO if not plain else UIKit.DISABLED, 10, UIKit.EDGE if not plain else UIKit.DISABLED_EDGE), c[2])
	PixelGlyphs.icon(card, "reset", c[2].get_center(), UIKit.TEXT if not plain else Color(UIKit.MUTED, 0.45))

static func _draw_fixed(card: Control, line: Dictionary, r: Rect2) -> void:
	card.draw_style_box(UIKit.box(UIKit.PANEL_LO, 12, Color(1, 1, 1, 0.06)), r)
	var display := UIKit.font("display")
	var c := SettingsHotkeys.cells(r)
	var fs := UIKit.fit_line(display, line.label, c[0].position.x - r.position.x - 48, 28, 18)
	card.draw_string(display, Vector2(r.position.x + 24, r.get_center().y + fs * 0.36), line.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
	# The caps right-aligned where an action's key slots sit (not buttons: nothing to click).
	var x: float = c[2].end.x
	var keys: Array = line.keys
	for i in range(keys.size() - 1, -1, -1):
		var token := "key:" + str(keys[i])
		var kw := DeskGlyphs.width(token, 40)
		x -= kw
		DeskGlyphs.draw(card, token, Rect2(x, r.get_center().y - 20, kw, 40))
		x -= 12

static func _centred(card: Control, f: Font, s: String, r: Rect2, size: int, color: Color) -> void:
	var fs := UIKit.fit_line(f, s, r.size.x - 16, size, 18)
	var sw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	card.draw_string(f, Vector2(r.get_center().x - sw / 2.0, r.get_center().y + fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
