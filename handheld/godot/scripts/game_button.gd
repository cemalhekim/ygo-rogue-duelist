class_name GameButton
extends Control
## A game button (handheld design §4): chunky pixel key (stepped corners, keyline, block lip), the gold focus frame, a press squash and a
## spring back. Focus and presses come from the screen's pad handling; in desk mode the screen's pointer_focus and
## Pointer's click mapping reach the same paths (the button itself takes no mouse events), with stage_rect() as target.

var text := ""
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.2)
		focused = v
## A disabled button is greyed (screens never focus it); an active one is the chosen option of a group (variant picker).
var disabled := false
var active := false
## A coloured face (the web's primary buttons); transparent keeps the panel colour.
var tint := Color(0, 0, 0, 0)
## Price labels (web "Reveal · [coin] 15", "↻ REROLL [coin] 30"): an icon drawn after the text, then `suffix`;
## `refresh` draws the ↻ mark before the text (the game fonts have no such glyph).
var icon: Texture2D
var suffix := ""
var refresh := false
## Largest font size; the text shrinks below it until it fits the button.
var font_size := 0
## A face shared with the button's peers [font, size] (share_face); empty: the button fits its own label.
var peer_face: Array = []
var scl := Spring.new(1.0, 320.0, 18.0)
var _t := 0.0

static func make(label: String, at: Vector2, sz: Vector2) -> GameButton:
	var b := GameButton.new()
	b.text = label
	b.position = at
	b.size = sz
	b.pivot_offset = sz / 2
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

## The button's rect on the stage at rest (the press squash and focus bounce do not move the target): a Pointer target.
func stage_rect() -> Rect2:
	var parent := get_parent() as CanvasItem
	var r := Rect2(position, size)
	return parent.get_global_transform() * r if parent else r

func punch() -> void:
	scl.kick(-3.0)

func _process(dt: float) -> void:
	_t += dt
	scl.target = 1.0  # rest at 1.0 (Task 8F: on the PX grid); the focus kick still bounces
	scl.step(dt)
	scale = Vector2.ONE * scl.value
	queue_redraw()

func _draw() -> void:
	var r := PixelDraw.snap_rect(Rect2(Vector2.ZERO, size))
	var face := UIKit.PANEL_HI if focused else UIKit.PANEL
	var edge := UIKit.EDGE.lightened(0.25) if focused else UIKit.EDGE
	if active:
		face = UIKit.CURRENT.darkened(0.35)
		edge = UIKit.CURRENT_EDGE
	if tint.a > 0.0:
		face = tint.lightened(0.12) if focused else tint
		edge = tint.lightened(0.35)
	if disabled:
		face = UIKit.DISABLED
		edge = UIKit.DISABLED_EDGE
	# Lip under the face (a hard block shadow), the face, a 1-block keyline and a 1-block highlight row: a physical key.
	PixelDraw.fill(self, Rect2(r.position + Vector2(0, 2 * UIKit.PX), r.size), 2, UIKit.KEYLINE)
	PixelDraw.panel(self, r, face, UIKit.KEYLINE, 2)
	PixelDraw.ring(self, r.grow(-UIKit.PX), UIKit.PX, 1, edge)
	draw_rect(Rect2(r.position + Vector2(3 * UIKit.PX, 2 * UIKit.PX), Vector2(r.size.x - 6 * UIKit.PX, UIKit.PX)), Color(1, 1, 1, 0.12))
	var ink := UIKit.MUTED if disabled else UIKit.TEXT
	if text == "✕":
		# The close cross as a pixel icon (no font carries ✕ on the pixel grid).
		PixelGlyphs.icon(self, "cross", r.get_center(), ink, 2.0 * UIKit.PX)
		if focused:
			UIKit.draw_focus(self, r, 16, _t)
		return
	var ff: Array = peer_face if not peer_face.is_empty() else _fit_cached()
	var f: Font = ff[0]
	var fs: int = ff[1]
	var shown := _shown_text(f, fs)
	var x := roundf((size.x - _label_w(f, fs, shown)) / 2.0)
	var base := roundf(size.y * 0.5 + f.get_ascent(fs) * 0.5 - TextFit.font_px(f, fs))
	if refresh:
		_draw_refresh(Vector2(x + fs * 0.35, size.y * 0.5), fs * 0.3, ink)
		x += fs * 0.7 + 8.0
	UIKit.shadow_string(self, f, Vector2(x, base), shown, fs, ink)
	x += f.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if icon:
		var s := fs * 0.8
		# Centred on the digits' cap height (about 0.72 of the ascent) above the baseline, not on the button's middle.
		var mid := base - roundf(f.get_ascent(fs) * 0.72) / 2.0
		PixelArt.rect(self, icon, Rect2(x + 6.0, roundf(mid - s / 2.0), s, s), Color(1, 1, 1, 0.6) if disabled else Color.WHITE)
		x += s + 12.0
	UIKit.shadow_string(self, f, Vector2(x, base), suffix, fs, ink)
	if focused:
		UIKit.draw_focus(self, r, 16, _t)

