class_name EncounterCard
extends Control
## One opponent of the route map (web encounter-reveal.js encounterCard): the portrait (or the "?" reveal button with
## its cost), the SHOP BOOST row, the GUARANTEED PACK row ("View contents"), the curse icons, "View deck" with the Deck
## Spyglass, and the Start duel button ("Challenge boss" on a boss round). A row whose reward or pack is missing is
## left out, as in the web. The focusable parts are listed by items(); the route map moves the focus between them.

const PRIMARY := UIKit.PRIMARY
const TIER_BORDER := {1: Color("b87c48"), 2: Color("c5d3df"), 3: Color("e05a7a"), 4: Color("b28be8")}

var opponent := 0
var boss := false
## The focused part ("reveal", "pack", "peek", "start", "curse:<n>") or "" when the focus is elsewhere.
var focus := ""
## A white flash over the portrait (web playPortraitReveal), 0..1.
var flash := 0.0
var appear := Spring.new(0.0, 170.0, 18.0)
var start_button: GameButton
var peek_button: GameButton
var _hero := Rect2()
var _boost := Rect2()
var _pack := Rect2()
var _curses: Array = []
var _reward: Dictionary = {}
var _pack_info: Dictionary = {}
var _curse_keys: Array = []
var _t := 0.0

func setup(i: int, at: Vector2, sz: Vector2, is_boss: bool) -> EncounterCard:
	opponent = i
	boss = is_boss
	position = at
	size = sz
	pivot_offset = sz / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	var r := RouteRules.run()
	var rewards = r.get("route_rewards")
	_reward = rewards.get(str(i), {}) if rewards is Dictionary and rewards.get(str(i)) is Dictionary else {}
	_pack_info = Rarity.pack_info(str(_reward.get("pack", ""))) if not _reward.is_empty() else {}
	var curses = r.get("route_curses")
	_curse_keys = Curses.stacks(curses.get(str(i), [])) if curses is Dictionary and curses.get(str(i)) is Array else []
	_layout()
	return self

## Row heights: the boost label and the pack name may take two lines (the longest, "Quick-Play Spells and Counter
## Traps" and "Legend of Blue Eyes White Dragon", do in a five-column card).
const BOOST_H := 100.0
const PACK_H := 132.0
const ROW_GAP := 12.0
## Buttons sit this far inside their column, so the focused one (grown 6 % with its glow) stays inside the panel.
const BUTTON_INSET := 22.0

func _layout() -> void:
	var pad := 16.0
	var spy := RouteRules.spyglass(RouteRules.run())
	var rows := 0.0
	if not _reward.is_empty():
		rows += BOOST_H + ROW_GAP
	if not _pack_info.is_empty():
		rows += PACK_H + ROW_GAP
	if not _curse_keys.is_empty():
		rows += 78.0
	if spy:
		rows += 78.0
	var start_h := 84.0
	var foot := start_h + BUTTON_INSET
	# Ordinary rounds stack everything in a column; a boss sits beside its rows (web .page.boss landscape grid), with a
	# gap wide enough that the focused button's frame stays clear of the portrait's border.
	var col := Rect2(pad, pad, size.x - pad * 2.0, size.y - pad * 2.0)
	if boss:
		_hero = Rect2(pad, pad, size.x * 0.5 - pad - 20.0, size.y - pad * 2.0)
		col = Rect2(size.x * 0.5 + 20.0, pad, size.x * 0.5 - pad - 20.0, size.y - pad * 2.0)
	else:
		_hero = Rect2(pad, pad, col.size.x, minf(col.size.y - foot - 14.0 - rows, 400.0))
	var y := _hero.end.y + 14.0 if not boss else col.position.y + maxf(0.0, (col.size.y - foot - 14.0 - rows) / 2.0)
	var inner := col.size.x
	var x0 := col.position.x
	if not _reward.is_empty():
		_boost = Rect2(x0, y, inner, BOOST_H)
		y += BOOST_H + ROW_GAP
	if not _pack_info.is_empty():
		_pack = Rect2(x0, y, inner, PACK_H)
		y += PACK_H + ROW_GAP
	_curses.clear()
	if not _curse_keys.is_empty():
		var n := _curse_keys.size()
		var s := 60.0
		var gap := 10.0
		var x := x0 + (inner - (n * s + (n - 1) * gap)) / 2.0
		for k in n:
			_curses.append(Rect2(x + k * (s + gap), y + 4, s, s))
		y += 78.0
	var bx := x0 + BUTTON_INSET
	var bw := inner - BUTTON_INSET * 2.0
	if spy:
		peek_button = GameButton.make("View deck", Vector2(bx, y), Vector2(bw, 64))
		peek_button.font_size = 32
		add_child(peek_button)
		y += 78.0
	start_button = GameButton.make("Challenge boss" if boss else "Start duel", Vector2(bx, col.end.y - foot), Vector2(bw, start_h))
	start_button.font_size = 44
	start_button.tint = PRIMARY
	add_child(start_button)

