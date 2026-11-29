class_name PixelGlyphs
## Controller button prompts as pixel icons on the PX grid (Task 8F), drawn from a handful of rects (no textures):
## A/B/X/Y as stepped coloured discs with a pixel letter, bumpers/triggers as light pills with pixel letters, Start
## (three bars) and Select (two squares) as pills, the D-pad as a pixel cross. Letters are 3x5 blocks.

const P := PixelDraw.P
## The face buttons' own colours (the controller's colour code, not a UI state).
const FACE := {"a": Color("4fae3f"), "b": Color("d8433b"), "x": Color("3b78d8"), "y": Color("d2a536")}
const PILL := Color("dfe7ec")
const LETTER_DARK := Color("162027")
## 3x5 letters, rows top to bottom, bits left to right.
## The whole alphabet, the digits and the punctuation keys carry: key caps in desk mode (DeskGlyphs) spell key names.
const LETTERS := {
	"A": [2, 5, 7, 5, 5], "B": [6, 5, 6, 5, 6], "C": [3, 4, 4, 4, 3], "D": [6, 5, 5, 5, 6], "E": [7, 4, 6, 4, 7],
	"F": [7, 4, 6, 4, 4], "G": [3, 4, 5, 5, 3], "H": [5, 5, 7, 5, 5], "I": [7, 2, 2, 2, 7], "J": [1, 1, 1, 5, 2],
	"K": [5, 5, 6, 5, 5], "L": [4, 4, 4, 4, 7], "M": [5, 7, 7, 5, 5], "N": [6, 5, 5, 5, 5], "O": [2, 5, 5, 5, 2],
	"P": [6, 5, 6, 4, 4], "Q": [2, 5, 5, 6, 3], "R": [6, 5, 6, 5, 5], "S": [3, 4, 2, 1, 6], "T": [7, 2, 2, 2, 2],
	"U": [5, 5, 5, 5, 7], "V": [5, 5, 5, 5, 2], "W": [5, 5, 7, 7, 5], "X": [5, 5, 2, 5, 5], "Y": [5, 5, 2, 2, 2],
	"Z": [7, 1, 2, 4, 7],
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [6, 1, 2, 4, 7], "3": [6, 1, 2, 1, 6], "4": [5, 5, 7, 1, 1],
	"5": [7, 4, 6, 1, 6], "6": [3, 4, 7, 5, 7], "7": [7, 1, 2, 2, 2], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 6],
	"-": [0, 0, 7, 0, 0], "=": [0, 7, 0, 7, 0], ".": [0, 0, 0, 0, 2], ",": [0, 0, 0, 2, 4], "/": [1, 1, 2, 4, 4],
	"\\": [4, 4, 2, 1, 1], ";": [0, 2, 0, 2, 4], "'": [2, 2, 0, 0, 0], "[": [6, 4, 4, 4, 6], "]": [3, 1, 1, 1, 3],
	"`": [4, 2, 0, 0, 0], "?": [6, 1, 2, 0, 2], " ": [0, 0, 0, 0, 0],
}

## Draws the prompt for `button` (a b x y lb rb lt rt start select dpad) centred in `rect`.
static func draw(ci: CanvasItem, button: String, rect: Rect2) -> void:
	var c := rect.get_center()
	var d := PixelDraw.snap(minf(rect.size.x, rect.size.y))
	match button:
		"a", "b", "x", "y":
			PixelDraw.disc(ci, c + Vector2(0, P), d / 2.0, UIKit.KEYLINE)
			PixelDraw.disc(ci, c, d / 2.0, UIKit.KEYLINE)
			PixelDraw.disc(ci, c, d / 2.0 - P, FACE[button])
			PixelDraw.disc(ci, c + Vector2(-P, -P), d / 2.0 - 3 * P, Color(FACE[button]).lightened(0.18))
			_word(ci, button.to_upper(), c, Color.WHITE)
		"lb", "rb", "lt", "rt":
			var r := Rect2(c - Vector2(d / 2.0, d * 0.34), Vector2(d, PixelDraw.snap(d * 0.68)))
			_pill(ci, r)
			_word(ci, button.to_upper(), r.get_center(), LETTER_DARK)
		"start", "select":
			var r := Rect2(c - Vector2(d * 0.42, d * 0.34), Vector2(PixelDraw.snap(d * 0.84), PixelDraw.snap(d * 0.68)))
			_pill(ci, r)
			var m := PixelDraw.snap_rect(r).get_center()
			if button == "start":
				for i in 3:
					ci.draw_rect(Rect2(PixelDraw.snap(m.x - 2 * P), PixelDraw.snap(m.y - 2.5 * P) + i * 2 * P, 4 * P, P), LETTER_DARK)
			else:
				var o := Vector2(PixelDraw.snap(m.x - 2.5 * P), PixelDraw.snap(m.y - 2.5 * P))
				PixelDraw.ring(ci, Rect2(o, Vector2(3 * P, 3 * P)), P, 0, LETTER_DARK)
				PixelDraw.ring(ci, Rect2(o + Vector2(2 * P, 2 * P), Vector2(3 * P, 3 * P)), P, 0, LETTER_DARK)
		_:
			# D-pad: a light cross with a dark keyline and a darker centre.
			var arm := PixelDraw.snap(d / 3.0)
			var o := Vector2(PixelDraw.snap(c.x - d / 2.0), PixelDraw.snap(c.y - d / 2.0))
			ci.draw_rect(Rect2(o + Vector2(arm, 0), Vector2(arm, d)).grow(P), UIKit.KEYLINE)
			ci.draw_rect(Rect2(o + Vector2(0, arm), Vector2(d, arm)).grow(P), UIKit.KEYLINE)
			ci.draw_rect(Rect2(o + Vector2(arm, 0), Vector2(arm, d)), PILL)
			ci.draw_rect(Rect2(o + Vector2(0, arm), Vector2(d, arm)), PILL)
			ci.draw_rect(Rect2(o + Vector2(arm, arm), Vector2(arm, arm)).grow(-P), Color("8d9aa2"))

