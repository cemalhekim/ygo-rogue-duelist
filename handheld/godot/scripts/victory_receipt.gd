class_name VictoryReceipt
extends Modal
## The victory receipt shown again when a run with waiting rewards is resumed from the title (web load-slot →
## go('shop') → showVictoryReceipt): the deck-minimum notice, the coins won, the personal bests and what the coins
## were paid for (DuelResult.reward_rows: hidden feats, rewards, battle bonuses), in two columns paged with LT/RT (desk
## mode: the wheel or the page arrows);
## Continue (A) goes on to the reward slots (web data-do="reward-slots").

const PER_COLUMN := 9
const ROW_H := 42.0

var rows: Array = []
var page := 0
var button: GameButton

func _init() -> void:
	super(Vector2(1400, 900), "")
	rows = DuelResult.reward_rows(ShopRules.run())
	button = GameButton.make("Continue", Vector2(card.size.x / 2.0 - 170, card.size.y - 106), Vector2(340, 72))
	button.tint = UIKit.PRIMARY
	button.font_size = 38
	button.focused = true
	card.add_child(button)
	_update_legend()

func pages() -> int:
	return maxi(1, ceili(rows.size() / float(PER_COLUMN * 2)))

func _update_legend() -> void:
	var list: Array = [["a", "Continue"]]
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page", "mouse:wheel"])
	set_legend(list)

func _process(dt: float) -> void:
	super(dt)
	button.focused = not covered

func draw_card(_time: float) -> void:
	var r := ShopRules.run()
	var df := UIKit.font("display")
	var tf := UIKit.font("text")
	var y := 40.0
	var deck_min := int(RouteRules.num(r.get("last_deck_minimum_increase")))
	if deck_min > 0:
		UIKit.draw_block(card, tf, Rect2(40, y, card.size.x - 80, 34), "Minimum Deck Size +%d" % deck_min, 26, UIKit.NOTICE, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += 38.0
	var total := "+" + RouteRules.thousands(int(r.get("last_gold", 0)))
	var tw := df.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 80).x
	var left := card.size.x / 2.0 - (tw + 76.0) / 2.0
	card.draw_string(df, Vector2(left, y + 72), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, UIKit.COIN)
	var coin := Backend.texture("assets/ui/coins.png")
	if coin:
		PixelArt.rect(card, coin, Rect2(left + tw + 12, y + 12, 64, 64))
	y += 92.0
	var bests: Array = r.get("personal_bests") if r.get("personal_bests") is Array else []
	if not bests.is_empty():
		UIKit.draw_block(card, tf, Rect2(40, y, card.size.x - 80, 32), " · ".join(bests), 24, UIKit.LIT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += 40.0
	var col_w := (card.size.x - 120.0) / 2.0
	var first := page * PER_COLUMN * 2
	for k in range(first, mini(rows.size(), first + PER_COLUMN * 2)):
		var i := k - first
		var row: Dictionary = rows[k]
		var box := Rect2(40 + (i / PER_COLUMN) * (col_w + 40.0), y + (i % PER_COLUMN) * ROW_H, col_w, ROW_H - 4)
		card.draw_rect(box, Color(1, 1, 1, 0.07 if row.header else 0.03))
		var value := "%s%d" % ["+" if int(row.value) > 0 else "", int(row.value)]
		var vw := df.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		card.draw_string(df, Vector2(box.end.x - 10 - vw, box.position.y + 30), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.COIN)
		var label := ("Hidden feat! " if row.secret else "") + str(row.label) + ("  · " + str(row.note) if str(row.note) != "" else "")
		var room := box.size.x - vw - 34.0
		var fs := UIKit.fit_line(tf, label, room, 24 if not row.header else 26, 18)
		var ink := UIKit.LIT if row.secret else (UIKit.TEXT if not row.header else UIKit.COIN)
		card.draw_string(tf, Vector2(box.position.x + 12, box.position.y + 28), label, HORIZONTAL_ALIGNMENT_LEFT, room, fs, ink)
	if pages() > 1:
		page_line(Vector2(card.size.x - 220, card.size.y - 60), page, pages())

func pad_button(name: String) -> void:
	if is_closing():
		return
	match name:
		"a":
			button.punch()
			Sfx.play("press")
			Pad.rumble(0.35, 0.25, 0.1)
			close()
		"lt", "rt":
			var p := page + (1 if name == "rt" else -1)
			if p >= 0 and p < pages():
				page = p
				Sfx.play("tick")
				_update_legend()

## Desk mode: Continue (a click presses it, A) and the page arrows.
func pointer_targets() -> Array:
	if is_closing():
		return []
	return [{"id": "continue", "rect": button.stage_rect()}] + pager_targets()
