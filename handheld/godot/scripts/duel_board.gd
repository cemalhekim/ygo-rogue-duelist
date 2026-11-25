class_name DuelBoard
extends Control
## The duel mat (web renderDuel .mat: a 9 x 5 grid). Opponent across the table with their zones reversed: Deck and
## Extra Deck on row 1, Graveyard / Banished / Field Zone on row 2, their Spell & Trap Zones on row 1 and Monster
## Zones on row 2 (columns 7 to 3); the phase bar on row 3; your Monster Zones on row 4 and Spell & Trap Zones on row 5
## (columns 3 to 7), your Field Zone, Extra Deck, Graveyard, Banished and Deck around them. Cards on the field are
## DuelCard nodes (they can travel); the zone frames, piles and phase bar are drawn here, and only redrawn when the
## duel changes.

const COL0 := 470.0
const CELL := Vector2(140, 132)
const GAP_X := 22.0
## Top of each of the five rows; row 3 is the thin phase row.
const ROW_Y := [148.0, 286.0, 424.0, 474.0, 612.0]
const PHASE_ROW_H := 44.0
## The mat's centre (columns 1-9, rows 1-5): every effect, dialog and the shake pivot derive from it.
static var CENTER := Vector2(COL0 + (9 * CELL.x + 8 * GAP_X) / 2.0, (ROW_Y[0] + ROW_Y[4] + CELL.y) / 2.0)
## The field: the stage right of the card panel (x 460 on, 10 px left of the mat's first column). Effects, their clips
## and the dimming of the field windows keep to it.
static var FIELD := Rect2(COL0 - 10.0, 0.0, 1920.0 - (COL0 - 10.0), 1080.0)
## The centre of your two rows (Monster and Spell & Trap Zones).
static var OWN_CENTER := Vector2(CENTER.x, (ROW_Y[3] + ROW_Y[4] + CELL.y) / 2.0)
## Phase pill label: Pixelify at 22 has a 14-px cap (7 font pixels of 2 px); padding above and below it.
const PILL_CAP := 14.0
const PILL_PAD := 7.0
const PHASES := [[1, "DP"], [2, "SP"], [4, "MP1"], [8, "BP"], [256, "MP2"], [512, "EP"]]
const PILE_NAMES := {"deck": "Deck", "extra": "Extra", "grave": "Graveyard", "banished": "Banished"}
## [player, kind, col, row] (web pile(...) calls).
const PILES := [[1, "deck", 2, 1], [1, "extra", 8, 1], [1, "grave", 2, 2], [1, "banished", 1, 2], [0, "extra", 2, 5], [0, "grave", 8, 4], [0, "banished", 9, 4], [0, "deck", 8, 5]]

var session: DuelSession
## "p:loc:seq" -> DuelCard
var cards := {}
var layer: Node2D
var _pile_tex := {}
## What each pile shows: {"<p><kind>": {count, top}}. Read from the snapshot at refresh; while cues play, cards leave
## and land one by one (take_pile / land_pile), so a pile never shows a card that is still in the air.
var _piles := {}
## Your piles holding a card with an action now ("0grave": true): they carry the "can act" rim.
var pile_glow := {}
## The lit phase; a phase cue lights the next one before the snapshot is read again.
var shown_phase := 0
## Hand & Deck Warnings (JuiceWarnings): your Deck's count is amber at "warn", red at "danger" / "critical".
var deck_warn := "":
	set(v):
		if v != deck_warn:
			deck_warn = v
			queue_redraw()

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer = Node2D.new()
	add_child(layer)

static func cell(col: int, row: int) -> Rect2:
	var h: float = PHASE_ROW_H if row == 3 else CELL.y
	return Rect2(COL0 + (col - 1) * (CELL.x + GAP_X), ROW_Y[row - 1], CELL.x, h)

