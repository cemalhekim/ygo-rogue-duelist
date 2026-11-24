class_name UIKit
## Shared look for every interactive thing (handheld design §4): colours, fonts, the gold focus frame and helpers.

## Wrapped text never starts a line with the space it broke on.
const WRAP := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
const GOLD := Color("ffd54a")
const INK := Color("081923")
const PANEL := Color("10252f")
const PANEL_HI := Color("17394a")
const TEXT := Color("f2efe6")
const MUTED := Color("9fb4bf")
const FRAME := {
	"spell": Color("1d9a7f"), "trap": Color("b2477f"), "effect": Color("c7692e"),
	"normal": Color("c9a24a"), "fusion": Color("7a4fa3"), "ritual": Color("3f6fb5"),
}

static var _fonts := {}
static func font(name: String) -> Font:
	if _fonts.has(name):
		return _fonts[name]
	var files := {"display": "BebasNeue-Regular.ttf", "name": "SpectralSC-SemiBold.ttf", "text": "Spectral-Medium.ttf"}
	var f := FontFile.new()
	f.load_dynamic_font(Backend.asset("assets/fonts/" + files.get(name, files.text)))
	_fonts[name] = f
	return f

static var _glyphs := {}
## Xbox button glyph (Kenney Input Prompts, CC0, shipped with the game): a b x y lb rb select start dpad.
static func glyph(button: String) -> Texture2D:
	if _glyphs.has(button):
		return _glyphs[button]
	var img := Image.new()
	var data := FileAccess.get_file_as_bytes(Backend.asset("assets/pad/xbox-%s.svg" % button))
	var tex: Texture2D = null
	if data.size() and img.load_svg_from_buffer(data, 3.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_glyphs[button] = tex
	return tex

## A panel style: rounded, inner border, drop shadow.
static func panel(color: Color = PANEL, radius: int = 16, border: Color = Color(1, 1, 1, 0.08)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(2)
	s.border_color = border
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 5)
	s.anti_aliasing = true
	return s

## Draws the breathing gold focus frame around a rect (used by every focusable control).
static func draw_focus(ci: CanvasItem, rect: Rect2, radius: float, t: float) -> void:
	var glow := 0.55 + 0.25 * sin(t * 4.0)
	for i in 4:
		var grow := 3.0 + i * 3.0
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(int(radius + grow))
		sb.set_border_width_all(2)
		sb.border_color = Color(GOLD, glow * (0.5 - i * 0.12))
		sb.anti_aliasing = true
		sb.draw(ci.get_canvas_item(), rect.grow(grow))
	var core := StyleBoxFlat.new()
	core.draw_center = false
	core.set_corner_radius_all(int(radius + 2))
	core.set_border_width_all(4)
	core.border_color = GOLD
	core.anti_aliasing = true
	core.draw(ci.get_canvas_item(), rect.grow(2))

## Largest font size (from `start` down to `smallest`) at which one line of `text` fits `width`.
static func fit_line(f: Font, text: String, width: float, start: int, smallest: int = 12) -> int:
	var fs := start
	while fs > smallest and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs

## Largest font size at which wrapped `text` fits a width x height box.
static func fit_block(f: Font, text: String, box: Vector2, start: int, smallest: int = 12) -> int:
	var fs := start
	while fs > smallest and f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, WRAP).y > box.y:
		fs -= 1
	return fs

## Draws wrapped text centred both ways inside `rect`, shrunk until it fits. Nothing ever spills out of its box.
static func draw_block(ci: CanvasItem, f: Font, rect: Rect2, text: String, start: int, color: Color) -> void:
	var fs := fit_block(f, text, rect.size, start)
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, WRAP).y
	var y := rect.position.y + (rect.size.y - h) / 2.0 + f.get_ascent(fs)
	ci.draw_multiline_string(f, Vector2(rect.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, color, WRAP)
