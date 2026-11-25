class_name CoinBreakdown
extends Modal
## "Victory coin breakdown" (web reward-details → victoryRewardsMarkup): what the last victory paid for — hidden feats,
## the ordinary rewards with their notes, then "Battle bonuses" with their total and each bonus — in two columns, paged
## with LT/RT when they do not fit. B closes.

const PER_COLUMN := 14
const ROW_H := 44.0

var rows: Array = []
var page := 0

func _init() -> void:
	super(Vector2(1500, 860), "Victory coin breakdown")
	rows = DuelResult.reward_rows(ShopRules.run())
	_update_legend()

func pages() -> int:
	return maxi(1, ceili(rows.size() / float(PER_COLUMN * 2)))

func _update_legend() -> void:
	var list: Array = []
	var paging: Array = []
	if page > 0:
		paging.append("lt")
	if page < pages() - 1:
		paging.append("rt")
	if not paging.is_empty():
		list.append([paging, "Page"])
	list.append(["b", "Close"])
	set_legend(list)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	var df := UIKit.font("display")
	if rows.is_empty():
		UIKit.draw_block(card, tf, Rect2(60, 200, card.size.x - 120, 200), "No coins this duel.", 30, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		return
	var col_w := (card.size.x - 120.0 - 40.0) / 2.0
	var first := page * PER_COLUMN * 2
	for k in range(first, mini(rows.size(), first + PER_COLUMN * 2)):
		var i := k - first
		var r: Dictionary = rows[k]
		var box := Rect2(60 + (i / PER_COLUMN) * (col_w + 40.0), 110 + (i % PER_COLUMN) * ROW_H, col_w, ROW_H - 4)
		card.draw_rect(box, Color(1, 1, 1, 0.07 if r.header else 0.03))
		var value := "%s%d" % ["+" if int(r.value) > 0 else "", int(r.value)]
		var vw := df.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		card.draw_string(df, Vector2(box.end.x - 10 - vw, box.position.y + 31), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("ffe08a"))
		var label := ("Hidden feat! " if r.secret else "") + str(r.label) + ("  · " + str(r.note) if str(r.note) != "" else "")
		var room := box.size.x - vw - 34.0
		var fs := UIKit.fit_line(tf, label, room, 24 if not r.header else 26, 18)
		var ink := Color("8ff3ff") if r.secret else (UIKit.TEXT if not r.header else Color("ffe08a"))
		card.draw_string(tf, Vector2(box.position.x + 12, box.position.y + 29), label, HORIZONTAL_ALIGNMENT_LEFT, room, fs, ink)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(df, Vector2(card.size.x - 220, card.size.y - 30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UIKit.TEXT)

func pad_button(name: String) -> void:
	if name in ["lt", "rt"]:
		var p := page + (1 if name == "rt" else -1)
		if p >= 0 and p < pages():
			page = p
			Sfx.play("tick")
			_update_legend()
		return
	super(name)
