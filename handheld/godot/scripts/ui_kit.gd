class_name UIKit
## Shared look for every interactive thing (handheld design §4): colours, fonts, the gold focus frame and helpers.

## Wrapped text never starts a line with the space it broke on.
const WRAP := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
## Colour roles (Task 8F palette). Gold is the focus frame's alone; no screen uses it for anything else.
const FOCUS := Color("ffd54a")
const INK := Color("081923")
const PANEL := Color("10252f")
const PANEL_HI := Color("17394a")
const PANEL_LO := Color("0b1b23")
## Dark pixel outline / keyline (panel edges, card outlines, the focus frame's rims).
const KEYLINE := Color("03080b")
## A panel's visible 1-block border.
const EDGE := Color("2b4a59")
const TEXT := Color("f2efe6")
const MUTED := Color("9fb4bf")
## Primary action (OPEN PACK, START RUN, START DUEL, BUY …): a strong coral red, never gold.
const PRIMARY := Color("cf4a3c")
const PRIMARY_EDGE := Color("ff8a72")
## The current one of a group: selected tab, current phase, chosen option.
const CURRENT := Color("2f9fb3")
const CURRENT_EDGE := Color("8fe6f2")
## A selected tab / chip fill and its edge (the "current" family, darker), a lit cyan accent (stack counts, lit
## indicators) and the disabled key face and edge.
const TAB_ON := Color("1d6f5f")
const TAB_ON_EDGE := Color("72deb1")
const LIT := Color("8ff3ff")
const DISABLED := Color("2a3338")
const DISABLED_EDGE := Color("3a464d")
## Highlighted text that used to be gold: card and duelist names, headings, bonuses.
const NAME := Color("a9dcff")
const GOOD := Color("62d17a")
const BAD := Color("ef5f5f")
## A warning that is not yet bad (low deck, low LP): orange, clearly apart from the focus gold.
const WARN := Color("ff8f52")
## Coins, prices and coin totals: money green (never gold).
const COIN := Color("8ff0b0")
## Refusals and notices (was peach): a light red.
const NOTICE := Color("ffb3b3")
## In the Deck / owned / done marks (teal, matching the stack pips).
const IN_DECK := Color("72deb1")
## A gain / stat-up / bonus value, favourites and the Yes mark (was amber).
const BOOST := Color("ff9de2")
## Rarity tiers: a tier colour for pills and sparkle (never a solid gold frame).
const TIER := {"rare": Color("7fb6ff"), "super": Color("c792ff"), "ultra": Color("ff7ad0")}
const SHADOW := Color(0, 0, 0, 0.55)
const FRAME := {
	"spell": Color("1d9a7f"), "trap": Color("b2477f"), "effect": Color("c7692e"),
	"normal": Color("c9a24a"), "fusion": Color("7a4fa3"), "ritual": Color("3f6fb5"),
}
## The pixel grid: one block = 3 stage px (the "Soft" picture block).
const PX := 3.0

## Pixel fonts (SIL OFL, handheld/godot/fonts; patched copies "Jersey 10 HH" / "Pixelify Sans HH" built by
## fonts/src/patch_fonts.py): Jersey 10 for headings and numbers, Pixelify Sans for body, card text and names. FreeType rasterises every used size directly (no anti-aliasing, no hinting, whole-pixel positions, no
## system fallback) at whole multiples of the face's design grid, so a font pixel is a hard-edged square of 2 or 3
## stage px (never a scaled, filtered texture). Size ladders (font px per stage px in brackets):
##   body    Pixelify Sans HH, 11 font pixels per em: 22 (2), 33 (3), 44 (4), 55 (5) …
##   display Jersey 10 HH, 20 font pixels per em (unitsPerEm rescaled by patch_fonts.py): 40 (2), 60 (3), 80 (4), 100 (5) …
## The smallest step of each face (22, 40) uses 2-px font pixels; every larger step is on the PX grid (3 px) or a whole
## multiple. Oversampling is off (FontFile.oversampling = 1.0, here and in the .import files), so a size is rasterised
## exactly once at that size whatever the window scale.
const FACES := {"display": ["res://fonts/Jersey10HH.ttf", 20.0], "text": ["res://fonts/PixelifySansHH.ttf", 11.0]}
const T_S := 22
const T_M := 33
const T_L := 44
const D_S := 40
const D_M := 60
const D_L := 80

