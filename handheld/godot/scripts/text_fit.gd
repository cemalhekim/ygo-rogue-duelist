class_name TextFit
## Text that always fits its box (split from UIKit): the largest on-grid size of a pixel font for one line, a wrapped
## block or a few lines, drawing such text, and the wrapping itself. The busiest entry points stay reachable as UIKit.*
## (fit_line, draw_block, fit_lines, draw_lines).

## Largest on-grid font size (from `start` down to `smallest`) at which one line of `text` fits `width`. A pixel font
## steps through whole multiples of its native size only (never an in-between size) and never below two font pixels.
static func fit_line(f: Font, text: String, width: float, start: int, smallest: int = 12) -> int:
	var e := UIKit.em(f)
	if e == 0.0:
		var fs := start
		while fs > smallest and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			fs -= 1
		return fs
	var k := maxi(2, floori(start / e + 0.05))
	var low := mini(k, maxi(2, ceili(smallest / e - 0.05)))
	while k > low and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.step(f, k)).x > width:
		k -= 1
	return UIKit.step(f, k)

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
	var e := UIKit.em(f)
	var k := maxi(2, floori(start / e + 0.05)) if e > 0.0 else 0
	var fs := start if e == 0.0 else UIKit.step(f, k)
	var low := smallest if e == 0.0 else mini(fs, UIKit.step(f, maxi(2, ceili(smallest / e - 0.05))))
	while fs > low and (f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, UIKit.WRAP).y > box.y \
			or f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x):
		if e == 0.0:
			fs -= 1
		else:
			k -= 1
			fs = UIKit.step(f, k)
	return fs

## Draws wrapped text centred (or `align`ed across) inside `rect`, at the largest on-grid size that fits. `top` starts
## the text at the top of the box instead of centring it (card text); `smallest` is the size it never shrinks below.
static func draw_block(ci: CanvasItem, f: Font, rect: Rect2, text: String, start: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, top: bool = false, smallest: int = 12) -> void:
	var fs := fit_block(f, text, rect.size, start, smallest)
	# The display face's smallest step is 40: a heading that still does not fit goes to the body face.
	if UIKit.em(f) == UIKit.FACES.display[1] and not _block_fits(f, text, rect.size, fs):
		f = UIKit.font("text")
		fs = fit_block(f, text, rect.size, UIKit.T_M, smallest)
	if not _block_fits(f, text, Vector2(rect.size.x, 1e6), fs):
		# A word wider than the box even at the smallest size: broken with a hyphen (wrap_lines), and only beyond the
		# box's lines ended with a visible "…" (never a silent cut).
		var lh := roundf(f.get_height(fs))
		var fit := fit_lines(f, text, rect.size.x, fs, fs, maxi(1, floori(rect.size.y / lh)))
		var y0: float = rect.position.y + (0.0 if top else (rect.size.y - lh * fit[1].size()) / 2.0) + f.get_ascent(fs)
		draw_lines(ci, f, Vector2(rect.position.x, y0), fit, rect.size.x, color, align)
		return
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, -1, UIKit.WRAP).y
	var y := rect.position.y + (0.0 if top else (rect.size.y - h) / 2.0) + f.get_ascent(fs)
	ci.draw_multiline_string(f, Vector2(roundf(rect.position.x), roundf(y)), text, align, rect.size.x, fs, -1, color, UIKit.WRAP)

## The height draw_block's text takes at `fs` in a box `width` wide: Godot's own wrap when every word fits, else the
## hyphenated wrap_lines (the path draw_block takes then).
static func block_height(f: Font, text: String, width: float, fs: int) -> float:
	if _block_fits(f, text, Vector2(width, 1e6), fs):
		return f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, UIKit.WRAP).y
	return wrap_lines(f, text, width, fs).size() * roundf(f.get_height(fs))

static func _block_fits(f: Font, text: String, box: Vector2, fs: int) -> bool:
	if f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x, fs, -1, UIKit.WRAP).y > box.y:
		return false
	for part in text.replace("\n", " ").split(" ", false):
		if f.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x:
			return false
	return true

## The font and on-grid size for one line of `text` in `width`: `f` stepped down to its smallest size, then, if a
## display-face line still does not fit, the body face (whose steps are smaller). [font, size]
static func fit_face(f: Font, text: String, width: float, start: int, smallest: int = 12) -> Array:
	var fs := fit_line(f, text, width, start, smallest)
	if UIKit.em(f) == UIKit.FACES.display[1] and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		var t := UIKit.font("text")
		return [t, fit_line(t, text, width, UIKit.T_M, smallest)]
	return [f, fs]

## One line of `text` in `width`: [font, size, text] — fit_face, and a text too wide even then ends in a visible "…".
static func fit_one(f: Font, text: String, width: float, start: int, smallest: int = UIKit.T_S) -> Array:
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
	var e := UIKit.em(f)
	return 1.0 if e == 0.0 else float(maxi(1, roundi(fs / e)))
