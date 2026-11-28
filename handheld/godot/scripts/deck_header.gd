class_name DeckHeader
extends Control
## The deck editor's top (web renderDraft .draft-summary and .draft-tabs): the "Build your deck" heading, the count
## line ("23 / 20+ minimum main", Monster / Spell / Trap chips, the Extra Deck chip, the copy limit), the help line,
## the type tabs (All / Monster / Spell / Trap / Extra Deck, LB/RB) and the status line with the active sort, filters
## and the number of matching cards (handheld design §6).

const KIND_COLORS := {"monster": Color("ee7d32"), "spell": Color("2fa86a"), "trap": Color("cc3f93"), "extra": Color("8f52c8")}
const TAB_Y := 176.0
const TAB_H := 56.0

## [main, monsters, spells, traps, extra]
var counts := [0, 0, 0, 0, 0]
var minimum := 20
var limit_text := ""
var read_only := ""
var tab := "All"
var status := ""
## Whether either pane has more than one page (the help names LT / RT only then).
var paged := false
var _tab_pop := Spring.new(0.0, 300.0, 20.0)

func _init() -> void:
	size = Vector2(1920, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func kick_tab() -> void:
	_tab_pop.value = 0.0
	_tab_pop.target = 1.0

func _process(dt: float) -> void:
	_tab_pop.step(dt)
	queue_redraw()

func _draw() -> void:
	var d := UIKit.font("display")
	draw_string(d, Vector2(48, 74), "Build your deck", HORIZONTAL_ALIGNMENT_LEFT, -1, 60, UIKit.TEXT)
	_draw_count_line(Rect2(48, 92, 1480, 40))
	# Desk mode names the mouse (web: right click inspects, the wheel scrolls).
	var help := "Press X to inspect a card" + (" · LT / RT turn the pages" if paged else "")
	if Pad.desk():
		help = "Right click to inspect a card" + (" · The wheel turns the pages" if paged else "")
	var tf := UIKit.font("text")
	draw_string(tf, Vector2(48, 158), help, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.fit_line(tf, help, 1480, 22, 18), UIKit.NAME)
	_draw_tabs()

## The count line, shrunk as one piece until it fits its box: text runs and the deck-kind chips (a small card-frame
## icon in the kind's colour and the number).
func _draw_count_line(box: Rect2) -> void:
	var parts: Array = ["%d / %d+ minimum main " % [counts[0], minimum], ["monster", counts[1]], ["spell", counts[2]], ["trap", counts[3]],
		" · ", ["extra", counts[4]], " Extra Deck · " + limit_text + (" " + read_only if read_only != "" else "")]
	var f := UIKit.font("text")
	# On the body face's grid only: 33, else 22.
	var fs := UIKit.T_M
	if _width(parts, f, fs) > box.size.x:
		fs = UIKit.T_S
	var x := box.position.x
	var base := box.position.y + 30
	for p in parts:
		if p is String:
			draw_string(f, Vector2(x, base), p, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
			x += f.get_string_size(p, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		else:
			x += _draw_chip(Vector2(x, base), str(p[0]), int(p[1]), fs, f)

func _width(parts: Array, f: Font, fs: int) -> float:
	var w := 0.0
	for p in parts:
		w += f.get_string_size(p, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if p is String else _chip_w(int(p[1]), fs, f)
	return w

func _chip_w(n: int, fs: int, f: Font) -> float:
	return fs * 0.5 + 6.0 + f.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0

## web .deck-frame-icon: a coloured card frame with a dark name bar, then the bold count.
func _draw_chip(at: Vector2, kind: String, n: int, fs: int, f: Font) -> float:
	var ih := fs * 0.75
	var icon := Rect2(at.x, at.y - ih + 2, ih * 0.7, ih)
	draw_rect(icon, KIND_COLORS[kind])
	draw_rect(Rect2(icon.position + Vector2(icon.size.x * 0.2, ih * 0.2), Vector2(icon.size.x * 0.6, ih * 0.33)), Color("0a1c24bb"))
	PixelDraw.ring(self, PixelDraw.snap_rect(icon), UIKit.PX, 0, Color(0, 0, 0, 0.45))
	draw_string(f, Vector2(icon.end.x + 6, at.y), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	return _chip_w(n, fs, f)

func tab_rects() -> Array:
	var out: Array = []
	var x := 104.0
	for t in DeckRules.TABS:
		var label: String = "Extra Deck" if t == "Extra" else t
		var w := UIKit.font("display").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 44.0
		out.append(Rect2(x, TAB_Y, w, TAB_H))
		x += w + 10.0
	return out

func _draw_tabs() -> void:
	var rects := tab_rects()
	var d := UIKit.font("display")
	UIKit.draw_binding(self, "lb", "hk:tab.prev", Rect2(52, TAB_Y + 10, 36, 36))
	for i in rects.size():
		var t: String = DeckRules.TABS[i]
		var r: Rect2 = rects[i]
		var on: bool = t == tab
		if on:
			var k := 1.0 + 0.06 * sin(clampf(_tab_pop.value, 0.0, 1.0) * PI)
			r = Rect2(r.get_center() - r.size * k / 2.0, r.size * k)
		draw_style_box(UIKit.box(UIKit.CURRENT.darkened(0.25) if on else UIKit.PANEL, 12, UIKit.CURRENT_EDGE if on else Color(1, 1, 1, 0.14)), r)
		var label: String = "Extra Deck" if t == "Extra" else t
		var w := d.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string(d, Vector2(r.get_center().x - w / 2.0, r.get_center().y + 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT if on else UIKit.MUTED)
	var last: Rect2 = rects[-1]
	UIKit.draw_binding(self, "rb", "hk:tab.next", Rect2(last.end.x + 14, TAB_Y + 10, 36, 36))
	# Status line (handheld design §6), right-aligned beside the tabs.
	var tf := UIKit.font("text")
	var room := status_rect().size.x
	var fs := UIKit.fit_line(tf, status, room, 26, 18)
	var sw := tf.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(tf, Vector2(1872.0 - sw, TAB_Y + 38), status, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("cfe0e6"))

## The status line's box (desk mode: a click opens Sort / filter, as Y), in the header's coordinates.
func status_rect() -> Rect2:
	return Rect2(tab_rects()[-1].end.x + 80.0, TAB_Y, 1872.0 - tab_rects()[-1].end.x - 80.0, TAB_H)

## The status line (handheld design §6): the active sort and filters and the number of matching cards.
static func status_line(sort: String, filters: Dictionary, n: int) -> String:
	var parts: Array = ["Sort: " + sort]
	if str(filters.get("q", "")) != "":
		parts.append("“%s”" % filters.q)
	if filters.get("marked", false):
		parts.append("Marked Yes")
	if filters.get("random", false):
		parts.append("Randomized only")
	if filters.has("race"):
		parts.append(filters.race)
	if filters.has("attribute"):
		parts.append(filters.attribute)
	if filters.has("level"):
		for l in DeckRules.LEVELS:
			if l[0] == filters.level:
				parts.append(l[1])
	var effects: Array = filters.get("effects", [])
	if effects.size() == 1:
		for g in DeckGenres.all():
			if g.id == effects[0]:
				parts.append(g.name)
	elif effects.size() > 1:
		parts.append("%d effects (%s)" % [effects.size(), "all" if filters.get("all", false) else "any"])
	parts.append("%d cards" % n)
	return " · ".join(parts)
