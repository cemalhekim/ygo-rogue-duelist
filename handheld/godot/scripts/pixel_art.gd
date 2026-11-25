class_name PixelArt
## The pixel look (Settings › Display › Pixel look: Off / Soft / Strong): every bitmap the game draws — card scans and
## composed faces, portraits and figures, backgrounds, packs, relics and curses, the shopkeeper, boss art, coins, the
## logo — is shown as square blocks of one colour on a fixed grid of the screen, so a card on the board and the same
## card in the inspection view have the same block size. Text, glyphs, panels, the focus frame and other vector
## drawing stay crisp.
##
## One mechanism: a canvas shader on the canvas item that draws the picture. Each fragment of a picture finds its
## block on the stage's pixel grid (in window pixels, the block scaled with the stage) and takes the picture's colour
## at the block's centre, filtered from the texture's mip levels over half the block (textureGrad), then lightly
## quantises the colour. The grid never moves with the picture, so a card moving or scaling on a spring does not make
## its blocks crawl; the blocks change colour smoothly as it moves (filtered, never a bare texel: no shimmer). Off
## draws exactly as before: no material, the plain draw calls (procedural gradients and the pad glyphs never use it).
##
## Images drawn in a _draw that also draws text go through rect() / region(): they are drawn as a quad whose UVs are
## shifted by TAG, which the shader recognises as "a picture" (text and vector drawing never have UVs above 1), so the
## text in the same canvas item is untouched. A node that only shows a picture (a TextureRect) is attach()ed instead.

const MODES := ["off", "soft", "strong"]
const LABELS := {"off": "Off", "soft": "Soft", "strong": "Strong"}
## Block size on the 1920x1080 stage and colour levels per channel (0: none), per mode.
const BLOCK := {"off": 0, "soft": 3, "strong": 5}
const LEVELS := {"off": 0, "soft": 48, "strong": 20}
## The device setting's key (GameSettings.device: the campaign's settings store keeps only its own keys).
const KEY := "handheld-pixel-look"
const TAG := 4.0

const SHADER := """
shader_type canvas_item;
uniform float block = 3.0;
uniform vec2 origin = vec2(0.0);
uniform float levels = 0.0;
uniform bool whole = false;
uniform bool grey = false;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	bool picture = whole || UV.x > 2.0;
	vec2 uv = whole ? UV : UV - vec2(%.1f);
	// The picture's UV across one window pixel (quads are affine: exact everywhere in the quad).
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (picture) {
		vec2 cell = floor((FRAGCOORD.xy - origin) / block);
		vec2 d = origin + (cell + 0.5) * block - FRAGCOORD.xy;
		vec2 at = uv + dx * d.x + dy * d.y;
		// One sample at the block's centre, filtered over half the block (the mip level of that footprint): the block
		// gets the picture's colour there without the blur of a whole-block footprint, which bleeds into neighbours.
		vec4 c = textureGrad(TEXTURE, clamp(at, vec2(0.0), vec2(1.0)), dx * block * 0.5, dy * block * 0.5);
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
""" % TAG

static var _mode := ""
static var _shader: Shader
## [whole: false/true][grey: false/true] -> ShaderMaterial
static var _mats := {}
## Canvas items given a material or a mip filter: instance id -> WeakRef (released on a mode change).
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
	if not _prepare(ci, tex):
		ci.draw_texture_rect(tex, r, false, modulate)
		return
	_quad(ci, tex, r, Rect2(0, 0, 1, 1), modulate)

## Draws the `src` part of `tex` over `rect` (as draw_texture_rect_region) in the pixel look.
static func region(ci: CanvasItem, tex: Texture2D, r: Rect2, src: Rect2, modulate: Color = Color.WHITE) -> void:
	if tex == null:
		return
	if not _prepare(ci, tex):
		ci.draw_texture_rect_region(tex, r, src, modulate)
		return
	var ts := tex.get_size()
	_quad(ci, tex, r, Rect2(src.position / ts, src.size / ts), modulate)

## Draws a textured polygon (as draw_colored_polygon with `uvs` in 0..1) in the pixel look (the torn pack).
static func polygon(ci: CanvasItem, pts: PackedVector2Array, color: Color, uvs: PackedVector2Array, tex: Texture2D) -> void:
	if tex == null or not _prepare(ci, tex):
		ci.draw_colored_polygon(pts, color, uvs, tex)
		return
	var shifted := PackedVector2Array()
	for uv in uvs:
		shifted.append(uv + Vector2(TAG, TAG))
	ci.draw_colored_polygon(pts, color, shifted, tex)

## A node that only shows a picture (TextureRect): the pixel material on the whole node (`grey`: drawn in greyscale,
## as UIKit.grey_material(), a locked or "No" card). Called again whenever `grey` changes.
static func attach(node: CanvasItem, grey: bool = false) -> void:
	node.set_meta("pixel_grey", grey)
	if on():
		node.material = _material(true, grey)
		_filter(node)
	else:
		node.material = UIKit.grey_material() if grey else null
	_touched[node.get_instance_id()] = weakref(node)

static func _quad(ci: CanvasItem, tex: Texture2D, r: Rect2, uv: Rect2, modulate: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var o := Vector2(TAG, TAG)
	var uvs := PackedVector2Array([uv.position + o, Vector2(uv.end.x, uv.position.y) + o, uv.end + o, Vector2(uv.position.x, uv.end.y) + o])
	ci.draw_primitive(pts, PackedColorArray([modulate, modulate, modulate, modulate]), uvs, tex)

## Readies `ci` for a picture: true when it is drawn in the pixel look (its mip levels on). Off leaves it untouched.
## An item with a material of its own keeps it and draws plainly.
static func _prepare(ci: CanvasItem, _tex: Texture2D) -> bool:
	if not on():
		return false
	if ci.material == null:
		ci.material = _material(false, false)
	elif ci.material != _material(false, false):
		return false
	_filter(ci)
	return true

static func _filter(ci: CanvasItem) -> void:
	if ci.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		return
	ci.set_meta("pixel_filter", ci.texture_filter)
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_touched[ci.get_instance_id()] = weakref(ci)

## Back to how the item was before the pixel look touched it (attached nodes get the new mode's material).
static func _release(ci: CanvasItem) -> void:
	if ci.has_meta("pixel_filter"):
		ci.texture_filter = ci.get_meta("pixel_filter")
		ci.remove_meta("pixel_filter")
	if ci.has_meta("pixel_grey"):
		attach(ci, ci.get_meta("pixel_grey"))
	elif ci.material == _material(false, false):
		ci.material = null

static func _material(whole: bool, grey: bool) -> ShaderMaterial:
	var key := int(whole) * 2 + int(grey)
	if not _mats.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("whole", whole)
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
	var b := maxf(1.0, roundf(BLOCK[_mode if _mode != "" else "soft"] * k))
	for key in _mats:
		var m: ShaderMaterial = _mats[key]
		m.set_shader_parameter("block", b)
		m.set_shader_parameter("origin", origin)
		m.set_shader_parameter("levels", float(LEVELS[_mode if _mode != "" else "soft"]))

## The window was resized: the grid follows the stage.
static func resized() -> void:
	_update()