static var _fonts := {}
static var _em := {}
static func font(name: String) -> Font:
	if _fonts.has(name):
		return _fonts[name]
	var spec: Array = FACES.get(name, FACES.text)
	var f: FontFile = load(spec[0])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = false
	f.allow_system_fallback = false
	# 0.0 would mean "use the global / viewport oversampling": pin it to 1 (no oversampled rasters).
	f.oversampling = 1.0
	# No fallback font: the symbols the game draws as text (★ ☆ ♥ → ◷ ✦ ⛓ ⌫ ↻ ✕ ● ∞ α ≥ Ω ▏) are part of both faces,
	# drawn on each face's own pixel grid by fonts/src/patch_fonts.py.
	_fonts[name] = f
	_em[f] = spec[1]
	return f

## A pixel font's design grid in font pixels per em (0 for any other font): Jersey 10 HH 20, Pixelify Sans HH 11.
static func em(f: Font) -> float:
	if f is FontVariation:
		f = (f as FontVariation).base_font
	return _em.get(f, 0.0)

## The size at which one font pixel is `k` stage px (FreeType rasterises it there directly, no scaling).
static func step(f: Font, k: int) -> int:
	return roundi(em(f) * k)

## The largest on-grid size of `f` not above `want` (never under two stage px per font pixel).
static func size(f: Font, want: float) -> int:
	var e := em(f)
	if e == 0.0:
		return int(want)
	return step(f, maxi(2, floori(want / e + 0.05)))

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
## Xbox button glyph texture (Kenney Input Prompts, CC0) — kept for any caller that needs a texture; prompts on screen
## are drawn as pixel icons by draw_prompt.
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

## A button prompt in `rect`: the pixel controller icon (PixelGlyphs).
static func draw_prompt(ci: CanvasItem, button: String, rect: Rect2) -> void:
	PixelGlyphs.draw(ci, button, rect)

## A panel style: a pixel box (stepped corners, 1-block border, hard shadow), see PixelBox.
static var _boxes := {}
## UIKit.panel's box from a cache, for drawing it as is (never change the returned box): no allocation per frame.
static func box(color: Color = PANEL, radius: int = 16, border: Color = EDGE) -> PixelBox:
	var key := [color, radius, border]
	var b: PixelBox = _boxes.get(key)
	if b == null:
		if _boxes.size() > 1024:
			_boxes.clear()  # animated alphas make new keys; keep the cache bounded
		b = panel(color, radius, border)
		_boxes[key] = b
	return b

static func panel(color: Color = PANEL, radius: int = 16, border: Color = EDGE) -> PixelBox:
	var s := PixelBox.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(2)
	s.border_color = border
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 6)
	return s

## The focus frame (one look for every focusable thing): a thick gold block ring with a dark keyline on both sides,
## gold corner brackets, breathing in two steps of one block (still under Reduce Motion). Drawn on top by its caller.
## How far the focus frame reaches beyond its item at most (brackets and keyline, breathing included).
const FOCUS_REACH := 5 * PX

static func draw_focus(ci: CanvasItem, rect: Rect2, _radius: float, t: float) -> void:
	var b := 0.0 if GameSettings.still() else (PX if fmod(t * 1.5, 1.0) < 0.5 else 0.0)
	# Rings from the inside out: dark keyline (1 block, on the item's edge), gold (2 blocks), dark keyline (1 block);
	# gold corner brackets standing one block out of the gold ring, keylined. Reach: FOCUS_REACH (12 px, 15 breathing)
	# beyond the item, so layouts keep that much clear of headings, labels and neighbours.
	var r := PixelDraw.snap_rect(rect).grow(2 * PX + b)
	PixelDraw.ring(ci, r.grow(PX), PX, 2, KEYLINE)
	PixelDraw.ring(ci, r, 2 * PX, 1, FOCUS)
	PixelDraw.ring(ci, r.grow(-2 * PX), PX, 0, Color(KEYLINE, 0.85))
	var o := r.grow(PX)
	var arm := minf(6 * PX, PixelDraw.snap(minf(o.size.x, o.size.y) * 0.3))
	for corner in 4:
		var x := o.position.x if corner % 2 == 0 else o.end.x - arm
		var y := o.position.y if corner < 2 else o.end.y - 2 * PX
		var vx := o.position.x if corner % 2 == 0 else o.end.x - 2 * PX
		var vy := o.position.y if corner < 2 else o.end.y - arm
		ci.draw_rect(Rect2(x, y, arm, 2 * PX).grow(PX), KEYLINE)
		ci.draw_rect(Rect2(vx, vy, 2 * PX, arm).grow(PX), KEYLINE)
	for corner in 4:
		var x := o.position.x if corner % 2 == 0 else o.end.x - arm
		var y := o.position.y if corner < 2 else o.end.y - 2 * PX
		var vx := o.position.x if corner % 2 == 0 else o.end.x - 2 * PX
		var vy := o.position.y if corner < 2 else o.end.y - arm
		ci.draw_rect(Rect2(x, y, arm, 2 * PX), FOCUS)
		ci.draw_rect(Rect2(vx, vy, 2 * PX, arm), FOCUS)

