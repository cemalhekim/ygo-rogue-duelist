class_name SettingsDraw
## The Settings window's row controls (web input.switch, the Pixel look's choice, input[type=range] + output), drawn on
## the window's card. Moved out of SettingsWindow unchanged.

## A switch (web input.switch): a pill whose knob springs across; teal when on. `knobs`: the window's springs per key.
static func switch(card: Control, knobs: Dictionary, key: String, on: bool, r: Rect2) -> void:
	if not knobs.has(key):
		knobs[key] = Spring.new(1.0 if on else 0.0, 320.0, 22.0)
	var k: Spring = knobs[key]
	k.target = 1.0 if on else 0.0
	var pill := UIKit.panel(Color("1d9a7f") if on else UIKit.DISABLED, int(r.size.y / 2.0), UIKit.IN_DECK if on else Color(1, 1, 1, 0.18))
	pill.shadow_size = 0
	card.draw_style_box(pill, r)
	var d := r.size.y - 12
	var x := lerpf(r.position.x + 6, r.end.x - 6 - d, clampf(k.value, 0.0, 1.0))
	PixelDraw.disc(card, Vector2(x + d / 2.0, r.get_center().y), d / 2.0, Color.WHITE if on else Color("b9c6cc"))
	var f := UIKit.font("display")
	var label := "ON" if on else "OFF"
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	card.draw_string(f, Vector2(r.position.x - 24 - w, r.get_center().y + 11), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT if on else UIKit.MUTED)

## The Pixel look's three settings side by side, the chosen one lit teal (as the switch when on).
static func choice(card: Control, value: String, r: Rect2) -> void:
	var f := UIKit.font("display")
	var n := PixelArt.MODES.size()
	var w := (r.size.x - 12.0 * (n - 1)) / n
	for i in n:
		var m: String = PixelArt.MODES[i]
		var on := m == value
		var cell := Rect2(r.position.x + i * (w + 12.0), r.get_center().y - 28, w, 56)
		var pill := UIKit.panel(Color("1d9a7f") if on else UIKit.DISABLED, 28, UIKit.IN_DECK if on else Color(1, 1, 1, 0.18))
		pill.shadow_size = 0
		card.draw_style_box(pill, cell)
		var label: String = PixelArt.LABELS[m]
		var fs := UIKit.fit_line(f, label, w - 20, 30, 18)
		var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(f, Vector2(cell.get_center().x - lw / 2.0, cell.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT if on else UIKit.MUTED)

## A slider: the track (`track`, see SettingsWindow._track_rect), its filled part, the knob and the value with its unit.
static func slider(card: Control, row: Dictionary, v: int, r: Rect2, track: Rect2) -> void:
	var f := UIKit.font("display")
	var label := "%d%s" % [v, row.unit]
	var lw := 120.0
	var k := clampf(float(v - row.min) / float(maxi(1, row.max - row.min)), 0.0, 1.0)
	# A pixel bar (trough, flat fill with a highlight row) and a square block knob with a keyline and a hard shadow.
	PixelDraw.bar(card, track, k, Color("1d9a7f"))
	var knob := Rect2(track.position.x + track.size.x * k - 15, track.get_center().y - 18, 30, 36)
	PixelDraw.panel(card, knob, Color.WHITE, UIKit.KEYLINE, 1, UIKit.PX, UIKit.SHADOW)
	card.draw_rect(PixelDraw.snap_rect(Rect2(knob.get_center().x - 1.5, knob.position.y + 9, 3, 18)), Color("9fb4bf"))
	var fs := UIKit.fit_line(f, label, lw, 34, 18)
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	card.draw_string(f, Vector2(r.end.x - w, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
