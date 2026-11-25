class_name Backdrop
extends Control
## Title backdrop: the web menu's dark teal hex field with a slow light drift, in pixel art (Task 8F): one hex tile
## rasterised once on the PX block grid (hard edges, no anti-aliasing) and tiled, and the light as a few flat bands
## baked once at a coarse block size, moved in whole blocks. Nothing is rasterised per frame.

var _t := 0.0
static var _tile: ImageTexture
static var _light: ImageTexture

## Hex size in stage px (centre to corner) and the tile it repeats in: one hex plus the two half hexes of the next row.
const R := 58.0
const TILE := Vector2i(34, 58)  # blocks of UIKit.PX: 102 x 174 stage px (the hex grid's period, 1.5 % narrower)
## The light's texture block (4 PX) and its bands.
const LIGHT_BLOCK := 12
const BANDS := 4

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if _tile == null:
		_tile = ImageTexture.create_from_image(_hex_tile())
		_light = ImageTexture.create_from_image(_light_image())

func _process(dt: float) -> void:
	# Reduce Motion and Performance Mode (web .performance-mode .particle) still the drifting light.
	if not GameSettings.still():
		var before := _light_x()
		_t += dt
		if _light_x() != before:
			queue_redraw()

## The light's left edge, snapped to its own blocks (it moves in whole blocks).
func _light_x() -> float:
	var vp := get_viewport_rect().size
	var cx := vp.x * (0.5 + 0.25 * sin(_t * 0.15))
	return snappedf(cx - _light.get_width() * LIGHT_BLOCK / 2.0, LIGHT_BLOCK)

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), Color("0b2230"))
	var px := float(UIKit.PX)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(px, px))
	draw_texture_rect(_tile, Rect2(Vector2(-TILE.x / 2.0, -TILE.y / 3.0).floor(), (vp / px).ceil() + Vector2(TILE)), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ls := Vector2(_light.get_size()) * LIGHT_BLOCK
	draw_texture_rect(_light, Rect2(Vector2(_light_x(), vp.y * 0.45 - ls.y / 2.0).snapped(Vector2(LIGHT_BLOCK, LIGHT_BLOCK)), ls), false)

## One period of the hex field at one pixel per block: cells filled, their edges 1 block wide.
static func _hex_tile() -> Image:
	var img := Image.create(TILE.x, TILE.y, false, Image.FORMAT_RGBA8)
	var b := float(UIKit.PX)
	var w := TILE.x * b
	var h := TILE.y * b
	# Hex centres of this period (pointy-top rows 1.5 R apart, odd rows shifted half a width), and their neighbours.
	var centres: Array[Vector2] = []
	for row in range(-1, 3):
		for col in range(-1, 3):
			centres.append(Vector2(col * w + (w / 2.0 if row % 2 != 0 else 0.0), row * h / 2.0))
	var inner := (R - 3.0) * sqrt(3.0) / 2.0  # flat-side distance of the drawn hex
	for y in TILE.y:
		for x in TILE.x:
			var p := Vector2((x + 0.5) * b, (y + 0.5) * b)
			var best := INF
			var c0 := Vector2.ZERO
			for c in centres:
				var d := p.distance_squared_to(c)
				if d < best:
					best = d
					c0 = c
			# Distance to the hex's edge along its nearest side normal (pointy-top: sides at 0, 60, 120 degrees).
			var v := p - c0
			var side := 0.0
			for a in [0.0, PI / 3.0, 2.0 * PI / 3.0]:
				side = maxf(side, absf(v.dot(Vector2(cos(a), sin(a)))))
			if side > inner:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif side > inner - b:
				img.set_pixel(x, y, Color(0.3, 0.5, 0.6, 0.16))
			else:
				img.set_pixel(x, y, Color(0.09, 0.2, 0.26, 0.4))
	return img

## The drifting light: a few flat bands (strongest in the middle), 0 at 70 % of the stage width away.
static func _light_image() -> Image:
	var rad := 1920.0 * 0.7
	var n := int(ceil(rad * 2.0 / LIGHT_BLOCK))
	var m := int(ceil(rad * 1.2 / LIGHT_BLOCK))
	var img := Image.create(n, m, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, m) / 2.0
	for y in m:
		for x in n:
			var k := clampf(1.0 - Vector2(x + 0.5, y + 0.5).distance_to(c) * LIGHT_BLOCK / rad, 0.0, 1.0)
			var q := floorf(k * BANDS) / BANDS
			img.set_pixel(x, y, Color(0.12, 0.27, 0.34, 0.3 * q))
	return img
