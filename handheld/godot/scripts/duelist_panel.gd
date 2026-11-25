class_name DuelistPanel
extends Control
## The right side of the character select (web .duelist-selection, renderCharacters): title, hero picture with name
## and challenge level badge, variant selector, loadout (starting packs fanned, signature cards), starting relic and
## the START RUN button. Shows whichever duelist the roster focus is on.

const W := 620.0
const HERO := Rect2(0, 72, W, 300)
const VARIANT_Y := 386.0
const LOADOUT := Rect2(0, 494, W, 186)
const RELIC := Rect2(0, 690, W, 178)
const SPECIAL := Rect2(0, 868, W, 30)
const START := Rect2(0, 900, W, 66)

var index := -1
var variant := 0
var locked := false
var has_alternate := false
var alternate_open := false
var level := 0
var data: Dictionary = {}
var packs: Array = []
var cards: Array[Texture2D] = []
var relic_name := ""
var relic_text := ""
var relic_art: Texture2D
var variant_buttons: Array[GameButton] = []
var start_button: GameButton
var _enter := Spring.new(1.0, 200.0, 20.0)
var _t := 0.0

func _ready() -> void:
	size = Vector2(W, START.end.y)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		var b := GameButton.make("", Vector2(i * (W + 16) / 2.0, VARIANT_Y), Vector2((W - 16) / 2.0, 58))
		b.font_size = 34
		variant_buttons.append(b)
		add_child(b)
	start_button = GameButton.make("START RUN", START.position, START.size)
	start_button.font_size = 46
	start_button.tint = UIKit.PRIMARY
	add_child(start_button)

## Shows a duelist; `variant` 1 is the alternate (falls back to 0 while it is locked).
func show_duelist(character_index: int, chosen_variant: int) -> void:
	if character_index != index:
		_enter.value = 0.0
		_enter.velocity = 0.0
	index = character_index
	var base := Game.character(index)
	has_alternate = base.get("alternate") is Dictionary
	alternate_open = has_alternate and Game.alternate_unlocked(index)
	variant = chosen_variant if alternate_open else 0
	# Web: {...base, ...base.alternate, name: base.name}.
	data = base.duplicate()
	if variant == 1:
		data.merge(base.alternate, true)
		data["name"] = base.get("name", "")
	locked = not Game.unlocked(index)
	level = Game.remembered_level(index)
	_build_loadout()
	_build_relic()
	for i in 2:
		var b := variant_buttons[i]
		b.visible = has_alternate
		b.text = "Standard" if i == 0 else str(base.get("alternate", {}).get("name", "")) if has_alternate else ""
		b.active = i == variant
		b.disabled = i == 1 and not alternate_open
	var unlock := DisplayNames.of(Game.unlock_text(index))
	start_button.text = (unlock if unlock != "" else "LOCKED") if locked else "START RUN"
	start_button.disabled = locked

func _build_loadout() -> void:
	packs = []
	if not (data.get("copycat", false) or data.get("engine_deck", false) or data.get("random_packs", false)):
		var p = data.get("starting_packs")
		if p is Array and not p.is_empty():
			packs = p
		else:
			packs = [data.get("pack"), data.get("pack"), data.get("pack"), data.get("pack")]
	cards = []
	for n in data.get("cards", []):
		var card := Game.card_named(str(n))
		if not card.is_empty():
			cards.append(Game.card_texture(int(card.id)))

func _build_relic() -> void:
	var relic := str(data.get("starting_relic", "none"))
	var row: Array = Game.content.get("artifacts", {}).get(relic, [])
	match relic:
		"random":
			relic_name = "Random relic"
			relic_text = "A different relic is rolled for each new run."
		"random_archetype":
			relic_name = "Random archetype relic"
			relic_text = "Start with a random relic that adds cards from an archetype to shop stock."
		"random_pack_archetype":
			relic_name = "Random archetype relic"
			relic_text = "Start with 4 copies of one random character pack and a relic for an archetype in that pack."
		"none":
			relic_name = "No relic"
			relic_text = "The Dueling Engine starts with no relic."
		_:
			relic_name = str(row[0]) if row.size() > 0 else ""
			relic_text = str(row[2]) if row.size() > 2 else ""
	relic_art = null
	var info = Game.content.get("artifactInfo", {}).get(relic) if relic != "none" else null
	if info is Dictionary:
		var art := str(info.get("art", ""))
		# ui-art.js relicImage: file names with an extension as they are, card ids as <id>.jpg.
		if art.ends_with(".png") or art.ends_with(".svg"):
			relic_art = Backend.texture("assets/relics/" + art)
		else:
			relic_art = Backend.texture("assets/relics/%d.jpg" % int(float(art)))
	elif relic != "none":
		relic_art = Backend.texture("assets/card-back.jpg")