## The grid cell of a zone (web zone(...) calls): Monster Zones and Spell & Trap Zones 0-4, Field Zone 5.
static func zone_rect(p: int, loc: int, seq: int) -> Rect2:
	if loc == DuelSession.SZONE and seq == 5:
		return cell(8, 2) if p == 1 else cell(2, 4)
	var col := 7 - seq if p == 1 else seq + 3
	var row := (1 if loc == DuelSession.SZONE else 2) if p == 1 else (4 if loc == DuelSession.MZONE else 5)
	return cell(col, row)

static func pile_rect(p: int, kind: String) -> Rect2:
	for e in PILES:
		if e[0] == p and e[1] == kind:
			return cell(e[2], e[3])
	return Rect2()

static func phase_rect(i: int) -> Rect2:
	var bar := Rect2(cell(3, 3).position, Vector2(cell(7, 3).end.x - cell(3, 3).position.x, PHASE_ROW_H))
	var w := floorf((bar.size.x - 5 * 6.0) / 6.0)
	# As tall as the label's cap plus even padding, centred in its row, so the focus frame (UIKit.FOCUS_REACH) stays
	# clear of the stat labels above.
	var h := PILL_CAP + 2 * PILL_PAD
	return Rect2(bar.position.x + i * (w + 6.0), bar.position.y + floorf((PHASE_ROW_H - h) / 2.0), w, h)

## Builds, updates and removes the field's card nodes from the session's snapshot. `entering`: new cards appear in
## place (the screen's entrance) instead of popping in.
func refresh(entering: bool = false) -> void:
	var seen := {}
	for p in 2:
		for loc in [DuelSession.MZONE, DuelSession.SZONE]:
			for seq in (5 if loc == DuelSession.MZONE else 6):
				var c := session.at(p, loc, seq)
				if c.is_empty():
					continue
				var key := "%d:%d:%d" % [p, loc, seq]
				seen[key] = true
				var node: DuelCard = cards.get(key)
				var r := zone_rect(p, loc, seq)
				if node == null:
					node = DuelCard.new()
					cards[key] = node
					layer.add_child(node)
					node.snap_to(r.get_center(), r.size)
					node.scl.value = 0.6 if not entering else 1.0
					node.fade.value = 0.0
				var fresh := not node.has_meta("placed")
				node.set_meta("placed", true)
				node.move_to(r.get_center(), r.size)
				node.z_index = 0
				_dress(node, c, p, loc, seq)
				# A card that first appears already lies in its position; only a change of position turns it.
				if fresh:
					node.turn.value = node.turn.target
	for key in cards.keys():
		if not seen.has(key):
			var gone: DuelCard = cards[key]
			cards.erase(key)
			gone.vanish()
	_piles.clear()
	for e in PILES:
		_piles[str(e[0]) + str(e[1])] = {"count": session.pile_count(int(e[0]), str(e[1])), "top": pile_top(int(e[0]), str(e[1]))}
	_pile_tex.clear()
	shown_phase = int(session.snap.get("phase", 0))
	queue_redraw()

## A field card leaves its zone to travel (web MOVE from a Monster or Spell & Trap Zone); null when no node is there.
func take(p: int, loc: int, seq: int) -> DuelCard:
	var key := "%d:%d:%d" % [p, loc, seq]
	var node: DuelCard = cards.get(key)
	cards.erase(key)
	return node

## A travelling card lands on a zone: it flies there from where it is, face up or down and turned as the cue says.
func put(node: DuelCard, p: int, loc: int, seq: int) -> void:
	var key := "%d:%d:%d" % [p, loc, seq]
	var old: DuelCard = cards.get(key)
	if old != null and old != node:
		old.vanish()
	if node.get_parent() != layer:
		node.reparent(layer, true)
	cards[key] = node
	node.set_meta("placed", true)
	node.z_index = 10
	node.stats = {}
	node.chips = []
	node.sword = false
	node.glow = false
	var r := zone_rect(p, loc, seq)
	node.move_to(r.get_center(), r.size)
	node.set_focused(false)
	node.mark_dirty()

## The count a pile shows now (it follows cards landing and leaving while cues play).
func pile_count_shown(p: int, kind: String) -> int:
	return int(_piles.get(str(p) + kind, {}).get("count", 0))

