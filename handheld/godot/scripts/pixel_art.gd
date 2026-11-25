class_name PixelArt
## The pixel look (Settings › Display › Pixel look: Off / Soft / Strong): every bitmap the game draws — card scans and
## composed faces, portraits and figures, backgrounds, packs, relics and curses, the shopkeeper, boss art, coins, the
## logo — is shown as square blocks of one colour on a fixed grid of the screen, so a card on the board and the same
## card in the inspection view have the same block size. Text, glyphs, panels, the focus frame and other vector
## drawing stay crisp.
##
## One mechanism: a canvas shader on the canvas item that draws the picture. Each fragment of a picture finds its
## block on the stage's pixel grid (in window pixels, the block scaled with the stage) and takes the picture's colour
## at the block's centre, filtered from the texture's mip levels over half the block (textureGrad), kept inside the
## drawn part of the texture, then lightly quantises the colour. The grid never moves with the picture, so a card
## moving or scaling on a spring does not make its blocks crawl; the blocks change colour smoothly as it moves
## (filtered, never a bare texel: no shimmer). Off draws exactly as before: no material, the plain draw calls
## (procedural gradients and the pad glyphs never use it).
##
## Size rules (controller ruling): a picture drawn under SMALL px on screen is not pixelated at all (inline coins and
## icons); one under CAPPED px, and logos and pack art (the "logo" texture meta, Backend), never get a block larger than
## Soft's, so "Rogue Duelist" stays legible at Strong.
##
## Images drawn in a _draw that also draws text go through rect() / region(): they are drawn as two triangles whose
## UVs are shifted by a tag (4 + 8 k, k: which triangle, capped or not), which the shader recognises as "a picture"
## (text and vector drawing never have UVs above 1), so the text in the same canvas item is untouched. From the
## triangle's vertex index the shader also knows each corner's place in the drawn rectangle, so the block's sample
## stays inside the source rectangle. A node that only shows a picture (a TextureRect) is attach()ed instead.

const MODES := ["off", "soft", "strong"]
const LABELS := {"off": "Off", "soft": "Soft", "strong": "Strong"}
## Block size on the 1920x1080 stage and colour levels per channel (0: none), per mode.
const BLOCK := {"off": 0, "soft": 3, "strong": 5}
const LEVELS := {"off": 0, "soft": 48, "strong": 20}
## Drawn sizes (the smaller side, stage px): under SMALL no pixel look, under CAPPED at most Soft's block.
const SMALL := 32.0
const CAPPED := 40.0
## The device setting's key (GameSettings.device: the campaign's settings store keeps only its own keys).
const KEY := "handheld-pixel-look"
## Tag kinds: 0 / 1 the two triangles of a rectangle, 2 a polygon (no source rectangle); +3 capped.
const POLYGON := 2

const SHADER := """
shader_type canvas_item;
uniform float block = 3.0;
uniform float block_cap = 3.0;
uniform vec2 origin = vec2(0.0);
uniform float levels = 0.0;
uniform bool whole = false;
uniform bool whole_cap = false;
uniform bool grey = false;
varying vec4 tint;
varying vec2 puv;
varying vec2 q;
varying float picture;
varying float kind;
varying float capped;

void vertex() {
	tint = COLOR;
	puv = UV;
	q = vec2(0.0);
	kind = 2.0;
	capped = whole_cap ? 1.0 : 0.0;
	picture = whole ? 1.0 : 0.0;
	if (!whole && UV.x > 2.0) {
		float k = floor((UV.x - 4.0) / 8.0);
		puv = UV - vec2(4.0 + 8.0 * k);
		capped = k >= 3.0 ? 1.0 : 0.0;
		kind = mod(k, 3.0);
		picture = 1.0;
		// The corner of the rectangle each vertex is (0,0 top left .. 1,1 bottom right): triangle 0 is its corners
		// 0,1,2 (top left, top right, bottom right), triangle 1 its corners 0,2,3.
		int i = VERTEX_ID;
		if (kind < 0.5) {
			q = i == 0 ? vec2(0.0) : (i == 1 ? vec2(1.0, 0.0) : vec2(1.0));
		} else {
			q = i == 0 ? vec2(0.0) : (i == 1 ? vec2(1.0) : vec2(0.0, 1.0));
		}
	}
}

void fragment() {
	// The picture's UV across one window pixel (affine in a triangle: exact everywhere in it).
	vec2 dx = dFdx(puv);
	vec2 dy = dFdy(puv);
	vec2 qx = dFdx(q);
	vec2 qy = dFdy(q);
	if (picture > 0.5) {
		float b = capped > 0.5 ? min(block, block_cap) : block;
		vec2 cell = floor((FRAGCOORD.xy - origin) / b);
		vec2 d = origin + (cell + 0.5) * b - FRAGCOORD.xy;
		vec2 at = puv + dx * d.x + dy * d.y;
		// The drawn part of the texture: uv = lo + q * size on each axis, size from the derivatives.
		vec2 lo = vec2(0.0);
		vec2 hi = vec2(1.0);
		if (kind < 1.5) {
			vec2 den = qx * qx + qy * qy;
			vec2 size = (dx * qx + dy * qy) / max(den, vec2(1e-12));
			vec2 a = puv - q * size;
			lo = min(a, a + size);
			hi = max(a, a + size);
		}
		// One sample at the block's centre, filtered over half the block (the mip level of that footprint): the block
		// gets the picture's colour there without the blur of a whole-block footprint, which bleeds into neighbours.
		vec4 c = textureGrad(TEXTURE, clamp(at, lo, hi), dx * b * 0.5, dy * b * 0.5);
		if (levels > 0.0) {
			c.rgb = floor(c.rgb * levels + 0.5) / levels;
		}
		c *= tint;
		if (grey) {
			c.rgb = vec3(dot(c.rgb, vec3(0.299, 0.587, 0.114)));
		}
		COLOR = c;
	}
}
"""

