class_name DuelResult
extends Control
## The duel's result screen (web completeDuel's after-duel windows: the victory receipt showVictoryReceipt with
## deckMinimumNotice, the coin total, personal bests and victoryRewardsMarkup's lines; the DEFEAT that leads to the
## run's end), over the dimmed duel. Its head says who won and why (the engine's win reason, or the surrender), the turn
## it ended on and both duelists' LP; a win lists what the coins were paid for: hidden feats ("Hidden feat!"), the
## ordinary rewards with their notes, then "Battle bonuses" with their total and each bonus, in two columns, paged with
## LT / RT when they do not fit. One button: Continue (Try again when the result could not be recorded).

const PANEL := Rect2(300, 60, 1320, 900)
const LIST := Rect2(340, 430, 1240, 400)
const ROW_H := 40.0
const PER_COLUMN := 10
## The web's win-reason texts (victory-reasons.js, keyed by ocgcore's win reason), read from the shipped file.
static var _reasons := {}

## {won, reason, turn, lp: [own, theirs], names: [own, theirs], gold, deck_min, bests: [], rows: [{label, value, note,
## secret, header}], failed: text or "", debug: text or ""}
var data: Dictionary = {}
var page := 0
## The panel: the full one when a win lists rewards, a shorter one for a loss or a note.
var panel := PANEL
## The reward list's top: right under the coin total, lower when personal bests take a line.
var list_top := LIST.position.y
var button: GameButton
var _shown := Spring.new(0.0, 170.0, 19.0)
var _t := 0.0

func _init(result: Dictionary) -> void:
	data = result
	if not (data.get("won", false) and not (data.get("rows", []) as Array).is_empty() and str(data.get("failed", "")) == "" and str(data.get("debug", "")) == ""):
		panel = Rect2(PANEL.position.x, 250, PANEL.size.x, 540)
	if (data.get("bests", []) as Array).is_empty() and panel == PANEL:
		list_top -= 44.0
		panel = Rect2(PANEL.position.x, PANEL.position.y, PANEL.size.x, PANEL.size.y - 44.0)
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button = GameButton.make("Try again" if str(data.get("failed", "")) != "" else "Continue", Vector2(panel.get_center().x - 170, panel.end.y - 96), Vector2(340, 70))
	button.font_size = 36
	button.focused = true
	if not data.get("won", false):
		button.tint = Color("7a2030")
	add_child(button)
	_shown.target = 1.0

## web rewards: the run's last rewards as rows — hidden feats, ordinary rewards, then the battle bonuses under their
## heading with its total (experience-ui.js victoryRewardsMarkup).
static func reward_rows(run: Dictionary) -> Array:
	var bonus_labels: Array = Game.content.get("battleBonusLabels", [])
	var secret: Array = (Game.content.get("secretCoinRules", []) as Array).map(func(r): return str(r.get("label", "")) if r is Dictionary else "")
	var notes: Dictionary = run.get("last_reward_notes", {}) if run.get("last_reward_notes") is Dictionary else {}
	var rewards: Dictionary = run.get("last_rewards", {}) if run.get("last_rewards") is Dictionary else {}
	var hidden: Array = []
	var ordinary: Array = []
	var bonuses: Array = []
	for label in rewards:
		var value := int(rewards[label])
		if value == 0:
			continue
		var n = notes.get(label)
		var note := ""
		if n is Array and n.size() > 0 and n[0]:
			note = str(n[0]) + (" " + str(n[1]) if n.size() > 1 and n[1] else "")
		var row := {"label": str(label), "value": value, "note": note, "secret": false, "header": false}
		if label in secret:
			row.secret = true
			hidden.append(row)
		elif label in bonus_labels:
			bonuses.append(row)
		else:
			ordinary.append(row)
	var out := hidden + ordinary
	if not bonuses.is_empty():
		out.append({"label": "Battle bonuses", "value": bonuses.reduce(func(s, r): return s + int(r.value), 0), "note": "", "secret": false, "header": true})
		out += bonuses
	return out

## victory-reasons.js: `export const victoryReasons={...};` — the object is JSON, parsed once.
static func reasons() -> Dictionary:
	if _reasons.is_empty():
		var text := FileAccess.get_file_as_string(Backend.asset("victory-reasons.js"))
		var at := text.find("{")
		var parsed = JSON.parse_string(text.substr(at, text.rfind("}") - at + 1)) if at >= 0 else null
		_reasons = parsed if parsed is Dictionary else {"_": ""}
	return _reasons

## The web's text for the duel's end: its win reason (a surrender, which ends with no engine result, is reason 0);
## a reason the table does not know shows nothing (the web names none).
static func reason_text(winner: int, fin: Variant) -> String:
	var code := int(fin.get("reason", 0)) if fin is Dictionary else 0
	return str(reasons().get(str(code), ""))

func pages() -> int:
	var rows: Array = data.get("rows", [])
	return maxi(1, ceili(rows.size() / float(PER_COLUMN * 2)))