func node_at(p: int, loc: int, seq: int) -> DuelCard:
	return cards.get("%d:%d:%d" % [p, loc, seq])

## A card leaves a pile: one fewer, and the pile shows the snapshot's top from now on.
func take_pile(p: int, kind: String) -> void:
	var k := str(p) + kind
	if not _piles.has(k):
		return
	_piles[k].count = maxi(0, int(_piles[k].count) - 1)
	_piles[k].top = pile_top(p, kind) if int(_piles[k].count) > 0 else 0
	_pile_tex.erase(k)
	queue_redraw()

## A card lands on a pile: one more, its face on top when the pile shows it (`code` 0: a back).
func land_pile(p: int, kind: String, code: int) -> void:
	var k := str(p) + kind
	if not _piles.has(k):
		return
	_piles[k].count = int(_piles[k].count) + 1
	_piles[k].top = code if kind in ["grave", "banished"] else 0
	_pile_tex.erase(k)
	queue_redraw()

func show_phase(phase: int) -> void:
	shown_phase = phase
	queue_redraw()

func _dress(node: DuelCard, c: Dictionary, p: int, loc: int, seq: int) -> void:
	var up := DuelSession.face_up(c)
	node.set_face(int(c.get("code", 0)), up, DuelLook.back_for(int(c.get("owner", p)) if c.get("owner") != null else p))
	var mon := loc == DuelSession.MZONE
	node.set_sideways(mon and DuelSession.defense(c))
	var base: Dictionary = Game.card(int(c.get("code", 0)))
	node.stats = {}
	node.chips = []
	node.level_note = 0
	if up and mon:
		node.stats = {"attack": int(c.get("attack", 0)), "defense": int(c.get("defense", 0)), "base_attack": int(base.get("atk", c.get("attack", 0)))}
	# web zone(): the Level change shows on every monster you know (known && mon), your own Set ones included.
	var lvl := int(c.get("level", 0))
	if mon and (up or p == 0) and lvl >= 1 and int(base.get("level", 0)) >= 1 and lvl != int(base.get("level", 0)):
		node.level_note = lvl
	if up:
		node.chips = counter_chips(c)
	node.sword = can_attack(p, seq) if mon else false
	node.fade.target = 1.0
	node.scl.target = 1.0
	node.mark_dirty()

## web cardCountersMarkup: the turns a card has counted (◷) and its Spell Counters (✦).
static func counter_chips(c: Dictionary) -> Array:
	var out: Array = []
	if c.get("turnCount") != null:
		out.append("◷ %d" % int(c.turnCount))
	var spell := 0
	var raw = c.get("counters", {})
	if raw is Dictionary:
		spell = int(raw.get("1", 0))
	elif raw is Array:
		for x in raw:
			if x is Dictionary and int(x.get("type", x.get("counter_type", 0))) == 1:
				spell += int(x.get("count", x.get("counter_count", 0)))
	if spell > 0:
		out.append("✦ %d" % spell)
	return out

## web zone(): the sword on a monster that can attack now (its attack is among the battle prompt's choices).
func can_attack(p: int, seq: int) -> bool:
	var m := session.pending()
	if p != 0 or int(m.get("player", -1)) != 0:
		return false
	for a in m.get("attacks", []):
		if a is Dictionary and int(a.get("sequence", -1)) == seq and int(a.get("controller", 0)) == 0:
			return true
	return false

## web pile(): the Deck shows a revealed top card, else its back; the Graveyard its top card; Banished its top card
## when face up; the Extra Deck its back. Nothing for an empty pile.
func _pile_image(p: int, kind: String) -> String:
	var state: Dictionary = _piles.get(str(p) + kind, {})
	if int(state.get("count", 0)) == 0:
		return ""
	var shown := int(state.get("top", 0))
	return Game.card_image(shown) if shown > 0 else DuelLook.back_for(p)

