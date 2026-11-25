class_name PixelDraw
## The pixel GUI's drawing primitives (Task 8F): every panel, border, corner step, shadow, pip, bar, divider and card
## edge the game draws is made of whole PX blocks (UIKit.PX = 3 stage px, the "Soft" picture block) at positions
## snapped to the PX grid of the canvas item, from a few plain draw_rect calls (no anti-aliasing, no per-frame
## allocation). Corners are stepped by 0, 1 or 2 blocks; shadows are hard offset copies; fades are flat bands.

const P := 3.0

## A value rounded to the PX grid.
static func snap(v: float) -> float:
	return roundf(v / P) * P

## A rect whose corners lie on the PX grid (at least one block each way).
static func snap_rect(r: Rect2) -> Rect2:
	var a := Vector2(snap(r.position.x), snap(r.position.y))
	var b := Vector2(snap(r.end.x), snap(r.end.y))
	return Rect2(a, Vector2(maxf(P, b.x - a.x), maxf(P, b.y - a.y)))

## Corner steps for a former corner radius (stage px): square, one block or two blocks.
static func steps_for(radius: float) -> int:
	return 0 if radius <= 1.0 else (1 if radius < 12.0 else 2)

## A filled rect with stepped corners (`s` blocks: 0, 1 or 2), non-overlapping parts so a translucent colour stays even.
static func fill(ci: CanvasItem, r: Rect2, s: int, color: Color) -> void:
	fill_rid(ci.get_canvas_item(), r, s, color)

static func fill_rid(ci: RID, r: Rect2, s: int, color: Color) -> void:
	r = snap_rect(r)
	s = mini(s, int(minf(r.size.x, r.size.y) / (2.0 * P)))
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	if s <= 0:
		RenderingServer.canvas_item_add_rect(ci, r, color)
	elif s == 1:
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + P, y, w - 2 * P, h), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + P, P, h - 2 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - P, y + P, P, h - 2 * P), color)
	else:
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + 2 * P, y, w - 4 * P, h), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + P, y + P, P, h - 2 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - 2 * P, y + P, P, h - 2 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + 2 * P, P, h - 4 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - P, y + 2 * P, P, h - 4 * P), color)

## The border ring of a stepped rect: `t` thick (whole blocks), corners stepped by `s`; parts never overlap.
static func ring(ci: CanvasItem, r: Rect2, t: float, s: int, color: Color) -> void:
	ring_rid(ci.get_canvas_item(), r, t, s, color)

static func ring_rid(ci: RID, r: Rect2, t: float, s: int, color: Color) -> void:
	r = snap_rect(r)
	t = maxf(P, snap(t))
	s = mini(s, int(minf(r.size.x, r.size.y) / (2.0 * P)))
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	if s >= 2 and t <= P:
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + 2 * P, y, w - 4 * P, P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + 2 * P, y + h - P, w - 4 * P, P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + 2 * P, P, h - 4 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - P, y + 2 * P, P, h - 4 * P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + P, y + P, P, P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - 2 * P, y + P, P, P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + P, y + h - 2 * P, P, P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - 2 * P, y + h - 2 * P, P, P), color)
		return
	var c := P if s >= 1 else 0.0
	RenderingServer.canvas_item_add_rect(ci, Rect2(x + c, y, w - 2 * c, t), color)
	RenderingServer.canvas_item_add_rect(ci, Rect2(x + c, y + h - t, w - 2 * c, t), color)
	RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + t, t, h - 2 * t), color)
	RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - t, y + t, t, h - 2 * t), color)
	if c > 0.0 and t > P:
		RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + P, P, t - P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - P, y + P, P, t - P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x, y + h - t, P, t - P), color)
		RenderingServer.canvas_item_add_rect(ci, Rect2(x + w - P, y + h - t, P, t - P), color)

## A pixel panel: hard shadow (offset blocks), fill, a border ring of `t` (0: none), corners stepped by `s`.
static func panel(ci: CanvasItem, r: Rect2, fill_color: Color, border: Color, s: int = 1, t: float = P, shadow: Color = Color(0, 0, 0, 0), shadow_off: Vector2 = Vector2(0, P)) -> void:
	panel_rid(ci.get_canvas_item(), r, fill_color, border, s, t, shadow, shadow_off)

static func panel_rid(ci: RID, r: Rect2, fill_color: Color, border: Color, s: int = 1, t: float = P, shadow: Color = Color(0, 0, 0, 0), shadow_off: Vector2 = Vector2(0, P)) -> void:
	r = snap_rect(r)
	if shadow.a > 0.0:
		fill_rid(ci, Rect2(r.position + Vector2(snap(shadow_off.x), snap(shadow_off.y)), r.size), s, shadow)
	var has_border := border.a > 0.0 and t > 0.0
	t = maxf(P, snap(t)) if has_border else 0.0
	if fill_color.a > 0.0:
		if has_border:
			fill_rid(ci, r.grow(-t), maxi(0, s - int(t / P)), fill_color)
		else:
			fill_rid(ci, r, s, fill_color)
	if has_border:
		ring_rid(ci, r, t, s, border)

