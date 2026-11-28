class_name SettingsWindow
extends Modal
## Settings (web renderSettings, and the duel's Settings dialog): the tab rail (LB / RB), the tab's rows — a name and
## its one-line description on the left, the switch or slider on the right — and "page n / m" when a tab has more rows
## than fit (LT / RT). Up/down moves between rows, left/right changes the focused row (a switch flips, a slider steps),
## A flips a switch. Every change applies at once; the settings are saved through the campaign's "settings" command
## (the web's) a moment after the last change and when the window closes. Opened from the title, the duel's Options and
## Select in the deck editor and the run's end. Rows and tabs: SettingsRows.
## Desk mode: a click on a tab opens it, on a row focuses and switches it (on a Pixel look cell picks that cell), a
## slider follows a drag or a click on it and steps with the wheel; the wheel elsewhere pages; tab.prev / tab.next keys.

const ROW_H := 104.0
const ROW_GAP := 14.0
const PER_PAGE := 6
const PANE := Rect2(60, 200, 1380, 6 * 104.0 + 5 * 14.0)

var tab := 0
var sel := 0
## web settingsTab: the window opens on the tab used last in this session.
static var last_tab := 0
var page := 0
var _knobs := {}
var _save_in := -1.0
var _tab_x := Spring.new(0.0, 260.0, 22.0)

func _init() -> void:
	super(Vector2(1500, 940), "Settings")
	tab = last_tab
	_tab_x.value = float(tab)
	_legend()

func _rows() -> Array:
	return SettingsRows.rows(tab)

## Rows per page: six, five under a tab's intro line.
func _per_page() -> int:
	return PER_PAGE - (1 if SettingsRows.TABS[tab][1] != "" else 0)

func pages() -> int:
	return maxi(1, ceili(_rows().size() / float(_per_page())))

func _page_rows() -> Array:
	return _rows().slice(page * _per_page(), page * _per_page() + _per_page())

func _row() -> Dictionary:
	var list := _page_rows()
	return list[sel] if sel >= 0 and sel < list.size() else {}

func _legend() -> void:
	var list: Array = []
	var row := _row()
	if row.get("kind", "") == "slider":
		list.append(["dpad", "Adjust"])
	else:
		list.append(["a", "Switch"])
	list.append([["lb", "rb"], "Tabs", ["hk:tab.prev", "hk:tab.next"]])
	if pages() > 1:
		var paging: Array = []
		if page > 0:
			paging.append("lt")
		if page < pages() - 1:
			paging.append("rt")
		list.append([paging, "Page", "mouse:wheel"])
	list.append(["b", "Back"])
	set_legend(list)

func _process(dt: float) -> void:
	super(dt)
	_tab_x.target = float(tab)
	_tab_x.step(dt)
	for key in _knobs:
		_knobs[key].step(dt)
	if _save_in > 0.0:
		_save_in -= dt
		if _save_in <= 0.0:
			_store()

## Saved a moment after the last change: a held slider sends one command.
func _store() -> void:
	_save_in = -1.0
	GameSettings.save_then({}, _saved)

func _saved(ok: bool) -> void:
	status = "" if ok else "The settings could not be saved."

## A change not saved yet is saved as the window closes (by the static helper: the window is freed meanwhile).
func close() -> void:
	if _save_in > 0.0:
		_save_in = -1.0
		GameSettings.save({}, true)
	super()

func _tab_rect(i: int) -> Rect2:
	var w := 250.0
	var gap := 16.0
	var n := SettingsRows.TABS.size()
	var total := n * w + (n - 1) * gap
	return Rect2((card.size.x - total) / 2.0 + i * (w + gap), 100, w, 66)

func _row_rect(i: int) -> Rect2:
	return Rect2(PANE.position.x, PANE.position.y + i * (ROW_H + ROW_GAP), PANE.size.x, ROW_H)

## Rows start one slot down under a tab's intro line.
func _top() -> int:
	return 1 if SettingsRows.TABS[tab][1] != "" else 0

## A row's switch / slider / choice area (right side of the row).
static func _control_rect(r: Rect2) -> Rect2:
	return Rect2(r.end.x - 440.0 - 32, r.position.y, 440.0, r.size.y)

static func _track_rect(control: Rect2) -> Rect2:
	return PixelDraw.snap_rect(Rect2(control.position.x, control.get_center().y - 9, control.size.x - 120.0 - 24, 18))

