class_name PackChrome
extends Control
## The pack theatre's frame (web .pack-theatre with its header and footer): the violet radial backdrop, the small
## letter-spaced line ("BOOSTER 1 / 4", "ALL 3 PACKS") over the heading (the pack name, "All your pulls"), and the
## footer's progress line, highlight-coloured (gold on the web) once every card is shown.

var small := ""
var heading := ""
var progress := ""
var gold := false
var _bg: GradientTexture2D

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = GradientTexture2D.new()
	_bg.gradient = Gradient.new()
	_bg.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	_bg.gradient.colors = PackedColorArray([Color("533957"), Color("171a32"), Color("060e18")])
	_bg.fill = GradientTexture2D.FILL_RADIAL
	_bg.fill_from = Vector2(0.5, 0.4)
	_bg.fill_to = Vector2(1.28, 0.4)

## Header and footer text for the theatre's current state (web show() / openAll() / revealOne()).
func sync(t: PackTheatre) -> void:
	var summing := t.state == "summary"
	small = "ALL %d PACKS" % t._summary_count if summing else "BOOSTER %d / %d" % [t.index + 1, t.packs.size()]
	heading = "All your pulls" if summing else str(t._info().get("name", "Your cards"))
	gold = t.state in ["revealed", "summary"]
	if summing:
		var n := t.summary.counts()
		progress = "%d cards · %d new" % n if t.owned is Dictionary else "%d cards" % n[0]
	elif t.state in ["revealing", "revealed"]:
		progress = "%d / %d revealed" % [t.revealed, t.pulls.size()]
	else:
		progress = "Your cards are already in your collection"
	queue_redraw()

## The theatre's legend: A names what the focused control does (OPEN PACK, Open all (n), Reveal all, Next pack /
## Continue), X inspects a turned card, LT / RT page the summary only toward a page that exists.
func legend_for(t: PackTheatre) -> Array:
	var a := ""
	match t.focus:
		"open":
			a = "Open pack"
		"all":
			a = t.open_all.text
		"skip":
			a = "Reveal all"
		"next":
			a = t.action.text
		"card":
			a = t.action.text if t.state in ["revealed", "summary"] else "Reveal all"
	# Desk mode: a click on a turned card inspects it, so A on a focused card is the Enter key there.
	var inspecting: bool = t.focus == "card" and t.state in ["revealed", "summary"]
	var list: Array = [["a", a, "key:Enter" if inspecting else "mouse:left"]] if a != "" else []
	if inspecting:
		list.append(["x", "Inspect", "mouse:right"])
	if t.state == "summary" and t.summary.page > 0:
		list.append(["lt", "Previous page", "mouse:wheel"])
	if t.state == "summary" and t.summary.page < t.summary.pages - 1:
		list.append(["rt", "Next page", "mouse:wheel"])
	list.append(["b", "Close"])
	return list

func _draw() -> void:
	draw_texture_rect(_bg, Rect2(Vector2.ZERO, size), false)
	draw_string(UIKit.spaced("display", 4), Vector2(60, 62), small, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("bfcbe0"))
	var f := UIKit.font("display")
	var fs := UIKit.fit_line(f, heading, 1560, 64, 30)
	draw_string(f, Vector2(60, 122), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME)
	var tf := UIKit.font("text")
	var ls := UIKit.fit_line(tf, progress, 1400, 28, 18)
	draw_string(tf, Vector2(60, 964), progress, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, UIKit.NAME if gold else UIKit.MUTED)
