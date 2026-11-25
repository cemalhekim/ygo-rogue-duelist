class_name JuiceCutin
extends JuiceFx
## A legendary summon (web legendary-summon.js playLegendarySummon; Settings › Effects › Summon Cut-ins): when one of
## the game's legendary monsters is Normal or Special Summoned, the field dims and lights in the monster's colour, its
## card art fades in large in a frame of that colour with its name under it, and its name is spoken (0.5 s in,
## assets/sfx/summon-<code>.mp3); the duel's music turns to the summon theme (summon-epic, Dark Magician Girl's
## summon-cute with rising hearts) and the board jolts. It lasts 3 s and the duel waits for it (as the web's does).
## Reduce Motion: no zoom, no jolt, the hearts stand still. The monsters and their colours are read from the web's own
## table (legendary-summon.js).

const FIELD := Rect2(460, 64, 1460, 716)
const SPAN := 3.0

static var _table := {}

var code := 0
var color := Color.WHITE
var title := ""
var hearts := false
var reduced := false
var _art: Texture2D

## {code: {name, color, hearts}} from legendary-summon.js.
static func table() -> Dictionary:
	if _table.is_empty():
		var text := FileAccess.get_file_as_string(Backend.asset("legendary-summon.js"))
		var re := RegEx.create_from_string("(\\d+):\\{\"?name\"?:\\s*['\"]([^'\"]+)['\"],\\s*\"?color\"?:\\s*['\"](#[0-9a-fA-F]{6})['\"](,hearts:true)?")
		for m in re.search_all(text):
			_table[int(m.get_string(1))] = {"name": m.get_string(2), "color": Color(m.get_string(3)), "hearts": m.get_string(4) != ""}
	return _table

static func legendary(card_code: int) -> bool:
	return table().has(card_code)

func _init(card_code: int, is_reduced: bool) -> void:
	super(SPAN)
	code = card_code
	var theme: Dictionary = table().get(code, {})
	color = theme.get("color", Color.WHITE)
	title = str(theme.get("name", ""))
	hearts = theme.get("hearts", false)
	reduced = is_reduced
	_art = Game.card_texture(code)

func _draw() -> void:
	var t := k()
	# web .legendary-summon: the field dimmed (#02081255), the light in the monster's colour.
	draw_rect(FIELD, Color(0.008, 0.03, 0.07, 0.33))
	var light: float = JuiceFx.keys(t, [[0.0, 0.0], [0.16, 0.75], [0.7, 0.4], [1.0, 0.0]])
	var c := FIELD.get_center()
	var half := FIELD.size / 2.0 * 1.15
	UIKit.draw_clipped(self, _light(), Rect2(c - half, half * 2.0), FIELD, Color(color, light))
	# The art: min(68 % of the field, 65 % of the height) wide, 1.18:1, the card's picture box (background-size
	# 132 % 250 %, position centre 36.7 %).
	var e := JuiceFx.ease_out(t)
	var a: float = JuiceFx.keys(e, [[0.0, 0.0], [0.16, 0.0], [0.32, 1.0], [0.78, 1.0], [1.0, 0.0]])
	var s: float = 1.0 if reduced else JuiceFx.keys(e, [[0.0, 0.72], [0.16, 0.72], [0.32, 1.0], [0.78, 1.035], [1.0, 1.1]])
	var w := minf(FIELD.size.x * 0.68, 1080.0 * 0.65)
	var h := w / 1.18
	var label_h := 44.0
	var art := Rect2(c.x - w * s / 2.0, c.y - (h + 10.0 + label_h) / 2.0 + h * (1.0 - s) / 2.0, w * s, h * s)
	if a > 0.0 and _art:
		var ts := _art.get_size()
		var src := Rect2(ts.x * (1.0 - 1.0 / 1.32) / 2.0, ts.y * 0.367 * (1.0 - 1.0 / 2.5), ts.x / 1.32, ts.y / 2.5)
		draw_style_box(_frame(a), art.grow(2.0))
		draw_texture_rect_region(_art, art, src, Color(1, 1, 1, a))
	var la: float = JuiceFx.keys(t, [[0.0, 0.0], [0.25, 0.0], [0.36, 1.0], [0.8, 1.0], [1.0, 0.0]])
	if la > 0.0:
		var f := UIKit.font("display")
		var fs := UIKit.fit_line(f, title, FIELD.size.x - 80, 46, 24)
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(c.x - tw / 2.0, c.y - (h + 10.0 + label_h) / 2.0 + h + 10.0 + fs * 0.8)
		draw_string_outline(f, base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(color, 0.45 * la))
		draw_string_outline(f, base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, la))
		draw_string(f, base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, la))
	if hearts:
		_draw_hearts()

## Dark Magician Girl: twelve hearts float up the field (2.8 s, staggered by 0.12 s); still under Reduce Motion.
func _draw_hearts() -> void:
	var f := UIKit.font("text")
	for i in 12:
		var x := FIELD.position.x + FIELD.size.x * (8.0 + i * 7.4) / 100.0
		var ha := 0.65
		var y := FIELD.end.y - FIELD.size.y * 0.25
		var s := 1.0
		if not reduced:
			var t := clampf((age - (i % 4) * 0.12) / 2.8, 0.0, 1.0)
			var e := JuiceFx.ease_out(t)
			ha = JuiceFx.keys(e, [[0.0, 0.0], [0.2, 0.9], [1.0, 0.0]])
			y = FIELD.end.y - FIELD.size.y * 0.05 - 1080.0 * 0.55 * e
			s = lerpf(0.5, 1.2, e)
		var fs := int(45 * s)
		draw_string_outline(f, Vector2(x, y), "♥", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color("ff329b", 0.4 * ha))
		draw_string(f, Vector2(x, y), "♥", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffacd9", ha))

var _sb := StyleBoxFlat.new()

func _frame(a: float) -> StyleBoxFlat:
	var sb := _sb
	sb.bg_color = Color(0, 0, 0, 0.5 * a)
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color(color, a)
	sb.shadow_color = Color(color, 0.6 * a)
	sb.shadow_size = 30
	return sb

static var _light_tex: GradientTexture2D

static func _light() -> GradientTexture2D:
	if _light_tex == null:
		_light_tex = JuiceFx.glow(Color.WHITE, Color(1, 1, 1, 0.5), 0.5)
	return _light_tex
