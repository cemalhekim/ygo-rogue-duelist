class_name RunEndUnlocks
extends Control
## The left column of the run's end (web renderEnding .run-end-left): the new variant (variantUnlockMarkup: its art,
## name, first three signature cards and starting relic), the card sleeve (sleeveUnlockMarkup), CHALLENGE LVL n
## UNLOCKED, and "Unlocked during this run" with each unlock's picture and name ("No new unlocks this run."), paged with
## LB / RB when they do not fit.

const W := 560.0
const TILE := Vector2(128, 178)

var r := {}
var sections: Array = []
var unlocks: Array = []
var page := 0
var per_page := 1
## Desk mode: the page arrows drawn this frame, {dir: rect on this column} (a click turns the page, RunEnd).
var pagers := {}
var _list_top := 0.0
var _t := 0.0

func setup(run: Dictionary) -> RunEndUnlocks:
	r = run
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, 850)
	var won := str(r.get("stage", "")) == "complete"
	var alt = Game.character(int(r.get("character", -1))).get("alternate")
	if r.get("variant_unlocked", false) and alt is Dictionary:
		sections.append(["variant", 330.0])
	if won and r.get("sleeve_unlocked", false):
		sections.append(["sleeve", 170.0])
	if won and r.get("level_unlocked") != null:
		sections.append(["level", 150.0])
	var content_ids: Array = r.get("content_unlocks_earned") if r.get("content_unlocks_earned") is Array else []
	var chars: Array = (r.get("unlocks_earned") if r.get("unlocks_earned") is Array else []).map(func(x): return int(x))
	for a in Game.state.get("achievements", []):
		var id := str(a.get("id", ""))
		if id in content_ids or (id.begins_with("character:") and int(id.split(":")[1]) in chars):
			unlocks.append(a)
	var used := 0.0
	for s in sections:
		used += s[1] + 18.0
	_list_top = used + 56.0
	var cols := int(W / TILE.x)
	per_page = maxi(1, cols * maxi(1, int((size.y - _list_top - 40.0) / (TILE.y + 12.0))))
	return self

func pages() -> int:
	return maxi(1, ceili(unlocks.size() / float(per_page)))

func turn(dir: int) -> bool:
	var next := page + dir
	if next < 0 or next >= pages():
		return false
	page = next
	return true

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	var y := 0.0
	for s in sections:
		var box := Rect2(0, y, W, s[1])
		call("_draw_" + str(s[0]), box)
		y += s[1] + 18.0
	_draw_unlocks(Rect2(0, y, W, size.y - y))

func _section(box: Rect2, border: Color) -> void:
	draw_style_box(UIKit.box(Color("0d2029"), 18, border), box)

func _draw_variant(box: Rect2) -> void:
	var base := Game.character(int(r.get("character", -1)))
	var alt: Dictionary = base.get("alternate")
	_section(box, Color("c59cf0"))
	var art := Backend.texture("assets/" + str(alt.get("background", "character-backgrounds/%d.jpg" % int(r.get("character", 0)))))
	if art:
		PixelArt.region(self, art, box.grow(-3), UIKit.cover(art, box.size - Vector2(6, 6)), Color(1, 1, 1, 0.28))
	var f := UIKit.font("display")
	_text(UIKit.spaced("display", 2), "NEW VARIANT UNLOCKED", Rect2(box.position.x + 20, box.position.y + 14, box.size.x - 40, 30), 26, Color("e2cdfa"))
	_text(f, str(alt.get("name", "")), Rect2(box.position.x + 20, box.position.y + 46, box.size.x - 40, 52), 48, UIKit.TEXT)
	var x := box.position.x + 20
	for name in (alt.get("cards", []) as Array).slice(0, 3):
		var c := Game.card_named(str(name))
		var tex := Game.card_texture(int(c.get("id", 0))) if not c.is_empty() else null
		if tex:
			PixelArt.rect(self, tex, Rect2(x, box.position.y + 108, 100, 146))
			x += 112
	var relic := str(alt.get("starting_relic", ""))
	if Game.content.get("artifactInfo", {}).has(relic):
		var icon := Backend.texture(DuelLook.relic_art(relic))
		var ir := Rect2(box.position.x + 20, box.end.y - 60, 46, 46)
		if icon:
			PixelArt.region(self, icon, ir, UIKit.cover(icon, ir.size))
		_text(UIKit.font("text"), "Starts with " + DuelLook.relic_name(relic), Rect2(ir.end.x + 12, ir.position.y, box.end.x - ir.end.x - 32, 46), 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)

