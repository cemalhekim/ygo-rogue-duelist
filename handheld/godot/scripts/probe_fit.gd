class_name ProbeFit
## Probe-only text fit check (probe step "fitcheck"): measures the longest real strings — every card name, relic name,
## duelist name, option label and the ATK/DEF strip — with the game's fonts against each slot's REAL text box, taken
## from the screens' own layout (constants and layout functions, not copies), through the same fit the screen uses.
## A string fails when its drawn lines are wider than the slot, taller than the slot's height, or end in an ellipsis.

## [slot, font, width, start size, smallest, max lines, source, height (0: unbounded)], built from the screens.
static func slots() -> Array:
	var tf := UIKit.font("text")
	var big := UIKit.font("display")
	var lp_room := (DuelLpBar.BAR.size.x - DuelLpBar.TURN_W) / 2.0 - big.get_string_size("88888", HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x - 60.0
	var reward_w := minf(420.0, (1800.0 - 120.0 - 2 * 24.0) / 3.0)
	var relic := ShopLayout.slot("relics", 0, {"kind": "artifact"}, false)
	var roster_w := (CharacterSelect.ROSTER.size.x - CharacterSelect.GAP * (CharacterSelect.COLS - 1)) / CharacterSelect.COLS
	var option_w := DuelQuestion.STRIP.size.x - DuelQuestion.PAD - 64.0 - 20.0
	return [
		["duel detail name", "name", DuelDetail.AREA.size.x - 2 * DuelDetail.PAD, 34, 18, 2, "cards", 0.0],
		["card dialog title", "display", 1440.0 - 80.0, 54, 24, 1, "cards", 0.0],
		["reward slot name (3 slots)", "name", reward_w - 24.0, UIKit.T_M, UIKit.T_S, 2, "cards", 120.0 - 46.0],
		["shop relic name", "text", relic.size.x - 12.0, 22, 18, 2, "relics", 0.0],
		["roster tile name (shared body face)", "text", roster_w - 14.0, 22, 22, 2, "playable", 0.0],
		["LP bar name", "name", lp_room, 30, 18, 2, "duelists", DuelLpBar.BAR.size.y],
		["duel name plate", "name", DuelLpBar.OWN_PLATE.size.x - 2 * UIKit.PX, UIKit.T_S, UIKit.T_S, 4, "duelists", DuelLpBar.OWN_PLATE.size.y],
		["chain panel card name (one line)", "fit_one", DuelFx.chain_name_room(), UIKit.D_S, UIKit.T_S, 1, "cards", 0.0],
		["prompt option label (own page)", "text", option_w, UIKit.T_S, UIKit.T_S, 4, "options", 4 * 30.0],
		["pack summary name (2 x 9 page holding it)", "summary", 0.0, 20, 18, 6, "cards", 0.0],
	]

## The pack summary's own layout for a full page (two packs of nine) holding `t`: [card width, its name box - 4].
static func _summary_box(t: String) -> Vector2:
	var one: Array = [t]
	one.resize(9)
	one.fill("")
	one[0] = t
	var empty: Array = []
	empty.resize(9)
	empty.fill("")
	var p := PackSummary.plan([one, empty])
	return Vector2(p.w, p.rows[0][0] - 4.0)

static func run() -> void:
	var src := {"cards": [], "relics": [], "duelists": [], "playable": [], "options": []}
	for c in Game._card_by_id.values():
		src.cards.append(str(c.get("name", "")))
		src.options.append("Activate · " + str(c.get("name", "")))
	for k in Game.content.get("artifacts", {}):
		src.relics.append(DuelLook.relic_name(str(k)))
	for c in Game.content.get("characters", []):
		src.duelists.append(DisplayNames.of(str(c.get("name", ""))))
	for i in Game.content.get("playable", []):
		src.playable.append(DisplayNames.of(str(Game.character(int(i)).get("name", ""))))
	var failures := 0
	for s in slots():
		var kind: String = s[1]
		var f := UIKit.font("text" if kind in ["summary", "fit_one"] else kind)
		var rows := []
		var wrapped := 0
		var bad := 0
		for t in src[s[6]]:
			var lines: PackedStringArray
			var fs: int
			if kind == "fit_one":
				var one := TextFit.fit_one(UIKit.font("display"), t, s[2], s[3], s[4])
				f = one[0]
				fs = one[1]
				lines = PackedStringArray([one[2]])
			elif kind == "summary":
				var box := _summary_box(t)
				s[2] = box.x
				s[7] = box.y
				fs = TextFit.fit_block(f, t, box, s[3], s[4])
				lines = TextFit.wrap_lines(f, t, box.x, fs)
			else:
				var fit := UIKit.fit_lines(f, t, s[2], s[3], s[4], s[5])
				fs = fit[0]
				lines = fit[1]
			var widest := 0.0
			for l in lines:
				widest = maxf(widest, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			var tall := roundf(f.get_height(fs)) * lines.size()
			if kind == "summary":
				# draw_block's own wrap decides the height there (Godot's wrap when every word fits).
				tall = TextFit.block_height(f, t, s[2], fs)
			if lines.size() > 1:
				wrapped += 1
			var fails: bool = widest > s[2] + 0.5 or (s[7] > 0.0 and tall > s[7]) or lines.size() > s[5] \
					or (lines[lines.size() - 1].ends_with("…") and not t.ends_with("…"))
			if kind == "summary":
				# Pack summary names break between words (or after a name's own hyphen) only: a hyphen is inserted only
				# into a word wider than the card; an inserted hyphen with no such word is a failure.
				var wide := false
				for word in t.split(" ", false):
					wide = wide or f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > s[2]
				if "".join(lines).count("-") > t.count("-") and not wide:
					fails = true
			if fails:
				bad += 1
				if bad <= 5:
					print("fitcheck:   FAIL %s: %s -> %d line(s) at %d, widest %.0f of %.0f, %.0f px tall (box %.0f) %s" % [s[0], t, lines.size(), fs, widest, s[2], tall, s[7], lines])
			rows.append([widest, t, fs, lines.size(), tall])
		failures += bad
		rows.sort_custom(func(a, b): return a[0] > b[0])
		print("fitcheck: %s (%.0f x %.0f px, %d strings): %d wrap, %d FAIL, widest drawn line %.0f px" % [s[0], s[2], s[7], rows.size(), wrapped, bad, rows[0][0] if rows.size() else 0.0])
		for r in rows.slice(0, 3):
			print("fitcheck:   %4.0f px  %s -> %d line(s) at %d, %.0f px tall" % [r[0], r[1], r[3], r[2], r[4]])
	# The duel zone's ATK / DEF strip (a 140-px cell, 122 px of text): the widest real pair.
	var tf := UIKit.font("text")
	var worst := ""
	for c in Game._card_by_id.values():
		var pair := "%d/%d" % [int(c.get("atk", 0)), int(c.get("defense", 0))]
		if tf.get_string_size(pair, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x > tf.get_string_size(worst, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x:
			worst = pair
	print("fitcheck: duel stat strip widest pair %s = %.0f px of 122 (wider pairs go to two lines)" % [worst, tf.get_string_size(worst, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x])
	print("fitcheck: TOTAL FAILURES %d" % failures)
