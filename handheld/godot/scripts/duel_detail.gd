class_name DuelDetail
extends Control
## The permanent card panel on the left of the duel (web .inspection, previewMarkup): it follows the focus at once.
## The card picture, its name, the type line (Monster Type, frame and Attribute icons with "Effect Monster ·
## Spellcaster · LIGHT"), for monsters the Level and live ATK / DEF, the effect category icons and the card text. The
## text shrinks to fit down to 18 px; if it still does not fit it ends with "…" and the hint that X shows the full card.
## A face-down card of the opponent shows only its back.

const AREA := Rect2(0, 0, 422, 1080)
const PAD := 18.0
const NAME_GOLD := Color("f2dc89")
const BADGE := Color("95e4c8")
const STATS := Color("ffeab6")
const ATTRIBUTES := {1: "EARTH", 2: "WATER", 4: "FIRE", 8: "WIND", 16: "LIGHT", 32: "DARK", 64: "DIVINE"}

## What the panel shows: {code, live (the snapshot card or {}), hidden (bool), title, note}.
var shown: Dictionary = {}
## True when the card text was cut and X shows the rest.
var truncated := false
var _card: Dictionary = {}
var _art: Texture2D
var _icons: Array = []
var _genres: Array = []
var _text := ""
var _text_fs := 24
var _key := ""

func _init() -> void:
	position = AREA.position
	size = AREA.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_card(what: Dictionary) -> void:
	var key := JSON.stringify(what)
	if key == _key:
		return
	_key = key
	shown = what
	var code := int(what.get("code", 0))
	_card = Game.card(code) if code > 0 and not what.get("hidden", false) else {}
	var back := str(what.get("back", DuelLook.CARD_BACK))
	_art = (Backend.texture(back) if back != "" else null) if _card.is_empty() else Backend.texture("assets/cards/%d.jpg" % code)
	if _art == null and not _card.is_empty():
		_art = Backend.texture(DuelLook.CARD_BACK)
	_icons = []
	_genres = []
	if not _card.is_empty():
		var race_file := _type_icon(_card)
		if race_file != "":
			_icons.append(race_file)
		_icons.append("assets/icons/pixel/type-%s.png" % CardFacts.kind(_card))
		var attr := str(_card.get("attribute", ""))
		if attr != "":
			_icons.append("assets/icons/pixel/attribute-%s.png" % attr.to_lower())
		for gid in DeckGenres.of(_card):
			for g in DeckGenres.all():
				if g.id == gid:
					_genres.append("assets/icons/yugipedia/" + str(g.icon))
	_layout_text()
	queue_redraw()

## card-search.js typeIcon: a monster's Type icon.
static func _type_icon(c: Dictionary) -> String:
	if not CardFacts.is_monster(c):
		return ""
	var letters := RegEx.create_from_string("[^a-zA-Z]").sub(str(c.get("race", "")), "", true).to_lower()
	var path := "assets/icons/yugipedia/types-%s.png" % letters
	return path if FileAccess.file_exists(Backend.asset(path)) else ""

func _art_rect() -> Rect2:
	var h := 470.0
	var w: float = h / DuelCard.RATIO
	return Rect2((AREA.size.x - w) / 2.0, PAD, w, h)

## Where the card text goes: under the name, type line, stats and icons.
func _text_rect() -> Rect2:
	var y := _art_rect().end.y + 14.0 + 46.0 + 52.0
	if CardFacts.is_monster(_card):
		y += 36.0
	if not _genres.is_empty():
		y += 40.0
	return Rect2(PAD, y, AREA.size.x - 2 * PAD, AREA.size.y - y - PAD)

## Shrinks the text to its box (24 px down to 18); still too long at 18, it is cut at a word with "…" and a hint line
## is kept free under it.
func _layout_text() -> void:
	truncated = false
	_text = ""
	if _card.is_empty():
		return
	var full := CardFacts.text(_card)
	var f := UIKit.font("text")
	var box := _text_rect().size
	_text_fs = UIKit.fit_block(f, full, box, 24, 18)
	if _height(full, box.x) <= box.y:
		_text = full
		return
	truncated = true
	_text_fs = 18
	var room := box.y - 40.0
	var words := full.split(" ")
	var lo := 0
	var hi := words.size()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if _height(" ".join(words.slice(0, mid)) + "…", box.x) <= room:
			lo = mid
		else:
			hi = mid - 1
	_text = " ".join(words.slice(0, lo)).strip_edges() + "…"