## The code of the pile's visible top card, 0 when it is hidden.
func pile_top(p: int, kind: String) -> int:
	if kind == "deck":
		var top = session.side(p).get("deckTop")
		return int(top) if top != null else 0
	if kind == "extra":
		return 0
	var list := session.pile_cards(p, kind)
	if list.is_empty():
		return 0
	var top: Dictionary = list[-1]
	return int(top.get("code", 0)) if kind == "grave" or DuelSession.face_up(top) else 0

func _draw() -> void:
	if session == null or session.snap.is_empty():
		return
	for p in 2:
		var locked := int(session.side(p).get("locked", 0))
		for loc in [DuelSession.MZONE, DuelSession.SZONE]:
			for seq in (5 if loc == DuelSession.MZONE else 6):
				var r := zone_rect(p, loc, seq)
				# web .zone[data-fx-power]: a burning monster's zone turns see-through, so its flame shows round the card.
				var burning: DuelCard = cards.get("%d:%d:%d" % [p, loc, seq])
				if burning == null or burning.power == 0:
					_draw_zone_frame(r, p)
				# The web's empty Field Zone icon (assets/icons/field-spell-placeholder.png) is not shipped, so it shows
				# an empty frame there too.
				var empty := session.at(p, loc, seq).is_empty()
				var bit := seq if loc == DuelSession.MZONE else 8 + seq
				if empty and (locked >> bit) & 1:
					_draw_cross(r.grow(-r.size.x * 0.08))
	for e in PILES:
		_draw_pile(int(e[0]), str(e[1]))
	_draw_phases()

func _draw_zone_frame(r: Rect2, p: int) -> void:
	var sb := PixelBox.new()
	sb.bg_color = Color("062b36b3")
	sb.set_corner_radius_all(5)
	sb.set_border_width_all(2)
	sb.border_color = Color("9ac2b4") if p == 1 else Color("a3afaa")
	sb.border_color.a = 0.7
	draw_style_box(sb, r)

## web .locked-zone: a red cross.
func _draw_cross(r: Rect2) -> void:
	var c := Color("e05a5a", 0.85)
	PixelDraw.line(self, r.position, r.end, c, 1)
	PixelDraw.line(self, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), c, 1)

func _draw_pile(p: int, kind: String) -> void:
	var r := pile_rect(p, kind)
	var sb := PixelBox.new()
	sb.bg_color = Color("062b36b3")
	sb.set_corner_radius_all(5)
	sb.set_border_width_all(2)
	sb.border_color = Color("5f8796")
	draw_style_box(sb, r)
	var pk := str(p) + kind
	if pile_glow.get(pk, false):
		var rim := PixelBox.new()
		rim.bg_color = Color(0, 0, 0, 0)
		rim.set_corner_radius_all(6)
		rim.set_border_width_all(3)
		rim.border_color = UIKit.CURRENT_EDGE
		rim.shadow_color = Color(UIKit.CURRENT_EDGE, 0.75)
		rim.shadow_size = 10
		draw_style_box(rim, r.grow(2.0))
	if not _pile_tex.has(pk):
		var path := _pile_image(p, kind)
		_pile_tex[pk] = Backend.texture(path) if path != "" else null
	var tex: Texture2D = _pile_tex.get(pk)
	var count := int(_piles.get(pk, {}).get("count", 0))
	if tex:
		var w := minf(r.size.x, r.size.y / DuelCard.RATIO)
		var pic := Rect2(r.get_center() - Vector2(w, w * DuelCard.RATIO) / 2.0, Vector2(w, w * DuelCard.RATIO))
		# web .zone.pile.stacked: a Deck of more than 10 cards shows its thickness.
		if kind == "deck" and count > 10:
			for k in [2.0 * UIKit.PX, UIKit.PX]:
				PixelDraw.panel(self, Rect2(pic.position + Vector2(k, -k), pic.size), Color(0.05, 0.08, 0.1, 0.95), UIKit.EDGE, 2)
		PixelDraw.card(self, tex, PixelDraw.snap_rect(pic))
	var f := UIKit.font("display")
	var text := str(count)
	var cs := UIKit.fit_line(f, text, r.size.x - 12, UIKit.D_M, UIKit.D_S)
	var w2 := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
	var at := Vector2(r.get_center().x - w2 / 2.0, r.position.y + r.size.y * 0.5 + cs * 0.3)
	var ink := Color.WHITE
	if p == 0 and kind == "deck" and deck_warn != "":
		ink = UIKit.WARN if deck_warn == "warn" else UIKit.BAD
	UIKit.outline_string(self, f, at, text, cs, ink)
	draw_pile_label(self, p, kind)

