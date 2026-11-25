class_name DuelDetail
extends Control
## The permanent card panel on the left of the duel (web .inspection, previewMarkup): it follows the focus at once.
## The card picture, its name, the type line (Monster Type, frame and Attribute icons with "Effect Monster ·
## Spellcaster · LIGHT"), for monsters the Level and live ATK / DEF, the effect category icons and the card text. The
## text shrinks to fit down to 18 px; if it still does not fit it ends with "…" and the hint that X shows the full card.
## A face-down card of the opponent shows only its back. Monsters add their stat forecast (web summonedStats: "Face-up:"
## / "On the field: ATK / DEF" when relics or a Field Spell change them) and what changes them now (web activeEffects:
## relic, curse and card icons with their amounts). A relic or curse from the rail shows its picture, name and text.

const AREA := Rect2(0, 0, 400, 1080)
const PAD := 18.0
const NAME_INK := UIKit.NAME
const BADGE := Color("95e4c8")
const STATS := Color("e6f2ff")
const SOURCE_LINE := 44.0
const ATTRIBUTES := {1: "EARTH", 2: "WATER", 4: "FIRE", 8: "WIND", 16: "LIGHT", 32: "DARK", 64: "DIVINE"}

## What the panel shows: {code, live (the snapshot card or {}), hidden (bool), title, note}.
var shown: Dictionary = {}
## True when the card text was cut and X shows the rest.
var truncated := false
var _card: Dictionary = {}
## Pictures drawn by path (the shown card's sources' art), held while that card is shown (the card cache may drop
## what nobody holds).
var _held := {}
var _art: Texture2D
var _icons: Array = []
var _genres: Array = []
var _text := ""
var _text_fs := 24
var _key := ""
## The host's stat forecast for the shown card (DuelSession.forecast), {} when none.
var forecast: Dictionary = {}
var _summoned := ""
var _sources: Array = []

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
	forecast = {}
	_summoned = ""
	_sources = []
	_held.clear()
	var code := int(what.get("code", 0))
	_card = Game.card(code) if code > 0 and not what.get("hidden", false) else {}
	var back := str(what.get("back", DuelLook.CARD_BACK))
	_art = (Backend.texture(back) if back != "" else null) if _card.is_empty() else Game.card_texture(code)
	if _art == null and not _card.is_empty():
		_art = Backend.texture(DuelLook.CARD_BACK)
	if what.get("info", false):
		_art = Backend.texture(str(what.art)) if str(what.get("art", "")) != "" else null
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

## The forecast arrived for what is shown: its lines go under the stats and the text is fitted again.
func set_forecast(data: Dictionary) -> void:
	forecast = data
	_summoned = ""
	_sources = []
	var live: Dictionary = shown.get("live", {})
	var s = data.get("summoned")
	if s is Dictionary:
		var atk := int(live.get("attack", _card.get("atk", 0))) if not live.is_empty() else int(_card.get("atk", 0))
		var def := int(live.get("defense", _card.get("defense", 0))) if not live.is_empty() else int(_card.get("defense", 0))
		if int(s.atk) != atk or int(s.defense) != def:
			_summoned = "%s ATK %d / DEF %d" % ["Face-up:" if s.get("faceUp", false) else "On the field:", int(s.atk), int(s.defense)]
	for x in data.get("sources", []):
		if not x is Dictionary:
			continue
		match str(x.get("kind")):
			"relic":
				if Game.content.get("artifactInfo", {}).has(str(x.key)):
					_sources.append({"art": DuelLook.relic_art(str(x.key)), "amount": amount(int(x.atk), int(x.def))})
			"curse":
				_sources.append({"art": Curses.icon(str(x.key)), "amount": amount(int(x.atk), int(x.def)), "contain": true})
			"card":
				_sources.append({"art": Game.card_image(int(x.code)), "amount": ""})
	_layout_text()
	queue_redraw()

## active-effects.js amountLabel: "+300 ATK/DEF", "+100 ATK", "−200 DEF".
static func amount(atk: int, def: int) -> String:
	var signed := func(n: int) -> String: return ("+" if n > 0 else "−") + str(absi(n))
	if atk != 0 and atk == def:
		return signed.call(atk) + " ATK/DEF"
	var parts: Array = []
	if atk != 0:
		parts.append(signed.call(atk) + " ATK")
	if def != 0:
		parts.append(signed.call(def) + " DEF")
	return " ".join(parts)

## Where the card text goes: under the name, type line, stats and icons.
func _text_rect() -> Rect2:
	if shown.get("info", false):
		var top := _info_art_rect().end.y + 14.0 + 46.0 + 40.0
		return Rect2(PAD, top, AREA.size.x - 2 * PAD, AREA.size.y - top - PAD)
	var y := _art_rect().end.y + 14.0 + 46.0 + 52.0
	if CardFacts.is_monster(_card):
		y += 36.0
	if _summoned != "":
		y += 32.0
	if not _sources.is_empty():
		y += SOURCE_LINE * _draw_sources(Vector2(PAD, y), false)
	if not _genres.is_empty():
		y += 40.0
	return Rect2(PAD, y, AREA.size.x - 2 * PAD, AREA.size.y - y - PAD)