## The focusable parts in map coordinates: [{key, rect}] in reading order.
func items() -> Array:
	var out: Array = []
	if not RouteRules.revealed(RouteRules.run(), opponent):
		out.append({"key": "reveal", "rect": _map(_hero)})
	if not _pack_info.is_empty():
		out.append({"key": "pack", "rect": _map(_pack)})
	for k in _curses.size():
		out.append({"key": "curse:%d" % k, "rect": _map(_curses[k])})
	if peek_button:
		out.append({"key": "peek", "rect": _map(Rect2(peek_button.position, peek_button.size))})
	out.append({"key": "start", "rect": _map(Rect2(start_button.position, start_button.size))})
	return out

func _map(r: Rect2) -> Rect2:
	return Rect2(position + r.position, r.size)

func pack_id() -> String:
	return str(_pack_info.get("id", ""))

func curse(k: int) -> Dictionary:
	return _curse_keys[k] if k >= 0 and k < _curse_keys.size() else {}

func hero_rect() -> Rect2:
	return _hero

## The reveal is possible (enough coins or LP); a greyed "?" is still focusable to show what it costs.
func can_reveal() -> bool:
	return bool(RouteRules.reveal_cost(RouteRules.run()).can)

func set_focus(key: String) -> void:
	focus = key
	start_button.focused = key == "start"
	if peek_button:
		peek_button.focused = key == "peek"

func _process(dt: float) -> void:
	_t += dt
	appear.step(dt)
	var a := clampf(appear.value, 0.0, 1.0)
	modulate.a = a
	scale = Vector2.ONE * lerpf(0.94, 1.0, a)
	queue_redraw()

func _draw() -> void:
	draw_style_box(UIKit.panel(Color("122934e8"), 14, Color("628994")), Rect2(Vector2.ZERO, size))
	var r := RouteRules.run()
	if RouteRules.revealed(r, opponent):
		_draw_hero(r)
	else:
		_draw_mystery(r)
	if not _reward.is_empty():
		_draw_boost()
	if not _pack_info.is_empty():
		_draw_pack()
	for k in _curses.size():
		_draw_curse(k)
	if flash > 0.0:
		draw_style_box(_fill(Color(1, 1, 1, flash), 10), _hero)
	if focus == "reveal":
		UIKit.draw_focus(self, _hero, 10, _t)
	elif focus == "pack":
		UIKit.draw_focus(self, _pack, 8, _t)
	elif focus.begins_with("curse:"):
		UIKit.draw_focus(self, _curses[int(focus.substr(6))], 8, _t)

func _fill(c: Color, radius: int) -> PixelBox:
	var s := PixelBox.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s

