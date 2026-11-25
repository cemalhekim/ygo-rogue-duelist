class_name DuelistArt
## A duelist's picture outside the duel (user, 2026-11-25): the Duel Links full-body art (DuelLook.art, kind "figure":
## name slug, then sprite key) wherever the game showed its own sprite; a duelist without that art keeps the sprite
## exactly as before (callers fall back when draw() returns false). How the figure fits a frame:
##   "head"  small and short frames (roster tiles, slots, map cards, result rows): the duelist's head rectangle from
##           handheld/assets/duel-characters/frames.json (hair or hat top to chin, both eyes; set per duelist by eye),
##           padded with shoulder room and widened or lengthened to the frame's shape; `room` keeps the bottom part
##           of the frame (a name bar) clear of the head
##   "bust"  the character select hero panel (wide and short): a deliberate waist-up crop, from just over the hair
##           or hat down to the duelist's waist line (frames.json "waists", set per duelist by eye), so every figure
##           shows the same body depth whatever its hair; standing on the frame's bottom (the name bar covers the waist)
##   "full"  tall frames (versus cut-in, boss preview): the whole figure fitted by height, standing on the frame's
##           bottom
## Every crop starts a margin (HEAD_MARGIN of the head's height) above the hair or hat top; where the art itself
## starts at the image's top edge that margin is empty (transparent), so no head ever touches its frame's top.
## A head crop keeps only the art connected (inside the crop) to the head rectangle's pixels: a raised hand whose arm
## lies outside the crop (Strings) is not shown as a stray fragment beside the head.
## A crop never stretches the art: when the image is too narrow for the frame's shape, the crop is shown whole,
## centred, standing on the frame's bottom.

static var _boxes := {}
## Keys already warned about: the missing-head-rect warning is printed once per key, not on every draw.
static var _warned := {}
const HEAD_MARGIN := 0.1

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
	if part == "head":
		# A cleaned crop texture (made once): the whole crop, its outside-the-image margin transparent.
		tex = _crop(c, tex, src, true)
		src = Rect2(Vector2.ZERO, src.size)
	else:
		# The part of the crop outside the image (the margin over a head at the image's top edge) stays empty.
		var inside := src.intersection(Rect2(Vector2.ZERO, tex.get_size()))
		if not inside.has_area():
			return true
		var kd := dest.size / src.size
		dest = Rect2(dest.position + (inside.position - src.position) * kd, inside.size * kd)
		src = inside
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
static var _waists := {}

## The head rectangle of `c`'s figure in image pixels (frames.json), the top fifth of its opaque area when missing.
static func head(c: Dictionary) -> Rect2:
	var tex := figure(c)
	if _heads.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(Backend.repo.path_join("handheld/assets/duel-characters/frames.json")))
		_heads = data.get("heads", {}) if data is Dictionary else {}
		_waists = data.get("waists", {}) if data is Dictionary else {}
		if _heads.is_empty():
			_heads = {"": []}
	var n = _heads.get(DuelLook.art_key(c, "figure"))
	if n is Array and n.size() == 4:
		var ts := tex.get_size()
		return Rect2(float(n[0]) * ts.x, float(n[1]) * ts.y, float(n[2]) * ts.x, float(n[3]) * ts.y)
	var key := DuelLook.art_key(c, "figure")
	if not _warned.has(key):
		_warned[key] = true
		push_warning("DuelistArt: no head rectangle for %s" % key)
	var used: Rect2 = _measure(tex).used
	return Rect2(used.position, Vector2(used.size.x, used.size.y * 0.25))

## The source region of `c`'s figure for a frame of `box` size.
static func region(c: Dictionary, box: Vector2, part: String, room: float = 0.0) -> Rect2:
	var tex := figure(c)
	if part == "full":
		return _measure(tex).used
	var ts := tex.get_size()
	var h := head(c)
	var top := h.position.y - h.size.y * HEAD_MARGIN
	if part == "bust":
		# Down to the waist line (normalised y in frames.json), else about 2.1 head heights.
		var w = _waists.get(DuelLook.art_key(c, "figure"))
		var bh := float(w) * ts.y - top if w != null else h.size.y * 2.1
		var bw := minf(ts.x, bh * box.x / maxf(1.0, box.y))
		var bx := clampf(h.get_center().x - bw / 2.0, 0.0, ts.x - bw)
		return Rect2(bx, top, bw, minf(bh, ts.y - top))
	# Padding: a margin over the hair or hat (may reach above the image: drawn empty), at the sides, and shoulder room
	# under the chin.
	var r := Rect2(h.position.x - h.size.x * 0.08, top, h.size.x * 1.16, h.size.y * (1.2 + HEAD_MARGIN))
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
		_atlases[key] = _crop(c, fig, region(c, box, part, room), part == "head")
	return _atlases[key]

## The duelist whose game sprite is `path` ("assets/<sprite>"), {} when none.
static func by_sprite(path: String) -> Dictionary:
	var sprite := path.trim_prefix("assets/")
	for c in Game.content.get("characters", []):
		if c is Dictionary and str(c.get("sprite", "")) == sprite:
			return c
	return {}

static var _crops := {}
## The `src` part of `fig` as its own texture (made once per figure and crop, cached): the margin outside the image
## is transparent; with `clean`, only the opaque art connected inside the crop to the head rectangle's pixels is kept.
static func _crop(c: Dictionary, fig: Texture2D, src: Rect2, clean: bool) -> Texture2D:
	var r := Rect2i(src)
	var key := "%d:%s:%s" % [fig.get_rid().get_id(), r, clean]
	if _crops.has(key):
		return _crops[key]
	var img := fig.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var crop := Image.create(maxi(1, r.size.x), maxi(1, r.size.y), false, Image.FORMAT_RGBA8)
	var inside := r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	crop.blit_rect(img, inside, inside.position - r.position)
	if clean:
		_keep_head(crop, Rect2i(head(c)).intersection(r), r.position)
	crop.generate_mipmaps()
	var tex := ImageTexture.create_from_image(crop)
	_crops[key] = tex
	return tex

## Clears every opaque pixel of `crop` that is not 4-connected (inside the crop) to an opaque pixel of the head
## rectangle `hr` (image coordinates; `at` is the crop's image position).
static func _keep_head(crop: Image, hr: Rect2i, at: Vector2i) -> void:
	var w := crop.get_width()
	var h := crop.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack := PackedInt32Array()
	for y in range(maxi(0, hr.position.y - at.y), mini(h, hr.end.y - at.y)):
		for x in range(maxi(0, hr.position.x - at.x), mini(w, hr.end.x - at.x)):
			if crop.get_pixel(x, y).a > 0.0:
				seen[y * w + x] = 1
				stack.append(y * w + x)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		var x := i % w
		var y := i / w
		for n in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w if y > 0 else -1, i + w if y < h - 1 else -1]:
			if n >= 0 and seen[n] == 0 and crop.get_pixel(n % w, n / w).a > 0.0:
				seen[n] = 1
				stack.append(n)
	if seen.count(1) == 0:
		return
	for y in h:
		for x in w:
			if seen[y * w + x] == 0:
				crop.set_pixel(x, y, Color(0, 0, 0, 0))
