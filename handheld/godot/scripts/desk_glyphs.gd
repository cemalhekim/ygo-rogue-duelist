class_name DeskGlyphs
## Desk mode prompts on the PX grid (keyboard and mouse plan), the counterpart of PixelGlyphs' pad buttons: key caps
## spelled with the pixel letters, a mouse with its left / right button or wheel lit, and the four arrow keys.
## A prompt is named by a token:
##   "mouse:left" / "mouse:right" / "mouse:wheel"   a mouse button
##   "keys:arrows"                                  the arrow keys (focus moves)
##   "hk:<action id>"                               the action's live first key (Hotkeys, so a rebinding shows)
##   "key:<web key name>"                           one fixed key ("key:Enter")
## Legend entries name the tokens (see Legend); DEFAULTS gives the desk prompt of a pad button where every screen
## means the same by it.

const P := PixelDraw.P
const DEFAULTS := {"a": "mouse:left", "b": "hk:back", "dpad": "keys:arrows"}
const CAP := Color("dfe7ec")
const LIT := Color("2f9fb3")
## The mouse, rows top to bottom: "k" keyline, "w" body, "L" / "R" the buttons, "m" the wheel.
const MOUSE := [
	".kkkkkkk.",
	"kLLLkRRRk",
	"kLLLmRRRk",
	"kLLLmRRRk",
	"kkkkkkkkk",
	"kwwwwwwwk",
	"kwwwwwwwk",
	"kwwwwwwwk",
	"kwwwwwwwk",
	".kwwwwwk.",
	"..kkkkk..",
]
## Small arrows for the arrow-key caps (3 wide).
const TINY := {
	"up": [".#.", "###"], "down": ["###", ".#."], "left": [".#", "##", ".#"], "right": ["#.", "##", "#."],
}

## The key a token shows ("" for a mouse or the arrow keys, or an action without a key).
static func key_of(token: String) -> String:
	if token.begins_with("hk:"):
		return Hotkeys.first_key(token.substr(3))
	if token.begins_with("key:"):
		return token.substr(4)
	return ""

## False for a token that draws nothing (an action without any key).
static func shows(token: String) -> bool:
	return token.begins_with("mouse:") or token == "keys:arrows" or key_of(token) != ""

## The prompt's width at height `h` (stage px).
static func width(token: String, h: float) -> float:
	if token.begins_with("mouse:"):
		return MOUSE[0].length() * P
	if token == "keys:arrows":
		return 3 * 6 * P + 2 * P
	var key := key_of(token)
	if key == "":
		return 0.0
	var cap := _cap_h(h)
	if Hotkeys.ARROWS.has(key):
		return cap
	var label := Hotkeys.key_label(key).to_upper()
	return maxf(cap, (PixelGlyphs.word_blocks(label) + 6) * P)

## Draws the prompt left-aligned in `rect`, centred on its height.
static func draw(ci: CanvasItem, token: String, rect: Rect2) -> void:
	var cy := rect.get_center().y
	var x := PixelDraw.snap(rect.position.x)
	if token.begins_with("mouse:"):
		_mouse(ci, Vector2(x, PixelDraw.snap(cy - MOUSE.size() * P / 2.0)), token.substr(6))
	elif token == "keys:arrows":
		var cw := 6 * P
		var chh := 5 * P
		var top := PixelDraw.snap(cy - chh - P / 2.0)
		_small_cap(ci, Rect2(x + cw + P, top, cw, chh), "up")
		for i in 3:
			_small_cap(ci, Rect2(x + i * (cw + P), top + chh + P, cw, chh), ["left", "down", "right"][i])
	else:
		var key := key_of(token)
		if key == "":
			return
		var r := Rect2(x, PixelDraw.snap(cy - _cap_h(rect.size.y) / 2.0), width(token, rect.size.y), _cap_h(rect.size.y))
		cap(ci, r, key)

## A key cap in `r` showing `key` (web key name).
static func cap(ci: CanvasItem, r: Rect2, key: String) -> void:
	PixelDraw.fill(ci, Rect2(r.position + Vector2(0, P), r.size), 1, UIKit.KEYLINE)
	PixelDraw.panel(ci, r, CAP, UIKit.KEYLINE, 1)
	var c := PixelDraw.snap_rect(r).get_center() - Vector2(0, P / 2.0)
	if Hotkeys.ARROWS.has(key):
		var dir: String = key.substr(5).to_lower()
		PixelGlyphs.icon(ci, "arrow_" + dir, c, PixelGlyphs.LETTER_DARK)
	else:
		PixelGlyphs.word(ci, Hotkeys.key_label(key).to_upper(), c, PixelGlyphs.LETTER_DARK)

static func _cap_h(h: float) -> float:
	return PixelDraw.snap(minf(h, 48.0) * 0.8)

static func _small_cap(ci: CanvasItem, r: Rect2, dir: String) -> void:
	ci.draw_rect(r.grow(P), UIKit.KEYLINE)
	ci.draw_rect(r, CAP)
	var rows: Array = TINY[dir]
	var w: int = str(rows[0]).length()
	var o := Vector2(PixelDraw.snap(r.get_center().x - w * P / 2.0), PixelDraw.snap(r.get_center().y - rows.size() * P / 2.0))
	for y in rows.size():
		for xx in w:
			if str(rows[y])[xx] == "#":
				ci.draw_rect(Rect2(o + Vector2(xx, y) * P, Vector2(P, P)), PixelGlyphs.LETTER_DARK)

static func _mouse(ci: CanvasItem, o: Vector2, part: String) -> void:
	var lit: String = {"left": "L", "right": "R", "wheel": "m"}.get(part, "")
	for y in MOUSE.size():
		var row: String = MOUSE[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var color := UIKit.KEYLINE
			if ch == lit:
				color = LIT
			elif ch == "m":
				color = Color("5b6870")
			elif ch in ["w", "L", "R"]:
				color = CAP
			ci.draw_rect(Rect2(o + Vector2(x, y) * P, Vector2(P, P)), color)