static var _mode := ""
static var _shader: Shader
## whole * 4 + cap * 2 + grey -> ShaderMaterial
static var _mats := {}
## Canvas items given a material, a mip filter or a twin texture: instance id -> WeakRef (released on a mode change).
static var _touched := {}

## The current mode ("off", "soft", "strong"), read once from the device settings (default Soft).
static func mode() -> String:
	if _mode == "":
		var saved := str(GameSettings.device(KEY, "soft"))
		_mode = saved if saved in MODES else "soft"
		_update()
	return _mode

static func on() -> bool:
	return mode() != "off"

## Changes the mode, saves it and redraws every screen at once.
static func set_mode(m: String, tree: SceneTree = null) -> void:
	if not m in MODES:
		return
	mode()
	if m != _mode:
		GameSettings.set_device(KEY, m)
	_mode = m
	_update()
	var before := _touched
	_touched = {}
	for id in before:
		var ci = before[id].get_ref()
		if ci is CanvasItem:
			_release(ci)
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree:
		tree.root.propagate_call("queue_redraw")

## Draws `tex` over `rect` (as draw_texture_rect) in the pixel look.
static func rect(ci: CanvasItem, tex: Texture2D, r: Rect2, modulate: Color = Color.WHITE) -> void:
	if tex == null:
		return
	var k := _kind(ci, tex, r.size)
	if k < 0:
		ci.draw_texture_rect(tex, r, false, modulate)
		return
	_quad(ci, _mip(tex), r, Rect2(0, 0, 1, 1), modulate, k)

## Draws the `src` part of `tex` over `rect` (as draw_texture_rect_region) in the pixel look.
static func region(ci: CanvasItem, tex: Texture2D, r: Rect2, src: Rect2, modulate: Color = Color.WHITE) -> void:
	if tex == null:
		return
	var k := _kind(ci, tex, r.size)
	if k < 0:
		ci.draw_texture_rect_region(tex, r, src, modulate)
		return
	var ts := tex.get_size()
	_quad(ci, _mip(tex), r, Rect2(src.position / ts, src.size / ts), modulate, k)

## Draws a textured polygon (as draw_colored_polygon with `uvs` in 0..1) in the pixel look (the torn pack).
static func polygon(ci: CanvasItem, pts: PackedVector2Array, color: Color, uvs: PackedVector2Array, tex: Texture2D) -> void:
	var k := -1
	if tex and not pts.is_empty():
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		k = _kind(ci, tex, box.size)
	if k < 0:
		ci.draw_colored_polygon(pts, color, uvs, tex)
		return
	var o := Vector2.ONE * _tag(POLYGON + k)
	var shifted := PackedVector2Array()
	for uv in uvs:
		shifted.append(uv + o)
	ci.draw_colored_polygon(pts, color, shifted, _mip(tex))