func _height(text: String, width: float) -> float:
	return UIKit.font("text").get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, _text_fs, -1, UIKit.WRAP).y

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, AREA.size), Color("061218e6"))
	draw_rect(Rect2(AREA.size.x - 2, 0, 2, AREA.size.y), Color("46626c"))
	if shown.is_empty():
		return
	var art := _art_rect()
	if _art:
		draw_rect(Rect2(art.position + Vector2(0, 4), art.size), Color(0, 0, 0, 0.5))
		draw_texture_rect(_art, art, false)
	var y := art.end.y + 14.0
	var name_font := UIKit.font("name")
	var title := str(_card.get("name", "")) if not _card.is_empty() else str(shown.get("title", ""))
	var ns := UIKit.fit_line(name_font, title, AREA.size.x - 2 * PAD, 34, 18)
	draw_string(name_font, Vector2(PAD, y + 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, NAME_GOLD)
	y += 46.0
	if _card.is_empty():
		if str(shown.get("note", "")) != "":
			UIKit.draw_block(self, UIKit.font("text"), Rect2(PAD, y, AREA.size.x - 2 * PAD, 60), str(shown.note), 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true, 18)
		return
	_draw_badges(Rect2(PAD, y, AREA.size.x - 2 * PAD, 48))
	y += 52.0
	if CardFacts.is_monster(_card):
		_draw_stats(Vector2(PAD, y))
		y += 36.0
	if not _genres.is_empty():
		var x := PAD
		for path in _genres:
			var tex := Backend.texture(path)
			if tex and x + 32 <= AREA.size.x - PAD:
				draw_texture_rect(tex, Rect2(x, y + 2, 32, 32), false)
				x += 38.0
		y += 40.0
	var box := _text_rect()
	var f := UIKit.font("text")
	draw_multiline_string(f, Vector2(box.position.x, box.position.y + f.get_ascent(_text_fs)), _text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, _text_fs, -1, UIKit.TEXT, UIKit.WRAP)
	if truncated:
		var hint_y := box.end.y - 34.0
		UIKit.draw_prompt(self, "x", Rect2(box.position.x, hint_y, 30, 30))
		draw_string(UIKit.font("text"), Vector2(box.position.x + 40, hint_y + 23), "Full card text", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UIKit.GOLD)

## web cardBadges: the Monster Type, frame and Attribute icons, then "Effect Monster · Spellcaster · LIGHT".
func _draw_badges(r: Rect2) -> void:
	var x := r.position.x
	for path in _icons:
		var tex := Backend.texture(path)
		if tex:
			draw_texture_rect(tex, UIKit.contain(tex, Rect2(x, r.position.y + 2, 24, 24)), false)
			x += 28.0
	var parts: Array = [str(_card.get("type", CardFacts.type_label(_card))), str(_card.get("race", ""))]
	if str(_card.get("attribute", "")) != "":
		parts.append(_attribute())
	var line := " · ".join(parts.filter(func(s): return s != ""))
	UIKit.draw_block(self, UIKit.font("text"), Rect2(x + 4, r.position.y, r.end.x - x - 4, r.size.y), line, 21, BADGE, HORIZONTAL_ALIGNMENT_LEFT, false, 18)

## The live Attribute of a face-up card (duel-presentation.js liveCardFacts), else the printed one.
func _attribute() -> String:
	var live: Dictionary = shown.get("live", {})
	var bits := int(live.get("attribute", 0))
	if bits > 0:
		var names: Array = []
		for b in ATTRIBUTES:
			if bits & b:
				names.append(ATTRIBUTES[b])
		if not names.is_empty():
			return " / ".join(names)
	return str(_card.get("attribute", ""))

## web .stats: the Level star and Level, then ATK / DEF, live on the field and in your hand.
func _draw_stats(at: Vector2) -> void:
	var live: Dictionary = shown.get("live", {})
	var level := int(live.get("level", _card.get("level", 0))) if live.has("level") else int(_card.get("level", 0))
	var atk := int(live.get("attack", _card.get("atk", 0))) if live.has("attack") else int(_card.get("atk", 0))
	var def := int(live.get("defense", _card.get("defense", 0))) if live.has("defense") else int(_card.get("defense", 0))
	var star := Backend.texture("assets/icons/level-star.png")
	if star:
		draw_texture_rect(star, Rect2(at.x, at.y + 4, 26, 26), false)
	var f := UIKit.font("display")
	var text := "%d     ATK %s / DEF %s" % [level, "?" if atk < 0 else str(atk), "?" if def < 0 else str(def)]
	var fs := UIKit.fit_line(f, text, AREA.size.x - 2 * PAD - 34, 32, 18)
	draw_string(f, Vector2(at.x + 34, at.y + 28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, STATS)