## The label's own face and size [font, size]: the display face stepped down on its grid, then the body face (largest
## step that fits) when even the display's smallest step is too wide.
func fit() -> Array:
	var f := UIKit.font("display")
	var fs := UIKit.size(f, font_size if font_size > 0 else size.y * 0.62)
	while fs > UIKit.D_S and _label_w(f, fs) > size.x - 28:
		fs = UIKit.size(f, fs - UIKit.em(f))
	if _label_w(f, fs) <= size.x - 28:
		return [f, fs]
	f = UIKit.font("text")
	fs = UIKit.T_M
	while fs > UIKit.T_S and _label_w(f, fs) > size.x - 28:
		fs = UIKit.size(f, fs - UIKit.em(f))
	return [f, fs]

## fit() for the current text and size, computed again only when either changes (the button redraws every frame).
var _fit_key := ""
var _fit_val: Array = []
func _fit_cached() -> Array:
	var key := "%s|%s|%s|%d" % [text, suffix, size, font_size]
	if key != _fit_key:
		_fit_key = key
		_fit_val = fit()
	return _fit_val

## The label as drawn: whole when it fits the key at this face and size, else cut with a visible "…" (never wider
## than the key; probe_fit reports every label that needs it).
func _shown_text(f: Font, fs: int) -> String:
	if _label_w(f, fs) <= size.x - 28:
		return text
	var l := text
	while l.length() > 1 and _label_w(f, fs, l + "…") > size.x - 28:
		l = l.left(-1)
	return l.strip_edges() + "…"

## True when the label fits its key whole at the face and size it is drawn with.
func label_fits() -> bool:
	var ff: Array = peer_face if not peer_face.is_empty() else fit()
	return _label_w(ff[0], ff[1]) <= size.x - 28

## Peers (one row or list of buttons) share one face and size: the display face if every label fits it, else the body
## face; the smallest size any of them needs.
static func share_face(peers: Array) -> void:
	var fits: Array = peers.map(func(b: GameButton) -> Array: return b.fit())
	var body := fits.any(func(x: Array) -> bool: return x[0] != UIKit.font("display"))
	var f := UIKit.font("text") if body else UIKit.font("display")
	var fs := 999
	for i in peers.size():
		var x: Array = fits[i]
		fs = mini(fs, x[1] if x[0] == f else peers[i].fit_in(f))
	for b in peers:
		b.peer_face = [f, fs]

## The largest on-grid size of `f` at which this label fits.
func fit_in(f: Font) -> int:
	var fs := UIKit.size(f, (UIKit.T_M if f == UIKit.font("text") else font_size if font_size > 0 else size.y * 0.62))
	var low := UIKit.T_S if f == UIKit.font("text") else UIKit.D_S
	while fs > low and _label_w(f, fs) > size.x - 28:
		fs = UIKit.size(f, fs - UIKit.em(f))
	return fs

func _label_w(f: Font, fs: int, label: String = text) -> float:
	var w := f.get_string_size(label + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if icon:
		w += fs * 0.8 + 12.0
	if refresh:
		w += fs * 0.7 + 8.0
	return w

## ↻ as a 7 x 7 block bitmap (one block = UIKit.PX; the same drawing as the fonts' ↻), centred on `c`: an open ring
## with its arrow head at the top right, readable at any key size (the old stepped ring read as a blob).
const REFRESH := [".###.#.", "#...##.", "#..###.", "#......", "#.....#", ".#...#.", "..###.."]
func _draw_refresh(c: Vector2, _r: float, ink: Color) -> void:
	var o := Vector2(PixelDraw.snap(c.x - 3.5 * UIKit.PX), PixelDraw.snap(c.y - 3.5 * UIKit.PX))
	for y in REFRESH.size():
		var row: String = REFRESH[y]
		for x in row.length():
			if row[x] == "#":
				draw_rect(Rect2(o + Vector2(x, y) * UIKit.PX, Vector2(UIKit.PX, UIKit.PX)), ink)