## Largest on-grid font size (from `start` down to `smallest`) at which one line of `text` fits `width`. A pixel font
## steps through whole multiples of its native size only (never an in-between size) and never below two font pixels.
static func fit_line(f: Font, text: String, width: float, start: int, smallest: int = 12) -> int:
	var e := em(f)
	if e == 0.0:
		var fs := start
		while fs > smallest and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			fs -= 1
		return fs
	var k := maxi(2, floori(start / e + 0.05))
	var low := mini(k, maxi(2, ceili(smallest / e - 0.05)))
	while k > low and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, step(f, k)).x > width:
		k -= 1
	return step(f, k)

## Largest on-grid font size at which wrapped `text` fits a width x height box, its longest word included (a word wider
## than the box would otherwise be cut, not wrapped).
static func fit_block(f: Font, text: String, box: Vector2, start: int, smallest: int = 12) -> int:
	var longest := ""
	var widest := 0.0
	for part in text.replace("\n", " ").split(" ", false):
		var w := f.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, start).x
		if w > widest:
			widest = w
			longest = part
	var e := em(f)
	var k := maxi(2, floori(start / e + 0.05)) if e > 0.0 else 0
	var fs := start if e == 0.0 else step(f, k)
	var low := smallest if e == 0.0 else mini(fs, step(f, maxi(2, ceili(smallest / e - 0.05))))
	while fs > low and (f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, WRAP).y > box.y \
			or f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x):
		if e == 0.0:
			fs -= 1
		else:
			k -= 1
			fs = step(f, k)
	return fs

## Draws wrapped text centred (or `align`ed across) inside `rect`, at the largest on-grid size that fits. `top` starts
## the text at the top of the box instead of centring it (card text); `smallest` is the size it never shrinks below.
static func draw_block(ci: CanvasItem, f: Font, rect: Rect2, text: String, start: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, top: bool = false, smallest: int = 12) -> void:
	var fs := fit_block(f, text, rect.size, start, smallest)
	# The display face's smallest step is 40: a heading that still does not fit goes to the body face.
	if em(f) == FACES.display[1] and not _block_fits(f, text, rect.size, fs):
		f = font("text")
		fs = fit_block(f, text, rect.size, T_M, smallest)
	if not _block_fits(f, text, Vector2(rect.size.x, 1e6), fs):
		# A word wider than the box even at the smallest size: broken with a hyphen (wrap_lines), and only beyond the
		# box's lines ended with a visible "…" (never a silent cut).
		var lh := roundf(f.get_height(fs))
		var fit := fit_lines(f, text, rect.size.x, fs, fs, maxi(1, floori(rect.size.y / lh)))
		var y0: float = rect.position.y + (0.0 if top else (rect.size.y - lh * fit[1].size()) / 2.0) + f.get_ascent(fs)
		draw_lines(ci, f, Vector2(rect.position.x, y0), fit, rect.size.x, color, align)
		return
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, WRAP).y
	var y := rect.position.y + (0.0 if top else (rect.size.y - h) / 2.0) + f.get_ascent(fs)
	ci.draw_multiline_string(f, Vector2(roundf(rect.position.x), roundf(y)), text, align, rect.size.x, fs, -1, color, WRAP)

