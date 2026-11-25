class_name PixelBox
extends StyleBox
## A StyleBox drawn as a pixel panel (Task 8F): same property names as StyleBoxFlat (bg_color, border_color,
## set_border_width_all, set_corner_radius_all, shadow_size / shadow_color / shadow_offset, draw_center), so every
## screen's box goes through one look (PixelDraw.panel_rid). Corners become 0-2 block steps (radius under 2: square,
## under 12: one block, else two), borders whole blocks (width under 4: one block, else two), the shadow a hard
## offset copy at least one block down; nothing is anti-aliased (`anti_aliasing` is accepted and ignored).

var bg_color := Color(0.6, 0.6, 0.6)
var border_color := Color(0.8, 0.8, 0.8)
var draw_center := true
var shadow_color := Color(0, 0, 0, 0.6)
var shadow_size := 0
var shadow_offset := Vector2.ZERO
var anti_aliasing := false
var _border := 0
var _radius := 0

func set_border_width_all(w: int) -> void:
	_border = w

func set_corner_radius_all(r: int) -> void:
	_radius = r

func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var t := 0.0 if _border <= 0 else (PixelDraw.P if _border < 4 else 2.0 * PixelDraw.P)
	var shade := shadow_color if shadow_size > 0 else Color(0, 0, 0, 0)
	if (not draw_center or bg_color.a < 0.05) and shade.a > 0.0:
		# A frame's glow (StyleBoxFlat drew its shadow outside only): two flat rings of blocks around the frame, never
		# a fill over what the frame surrounds.
		var r := PixelDraw.snap_rect(rect)
		PixelDraw.ring_rid(to_canvas_item, r.grow(2 * PixelDraw.P), PixelDraw.P, 2, Color(shade, shade.a * 0.5))
		PixelDraw.ring_rid(to_canvas_item, r.grow(PixelDraw.P), PixelDraw.P, 2, shade)
		shade = Color(0, 0, 0, 0)
	var off := Vector2(shadow_offset.x, maxf(PixelDraw.P, shadow_offset.y))
	PixelDraw.panel_rid(to_canvas_item, rect, bg_color if draw_center else Color(0, 0, 0, 0), border_color, PixelDraw.steps_for(_radius), t, shade, off)
