class_name RunStrip
extends Control
## The VICTORIES strip under the route map's header (web run-progress.js runProgressMarkup): one marker per duel of the
## loop (won filled, lost red, bosses as diamonds, the next duel ringed in gold) on a track filled up to the next duel,
## and "wins / 9". When a next boss is known the strip opens its preview (web: a tap; here Y, prompted on the strip).

var marks: Array = []
var preview := false
## The button that opens the preview, drawn on the strip ("" draws none: the shop focuses the strip and uses A).
var prompt := "y"
var focused := false
var _t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(r: Dictionary) -> void:
	marks = RouteRules.progress(r)
	preview = not RouteRules.next_boss(r).is_empty()
	queue_redraw()

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UIKit.panel(Color(0.03, 0.09, 0.12, 0.8), 14, Color(UIKit.NAME, 0.25)), r)
	var d := UIKit.font("display")
	var cy := size.y / 2.0
	draw_string(d, Vector2(28, cy + 12), "VICTORIES", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UIKit.NAME)
	var wins := 0
	var at := -1
	for i in marks.size():
		if marks[i].state == "won":
			wins += 1
		elif at < 0:
			at = i
	var count := "%d / %d" % [wins, marks.size()]
	var right := size.x - 28.0
	if preview:
		var hint := "Next boss"
		var hw := d.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string(d, Vector2(right - hw, cy + 11), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UIKit.TEXT)
		if prompt != "":
			UIKit.draw_prompt(self, prompt, Rect2(right - hw - 46, cy - 18, 36, 36))
		right -= hw + 80.0
	var cw := d.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	draw_string(d, Vector2(right - cw, cy + 13), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UIKit.TEXT)
	var x0 := 210.0
	var x1 := right - cw - 50.0
	var n := marks.size()
	if n < 2:
		return
	var step := (x1 - x0) / (n - 1)
	var done := (n - 1) if at < 0 else at
	PixelDraw.line(self, Vector2(x0, cy), Vector2(x1, cy), Color(1, 1, 1, 0.16), maxi(1, roundi((6.0) / 3.0)))
	PixelDraw.line(self, Vector2(x0, cy), Vector2(x0 + step * done, cy), UIKit.IN_DECK, maxi(1, roundi((6.0) / 3.0)))
	for i in n:
		var m: Dictionary = marks[i]
		var c := Vector2(x0 + step * i, cy)
		var fill: Color = {"won": UIKit.IN_DECK, "lost": Color("c0425a"), "next": Color("17394a"), "ahead": Color("17394a")}[m.state]
		var edge := UIKit.CURRENT_EDGE if m.state == "next" else (Color("d8fff0") if m.state == "won" else Color(1, 1, 1, 0.35))
		var s := 15.0 if m.boss else 12.0
		if m.state == "next":
			var glow := 0.4 + 0.3 * sin(_t * 4.0)
			PixelDraw.disc(self, c, s + 9.0, Color(UIKit.CURRENT, glow * 0.35))
		if m.boss:
			var pts := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)])
			PixelDraw.polygon(self, pts, fill)
			pts.append(pts[0])
			PixelDraw.polyline(self, pts, edge, maxi(1, roundi((3.0) / 3.0)))
		else:
			PixelDraw.disc(self, c, s, fill)
			PixelDraw.circle_ring(self, c, s, maxi(1, roundi((3.0) / 3.0)), edge)
	if focused:
		UIKit.draw_focus(self, r, 14, _t)
