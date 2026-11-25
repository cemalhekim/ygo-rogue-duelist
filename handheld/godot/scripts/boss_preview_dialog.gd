class_name BossPreviewDialog
extends Modal
## "Next boss" (web run-progress.js bossPreview, opened from the VICTORIES strip): the boss of the current stretch on its
## background with "Duel n" and its name, then each of its curses once with its count and description, "No curses."
## without any, and "Depends on the curse you take in Duel 1." while the LVL 6 curse is still open. B closes.

var boss: Dictionary
var level := 0

func _init(next: Dictionary, challenge_level: int) -> void:
	boss = next
	level = challenge_level
	# As tall as its curse rows need (one row for "No curses.").
	var rows := maxi(1, Curses.stacks(next.curses).size())
	super(Vector2(1100, minf(980.0, 400.0 + rows * 130.0 + (60.0 if next.pending else 0.0))), "Next boss")
	legend_entries = [["b", "Close"]]

func draw_card(_time: float) -> void:
	var i := int(boss.opponent)
	var c := Game.character(i)
	var hero := Rect2(50, 96, card.size.x - 100, 250)
	var bg := Backend.texture(RouteRules.background(i))
	if bg:
		PixelArt.region(card, bg, hero, UIKit.cover(bg, hero.size))
	var sprite := Backend.texture("assets/" + str(c.get("sprite", "")))
	var fig_box := Rect2(hero.position + Vector2(20, 10), Vector2(300, hero.size.y - 20))
	if not DuelistArt.draw(card, c, fig_box, "head", Color.WHITE, hero) and sprite:
		PixelArt.rect(card, sprite, UIKit.contain(sprite, fig_box, 1.0))
	card.draw_rect(Rect2(hero.position.x + 340, hero.position.y, hero.size.x - 340, hero.size.y), Color(0.02, 0.05, 0.08, 0.6))
	card.draw_string(UIKit.font("display"), Vector2(hero.position.x + 360, hero.position.y + 120), "Duel %d" % int(boss.duel), HORIZONTAL_ALIGNMENT_LEFT, -1, 37, UIKit.MUTED)
	UIKit.draw_outlined(card, UIKit.font("display"), DisplayNames.of(str(c.get("name", ""))), hero.position.x + 360 + (hero.size.x - 380) / 2.0, hero.position.y + 190, hero.size.x - 380, 64, Color.WHITE, 28)
	var y := hero.end.y + 24.0
	var tf := UIKit.font("text")
	var stacks := Curses.stacks(boss.curses)
	if stacks.is_empty():
		UIKit.draw_block(card, tf, Rect2(60, y, card.size.x - 120, 50), "No curses.", 28, UIKit.MUTED)
		y += 60.0
	var room := card.size.y - y - (90.0 if boss.pending else 30.0)
	var row_h := minf(130.0, room / maxf(1.0, stacks.size()))
	for s in stacks:
		var icon := Backend.texture(Curses.icon(str(s.key)))
		var ib := Rect2(70, y + 8, 56, 56)
		card.draw_style_box(UIKit.panel(Color("49192bd9"), 8, Color("dc879a")), ib)
		if icon:
			PixelArt.rect(card, icon, ib.grow(-8))
		var title := Curses.name(str(s.key)) + (" ×%d" % int(s.count) if int(s.count) > 1 else "")
		card.draw_string(UIKit.font("name"), Vector2(150, y + 36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.fit_line(UIKit.font("name"), title, card.size.x - 220, 30, 18), Color("ffd7df"))
		UIKit.draw_block(card, tf, Rect2(150, y + 44, card.size.x - 220, row_h - 50), Curses.description(str(s.key), level), 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true, 18)
		y += row_h
	if boss.pending:
		UIKit.draw_block(card, tf, Rect2(60, card.size.y - 80, card.size.x - 120, 44), "Depends on the curse you take in Duel 1.", 24, UIKit.MUTED)
