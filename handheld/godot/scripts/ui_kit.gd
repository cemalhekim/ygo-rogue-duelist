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

static var _spaced := {}
## A font with extra space between letters (CSS letter-spacing), e.g. the pack theatre's "BOOSTER 1 / 4".
static func spaced(name: String, px: int) -> Font:
	var key := "%s:%d" % [name, px]
	if not _spaced.has(key):
		var v := FontVariation.new()
		v.base_font = font(name)
		v.spacing_glyph = px
		_spaced[key] = v
	return _spaced[key]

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

## A button prompt in `rect`: the controller glyph, or, for a button without a glyph file (the triggers: the shipped
## Kenney set has no xbox-lt / xbox-rt), a dark pill with the button's name in the same size.
static func draw_prompt(ci: CanvasItem, button: String, rect: Rect2) -> void:
	var tex := glyph(button)
	if tex:
		ci.draw_texture_rect(tex, rect, false)
		return
	var pill := rect.grow_individual(4, 0, 4, 0)
	var sb := panel(Color("e8eef2"), int(rect.size.y / 2.0), Color(0, 0, 0, 0))
	sb.shadow_size = 0
	ci.draw_style_box(sb, pill)
	var f := font("display")
	var label := button.to_upper()
	var fs := fit_line(f, label, pill.size.x - 8, int(rect.size.y * 0.72), 12)
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, Vector2(pill.get_center().x - w / 2.0, pill.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("1b2328"))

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

## Largest font size at which wrapped `text` fits a width x height box, its longest word included (a word wider than
## the box would otherwise be cut, not wrapped).
static func fit_block(f: Font, text: String, box: Vector2, start: int, smallest: int = 12) -> int:
	var longest := ""
	var widest := 0.0
	for part in text.replace("\n", " ").split(" ", false):
		var w := f.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, start).x
		if w > widest:
			widest = w
			longest = part
	var fs := start
	while fs > smallest and (f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, WRAP).y > box.y \
			or f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x):
		fs -= 1
	return fs

## Draws wrapped text centred (or `align`ed across) inside `rect`, shrunk until it fits. Nothing ever spills out of its box.
## `top` starts the text at the top of the box instead of centring it (card text); `smallest` is the size it never
## shrinks below (callers that size their box for it pass 18, the stage's minimum).
static func draw_block(ci: CanvasItem, f: Font, rect: Rect2, text: String, start: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, top: bool = false, smallest: int = 12) -> void:
	var fs := fit_block(f, text, rect.size, start, smallest)
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, WRAP).y
	var y := rect.position.y + (0.0 if top else (rect.size.y - h) / 2.0) + f.get_ascent(fs)
	ci.draw_multiline_string(f, Vector2(rect.position.x, y), text, align, rect.size.x, fs, -1, color, WRAP)

## Challenge level colours (mobile.css level-badge / completed portrait): [gradient from, gradient to, border].
const LEVEL := {
	-1: ["5d7283", "2b3948", "c5d6e3"], 0: ["31966c", "104a36", "72deb1"], 1: ["368cd0", "173c89", "85c9ff"],
	2: ["9860cf", "4b2379", "d5a5ff"], 3: ["d14f70", "7d183c", "ff95b1"], 4: ["dc853d", "8b3c12", "ffc18c"],
	5: ["fff0a0", "bc791c", "ffe182"], 6: ["ff4f8b", "45c8ff", "ffffff"],
}

## Fill and border of a challenge level box; level 6 cycles through the rainbow like the web badge.
static func level_colors(level: int, t: float) -> Array:
	var c: Array = LEVEL.get(clampi(level, -1, 6))
	var fill := Color(c[0]).lerp(Color(c[1]), 0.5)
	# web .performance-mode .level-badge[data-challenge-level="6"] {animation:none}: the rainbow stops (Reduce Motion
	# too) on its first colour.
	if level >= 6:
		fill = Color.from_hsv(0.0 if GameSettings.still() else fmod(t * 0.12, 1.0), 0.65, 0.95)
	return [fill, Color(c[2])]

## Source region of `tex` that fills a box of `box` size without distortion (CSS object-fit: cover). `ay` places the
## crop vertically: 0 keeps the top, 0.5 the middle.
static func cover(tex: Texture2D, box: Vector2, ay: float = 0.5) -> Rect2:
	var ts := tex.get_size()
	var k := maxf(box.x / ts.x, box.y / ts.y)
	var src := box / k
	return Rect2(Vector2((ts.x - src.x) / 2.0, (ts.y - src.y) * ay), src)

## The largest rect with the texture's aspect inside `rect` (object-fit: contain), centred across, `ay` down.
static func contain(tex: Texture2D, rect: Rect2, ay: float = 0.5) -> Rect2:
	var ts := tex.get_size()
	var k := minf(rect.size.x / ts.x, rect.size.y / ts.y)
	var sz := ts * k
	return Rect2(rect.position + Vector2((rect.size.x - sz.x) / 2.0, (rect.size.y - sz.y) * ay), sz)

## Draws `tex` stretched over `dest`, showing only the part inside `clip` (the source region is cut to match).
static func draw_clipped(ci: CanvasItem, tex: Texture2D, dest: Rect2, clip: Rect2, modulate: Color = Color.WHITE) -> void:
	var shown := dest.intersection(clip)
	if shown.size.x <= 0.0 or shown.size.y <= 0.0:
		return
	var k := tex.get_size() / dest.size
	ci.draw_texture_rect_region(tex, shown, Rect2((shown.position - dest.position) * k, shown.size * k), modulate)

## Vertical fade from transparent to `color`, e.g. under a name written on a picture.
static func draw_fade(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	var clear := Color(color, 0.0)
	ci.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), PackedColorArray([clear, clear, color, color]))

## Text with a dark outline (the web roster's stroked names), one line, shrunk to `width` and centred on `center_x`.
static func draw_outlined(ci: CanvasItem, f: Font, text: String, center_x: float, baseline: float, width: float, start: int, color: Color, smallest: int = 12) -> void:
	var fs := fit_line(f, text, width, start, smallest)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(center_x - w / 2.0, baseline)
	ci.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 6), Color("061014"))
	ci.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

static var _grey: ShaderMaterial
## Greyscale material for locked pictures (web: filter grayscale(1)).
static func grey_material() -> ShaderMaterial:
	if _grey == null:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV) * COLOR;\n\tfloat l = dot(c.rgb, vec3(0.299, 0.587, 0.114));\n\tCOLOR = vec4(vec3(l), c.a);\n}\n"
		_grey = ShaderMaterial.new()
		_grey.shader = sh
	return _grey