## Background, the duelist standing on it, the name at the foot, the tier border (web .encounter-hero[data-tier]).
func _draw_hero(r: Dictionary) -> void:
	var c := Game.character(opponent)
	var bg := Backend.texture(RouteRules.background(opponent))
	if bg:
		PixelArt.region(self, bg, _hero, UIKit.cover(bg, _hero.size))
	else:
		draw_rect(_hero, Color("1b2a38"))
	var sprite := Backend.texture("assets/" + str(c.get("sprite", "")))
	var fig_box := Rect2(_hero.position + Vector2(8, 8), _hero.size - Vector2(16, 40))
	# The head stays above the name written over the hero's foot (its fade is 110 px tall).
	if not DuelistArt.draw(self, c, fig_box, "head", Color.WHITE, Rect2(), clampf(78.0 / fig_box.size.y, 0.0, 0.6)) and sprite:
		PixelArt.rect(self, sprite, UIKit.contain(sprite, fig_box, 1.0))
	UIKit.draw_fade(self, Rect2(_hero.position.x, _hero.end.y - 110, _hero.size.x, 110), Color(0.02, 0.05, 0.08, 0.9))
	# One outlined line; a name too long for one line at 24 px ("Yami Bakura First LP switch Dama") takes two.
	var d := UIKit.font("display")
	var title := DisplayNames.of(str(c.get("name", "")))
	if d.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x <= _hero.size.x - 30:
		UIKit.draw_outlined(self, d, title, _hero.get_center().x, _hero.end.y - 18, _hero.size.x - 30, 56 if boss else 46, Color.WHITE, 24)
	else:
		UIKit.draw_block(self, d, Rect2(_hero.position.x + 15, _hero.end.y - 86, _hero.size.x - 30, 76), title, 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, false, 22)
	if RouteRules.collector(r, opponent):
		var tag := Rect2(_hero.end.x - 70, _hero.position.y + 12, 58, 34)
		draw_style_box(_fill(Color("b0306a"), 6), tag)
		UIKit.draw_block(self, UIKit.font("display"), tag, "UC", 28, Color.WHITE)
	_draw_tier(_hero, RouteRules.tier(r))

func _draw_tier(rect: Rect2, t: int) -> void:
	var sb := PixelBox.new()
	sb.draw_center = false
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(5 if t == 4 else (4 if t == 2 else 3))
	sb.border_color = TIER_BORDER.get(t, TIER_BORDER[1])
	sb.anti_aliasing = true
	draw_style_box(sb, rect)
	if t == 3:
		var inner := PixelBox.new()
		inner.draw_center = false
		inner.set_corner_radius_all(6)
		inner.set_border_width_all(1)
		inner.border_color = Color("8a2a44")
		draw_style_box(inner, rect.grow(-7))

## The unknown opponent: "?" on a dark blue glow, the cost on the frame (web .encounter-mystery .reveal-cost).
func _draw_mystery(r: Dictionary) -> void:
	var cost := RouteRules.reveal_cost(r)
	var dim := 1.0 if cost.can else 0.65
	draw_style_box(_fill(Color("0a1020"), 10), _hero)
	var c := _hero.get_center()
	for k in 6:
		var rad := minf(_hero.size.x, _hero.size.y) * (0.48 - k * 0.07)
		PixelDraw.disc(self, c, rad, Color(Color("384764"), 0.18 * dim))
	var big := UIKit.font("name")
	var fs := UIKit.size(big, minf(_hero.size.y * 0.5, 160.0))
	var qw := big.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(big, Vector2(c.x - qw / 2.0, c.y + fs * 0.3), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIKit.MUTED, dim))
	UIKit.draw_fade(self, Rect2(_hero.position.x, _hero.end.y - 80, _hero.size.x, 80), Color(0.02, 0.06, 0.1, 0.85))
	# REVEAL · [coin] 15 (or the LP icon and amount under Blood Toll, or Free).
	var f := UIKit.font("display")
	var label := "REVEAL · "
	var amount := RouteRules.cost_text(cost)
	var icon: Texture2D = null
	if int(cost.amount) != 0:
		icon = Backend.texture("assets/icons/yugipedia/genres-reduce-life-points.png" if cost.unit == "LP" else "assets/ui/coins.png")
	var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
	var aw := f.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
	var iw := 34.0 if icon else 0.0
	var x := c.x - (lw + iw + aw) / 2.0
	var base := _hero.end.y - 22.0
	var ink := Color(UIKit.NAME if cost.can else UIKit.MUTED, dim)
	draw_string(f, Vector2(x, base), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, ink)
	if icon:
		PixelArt.rect(self, icon, Rect2(x + lw, base - 27, 28, 28), Color(1, 1, 1, dim))
	draw_string(f, Vector2(x + lw + iw, base), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, ink)
	var border := PixelBox.new()
	border.draw_center = false
	border.set_corner_radius_all(10)
	border.set_border_width_all(2)
	border.border_color = Color(Color("72829d"), 0.6)
	draw_style_box(border, _hero)