## LT / RT turn the reward pages. True when the page changed.
func turn(d: int) -> bool:
	var next := clampi(page + d, 0, pages() - 1)
	if next == page:
		return false
	page = next
	return true

func press() -> void:
	button.punch()

func _process(dt: float) -> void:
	_t += dt
	_shown.step(dt)
	var k := clampf(_shown.value, 0.0, 1.0)
	modulate.a = k
	button.position.y = panel.end.y - 96 + (1.0 - k) * 40.0
	queue_redraw()

func _draw() -> void:
	var won: bool = data.get("won", false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.03, 0.05, 0.78))
	draw_style_box(UIKit.panel(Color("0d2029"), 22, Color(1, 1, 1, 0.16) if won else Color("ff6b6b", 0.55)), panel)
	var df := UIKit.font("display")
	var tf := UIKit.font("text")
	var cx := panel.get_center().x
	var dy := panel.position.y - PANEL.position.y
	UIKit.draw_outlined(self, df, "VICTORY" if won else "DEFEAT", cx, 150 + dy, 1000, 96, Color("ffe08a") if won else Color(1.0, 0.36, 0.33), 96)
	var names: Array = data.get("names", ["", ""])
	var lp: Array = data.get("lp", [0, 0])
	var head := ("%s · " % str(data.reason) if str(data.get("reason", "")) != "" else "") + "Turn %d" % int(data.get("turn", 0))
	UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 40, 172 + dy, PANEL.size.x - 80, 40), head, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 20)
	var lps := "%s  %s LP     ·     %s  %s LP" % [str(names[0]), DuelLook.lp_text(lp[0]), str(names[1]), DuelLook.lp_text(lp[1])]
	UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 40, 216 + dy, PANEL.size.x - 80, 36), lps, 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var y := 270.0 + dy
	var failed := str(data.get("failed", ""))
	var debug := str(data.get("debug", ""))
	if failed != "" or debug != "":
		UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 80, y + 20, PANEL.size.x - 160, 200), failed if failed != "" else debug, 30, Color("ffc9a8") if failed != "" else UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true, 20)
		return
	if not won:
		# The run is over after a lost duel (its stage is "gameover"): said once, the next screen shows the rest.
		if data.get("ends", false):
			UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 80, y + 40, PANEL.size.x - 160, 100), "Game over", 40, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 20)
		return
	if int(data.get("deck_min", 0)) > 0:
		UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 40, y, PANEL.size.x - 80, 32), "Minimum Deck Size +%d" % int(data.deck_min), 26, Color("ffc9a8"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += 34.0
	var total := "+%s" % DuelEnd._thousands(int(data.get("gold", 0)))
	var tw := df.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
	var coin := Backend.texture("assets/ui/coins.png")
	var left := cx - (tw + 70.0) / 2.0
	draw_string(df, Vector2(left, y + 66), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color("ffe08a"))
	if coin:
		draw_texture_rect(coin, Rect2(left + tw + 12, y + 10, 58, 58), false)
	y += 82.0
	var bests: Array = data.get("bests", [])
	if not bests.is_empty():
		UIKit.draw_block(self, tf, Rect2(PANEL.position.x + 40, y, PANEL.size.x - 80, 30), " · ".join(bests), 22, Color("8ff3ff"), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	_draw_rows()

func _draw_rows() -> void:
	var rows: Array = data.get("rows", [])
	var tf := UIKit.font("text")
	var df := UIKit.font("display")
	var col_w := (LIST.size.x - 40.0) / 2.0
	var first := page * PER_COLUMN * 2
	for k in range(first, mini(rows.size(), first + PER_COLUMN * 2)):
		var i := k - first
		var r: Dictionary = rows[k]
		var box := Rect2(LIST.position.x + (i / PER_COLUMN) * (col_w + 40.0), list_top + (i % PER_COLUMN) * ROW_H, col_w, ROW_H - 4)
		draw_rect(box, Color(1, 1, 1, 0.07 if r.header else 0.03))
		var value := "%s%d" % ["+" if int(r.value) > 0 else "", int(r.value)]
		var vw := df.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string(df, Vector2(box.end.x - 10 - vw, box.position.y + 29), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("ffe08a"))
		var label := ("Hidden feat! " if r.secret else "") + str(r.label) + ("  · " + str(r.note) if str(r.note) != "" else "")
		var room := box.size.x - vw - 34.0
		var fs := UIKit.fit_line(tf, label, room, 24 if not r.header else 26, 18)
		var ink := Color("8ff3ff") if r.secret else (UIKit.TEXT if not r.header else Color("ffe08a"))
		draw_string(tf, Vector2(box.position.x + 12, box.position.y + 27), label, HORIZONTAL_ALIGNMENT_LEFT, room, fs, ink)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		var w := tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string(tf, Vector2(LIST.end.x - w, list_top + LIST.size.y + 30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