## The pager's prompts (previous, next) on the title line, for the label of width `w`.
func _pager_rects(w: float) -> Array:
	var x := card.size.x - 60 - w
	return [Rect2(x - 52, 30, 40, 34), Rect2(x + w + 12, 30, 40, 34)]

func _pager_w() -> float:
	return UIKit.font("display").get_string_size("page %d / %d" % [page + 1, pages()], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x

func draw_card(t: float) -> void:
	var display := UIKit.font("display")
	var text := UIKit.font("text")
	# The tab rail: the open tab is lit (teal, never gold: gold is the focus frame), LB / RB at its ends.
	var first := _tab_rect(0)
	var last := _tab_rect(SettingsRows.TABS.size() - 1)
	UIKit.draw_binding(card, "lb", "hk:tab.prev", Rect2(first.position.x - 76, first.get_center().y - 28, 56, 56))
	UIKit.draw_binding(card, "rb", "hk:tab.next", Rect2(last.end.x + 20, last.get_center().y - 28, 56, 56))
	var lit := first
	lit.position.x = lerpf(first.position.x, last.position.x, _tab_x.value / maxf(1.0, SettingsRows.TABS.size() - 1.0))
	for i in SettingsRows.TABS.size():
		var r := _tab_rect(i)
		card.draw_style_box(UIKit.box(UIKit.PANEL, 14, Color(1, 1, 1, 0.08)), r)
	card.draw_style_box(UIKit.box(UIKit.TAB_ON, 14, UIKit.TAB_ON_EDGE), lit)
	for i in SettingsRows.TABS.size():
		var r := _tab_rect(i)
		var label: String = SettingsRows.TABS[i][0]
		var fs := UIKit.fit_line(display, label, r.size.x - 24, 38, 18)
		var w := display.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(display, Vector2(r.get_center().x - w / 2.0, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT if i == tab else UIKit.MUTED)
	# The pane's intro line (web Effects: "Turn off anything you would rather not see…").
	var intro: String = SettingsRows.TABS[tab][1]
	var list := _page_rows()
	var top := 0
	if intro != "":
		UIKit.draw_block(card, text, Rect2(PANE.position.x, PANE.position.y, PANE.size.x, 60), intro, 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
		top = 1
	for i in list.size():
		_draw_row(list[i], _row_rect(i + top), i == sel and not covered and not busy and not is_closing(), t)
	if pages() > 1:
		var label := "page %d / %d" % [page + 1, pages()]
		var w := display.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		# Top right, on the title line: the rows fill the pane down to its foot.
		var x := card.size.x - 60 - w
		card.draw_string(display, Vector2(x, 58), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.MUTED)
		var pager := _pager_rects(w)
		# Desk mode: clickable pixel arrows (the wheel pages too, as the legend says).
		for k in 2:
			if (page > 0) if k == 0 else (page < pages() - 1):
				if Pad.desk():
					PixelGlyphs.icon(card, ["play_left", "play_right"][k], pager[k].get_center(), UIKit.TEXT)
				else:
					UIKit.draw_prompt(card, ["lt", "rt"][k], pager[k])

func _draw_row(row: Dictionary, r: Rect2, focused: bool, t: float) -> void:
	card.draw_style_box(UIKit.box(UIKit.PANEL_HI if focused else UIKit.PANEL, 16, Color(1, 1, 1, 0.08)), r)
	var name_font := UIKit.font("display")
	var text := UIKit.font("text")
	var control_w := 440.0
	var text_w := r.size.x - control_w - 72
	var title: String = row.title
	var desc: String = row.get("desc", "")
	if desc == "":
		var fs := UIKit.fit_line(name_font, title, text_w, 40, 18)
		card.draw_string(name_font, Vector2(r.position.x + 32, r.get_center().y + fs * 0.36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
	else:
		var fs := UIKit.fit_line(name_font, title, text_w, 38, 18)
		card.draw_string(name_font, Vector2(r.position.x + 32, r.position.y + 42), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
		# One line under the title with a gap, clear of the row's bottom edge (every description fits 22 px in one line).
		UIKit.draw_block(card, text, Rect2(r.position.x + 32, r.position.y + 58, text_w, 32), desc, 22, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	var control := _control_rect(r)
	var value = SettingsRows.read(row)
	if row.kind == "slider":
		_draw_slider(row, int(value), control)
	elif row.kind == "pixel":
		_draw_choice(str(value), control)
	else:
		_draw_switch(row.key, bool(value), Rect2(control.end.x - 112, control.get_center().y - 28, 112, 56))
	if focused:
		UIKit.draw_focus(card, r, 16, t)

## A switch (web input.switch): a pill whose knob springs across; teal when on.
func _draw_switch(key: String, on: bool, r: Rect2) -> void:
	if not _knobs.has(key):
		_knobs[key] = Spring.new(1.0 if on else 0.0, 320.0, 22.0)
	var k: Spring = _knobs[key]
	k.target = 1.0 if on else 0.0
	var pill := UIKit.panel(Color("1d9a7f") if on else UIKit.DISABLED, int(r.size.y / 2.0), UIKit.IN_DECK if on else Color(1, 1, 1, 0.18))
	pill.shadow_size = 0
	card.draw_style_box(pill, r)
	var d := r.size.y - 12
	var x := lerpf(r.position.x + 6, r.end.x - 6 - d, clampf(k.value, 0.0, 1.0))
	PixelDraw.disc(card, Vector2(x + d / 2.0, r.get_center().y), d / 2.0, Color.WHITE if on else Color("b9c6cc"))
	var f := UIKit.font("display")
	var label := "ON" if on else "OFF"
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	card.draw_string(f, Vector2(r.position.x - 24 - w, r.get_center().y + 11), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT if on else UIKit.MUTED)

## The Pixel look's three settings side by side, the chosen one lit teal (as the switch when on).
func _draw_choice(value: String, r: Rect2) -> void:
	var f := UIKit.font("display")
	var n := PixelArt.MODES.size()
	var w := (r.size.x - 12.0 * (n - 1)) / n
	for i in n:
		var m: String = PixelArt.MODES[i]
		var on := m == value
		var cell := Rect2(r.position.x + i * (w + 12.0), r.get_center().y - 28, w, 56)
		var pill := UIKit.panel(Color("1d9a7f") if on else UIKit.DISABLED, 28, UIKit.IN_DECK if on else Color(1, 1, 1, 0.18))
		pill.shadow_size = 0
		card.draw_style_box(pill, cell)
		var label: String = PixelArt.LABELS[m]
		var fs := UIKit.fit_line(f, label, w - 20, 30, 18)
		var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(f, Vector2(cell.get_center().x - lw / 2.0, cell.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT if on else UIKit.MUTED)

## A slider (web input[type=range] + output): the track, its filled part, the knob and the value with its unit.
func _draw_slider(row: Dictionary, v: int, r: Rect2) -> void:
	var f := UIKit.font("display")
	var label := "%d%s" % [v, row.unit]
	var lw := 120.0
	var track := _track_rect(r)
	var k := clampf(float(v - row.min) / float(maxi(1, row.max - row.min)), 0.0, 1.0)
	# A pixel bar (trough, flat fill with a highlight row) and a square block knob with a keyline and a hard shadow.
	PixelDraw.bar(card, track, k, Color("1d9a7f"))
	var knob := Rect2(track.position.x + track.size.x * k - 15, track.get_center().y - 18, 30, 36)
	PixelDraw.panel(card, knob, Color.WHITE, UIKit.KEYLINE, 1, UIKit.PX, UIKit.SHADOW)
	card.draw_rect(PixelDraw.snap_rect(Rect2(knob.get_center().x - 1.5, knob.position.y + 9, 3, 18)), Color("9fb4bf"))
	var fs := UIKit.fit_line(f, label, lw, 34, 18)
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	card.draw_string(f, Vector2(r.end.x - w, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

func _change(dir: int, wrap: bool = false) -> void:
	var row := _row()
	if row.is_empty() or not SettingsRows.change(row, dir, wrap):
		return
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_save_in = 0.4

func pad_dir(d: Vector2i) -> void:
	if busy or is_closing():
		return
	if d.y != 0:
		var next := clampi(sel + d.y, 0, _page_rows().size() - 1)
		if next != sel:
			sel = next
			Sfx.play("tick")
			Pad.rumble(0.15, 0.0, 0.04)
			_legend()
	elif d.x != 0:
		var row := _row()
		if row.get("kind", "") in ["slider", "pixel"]:
			_change(d.x)
		elif not row.is_empty() and bool(SettingsRows.read(row)) != (d.x > 0):
			_change(d.x)

func pad_button(name: String) -> void:
	if busy or is_closing():
		return
	match name:
		"a":
			if _row().get("kind", "") != "slider":
				_change(1, true)
		"lb", "rb":
			_open_tab((tab + (1 if name == "rb" else -1) + SettingsRows.TABS.size()) % SettingsRows.TABS.size())
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				sel = 0
				Sfx.play("tick")
				_legend()
		_:
			super(name)

func _open_tab(i: int) -> void:
	tab = i
	last_tab = tab
	sel = 0
	page = 0
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_legend()

## Desk mode (Pointer contract): tabs "tab:<i>", rows "row:<i>" (index on the page), the pager "page:-1" / "page:1".
func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var list: Array = []
	for i in SettingsRows.TABS.size():
		list.append({"id": "tab:%d" % i, "rect": to_stage(_tab_rect(i))})
	for i in _page_rows().size():
		list.append({"id": "row:%d" % i, "rect": to_stage(_row_rect(i + _top()))})
	if pages() > 1:
		var pager := _pager_rects(_pager_w())
		if page > 0:
			list.append({"id": "page:-1", "rect": to_stage(pager[0])})
		if page < pages() - 1:
			list.append({"id": "page:1", "rect": to_stage(pager[1])})
	return list

## A row takes the focus as up / down would; tabs and the pager are no focus targets.
func pointer_focus(id: Variant) -> void:
	if busy or is_closing() or not str(id).begins_with("row:"):
		return
	var i := int(str(id).substr(4))
	if i != sel and i < _page_rows().size():
		sel = i
		Sfx.play("tick")
		_legend()

func pointer_pages() -> bool:
	return pages() > 1

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if busy or is_closing():
		return true
	var key := str(id)
	if key.begins_with("tab:"):
		if button == MOUSE_BUTTON_LEFT:
			if int(key.substr(4)) != tab:
				_open_tab(int(key.substr(4)))
			return true
		return false
	if key.begins_with("page:"):
		if button == MOUSE_BUTTON_LEFT:
			pad_button("rt" if key == "page:1" else "lt")
			return true
		return false
	pointer_focus(id)
	var row := _row()
	if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if row.get("kind", "") != "slider":
			return false
		_change(1 if button == MOUSE_BUTTON_WHEEL_UP else -1)
		return true
	if button == MOUSE_BUTTON_LEFT and row.get("kind", "") == "pixel":
		# The Pixel look: the clicked cell (between cells: no change).
		var control := _control_rect(_row_rect(sel + _top()))
		var at := pointer_on_card()
		var n := PixelArt.MODES.size()
		var w := (control.size.x - 12.0 * (n - 1)) / n
		for i in n:
			var cell := Rect2(control.position.x + i * (w + 12.0), control.position.y, w, control.size.y)
			if cell.has_point(at) and PixelArt.MODES[i] != PixelArt.mode():
				_change(i - PixelArt.MODES.find(PixelArt.mode()))
		return true
	return false

## A slider follows a press on its control and the drag after it (the value under the pointer, on the row's step).
func pointer_drag(id: Variant, phase: String, _pos: Vector2) -> bool:
	if busy or is_closing() or not str(id).begins_with("row:"):
		return false
	if phase == "start":
		var i := int(str(id).substr(4))
		var list := _page_rows()
		if i >= list.size() or list[i].kind != "slider" or not _control_rect(_row_rect(i + _top())).has_point(pointer_on_card()):
			return false
		pointer_focus(id)
	elif phase == "end":
		return true
	var row := _row()
	if row.get("kind", "") != "slider":
		return true
	var track := _track_rect(_control_rect(_row_rect(sel + _top())))
	var k := clampf((pointer_on_card().x - track.position.x) / track.size.x, 0.0, 1.0)
	var step: int = row.step
	var v := clampi(row.min + roundi(k * (row.max - row.min) / float(step)) * step, row.min, row.max)
	if v != int(SettingsRows.read(row)):
		GameSettings.put(row.key, v)
		Sfx.play("tick")
		_save_in = 0.4
	return true

func hotkey(action: String) -> bool:
	if action in ["tab.prev", "tab.next"] and not busy and not is_closing():
		pad_button("lb" if action == "tab.prev" else "rb")
		return true
	return false