## The height draw_block's text takes at `fs` in a box `width` wide: Godot's own wrap when every word fits, else the
## hyphenated wrap_lines (the path draw_block takes then).
static func block_height(f: Font, text: String, width: float, fs: int) -> float:
	if _block_fits(f, text, Vector2(width, 1e6), fs):
		return f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, WRAP).y
	return wrap_lines(f, text, width, fs).size() * roundf(f.get_height(fs))

static func _block_fits(f: Font, text: String, box: Vector2, fs: int) -> bool:
	if f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, WRAP).y > box.y:
		return false
	for part in text.replace("\n", " ").split(" ", false):
		if f.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x:
			return false
	return true

## The font and on-grid size for one line of `text` in `width`: `f` stepped down to its smallest size, then, if a
## display-face line still does not fit, the body face (whose steps are smaller). [font, size]
static func fit_face(f: Font, text: String, width: float, start: int, smallest: int = 12) -> Array:
	var fs := fit_line(f, text, width, start, smallest)
	if em(f) == FACES.display[1] and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		var t := font("text")
		return [t, fit_line(t, text, width, T_M, smallest)]
	return [f, fs]

## One line of `text` in `width`: [font, size, text] — fit_face, and a text too wide even then ends in a visible "…".
static func fit_one(f: Font, text: String, width: float, start: int, smallest: int = T_S) -> Array:
	var ff := fit_face(f, text, width, start, smallest)
	var fit := fit_lines(ff[0], text, width, ff[1], ff[1], 1)
	return [ff[0], ff[1], fit[1][0]]

