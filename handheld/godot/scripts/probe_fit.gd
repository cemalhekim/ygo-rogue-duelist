class_name ProbeFit
## Probe-only text fit check (Task 8F I3, probe step "fitcheck"): measures the longest real strings — every card name,
## relic name, duelist name and the ATK/DEF strip — with the game's fonts against each slot's width through
## UIKit.fit_lines (one line at the largest on-grid step, else wrapped, never cut), and prints the worst cases.

## [slot, font, width, start size, smallest, max lines, source]. Widths are the slots' text widths on the 1080p stage.
const SLOTS := [
	["duel detail name", "name", 364.0, 34, 18, 2, "cards"],
	["card inspection name", "name", 700.0, 44, 24, 2, "cards"],
	["reward slot name", "name", 296.0, 28, 18, 2, "cards"],
	["shop relic name", "text", 188.0, 22, 18, 2, "relics"],
	["roster tile name (shared body face)", "text", 177.0, 22, 22, 2, "playable"],
	["LP bar name", "name", 380.0, 30, 18, 2, "duelists"],
]

static func run() -> void:
	var src := {"cards": [], "relics": [], "duelists": [], "playable": []}
	for c in Game._card_by_id.values():
		src.cards.append(str(c.get("name", "")))
	for k in Game.content.get("artifacts", {}):
		src.relics.append(DuelLook.relic_name(str(k)))
	for c in Game.content.get("characters", []):
		src.duelists.append(DisplayNames.of(str(c.get("name", ""))))
	for i in Game.content.get("playable", []):
		src.playable.append(DisplayNames.of(str(Game.character(int(i)).get("name", ""))))
	for s in SLOTS:
		var f := UIKit.font(s[1])
		var rows := []
		var wrapped := 0
		var cut := 0
		for t in src[s[6]]:
			var fit := UIKit.fit_lines(f, t, s[2], s[3], s[4], s[5])
			var lines: PackedStringArray = fit[1]
			var widest := 0.0
			for l in lines:
				widest = maxf(widest, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fit[0]).x)
			if lines.size() > 1:
				wrapped += 1
			if lines[lines.size() - 1].ends_with("…") and not t.ends_with("…"):
				cut += 1
			rows.append([f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit[0]).x, t, fit[0], lines.size(), widest])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		print("fitcheck: %s (%d px, %d strings): %d wrap, %d end in an ellipsis, widest drawn line %.0f px" % [s[0], s[2], rows.size(), wrapped, cut, rows.map(func(r): return r[4]).max() if rows.size() else 0.0])
		for r in rows.slice(0, 5):
			print("fitcheck:   %4.0f px  %s -> %d line(s) at %d, widest %.0f" % [r[0], r[1], r[3], r[2], r[4]])
	# The duel zone's ATK / DEF strip (128 px zone, 122 px of text): the widest real pair.
	var tf := UIKit.font("text")
	var worst := ""
	for c in Game._card_by_id.values():
		var pair := "%d/%d" % [int(c.get("atk", 0)), int(c.get("defense", 0))]
		if tf.get_string_size(pair, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x > tf.get_string_size(worst, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x:
			worst = pair
	print("fitcheck: duel stat strip widest pair %s = %.0f px of 122 (wider pairs go to two lines)" % [worst, tf.get_string_size(worst, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S).x])
