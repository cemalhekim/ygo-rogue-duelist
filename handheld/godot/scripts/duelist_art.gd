class_name DuelistArt
## A duelist's picture outside the duel (user, 2026-11-25): the Duel Links full-body art (DuelLook.art, kind "figure":
## name slug, then sprite key) wherever the game showed its own sprite; a duelist without that art keeps the sprite
## exactly as before (callers fall back when draw() returns false). How the figure fits a frame:
##   "head"  small and short frames (roster tiles, slots, map cards, result rows): the duelist's head rectangle from
##           handheld/assets/duel-characters/frames.json (hair or hat top to chin, both eyes; set per duelist by eye),
##           padded with shoulder room and widened or lengthened to the frame's shape; `room` keeps the bottom part
##           of the frame (a name bar) clear of the head
##   "full"  tall frames (hero panel, versus cut-in, boss preview): the whole figure fitted by height, standing on
##           the frame's bottom
## A crop never stretches the art: when the image is too narrow for the frame's shape, the crop is shown whole,
## centred, standing on the frame's bottom.

static var _boxes := {}

## The full-body art of `c`, null when the duelist has none.
static func figure(c: Dictionary) -> Texture2D:
	return DuelLook.art(c, "figure")

## Draws `c`'s full-body art into `rect` cropped by `part` (clipped to `clip` when it has a size), through the pixel
## look; false when the duelist has no such art (the caller draws its sprite as before).
static func draw(ci: CanvasItem, c: Dictionary, rect: Rect2, part: String = "head", modulate: Color = Color.WHITE, clip: Rect2 = Rect2(), room: float = 0.0) -> bool:
	var tex := figure(c)
	if tex == null:
		return false
	var src := region(c, rect.size, part, room)
	# The crop keeps its own shape (never stretched) and stands on the frame's bottom, centred across.
	var dest := UIKit.contain_size(src.size, rect, 1.0)
	if clip.has_area():
		var shown := dest.intersection(clip)
		if shown.size.x <= 0.0 or shown.size.y <= 0.0:
			return true
		var k := src.size / dest.size
		src = Rect2(src.position + (shown.position - dest.position) * k, shown.size * k)
		dest = shown
	PixelArt.region(ci, tex, dest, src, modulate)
	return true

static var _heads := {}

## The head rectangle of `c`'s figure in image pixels (frames.json), the top fifth of its opaque area when missing.
static func head(c: Dictionary) -> Rect2:
	var tex := figure(c)
	if _heads.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(Backend.repo.path_join("handheld/assets/duel-characters/frames.json")))
		_heads = data.get("heads", {}) if data is Dictionary else {}
		if _heads.is_empty():
			_heads = {"": []}
	var n = _heads.get(DuelLook.art_key(c, "figure"))
	if n is Array and n.size() == 4:
		var ts := tex.get_size()
		return Rect2(float(n[0]) * ts.x, float(n[1]) * ts.y, float(n[2]) * ts.x, float(n[3]) * ts.y)
	push_warning("DuelistArt: no head rectangle for %s" % DuelLook.art_key(c, "figure"))
	var used: Rect2 = _measure(tex).used
	return Rect2(used.position, Vector2(used.size.x, used.size.y * 0.25))

## The source region of `c`'s figure for a frame of `box` size.
static func region(c: Dictionary, box: Vector2, part: String, room: float = 0.0) -> Rect2:
	var tex := figure(c)
	if part == "full":
		return _measure(tex).used
	var ts := tex.get_size()
	var h := head(c)
	# Padding: a little over the hair, at the sides, and shoulder room under the chin.
	var r := Rect2(h.position - Vector2(h.size.x * 0.08, h.size.y * 0.05), h.size + Vector2(h.size.x * 0.16, h.size.y * 0.2))
	# A frame much wider than a head (roster tiles) is not filled across: the crop stays at most 1.3 : 1, so the head
	# fills the frame's height and the sides show the frame.
	var aspect := minf(1.3, box.x / maxf(1.0, box.y * (1.0 - room)))
	if r.size.x / r.size.y < aspect:
		var w := r.size.y * aspect
		r = Rect2(r.get_center().x - w / 2.0, r.position.y, w, r.size.y)
	else:
		r.size.y = r.size.x / aspect
	# The frame's bottom `room` (a name bar) lies under the head's crop.
	r.size.y /= (1.0 - room)
	r.size.x = minf(r.size.x, ts.x)
	r.position.x = clampf(r.position.x, 0.0, ts.x - r.size.x)
	r.position.y = clampf(r.position.y, 0.0, maxf(0.0, ts.y - r.size.y))
	r.size.y = minf(r.size.y, ts.y - r.position.y)
	return r

## The opaque area and the head's centre column of a figure (read once from its image).
static func _measure(tex: Texture2D) -> Dictionary:
	var id := tex.get_rid().get_id()
	if _boxes.has(id):
		return _boxes[id]
	var img := tex.get_image()
	var out := {"used": Rect2(Vector2.ZERO, tex.get_size()), "head_x": tex.get_width() / 2.0}
	if img:
		if img.is_compressed():
			img.decompress()
		var used := img.get_used_rect()
		if used.has_area():
			out.used = Rect2(used)
			# The head: the mean opaque column of the top eighth of the figure, sampled every few pixels.
			var top := used.position.y
			var rows := maxi(1, used.size.y / 8)
			var sum := 0.0
			var n := 0
			for yy in range(top, top + rows, 3):
				for xx in range(used.position.x, used.end.x, 3):
					if img.get_pixel(xx, yy).a > 0.5:
						sum += xx
						n += 1
			if n > 0:
				out.head_x = sum / n
	_boxes[id] = out
	return out

static var _atlases := {}
## A texture of `c`'s figure already cropped for a frame of `box` size (made once, cached), for places that take a texture
## (a TextureRect, a reel of pictures); the duelist's sprite texture when it has no full-body art.
static func picture(c: Dictionary, box: Vector2, part: String = "head", room: float = 0.0) -> Texture2D:
	var fig := figure(c)
	if fig == null:
		return Backend.texture("assets/" + str(c.get("sprite", ""))) if str(c.get("sprite", "")) != "" else null
	var key := "%d:%s:%d:%d:%.2f" % [fig.get_rid().get_id(), part, int(box.x), int(box.y), room]
	if not _atlases.has(key):
		# A real cropped texture, made once (the pixel-look shader of a TextureRect samples its texture whole, so an
		# AtlasTexture would show the full figure).
		var img := fig.get_image()
		if img.is_compressed():
			img.decompress()
		var crop := img.get_region(Rect2i(region(c, box, part, room)))
		crop.generate_mipmaps()
		_atlases[key] = ImageTexture.create_from_image(crop)
	return _atlases[key]

## The duelist whose game sprite is `path` ("assets/<sprite>"), {} when none.
static func by_sprite(path: String) -> Dictionary:
	var sprite := path.trim_prefix("assets/")
	for c in Game.content.get("characters", []):
		if c is Dictionary and str(c.get("sprite", "")) == sprite:
			return c
	return {}
