class_name RunCardPages
## The three pages of RunCard (web run-card.js header, portrait, identity, finalDeck / defeat, relicGrid, duelRecord),
## drawn into `box` on the card control `ci` with alpha `k` (the page flip).

const BOSS := Color("e05a7a")

static func _line(ci: CanvasItem, f: Font, text: String, x: float, y: float, width: float, start: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var fs := UIKit.fit_line(f, text, width, start, 18)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := x if align == HORIZONTAL_ALIGNMENT_LEFT else (x + (width - w) / 2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else x + width - w)
	ci.draw_string(f, Vector2(at, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

static func _panel(ci: CanvasItem, r: Rect2, k: float) -> void:
	var sb := UIKit.panel(Color(Color("10252f"), k), 12, Color(1, 1, 1, 0.1 * k))
	sb.shadow_size = 0
	ci.draw_style_box(sb, r)

## Page 1: header (eyebrow, title, subtitle), portrait, name, VICTORIES and the stats.
static func identity(ci: CanvasItem, d: Dictionary, box: Rect2, accent: Color, k: float) -> void:
	var display := UIKit.font("display")
	var y := box.position.y
	if d.eyebrow != "":
		_line(ci, UIKit.spaced("display", 2), d.eyebrow, box.position.x, y + 28, box.size.x, 26, Color(accent, k), HORIZONTAL_ALIGNMENT_CENTER)
		y += 36
	UIKit.draw_block(ci, display, Rect2(box.position.x, y + 4, box.size.x, 112), d.title, 54, Color(UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER, false, 24)
	y += 120
	if d.subtitle != "":
		_line(ci, UIKit.font("text"), d.subtitle, box.position.x, y + 22, box.size.x, 26, Color(UIKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER)
		y += 34
	y += 12
	var portrait := Rect2(box.position.x, y, 230, 270)
	_panel(ci, portrait, k)
	var tex := Backend.texture("assets/" + str(d.sprite)) if d.sprite != "" else null
	var who := DuelistArt.by_sprite(str(d.sprite)) if d.sprite != "" else {}
	if not DuelistArt.draw(ci, who, portrait.grow(-10), "head", Color(1, 1, 1, k)) and tex:
		PixelArt.rect(ci, tex, UIKit.contain(tex, portrait.grow(-10), 1.0), Color(1, 1, 1, k))
	var x := portrait.end.x + 24
	var w := box.end.x - x
	UIKit.draw_block(ci, display, Rect2(x, y + 10, w, 110), d.name, 50, Color(UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, false, 24)
	_line(ci, UIKit.spaced("display", 2), "VICTORIES", x, y + 196, w, 28, Color(UIKit.MUTED, k))
	_line(ci, display, "%d / %d" % [d.victories, d.run_length], x, y + 254, w, 56, Color(accent, k))
	y = portrait.end.y + 24
	var gap := 12.0
	var cw := (box.size.x - 2 * gap) / 3.0
	var ch := minf(112.0, (box.end.y - 50 - y - 2 * gap) / 3.0)
	for i in d.stats.size():
		var cell := Rect2(box.position.x + (i % 3) * (cw + gap), y + (i / 3) * (ch + gap), cw, ch)
		_panel(ci, cell, k)
		_line(ci, display, d.stats[i][1], cell.position.x + 8, cell.position.y + ch * 0.55, cell.size.x - 16, 42, Color(UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
		_line(ci, UIKit.font("text"), d.stats[i][0], cell.position.x + 8, cell.end.y - 14, cell.size.x - 16, 20, Color(UIKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER)

## Page 2: the final deck (a win) or the cause of defeat (a loss), then the relics.
static func deck_and_relics(ci: CanvasItem, d: Dictionary, box: Rect2, accent: Color, k: float) -> void:
	var top := Rect2(box.position.x, box.position.y, box.size.x, 430)
	_panel(ci, top, k)
	if d.won:
		_deck(ci, d.deck, top.grow(-14), k)
	else:
		_defeat(ci, d.outcome, top, k)
	var rel := Rect2(box.position.x, top.end.y + 20, box.size.x, box.end.y - 50 - top.end.y - 20)
	_panel(ci, rel, k)
	_relics(ci, d.relics, d.get("curses", []), rel.grow(-18), d.won, k)

static func _deck(ci: CanvasItem, deck: Dictionary, area: Rect2, k: float) -> void:
	var main: Array = deck.get("main", [])
	var extra: Array = deck.get("extra", [])
	var g := 4.0
	var split := 10.0 if not extra.is_empty() else 0.0
	for cols in range(4, 17):
		var cw := (area.size.x - g * (cols - 1)) / cols
		var ch := cw * 1.46
		var rows := ceili(main.size() / float(cols)) + ceili(extra.size() / float(cols))
		var used := rows * ch + maxf(0.0, rows - 1) * g + split
		if used <= area.size.y:
			var y := area.position.y + (area.size.y - used) / 2.0
			for list: Array in [main, extra]:
				for i in list.size():
					var row := i / cols
					var in_row := mini(cols, list.size() - row * cols)
					var ox := area.position.x + (area.size.x - (in_row * cw + (in_row - 1) * g)) / 2.0
					var r := Rect2(ox + (i % cols) * (cw + g), y + row * (ch + g), cw, ch)
					ci.draw_rect(r, Color(Color("0b1820"), k))
					var tex := Game.card_texture(int(list[i]))
					_hold(ci, tex)
					if tex:
						PixelArt.rect(ci, tex, r, Color(1, 1, 1, k))
				y += ceili(list.size() / float(cols)) * (ch + g) + split - g
			return

static func _defeat(ci: CanvasItem, o: Dictionary, r: Rect2, k: float) -> void:
	var display := UIKit.font("display")
	var text := UIKit.font("text")
	_line(ci, UIKit.spaced("display", 2), "CAUSE OF DEFEAT", r.position.x, r.position.y + 44, r.size.x, 30, Color(RunCard.LOSS, k), HORIZONTAL_ALIGNMENT_CENTER)
	var tx := r.position.x + 24
	if int(o.card) != 0:
		var slot := Rect2(r.position.x + 22, r.position.y + 70, 170, 248)
		var tex := Game.card_texture(int(o.card))
		_hold(ci, tex)
		if tex:
			PixelArt.rect(ci, tex, slot, Color(1, 1, 1, k))
		tx = slot.end.x + 22
	var tw := r.end.x - 22 - tx
	var y := r.position.y + 72
	UIKit.draw_block(ci, text, Rect2(tx, y, tw, 110), o.lead, 26, Color(UIKit.MUTED if o.card_name != "" else UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, true, 18)
	y += 116
	if o.card_name != "":
		UIKit.draw_block(ci, UIKit.font("name"), Rect2(tx, y, tw, 80), o.card_name, 32, Color(UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, true, 18)
		y += 86
	if o.amount != "":
		_line(ci, display, o.amount, tx, y + 50, tw, 60, Color(RunCard.LOSS, k))
		_line(ci, UIKit.spaced("display", 1), "DAMAGE", tx, y + 78, tw, 24, Color(UIKit.MUTED, k))
	_line(ci, text, o.detail, r.position.x + 16, r.end.y - 22, r.size.x - 32, 24, Color(UIKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER)

## web relicGrid + drawRelics + curseStrip: the relics as rounded squares (a shadow relic with the red edge), the
## curses of the final duel in a strip at the panel's foot.
static func _relics(ci: CanvasItem, relics: Array, curses: Array, area: Rect2, won: bool, k: float) -> void:
	area.size.y -= _curse_strip(ci, curses, area, k)
	var n := relics.size()
	if n == 0:
		_line(ci, UIKit.font("text"), "No relics this run", area.position.x, area.get_center().y + 10, area.size.x, 28, Color(UIKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER)
		return
	var best := {"s": 0.0, "cols": 1}
	for cols in range(1, n + 1):
		var rows := ceili(n / float(cols))
		var s := minf(minf(area.size.x / (cols + (cols - 1) / 6.0), area.size.y / (rows + (rows - 1) / 6.0)), 96.0)
		if s > best.s:
			best = {"s": s, "cols": cols}
	var s: float = best.s
	var cols: int = best.cols
	var rows := ceili(n / float(cols))
	var g := s / 6.0
	for i in n:
		var row := i / cols
		var in_row := n - row * cols if row == rows - 1 else cols
		var ox := area.position.x + (area.size.x - (in_row * s + (in_row - 1) * g)) / 2.0
		var r := Rect2(ox + (i - row * cols) * (s + g), area.position.y + (area.size.y - (rows * s + (rows - 1) * g)) / 2.0 + row * (s + g), s, s)
		var cursed: bool = relics[i].get("cursed", false)
		var fill := UIKit.panel(Color(Color("0b1820"), k), 6, Color(0, 0, 0, 0))
		fill.shadow_size = 0
		ci.draw_style_box(fill, r)
		var tex := Backend.texture(DuelLook.relic_art(str(relics[i].key)))
		if tex:
			PixelArt.region(ci, tex, r.grow(-3), UIKit.cover(tex, r.size - Vector2(6, 6)), Color(1, 1, 1, k))
		var edge := PixelBox.new()
		edge.draw_center = false
		edge.set_corner_radius_all(6)
		edge.set_border_width_all(3 if cursed else 2)
		edge.border_color = Color(Color("ff4d5a") if cursed else (RunCard.WIN if won else Color("628994")), k)
		edge.anti_aliasing = true
		if cursed:
			edge.shadow_color = Color(1.0, 0.24, 0.29, 0.55 * k)
			edge.shadow_size = 8
		ci.draw_style_box(edge, r)
		if int(relics[i].count) > 1:
			_badge(ci, r.position + Vector2(s - 4, 4), 15.0, "×%d" % int(relics[i].count), Color(RunCard.WIN if won else Color("e8f3f1"), k), Color(Color("06121a"), k))

static func _badge(ci: CanvasItem, c: Vector2, radius: float, text: String, fill: Color, ink: Color) -> void:
	PixelDraw.disc(ci, c, radius, fill)
	# The body face at 22 (cap 14 px): the display face has no on-grid size this small.
	var f := UIKit.font("text")
	var fs := UIKit.T_S
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, Vector2(roundf(c.x - w / 2.0), c.y + 7.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

## web curseStrip: a line, then one tile per curse (rows when they do not fit one), "×n" on stacked ones. Returns the
## height it takes from the bottom of `area`.
static func _curse_strip(ci: CanvasItem, curses: Array, area: Rect2, k: float) -> float:
	var n := curses.size()
	if n == 0:
		return 0.0
	var g := 10.0
	var room := area.size.x - 32.0
	var s := maxf(26.0, minf(46.0, (room - (n - 1) * g) / n))
	var cols := maxi(1, mini(n, int((room + g) / (s + g))))
	var rows := ceili(n / float(cols))
	var strip := rows * s + (rows - 1) * g + 30.0
	var top := area.end.y - strip
	PixelDraw.line(ci, Vector2(area.position.x + 12, top), Vector2(area.end.x - 12, top), Color(1.0, 0.43, 0.47, 0.35 * k), 1)
	for i in n:
		var row := i / cols
		var in_row := n - row * cols if row == rows - 1 else cols
		var ox := area.position.x + (area.size.x - (in_row * s + (in_row - 1) * g)) / 2.0
		var r := Rect2(ox + (i - row * cols) * (s + g), top + 14 + row * (s + g), s, s)
		var key := str(curses[i].key)
		var tile := UIKit.panel(Color(0.29, 0.1, 0.17, 0.85 * k), 7, Color(Color({"enemy_power": "ffd06c", "drain": "af8fff"}.get(key, "dc879a")), k))
		tile.shadow_size = 0
		ci.draw_style_box(tile, r)
		var tex := Backend.texture(Curses.icon(key))
		if tex:
			PixelArt.rect(ci, tex, r.grow(-s * 0.14), Color(1, 1, 1, k))
		if int(curses[i].count) > 1:
			_badge(ci, r.position + Vector2(s - 3, 3), 13.0, "×%d" % int(curses[i].count), Color(Color("ff8a92"), k), Color(Color("2a0710"), k))
	return strip

## Page 3: the duel record of the loop (nine rows: portrait, opponent, Win / Loss · LP · Boss) and the footer.
static func record(ci: CanvasItem, d: Dictionary, box: Rect2, accent: Color, k: float) -> void:
	var display := UIKit.font("display")
	var text := UIKit.font("text")
	_line(ci, UIKit.spaced("display", 2), d.record, box.position.x, box.position.y + 30, box.size.x, 30, Color(accent, k), HORIZONTAL_ALIGNMENT_CENTER)
	var y := box.position.y + 48
	var bottom := box.end.y - 104
	var rh := (bottom - y - 8 * 6.0) / 9.0
	for i in d.duels.size():
		var e: Dictionary = d.duels[i]
		var boss: bool = (i + 1) % 3 == 0
		var duel := e.has("name")
		var r := Rect2(box.position.x, y + i * (rh + 6.0), box.size.x, rh)
		var a := k * (1.0 if duel else 0.55)
		var sb := UIKit.panel(Color(Color("10252f"), a), 6, Color(BOSS, 0.75 * a) if boss else Color(1, 1, 1, 0.06 * a))
		sb.shadow_size = 0
		ci.draw_style_box(sb, r)
		if duel:
			ci.draw_rect(Rect2(r.position, Vector2(6, r.size.y)), Color(RunCard.WIN if e.won else RunCard.LOSS, k))
			var face := Rect2(r.position.x + 14, r.position.y + 4, r.size.y - 8, r.size.y - 8)
			var tex := Backend.texture("assets/" + str(e.sprite)) if str(e.sprite) != "" else null
			var who := DuelistArt.by_sprite(str(e.sprite)) if str(e.sprite) != "" else {}
			if not DuelistArt.draw(ci, who, face, "head", Color(1, 1, 1, k)) and tex:
				PixelArt.rect(ci, tex, UIKit.contain(tex, face), Color(1, 1, 1, k))
		if not duel:
			# web: the duel's number in place of a portrait not reached.
			_line(ci, display, str(i + 1), r.position.x + 14, r.get_center().y + 10, r.size.y - 8, 28, Color(BOSS if boss else UIKit.MUTED, a), HORIZONTAL_ALIGNMENT_CENTER)
		var tx := r.position.x + 14 + r.size.y + 6
		var tw := r.end.x - tx - 12
		var name: String = e.name if duel else ("Not recorded" if e.get("missing", false) else "Not reached")
		var result := ("%s · %s LP%s" % ["Win" if e.won else "Loss", RunCard._count(e.lp), " · Boss" if boss else ""]) if duel else ("Boss" if boss else "")
		if result != "":
			_line(ci, UIKit.font("name") if duel else text, name, tx, r.position.y + (rh * 0.45 if duel else rh * 0.62), tw * 0.58, 24 if duel else 22, Color(BOSS if boss and duel else (UIKit.TEXT if duel else UIKit.MUTED), a))
			_line(ci, text, result, tx + tw * 0.6, r.position.y + (rh * 0.45 if duel else rh * 0.62), tw * 0.4, 20, Color(RunCard.LOSS if duel and not e.won else UIKit.MUTED, a), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_line(ci, text, name, tx, r.position.y + rh * 0.62, tw, 22, Color(UIKit.MUTED, a))
	_line(ci, text, d.footer_left, box.position.x, box.end.y - 72, box.size.x, 22, Color(UIKit.MUTED, k))
	_line(ci, UIKit.spaced("display", 1), d.footer_right, box.position.x, box.end.y - 44, box.size.x, 22, Color(UIKit.MUTED, k))

## The card pictures a page draws stay held by the item drawing it (the card cache may drop what nobody holds).
static func _hold(ci: CanvasItem, tex: Texture2D) -> void:
	if tex == null:
		return
	if not ci.has_meta("held_cards"):
		ci.set_meta("held_cards", {})
	ci.get_meta("held_cards")[tex.get_instance_id()] = tex