static func pile_label_rect(p: int, kind: String) -> Rect2:
	var r := pile_rect(p, kind)
	return Rect2(r.position.x, r.end.y - 28, r.size.x, 28)

## A pile's name strip along its cell's bottom edge (the aim layer draws the opponent's again over its arrow).
static func draw_pile_label(ci: CanvasItem, p: int, kind: String) -> void:
	var name: String = PILE_NAMES[kind]
	var strip := pile_label_rect(p, kind)
	ci.draw_rect(strip, Color("03151bdf"))
	var tf := UIKit.font("text")
	var fs := UIKit.fit_line(tf, name, strip.size.x - 6, 20, 18)
	var nw := tf.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(tf, Vector2(strip.get_center().x - nw / 2.0, strip.position.y + 21), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)

## web .phases: DP SP MP1 BP MP2 EP, the current phase lit (the Battle Phase covers its steps 8-128).
func _draw_phases() -> void:
	for i in PHASES.size():
		draw_phase_pill(self, i, PILL_CURRENT if phase_index(shown_phase) == i else PILL_IDLE)

## The bar index of a phase (the Battle Phase covers its steps 8-128), -1 for none.
static func phase_index(phase: int) -> int:
	for i in PHASES.size():
		var n: int = PHASES[i][0]
		if (phase >= 8 and phase < 256) if n == 8 else phase == n:
			return i
	return -1

enum { PILL_IDLE, PILL_CURRENT, PILL_SELECTABLE, PILL_DISABLED }
## [fill, border, ink] per pill state: idle (resting bar), current (teal, dark ink), selectable (while the bar is in
## hand: light edge and ink), disabled (not offered now; ink about 4:1 on its fill).
const PILL_LOOK := [
	[UIKit.PANEL_HI, UIKit.EDGE, UIKit.MUTED],
	[UIKit.CURRENT, UIKit.CURRENT_EDGE, UIKit.INK],
	[UIKit.PANEL_HI, UIKit.TEXT, UIKit.TEXT],
	[UIKit.DISABLED, UIKit.DISABLED_EDGE, Color("8a979e")],
]

## One phase pill: a 1-block pixel panel with its label in the body face at 22 (cap 14 px), the cap centred with even
## padding (the pill is cap + 2 x 7 px tall). Shared by the board and the phase picker (DuelPhaseBar).
static func draw_phase_pill(ci: CanvasItem, i: int, state: int) -> void:
	var r := phase_rect(i)
	var look: Array = PILL_LOOK[state]
	PixelDraw.panel(ci, r, look[0], look[1])
	var f := UIKit.font("text")
	var label: String = PHASES[i][1]
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
	ci.draw_string(f, Vector2(roundf(r.get_center().x - w / 2.0), r.position.y + PILL_PAD + PILL_CAP), label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, look[2])

## The field's focusable places: occupied zones and every pile. [{key, p, loc, seq, pile, rect}]
func items() -> Array:
	var out: Array = []
	for key in cards:
		var parts: PackedStringArray = str(key).split(":")
		var p := int(parts[0])
		var loc := int(parts[1])
		var seq := int(parts[2])
		out.append({"key": "z:" + str(key), "p": p, "loc": loc, "seq": seq, "pile": "", "rect": zone_rect(p, loc, seq)})
	for e in PILES:
		out.append({"key": "p:%d:%s" % [e[0], e[1]], "p": int(e[0]), "loc": 0, "seq": -1, "pile": str(e[1]), "rect": pile_rect(int(e[0]), str(e[1]))})
	return out