## A stepped disc (pips, coin tosses, A/B/X/Y glyphs): one rect per block row, `d` blocks across.
static func disc(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var n := maxi(1, int(roundf(radius * 2.0 / P)))
	var x0 := snap(center.x - n * P / 2.0)
	var y0 := snap(center.y - n * P / 2.0)
	var rr := n / 2.0
	for i in n:
		var dy := i + 0.5 - rr
		var half := floorf(sqrt(maxf(0.0, rr * rr - dy * dy)) + 0.35)
		if half <= 0.0:
			continue
		ci.draw_rect(Rect2(x0 + (rr - half) * P, y0 + i * P, half * 2.0 * P, P), color)

## A stepped ring (open circle) `t` blocks thick, e.g. progress rings and target markers.
static func circle_ring(ci: CanvasItem, center: Vector2, radius: float, t: int, color: Color) -> void:
	var n := maxi(2, int(roundf(radius * 2.0 / P)))
	var x0 := snap(center.x - n * P / 2.0)
	var y0 := snap(center.y - n * P / 2.0)
	var ro := n / 2.0
	var ri := maxf(0.0, ro - t)
	for i in n:
		var dy := i + 0.5 - ro
		var outer := floorf(sqrt(maxf(0.0, ro * ro - dy * dy)) + 0.35)
		var inner := floorf(sqrt(maxf(0.0, ri * ri - dy * dy)) + 0.35) if absf(dy) < ri else 0.0
		if outer <= 0.0:
			continue
		if inner <= 0.0:
			ci.draw_rect(Rect2(x0 + (ro - outer) * P, y0 + i * P, outer * 2.0 * P, P), color)
		else:
			ci.draw_rect(Rect2(x0 + (ro - outer) * P, y0 + i * P, (outer - inner) * P, P), color)
			ci.draw_rect(Rect2(x0 + (ro + inner) * P, y0 + i * P, (outer - inner) * P, P), color)

## A pill (fully stepped ends): a panel whose corner steps follow its height.
static func pill(ci: CanvasItem, r: Rect2, fill_color: Color, border: Color = Color(0, 0, 0, 0)) -> void:
	panel(ci, r, fill_color, border, 2 if r.size.y >= 8 * P else 1)

## A 1-block divider line (horizontal or vertical by its longer side).
static func divider(ci: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	if absf(to.x - from.x) >= absf(to.y - from.y):
		ci.draw_rect(snap_rect(Rect2(Vector2(minf(from.x, to.x), from.y), Vector2(absf(to.x - from.x), P))), color)
	else:
		ci.draw_rect(snap_rect(Rect2(Vector2(from.x, minf(from.y, to.y)), Vector2(P, absf(to.y - from.y)))), color)

## A straight pixel line between two points as a row of blocks (arrows, aim lines, rays): no anti-aliasing.
static func line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, blocks: int = 1) -> void:
	var d := b - a
	var n := int(maxf(absf(d.x), absf(d.y)) / P)
	var sz := Vector2.ONE * P * blocks
	for i in n + 1:
		var p := a + d * (float(i) / maxf(1.0, n))
		ci.draw_rect(Rect2(Vector2(snap(p.x), snap(p.y)) - sz / 2.0, sz), color)

## A progress / LP bar: dark trough with a 1-block keyline, the filled part flat with a 1-block highlight row.
static func bar(ci: CanvasItem, r: Rect2, frac: float, color: Color, trough: Color = Color("061017")) -> void:
	r = snap_rect(r)
	panel(ci, r, trough, UIKit.KEYLINE, 1)
	var inner := r.grow(-P)
	var w := snap(inner.size.x * clampf(frac, 0.0, 1.0))
	if w <= 0.0:
		return
	ci.draw_rect(Rect2(inner.position, Vector2(w, inner.size.y)), color)
	ci.draw_rect(Rect2(inner.position, Vector2(w, P)), color.lightened(0.3))

## Vertical fade from clear to `color` in flat bands (no smooth gradient).
static func fade(ci: CanvasItem, r: Rect2, color: Color, bands: int = 5, upward: bool = false) -> void:
	r = snap_rect(r)
	var bh := snap(r.size.y / bands)
	var y := r.position.y
	for i in bands:
		var h := bh if i < bands - 1 else r.end.y - y
		var k := float(i + 1) / bands
		if upward:
			k = 1.0 - float(i) / bands
		ci.draw_rect(Rect2(r.position.x, y, r.size.x, h), Color(color, color.a * k))
		y += h

## Card frame, under the picture: a hard shadow that grows as the card lifts (`lift` 0..1: 1 to 3 blocks).
static func card_under(ci: CanvasItem, r: Rect2, lift: float = 0.0, shade: float = 0.55) -> void:
	var off := P * (1.0 + roundf(clampf(lift, 0.0, 1.0) * 2.0))
	fill(ci, Rect2(r.position + Vector2(off, off), r.size).grow(P), 2, Color(0, 0, 0, shade))

## Card frame, over the picture: a dark 1-block outline whose stepped corners also mask the picture's corner blocks.
static func card_over(ci: CanvasItem, r: Rect2, edge: Color = UIKit.KEYLINE) -> void:
	ring(ci, r.grow(P), P, 2, edge)

## A card picture with its pixel frame (shadow, picture through PixelArt, outline).
static func card(ci: CanvasItem, tex: Texture2D, r: Rect2, lift: float = 0.0, modulate: Color = Color.WHITE) -> void:
	card_under(ci, r, lift, 0.55 * modulate.a)
	if tex:
		PixelArt.rect(ci, tex, r, modulate)
	card_over(ci, r, Color(UIKit.KEYLINE, modulate.a))