## Shrinks the text to its box (24 px down to 18); still too long at 18, it is cut at a word with "…" and a hint line
## is kept free under it.
func _layout_text() -> void:
	truncated = false
	_text = ""
	if _card.is_empty() and not shown.get("info", false):
		return
	var full := CardFacts.text(_card) if not _card.is_empty() else str(shown.get("text", ""))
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
	if shown.get("info", false):
		_draw_info()
		return
	var art := _art_rect()
	if _art:
		draw_rect(Rect2(art.position + Vector2(0, 4), art.size), Color(0, 0, 0, 0.5))
		PixelDraw.card(self, _art, art)
	var y := art.end.y + 14.0
	var name_font := UIKit.font("name")
	var title := str(_card.get("name", "")) if not _card.is_empty() else str(shown.get("title", ""))
	var nfit := UIKit.fit_lines(name_font, title, AREA.size.x - 2 * PAD, 34, 18)
	y += UIKit.draw_lines(self, name_font, Vector2(PAD, y + 34), nfit, AREA.size.x - 2 * PAD, NAME_INK)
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
	if _summoned != "":
		var sf := UIKit.font("text")
		draw_string(sf, Vector2(PAD, y + 24), _summoned, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.fit_line(sf, _summoned, AREA.size.x - 2 * PAD, 22, 18), Color("8fe3ff"))
		y += 32.0
	if not _sources.is_empty():
		y += SOURCE_LINE * _draw_sources(Vector2(PAD, y))
	if not _genres.is_empty():
		var x := PAD
		for path in _genres:
			var tex := Backend.texture(path)
			if tex and x + 32 <= AREA.size.x - PAD:
				PixelArt.rect(self, tex, Rect2(x, y + 2, 32, 32))
				x += 38.0
		y += 40.0
	var box := _text_rect()
	var f := UIKit.font("text")
	draw_multiline_string(f, Vector2(box.position.x, box.position.y + f.get_ascent(_text_fs)), _text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, _text_fs, -1, UIKit.TEXT, UIKit.WRAP)
	_draw_hint(box)

## Cut text ends with the X glyph and "Full card" (X opens the full card view), as the legend names it.
func _draw_hint(box: Rect2) -> void:
	if not truncated:
		return
	var hint_y := box.end.y - 34.0
	UIKit.draw_prompt(self, "x", Rect2(box.position.x, hint_y, 30, 30))
	draw_string(UIKit.font("text"), Vector2(box.position.x + 40, hint_y + 23), "Full card", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.NAME)

func _info_art_rect() -> Rect2:
	var side := 260.0
	return Rect2((AREA.size.x - side) / 2.0, PAD + 20.0, side, side)

## A relic, curse or opponent relic from the rail: its picture, name, kind and text.
func _draw_info() -> void:
	var art := _info_art_rect()
	if _art:
		PixelDraw.card(self, _art, UIKit.contain(_art, art))
	var y := art.end.y + 14.0
	var name_font := UIKit.font("name")
	var title := str(shown.get("title", ""))
	var nfit := UIKit.fit_lines(name_font, title, AREA.size.x - 2 * PAD, 34, 18)
	y += UIKit.draw_lines(self, name_font, Vector2(PAD, y + 34), nfit, AREA.size.x - 2 * PAD, NAME_INK)
	y += 46.0
	draw_string(UIKit.font("text"), Vector2(PAD, y + 24), str(shown.get("note", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, BADGE)
	var box := _text_rect()
	var f := UIKit.font("text")
	draw_multiline_string(f, Vector2(box.position.x, box.position.y + f.get_ascent(_text_fs)), _text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, _text_fs, -1, UIKit.TEXT, UIKit.WRAP)
	_draw_hint(box)

## web .active-effects: an icon per relic, curse or card that changes the monster, with its amount; the row wraps
## onto further lines (nothing is left out). Returns the lines used.
func _draw_sources(at: Vector2, draw := true) -> int:
	var x := at.x
	var y := at.y
	var lines := 1
	var f := UIKit.font("text")
	for src in _sources:
		var label := str(src.amount)
		var w := 36.0 + (f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x + 8.0 if label != "" else 0.0)
		if x > at.x and x + w > AREA.size.x - PAD:
			x = at.x
			y += SOURCE_LINE
			lines += 1
		if draw:
			var tex: Texture2D = _held.get(str(src.art)) if _held.has(str(src.art)) else Backend.texture(str(src.art))
			_held[str(src.art)] = tex
			var icon := Rect2(x, y + 2, 36, 36)
			if tex:
				if src.get("contain", false):
					PixelArt.rect(self, tex, UIKit.contain(tex, icon))
				else:
					PixelArt.region(self, tex, icon, UIKit.cover(tex, icon.size))
			if label != "":
				draw_string(UIKit.font("text"), Vector2(x + 42, y + 27), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color("8dff9c") if label.begins_with("+") else Color("ff8f8f"))
		x += w + 10.0
	return lines
## web cardBadges: the Monster Type, frame and Attribute icons, then "Effect Monster · Spellcaster · LIGHT".
func _draw_badges(r: Rect2) -> void:
	var x := r.position.x
	for path in _icons:
		var tex := Backend.texture(path)
		if tex:
			PixelArt.rect(self, tex, UIKit.contain(tex, Rect2(x, r.position.y + 2, 24, 24)))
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
		PixelArt.rect(self, star, Rect2(at.x, at.y + 4, 26, 26))
	var f := UIKit.font("display")
	var text := "%d     ATK %s / DEF %s" % [level, "?" if atk < 0 else str(atk), "?" if def < 0 else str(def)]
	var fs := UIKit.fit_line(f, text, AREA.size.x - 2 * PAD - 34, 32, 18)
	draw_string(f, Vector2(at.x + 34, at.y + 28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, STATS)