func _process(dt: float) -> void:
	_t += dt
	_enter.target = 1.0
	_enter.step(dt)
	queue_redraw()

func _draw() -> void:
	var f := UIKit.font("display")
	draw_string(f, Vector2(4, 54), "Choose a duelist", HORIZONTAL_ALIGNMENT_LEFT, -1, 56, UIKit.TEXT)
	# The details sit on a dark card (web aside.char-details) so the small text reads over the backdrop.
	draw_style_box(UIKit.panel(Color(0.02, 0.07, 0.1, 0.78), 18, Color(1, 1, 1, 0.06)), Rect2(-12, HERO.position.y - 12, W + 24, SPECIAL.end.y - HERO.position.y + 12))
	_draw_hero()
	if has_alternate and not alternate_open:
		UIKit.draw_block(self, UIKit.font("text"), Rect2(0, VARIANT_Y + 64, W, 28), "Beat Challenge LVL 2 or LVL -1", UIKit.T_S, UIKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	if data.get("engine_deck", false):
		UIKit.draw_block(self, f, LOADOUT.grow(-20), "All decks are mine!" if variant == 1 else "Your decks are mine!", 64, UIKit.TEXT)
		return
	var loadout := LOADOUT
	if data.get("copycat", false):
		draw_string(f, Vector2(4, loadout.position.y + 26), "BORROWED DECK", HORIZONTAL_ALIGNMENT_LEFT, -1, 37, UIKit.NAME)
		loadout = loadout.grow_side(SIDE_TOP, -34)
	_draw_packs(Rect2(loadout.position, Vector2(230, loadout.size.y)))
	_draw_cards(Rect2(loadout.position.x + 246, loadout.position.y, W - 246, loadout.size.y))
	_draw_relic()
	if data.get("copycat", false):
		UIKit.draw_block(self, UIKit.font("text"), SPECIAL, "Opponent deck + one Copycat. Relics only.", 22, UIKit.MUTED)

func _draw_hero() -> void:
	var r := HERO
	draw_style_box(UIKit.panel(Color("10252f"), 16, Color(1, 1, 1, 0.14)), r)
	var inner := r.grow(-3)
	var bg_path: String = data.get("background", "character-backgrounds/%d.jpg" % index)
	var bg := Backend.texture("assets/" + bg_path)
	if bg:
		PixelArt.region(self, bg, inner, UIKit.cover(bg, inner.size))
	var sprite := Backend.texture("assets/" + str(data.get("sprite", "")))
	var k: float = _enter.value
	var box := Rect2(inner.position + Vector2(40.0 * (1.0 - k), 8), inner.size - Vector2(0, 8))
	# The Duel Links figure as a deliberate waist-up crop ("bust": hair or hat top with a margin down to the waist,
	# under the name bar), else the sprite; clipped to the hero picture: during the entrance the box sits up to 40 px
	# to the right.
	if not DuelistArt.draw(self, data, box, "bust", Color(1, 1, 1, clampf(k, 0.0, 1.0)), inner) and sprite:
		UIKit.draw_clipped(self, sprite, UIKit.contain(sprite, box, 1.0), inner, Color(1, 1, 1, clampf(k, 0.0, 1.0)))
	UIKit.draw_fade(self, Rect2(inner.position.x, inner.end.y - 90, inner.size.x, 90), Color(0.016, 0.063, 0.086, 0.9))
	UIKit.draw_outlined(self, UIKit.font("display"), DisplayNames.of(str(data.get("name", ""))), r.get_center().x, r.end.y - 18, r.size.x - 40, 58, UIKit.TEXT, 24)
	# Challenge level badge (web .level-badge), coloured by level.
	var badge := Rect2(r.end.x - 86, r.position.y + 10, 76, 76)
	var lc := UIKit.level_colors(level, _t)
	draw_style_box(UIKit.panel(lc[0], 10, lc[1]), badge)
	var f := UIKit.font("display")
	var lw := UIKit.font("text").get_string_size("LVL", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
	draw_string(UIKit.font("text"), Vector2(badge.get_center().x - lw / 2.0, badge.position.y + 26), "LVL", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color.WHITE)
	var n := str(level)
	var nw := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
	UIKit.outline_string(self, f, Vector2(badge.get_center().x - nw / 2.0, badge.end.y - 10), n, 37, Color.WHITE, Color(0, 0, 0, 0.6), HORIZONTAL_ALIGNMENT_LEFT, -1)

## Starting packs fanned like cards in a hand (web .draft-pack-fan); without fixed packs a card back and a caption.
func _draw_packs(r: Rect2) -> void:
	if packs.is_empty():
		var caption := "Borrowed deck" if data.get("copycat", false) else ("Victory deck choices" if data.get("engine_deck", false) else "4 random packs")
		var back := Backend.texture("assets/card-back.jpg")
		if back:
			PixelDraw.card(self, back, UIKit.contain(back, Rect2(r.position, r.size - Vector2(0, 40))))
		UIKit.draw_block(self, UIKit.font("text"), Rect2(r.position.x, r.end.y - 36, r.size.x, 36), caption, 22, UIKit.TEXT)
		return
	var h := r.size.y - 14
	var w := h / 2.0
	var mid := (packs.size() - 1) / 2.0
	# The outer packs lean out by their tilt: their top corner reaches w/2·(1−cos a) + h·sin a (+3 shadow) past the
	# pivot column, so the fan is inset by that much on both sides and stays inside its rect (and the details card).
	var outer := mid * 0.07
	var lean := w / 2.0 * (1.0 - cos(outer)) + h * sin(outer) + 3.0
	var step := (r.size.x - w - 2.0 * lean) / maxf(1.0, packs.size() - 1)
	for n in packs.size():
		var tex := Backend.texture("assets/packs/%s.jpg" % str(packs[n]))
		var angle := (n - mid) * 0.07
		var pivot := Vector2(r.position.x + lean + w / 2.0 + n * step, r.end.y - 4)
		draw_set_transform(pivot, angle, Vector2.ONE)
		var dest := Rect2(-w / 2.0, -h, w, h)
		draw_rect(dest.grow(3), Color(0, 0, 0, 0.45))
		if tex:
			PixelDraw.card(self, tex, dest)
		draw_set_transform_matrix(Transform2D.IDENTITY)

## The duelist's signature cards (web .signature-cards).
func _draw_cards(r: Rect2) -> void:
	if cards.is_empty():
		return
	var gap := 10.0
	var w := minf((r.size.x - gap * (cards.size() - 1)) / cards.size(), r.size.y * 288.0 / 420.0)
	var h := w * 420.0 / 288.0
	var x := r.position.x + (r.size.x - (w * cards.size() + gap * (cards.size() - 1))) / 2.0
	for tex in cards:
		var dest := Rect2(x, r.position.y + (r.size.y - h) / 2.0, w, h)
		draw_rect(dest.grow(3), Color(0, 0, 0, 0.45))
		if tex:
			PixelDraw.card(self, tex, dest)
		x += w + gap

func _draw_relic() -> void:
	var r := RELIC
	draw_style_box(UIKit.panel(Color(0.04, 0.12, 0.16, 0.85), 14, Color(1, 1, 1, 0.08)), r)
	var art := Rect2(r.position + Vector2(12, (r.size.y - 120) / 2.0), Vector2(120, 120))
	if relic_art:
		PixelArt.rect(self, relic_art, UIKit.contain(relic_art, art))
	var tx := art.end.x + 16
	var f := UIKit.font("name")
	var ns := UIKit.fit_line(f, relic_name, r.end.x - tx - 14, 30, 18)
	draw_string(f, Vector2(tx, r.position.y + 40), relic_name, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, UIKit.NAME)
	UIKit.draw_block(self, UIKit.font("text"), Rect2(tx, r.position.y + 50, r.end.x - tx - 14, r.size.y - 58), relic_text, 22, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