## SHOP BOOST and its label beside the boost's icon (web .reward); the label wraps to a second line when it must.
func _draw_boost() -> void:
	var icon := Backend.texture(RouteRules.boost_icon(str(_reward.get("key", ""))))
	var ib := Rect2(_boost.position + Vector2(6, 20), Vector2(48, 60))
	if icon:
		PixelArt.rect(self, icon, UIKit.contain(icon, ib))
	var tx := Rect2(_boost.position.x + 68, _boost.position.y, _boost.size.x - 72, _boost.size.y)
	draw_string(UIKit.font("text"), Vector2(tx.position.x, tx.position.y + 28), "SHOP BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED)
	UIKit.draw_block(self, UIKit.font("text"), Rect2(tx.position.x, tx.position.y + 34, tx.size.x, tx.size.y - 36), str(_reward.get("label", "")), 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true, 18)

## The guaranteed pack: its picture, GUARANTEED PACK, the name (★ when it is a favourite) and "View contents".
func _draw_pack() -> void:
	draw_style_box(UIKit.panel(Color("102a344d"), 8, Color("628994")), _pack)
	var tex := Backend.texture("assets/packs/%s.jpg" % pack_id())
	var ib := Rect2(_pack.position + Vector2(8, 8), Vector2(62, _pack.size.y - 16))
	if tex:
		PixelArt.rect(self, tex, UIKit.contain(tex, ib))
	var x := ib.end.x + 14
	var w := _pack.end.x - x - 10
	draw_string(UIKit.font("text"), Vector2(x, _pack.position.y + 32), "GUARANTEED PACK", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, UIKit.MUTED)
	var name := str(_pack_info.get("name", "")) + (" ★" if PackFacts.favourite(pack_id()) else "")
	UIKit.draw_block(self, UIKit.font("text"), Rect2(x, _pack.position.y + 40, w, 56), name, 26, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true, 18)
	draw_string(UIKit.font("text"), Vector2(x, _pack.position.y + 120), "View contents", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.NAME)

## A curse icon with its ×N badge (web .curse-icon).
func _draw_curse(k: int) -> void:
	var rect: Rect2 = _curses[k]
	var s: Dictionary = _curse_keys[k]
	draw_style_box(UIKit.panel(Color("49192bd9"), 8, Color("dc879a")), rect)
	var icon := Backend.texture(Curses.icon(str(s.key)))
	if icon:
		PixelArt.rect(self, icon, rect.grow(-9))
	if int(s.count) > 1:
		var t := "×%d" % int(s.count)
		var f := UIKit.font("display")
		var tw := UIKit.font("text").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x
		var b := Rect2(rect.end.x - tw - 6, rect.end.y - 20, tw + 10, 26)
		draw_style_box(_fill(Color("1b0d14"), 6), b)
		draw_string(UIKit.font("text"), Vector2(b.position.x + 5, b.end.y - 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color("ffd7df"))
