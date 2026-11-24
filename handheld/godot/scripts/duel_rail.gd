class_name DuelRail
extends Control
## The rail between the card panel and the field (web landscape .portrait-relics): on top, on purple, the duel's curses
## (×N when stacked) and the opponent's relics; under them your relics (×N for copies, greyed while Relic Seal negates
## them). Every icon can be focused; the card panel then shows its name and text. However many there are, they shrink
## to fit the rail's height (two columns when one would get too small); nothing scrolls. Absent when there is nothing.

const AREA := Rect2(400, 0, 60, 1080)
const GAP := 6.0
const CURSE_BG := Color("451e3980")
const CURSE_LINE := Color("a25a80")

## [{kind: "curse"|"enemy"|"relic", key, count, rect}]
var items: Array = []
var negated := false
var _tex := {}

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh() -> void:
	var curse_list: Array = DuelLook.run().get("curses", []) if DuelLook.run().get("curses") is Array else []
	var list: Array = []
	for s in Curses.stacks(curse_list):
		list.append({"kind": "curse", "key": s.key, "count": s.count})
	for k in DuelLook.enemy_relics():
		list.append({"kind": "enemy", "key": k, "count": 1})
	var top := list.size()
	for r in DuelLook.own_relics():
		list.append({"kind": "relic", "key": r.key, "count": r.count})
	negated = DuelLook.relics_negated()
	_layout(list, top)
	items = list
	for it in items:
		var path := Curses.icon(it.key) if it.kind == "curse" else DuelLook.relic_art(it.key)
		_tex[it.key + it.kind] = Backend.texture(path) if path != "" else null
	queue_redraw()

## Square icons as large as fit (48 px down to 26), else two columns; the curse group keeps a separator below it.
func _layout(list: Array, top: int) -> void:
	var n := list.size()
	if n == 0:
		return
	var sep := 10.0 if top > 0 and top < n else 0.0
	var avail := AREA.size.y - 16.0 - sep
	var cols := 1
	var s := minf(48.0, (avail - GAP * (n - 1)) / n)
	if s < 26.0:
		cols = 2
		var rows := ceili(n / 2.0) + (1 if top % 2 == 1 else 0)
		s = minf((AREA.size.x - 8.0 - GAP) / 2.0, (avail - GAP * (rows - 1)) / rows)
	var y := AREA.position.y + 8.0
	var col := 0
	for i in n:
		if i == top and i > 0:
			if col != 0:
				y += s + GAP
				col = 0
			y += sep
		var x := AREA.position.x + (AREA.size.x - (s * cols + GAP * (cols - 1))) / 2.0 + col * (s + GAP)
		list[i]["rect"] = Rect2(x, y, s, s)
		col += 1
		if col >= cols:
			col = 0
			y += s + GAP

func _draw() -> void:
	if items.is_empty():
		return
	draw_rect(AREA, Color("0b202bd9"))
	var curse_end := -1.0
	for it in items:
		if it.kind != "relic":
			curse_end = maxf(curse_end, (it.rect as Rect2).end.y)
	if curse_end > 0.0:
		var band := Rect2(AREA.position.x, AREA.position.y, AREA.size.x, curse_end + 4.0)
		draw_rect(band, CURSE_BG)
		draw_rect(Rect2(band.position.x, band.end.y, band.size.x, 2), CURSE_LINE)
	for it in items:
		var r: Rect2 = it.rect
		var tex: Texture2D = _tex.get(it.key + it.kind)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.bg_color = Color("102632")
		sb.set_border_width_all(1)
		sb.border_color = CURSE_LINE if it.kind != "relic" else Color("ebce78", 0.7)
		draw_style_box(sb, r)
		if tex:
			var dim := Color(1, 1, 1, 0.45) if it.kind == "relic" and negated else Color.WHITE
			if it.kind == "curse":
				draw_texture_rect(tex, UIKit.contain(tex, r.grow(-r.size.x * 0.12)), false, dim)
			else:
				draw_texture_rect_region(tex, r.grow(-2), UIKit.cover(tex, r.size), dim)
		if int(it.count) > 1:
			_badge("×%d" % int(it.count), r)

## web .relic-count / .curse-count: the copies, top right.
func _badge(text: String, r: Rect2) -> void:
	var f := UIKit.font("text")
	var fs := 18
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6.0
	var box := Rect2(r.end.x - w, r.position.y - 4.0, w, fs + 4.0)
	draw_rect(box, Color("102632eb"))
	draw_string(f, Vector2(box.position.x + 3, box.position.y + fs - 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe7a3"))

## The focusable icons for the duel's focus: [{key, p, loc, seq, pile, rect}].
func focus_items() -> Array:
	var out: Array = []
	for i in items.size():
		out.append({"key": "r:%d" % i, "p": 0, "loc": 0, "seq": i, "pile": "", "rect": items[i].rect})
	return out

## What the card panel shows for an icon.
func describe(i: int) -> Dictionary:
	var it: Dictionary = items[i]
	var level := int(RouteRules.num(DuelLook.run().get("challenge_level")))
	match str(it.kind):
		"curse":
			return {"info": true, "art": Curses.icon(it.key), "title": Curses.name(it.key), "note": "Curse" + (" ×%d" % int(it.count) if int(it.count) > 1 else ""), "text": Curses.description(it.key, level)}
		"enemy":
			return {"info": true, "art": DuelLook.relic_art(it.key), "title": DuelLook.relic_name(it.key), "note": "Opponent relic", "text": DuelLook.relic_text(it.key)}
	return {"info": true, "art": DuelLook.relic_art(it.key), "title": DuelLook.relic_name(it.key), "note": "Relic" + (" ×%d" % int(it.count) if int(it.count) > 1 else ""), "text": ("Negated this duel. " if negated else "") + DuelLook.relic_text(it.key)}