func _draw_sleeve(box: Rect2) -> void:
	_section(box, Color("8fd3f0"))
	var c := Game.character(int(r.get("character", -1)))
	var slug := RegEx.create_from_string("[^a-z0-9]+").sub(str(c.get("name", "")).to_lower(), "-", true).trim_prefix("-").trim_suffix("-")
	var tex := Backend.texture("assets/sleeves/%s.jpg" % slug)
	var img := Rect2(box.position.x + 18, box.position.y + 14, 98, 142)
	if tex:
		PixelArt.rect(self, tex, img)
	var x := img.end.x + 18
	var w := box.end.x - x - 18
	_text(UIKit.spaced("display", 2), "CARD SLEEVE UNLOCKED", Rect2(x, box.position.y + 18, w, 30), 24, Color("8fd3f0"), HORIZONTAL_ALIGNMENT_LEFT)
	_text(UIKit.font("display"), DisplayNames.of(str(c.get("name", ""))), Rect2(x, box.position.y + 52, w, 48), 44, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	# The web says "Choose it in Settings › Display."; choosing a sleeve is not in this build (Cosmetics is not built).
	_text(UIKit.font("text"), "Yours to keep. Choosing sleeves is not in the handheld build yet.", Rect2(x, box.position.y + 100, w, 56), 22, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT)

func _draw_level(box: Rect2) -> void:
	_section(box, UIKit.IN_DECK)
	# web .unlock-lights / .unlock-motes: a pulsing light, still with Reduce Motion, gone in Performance Mode.
	if not GameSettings.lite():
		var glow := 0.5 + 0.2 * sin(_t * 2.0) if not GameSettings.reduced_motion() else 0.6
		UIKit.draw_fade(self, box.grow(-4), Color(Color("1d9a7f"), glow * 0.5))
	var name := DisplayNames.of(str(Game.character(int(r.get("character", -1))).get("name", "")))
	_text(UIKit.font("display"), "CHALLENGE LVL %d UNLOCKED" % int(r.level_unlocked), Rect2(box.position.x + 20, box.position.y + 16, box.size.x - 40, 56), 50, UIKit.TEXT)
	_text(UIKit.font("text"), "Clear a full run to unlock the next level for %s." % name, Rect2(box.position.x + 20, box.position.y + 78, box.size.x - 40, 60), 26, UIKit.TEXT)

func _draw_unlocks(box: Rect2) -> void:
	_section(box, Color(1, 1, 1, 0.1))
	_text(UIKit.font("display"), "Unlocked during this run", Rect2(box.position.x + 20, box.position.y + 10, box.size.x - 40, 44), 38, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	pagers = {}
	if unlocks.is_empty():
		_text(UIKit.font("text"), "No new unlocks this run.", Rect2(box.position.x + 20, box.position.y + 64, box.size.x - 40, 40), 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
		return
	var cols := int(W / TILE.x)
	var gap := (box.size.x - 24 - cols * TILE.x) / maxf(1.0, cols - 1)
	var list := unlocks.slice(page * per_page, page * per_page + per_page)
	for i in list.size():
		var a: Dictionary = list[i]
		var t := Rect2(box.position.x + 12 + (i % cols) * (TILE.x + gap), box.position.y + 64 + (i / cols) * (TILE.y + 12), TILE.x, TILE.y)
		var tex := Backend.texture("assets/" + str(a.get("image", "")))
		var img := Rect2(t.position.x + 16, t.position.y, 96, 118)
		# An unlocked duelist's Duel Links figure (head and shoulders), else its sprite as before.
		var who := {"name": str(a.get("name", "")), "sprite": str(a.get("image", ""))}
		if not DuelistArt.draw(self, who, img, "head") and tex:
			PixelArt.rect(self, tex, UIKit.contain(tex, img))
		_text(UIKit.font("text"), DisplayNames.of(str(a.get("name", ""))), Rect2(t.position.x, img.end.y + 4, t.size.x, 54), 20, UIKit.TEXT)
	if pages() > 1:
		var f := UIKit.font("display")
		var label := "page %d / %d" % [page + 1, pages()]
		var w := UIKit.font("text").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
		var y := box.end.y - 14
		draw_string(UIKit.font("text"), Vector2(box.get_center().x - w / 2.0, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED)
		# Only toward a page that exists (as the run card's pager).
		if page > 0:
			pagers[-1] = Rect2(box.get_center().x - w / 2.0 - 52, y - 28, 36, 36)
		if page < pages() - 1:
			pagers[1] = Rect2(box.get_center().x + w / 2.0 + 16, y - 28, 36, 36)
		for dir in pagers:
			if Pad.desk():
				UIKit.draw_pager(self, dir, pagers[dir])
			else:
				UIKit.draw_prompt(self, "lb" if dir < 0 else "rb", pagers[dir])

func _text(f: Font, text: String, box: Rect2, start: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	UIKit.draw_block(self, f, box, text, start, color, align, false, 18)