## A node that only shows a picture (TextureRect): the pixel material on the whole node (`grey`: drawn in greyscale,
## as UIKit.grey_material(), a locked or "No" card). Called again whenever `grey` changes.
static func attach(node: CanvasItem, grey: bool = false) -> void:
	node.set_meta("pixel_grey", grey)
	var plain: Texture2D = node.get_meta("pixel_plain") if node.has_meta("pixel_plain") else node.get("texture")
	if on():
		var cap := plain != null and plain.has_meta("logo")
		node.material = _material(true, cap, grey)
		_filter(node)
		if plain and plain.has_meta("mip"):
			node.set_meta("pixel_plain", plain)
			node.set("texture", plain.get_meta("mip"))
	else:
		node.material = UIKit.grey_material() if grey else null
		if node.has_meta("pixel_plain"):
			node.set("texture", node.get_meta("pixel_plain"))
			node.remove_meta("pixel_plain")
	_touched[node.get_instance_id()] = weakref(node)

static func _tag(k: int) -> float:
	return 4.0 + 8.0 * k

static func _quad(ci: CanvasItem, tex: Texture2D, r: Rect2, uv: Rect2, modulate: Color, cap: int) -> void:
	var p := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var u := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	var cols := PackedColorArray([modulate, modulate, modulate])
	for t in 2:
		var idx := [0, 1, 2] if t == 0 else [0, 2, 3]
		var o := Vector2.ONE * _tag(t + cap)
		ci.draw_primitive(PackedVector2Array([p[idx[0]], p[idx[1]], p[idx[2]]]), cols,
			PackedVector2Array([u[idx[0]] + o, u[idx[1]] + o, u[idx[2]] + o]), tex)

## How `tex` drawn `size` big (item units) is drawn: -1 plainly (Off, too small, an item with a material of its own),
## else the tag offset for capped (3) or not (0). Readies the item (material, mip filter) for the pixel look.
static func _kind(ci: CanvasItem, tex: Texture2D, size: Vector2) -> int:
	if not on():
		return -1
	var shown := (size * ci.get_global_transform().get_scale()).abs()
	var side := minf(shown.x, shown.y)
	if side < SMALL:
		return -1
	if ci.material == null:
		ci.material = _material(false, false, false)
	elif ci.material != _material(false, false, false):
		return -1
	_filter(ci)
	_touched[ci.get_instance_id()] = weakref(ci)
	return 3 if side < CAPPED or tex.has_meta("logo") else 0

## A Backend asset's mip-filtered twin (its plain texture draws without mip levels, as before the pixel look).
static func _mip(tex: Texture2D) -> Texture2D:
	return tex.get_meta("mip") if tex.has_meta("mip") else tex

static func _filter(ci: CanvasItem) -> void:
	_touched[ci.get_instance_id()] = weakref(ci)
	if ci.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		return
	ci.set_meta("pixel_filter", ci.texture_filter)
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## Back to how the item was before the pixel look touched it (attached nodes get the new mode's material).
static func _release(ci: CanvasItem) -> void:
	if ci.has_meta("pixel_filter"):
		ci.texture_filter = ci.get_meta("pixel_filter")
		ci.remove_meta("pixel_filter")
	if ci.has_meta("pixel_grey"):
		attach(ci, ci.get_meta("pixel_grey"))
	elif ci.material == _material(false, false, false):
		ci.material = null

static func _material(whole: bool, cap: bool, grey: bool) -> ShaderMaterial:
	var key := int(whole) * 4 + int(cap) * 2 + int(grey)
	if not _mats.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("whole", whole)
		m.set_shader_parameter("whole_cap", whole and cap)
		m.set_shader_parameter("grey", grey)
		_mats[key] = m
		_update()
	return _mats[key]

## The grid in window pixels: the stage's block scaled with the window (a whole number of pixels, so every block is
## the same size), from the stage's top-left corner (letterboxing included).
static func _update() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var win := Vector2(1920, 1080)
	if tree and tree.root:
		win = Vector2(tree.root.size)
	var k := minf(win.x / 1920.0, win.y / 1080.0)
	var origin := ((win - Vector2(1920, 1080) * k) / 2.0).floor()
	var m := _mode if _mode != "" else "soft"
	for key in _mats:
		var mat: ShaderMaterial = _mats[key]
		mat.set_shader_parameter("block", maxf(1.0, roundf(BLOCK[m] * k)))
		mat.set_shader_parameter("block_cap", maxf(1.0, roundf(BLOCK["soft"] * k)))
		mat.set_shader_parameter("origin", origin)
		mat.set_shader_parameter("levels", float(LEVELS[m]))

## The window was resized: the grid follows the stage.
static func resized() -> void:
	_update()