static func _pill(ci: CanvasItem, r: Rect2) -> void:
	PixelDraw.fill(ci, Rect2(r.position + Vector2(0, P), r.size), 1, UIKit.KEYLINE)
	PixelDraw.panel(ci, r, PILL, UIKit.KEYLINE, 1)

## Pixel letters (3x5 blocks, one block apart) centred on `c`.
static func word(ci: CanvasItem, text: String, c: Vector2, color: Color) -> void:
	_word(ci, text, c, color)

static func _word(ci: CanvasItem, word: String, c: Vector2, color: Color) -> void:
	var w := word_blocks(word)
	var x0 := PixelDraw.snap(c.x - w * P / 2.0)
	var y0 := PixelDraw.snap(c.y - 2.5 * P)
	var x := 0
	for i in word.length():
		var cols := _cols(word[i])
		var rows: Array = WIDE.get(word[i], LETTERS.get(word[i], LETTERS["?"]))
		for row in rows.size():
			var bits: int = rows[row]
			for col in cols:
				if bits & ((1 << (cols - 1)) >> col):
					ci.draw_rect(Rect2(x0 + (x + col) * P, y0 + row * P, P, P), color)
		x += cols + 1

## The width of `word` in blocks (letters three blocks wide, WIDE ones four, one block apart).
static func word_blocks(word: String) -> int:
	var w := -1
	for ch in word:
		w += _cols(ch) + 1
	return maxi(w, 0)

static func _cols(ch: String) -> int:
	return 4 if WIDE.has(ch) else 3

## Letters a 3x5 block cannot draw unmistakably, four blocks wide (Q: an O with a diagonal tail).
const WIDE := {"Q": [6, 9, 9, 10, 5]}

## Small pixel icons (rows of a bitmap, "#" = block): stars, the No cross, locks, arrows, a check, a heart.
const ICONS := {
	"star": ["...#...", "...#...", "..###..", "#######", ".#####.", "..###..", ".##.##.", "##...##"],
	"star_outline": ["...#...", "...#...", "..#.#..", "###.###", ".#...#.", "..#.#..", ".##.##.", "##...##"],
	"cross": ["##...##", ".##.##.", "..###..", "...#...", "..###..", ".##.##.", "##...##"],
	"lock": [".###.", "#...#", "#...#", "#####", "#####", "#####", "#####"],
	"unlock": [".###.", "#...#", "#....", "#####", "#####", "#####", "#####"],
	"arrow_right": ["..#..", "..##.", "#####", "..##.", "..#.."],
	"arrow_left": ["..#..", ".##..", "#####", ".##..", "..#.."],
	"arrow_up": ["..#..", ".###.", "#####", "..#..", "..#.."],
	"arrow_down": ["..#..", "..#..", "#####", ".###.", "..#.."],
	"check": ["....#", "...##", "#.##.", "###..", ".#..."],
	"heart": [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."],
	"question": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
	"play_right": ["#...", "##..", "###.", "####", "###.", "##..", "#..."],
	"play_left": ["...#", "..##", ".###", "####", ".###", "..##", "...#"],
	"reset": ["#.###..", "##...#.", "###...#", "......#", "#.....#", ".#...#.", "..###.."],
}

## Draws icon `name` centred on `c`, each bitmap cell `b` stage px (a whole number of blocks).
static func icon(ci: CanvasItem, name: String, c: Vector2, color: Color, b: float = P) -> void:
	var rows: Array = ICONS.get(name, [])
	if rows.is_empty():
		return
	var w: int = str(rows[0]).length()
	var x0 := PixelDraw.snap(c.x - w * b / 2.0)
	var y0 := PixelDraw.snap(c.y - rows.size() * b / 2.0)
	for r in rows.size():
		var row: String = rows[r]
		var run := -1
		for k in w + 1:
			var on := k < w and row[k] == "#"
			if on and run < 0:
				run = k
			elif not on and run >= 0:
				ci.draw_rect(Rect2(x0 + run * b, y0 + r * b, (k - run) * b, b), color)
				run = -1

## An icon with a one-cell dark outline behind it (on pictures).
static func icon_outlined(ci: CanvasItem, name: String, c: Vector2, color: Color, b: float = P) -> void:
	icon(ci, name, c + Vector2(b, 0), UIKit.KEYLINE, b)
	icon(ci, name, c + Vector2(-b, 0), UIKit.KEYLINE, b)
	icon(ci, name, c + Vector2(0, b), UIKit.KEYLINE, b)
	icon(ci, name, c + Vector2(0, -b), UIKit.KEYLINE, b)
	icon(ci, name, c, color, b)