## One label in `width`: [size, lines]. One line at the largest on-grid step from `start` down to `smallest`; text that
## does not fit even there wraps at `smallest` into at most `max_lines` lines, and only a text longer than that ends its
## last line in a visible "…" (never cut silently, never wider than `width`).
static func fit_lines(f: Font, text: String, width: float, start: int, smallest: int, max_lines: int = 2) -> Array:
	var fs := fit_line(f, text, width, start, smallest)
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return [fs, PackedStringArray([text])]
	var lines := wrap_lines(f, text, width, fs)
	if lines.size() > max_lines:
		var rest := " ".join(lines.slice(max_lines - 1))
		lines = lines.slice(0, max_lines - 1)
		lines.append(rest)
	for i in lines.size():
		var l: String = lines[i]
		if f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			while l.length() > 1 and f.get_string_size(l + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				l = l.left(-1)
			lines[i] = l.strip_edges() + "…"
	return [fs, lines]

## Draws `fit_lines` output: the first baseline at `at` (or, with `up`, the LAST baseline at `at`, lines stacked above),
## each line `align`ed across `width`. Returns the height the extra lines took (0 for one line).
static func draw_lines(ci: CanvasItem, f: Font, at: Vector2, fit: Array, width: float, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, up: bool = false) -> float:
	var fs: int = fit[0]
	var lines: PackedStringArray = fit[1]
	var lh := roundf(f.get_height(fs))
	var y := at.y - (lh * (lines.size() - 1) if up else 0.0)
	for l in lines:
		ci.draw_string(f, Vector2(roundf(at.x), roundf(y)), l, align, width, fs, color)
		y += lh
	return lh * (lines.size() - 1)

## `text` broken into lines no wider than `width` at size `fs` (greedy, at spaces; a word wider than the line keeps a
## line of its own, broken with a hyphen when it is wider than the line). Callers cache the result: it measures every word.
static func wrap_lines(f: Font, text: String, width: float, fs: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	var words := PackedStringArray()
	# A word wider than the line is broken into pieces that fit (never cut, never wider than the line): after its own
	# hyphen when it has one there ("Tribe-" / "Infecting"), else with an added hyphen.
	for word in text.split(" ", false):
		while word.length() > 1 and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			var h := word.rfind("-", word.length() - 2)
			while h > 0 and f.get_string_size(word.left(h + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				h = word.rfind("-", h - 1)
			if h > 0:
				words.append(word.left(h + 1))
				word = word.substr(h + 1)
				continue
			var n := word.length() - 1
			while n > 1 and f.get_string_size(word.left(n) + "-", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				n -= 1
			words.append(word.left(n) + "-")
			word = word.substr(n)
		words.append(word)
	for word in words:
		var probe := word if line == "" else line + " " + word
		if line != "" and f.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = word
		else:
			line = probe
	if line != "":
		out.append(line)
	return out

## The stage px of one font pixel at size `fs` (2 or 3 and multiples; 1 for other fonts).
static func font_px(f: Font, fs: int) -> float:
	var e := em(f)
	return 1.0 if e == 0.0 else float(maxi(1, roundi(fs / e)))

const _OX := [-1, 0, 1, -1, 1, -1, 0, 1]
const _OY := [-1, -1, -1, 0, 0, 1, 1, 1]
## One line of text with a hard pixel outline one font pixel wide (8 offset copies in `outline`), then the text.
static func outline_string(ci: CanvasItem, f: Font, at: Vector2, text: String, fs: int, color: Color, outline: Color = KEYLINE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1) -> void:
	var k := font_px(f, fs)
	at = at.round()
	var o := Color(outline, outline.a * color.a)
	for d in 8:
		var off := Vector2(_OX[d], _OY[d]) * k
		ci.draw_string(f, at + off, text, align, width, fs, o)
	ci.draw_string(f, at, text, align, width, fs, color)

## One line of text with a hard drop shadow one font pixel down-right (headings, numbers on art).
static func shadow_string(ci: CanvasItem, f: Font, at: Vector2, text: String, fs: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1) -> void:
	var k := font_px(f, fs)
	at = at.round()
	ci.draw_string(f, at + Vector2(k, k), text, align, width, fs, Color(KEYLINE, 0.9 * color.a))
	ci.draw_string(f, at, text, align, width, fs, color)

## Challenge level colours (mobile.css level-badge / completed portrait): [gradient from, gradient to, border].
const LEVEL := {
	-1: ["5d7283", "2b3948", "c5d6e3"], 0: ["31966c", "104a36", "72deb1"], 1: ["368cd0", "173c89", "85c9ff"],
	2: ["9860cf", "4b2379", "d5a5ff"], 3: ["d14f70", "7d183c", "ff95b1"], 4: ["dc853d", "8b3c12", "ffc18c"],
	5: ["e9eef3", "7f8f9c", "ffffff"], 6: ["ff4f8b", "45c8ff", "ffffff"],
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

## The largest rect of `sz`'s aspect inside `rect`, centred across, `ay` down.
static func contain_size(sz: Vector2, rect: Rect2, ay: float = 0.5) -> Rect2:
	var k := minf(rect.size.x / sz.x, rect.size.y / sz.y)
	var out := sz * k
	return Rect2(rect.position + Vector2((rect.size.x - out.x) / 2.0, (rect.size.y - out.y) * ay), out)

## Draws `tex` stretched over `dest`, showing only the part inside `clip` (the source region is cut to match).
static func draw_clipped(ci: CanvasItem, tex: Texture2D, dest: Rect2, clip: Rect2, modulate: Color = Color.WHITE) -> void:
	var shown := dest.intersection(clip)
	if shown.size.x <= 0.0 or shown.size.y <= 0.0:
		return
	var k := tex.get_size() / dest.size
	PixelArt.region(ci, tex, shown, Rect2((shown.position - dest.position) * k, shown.size * k), modulate)

## Vertical fade from transparent to `color` in flat bands (pixel look: no smooth gradient).
static func draw_fade(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	PixelDraw.fade(ci, rect, color)

## Text with a dark pixel outline (the web roster's stroked names), one line, shrunk to `width` and centred on `center_x`.
static func draw_outlined(ci: CanvasItem, f: Font, text: String, center_x: float, baseline: float, width: float, start: int, color: Color, smallest: int = 12) -> void:
	var ff: Array = fit_face(f, text, width, start, smallest)
	var w: float = ff[0].get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ff[1]).x
	outline_string(ci, ff[0], Vector2(center_x - w / 2.0, baseline), text, ff[1], color)

static var _grey: ShaderMaterial
## Greyscale material for locked pictures (web: filter grayscale(1)).
static func grey_material() -> ShaderMaterial:
	if _grey == null:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV) * COLOR;\n\tfloat l = dot(c.rgb, vec3(0.299, 0.587, 0.114));\n\tCOLOR = vec4(vec3(l), c.a);\n}\n"
		_grey = ShaderMaterial.new()
		_grey.shader = sh
	return _grey
