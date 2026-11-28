class_name PortraitTile
extends Control
## One duelist of the character select roster (web .portrait): the sprite on a background coloured by the highest
## challenge level completed, the name on a bar at the bottom, greyed when locked, highlight-coloured (gold on the web) when LVL 5 is completed and a
## star for a relicless clear. Grows on focus with a spring.

var index := 0
var title := ""
## The roster's one name face and size [font, size], shared by every tile (peers never mix faces): see share_face.
## Setting it re-crops the art so the head stays above the (maybe two-line) name bar.
var peer_face: Array = []:
	set(v):
		peer_face = v
		if _art:
			_fit_art()
var locked := false
var completed := -1
var star := false
var focused := false:
	set(v):
		if v and not focused:
			scl.kick(1.4)
		focused = v
## The duelist shown in the panel while the focus is elsewhere (variant picker, START RUN).
var selected := false
## Desk mode: the mouse rests on this tile (a light keyline, never the gold focus frame).
var hover := false
var scl := Spring.new(1.0, 320.0, 18.0)
var _art: TextureRect
var _overlay: Control
var _t := 0.0

func setup(character_index: int, at: Vector2, sz: Vector2) -> PortraitTile:
	index = character_index
	var c := Game.character(index)
	title = str(c.get("name", ""))
	locked = not Game.unlocked(index)
	completed = mini(6, Game.character_level(index))
	star = Game.relicless_clear(index)
	position = at
	size = sz
	pivot_offset = sz / 2
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The sprite is a child so a locked one can be drawn through the greyscale material; the name bar and the frames
	# are drawn by an overlay child above it.
	_art = TextureRect.new()
	# Duel Links full-body art cropped to head and shoulders (DuelistArt), else the game's sprite as before.
	var fig := DuelistArt.figure(c)
	if fig:
		_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		_art.texture = Backend.texture("assets/" + str(c.get("sprite", "")))
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if not fig:
		_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.position = Vector2(4, 4)
	_art.size = sz - Vector2(8, 8)
	_art.clip_contents = true
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit_art()
	PixelArt.attach(_art, locked)
	if locked:
		_art.modulate = Color(1, 1, 1, 0.4)
	add_child(_art)
	_overlay = Control.new()
	_overlay.size = sz
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	return self

## The Duel Links crop (head and shoulders) with the whole head above the name bar: the bar is 42 px plus one line
## for a name that wraps to two lines in the roster's face (as _draw_overlay draws it).
func _fit_art() -> void:
	var c := Game.character(index)
	if DuelistArt.figure(c) == null:
		return
	var bar: float = 42.0 + float(_extra_lines()[1])
	_art.texture = DuelistArt.picture(c, _art.size, "head", clampf(bar / _art.size.y, 0.0, 0.6))

## [face, size] of the name and the height its second line adds to the bar.
func _extra_lines() -> Array:
	var name := DisplayNames.of(title)
	var ff: Array = peer_face if not peer_face.is_empty() else TextFit.fit_face(UIKit.font("display"), name, size.x - 14, UIKit.D_S, 18)
	var f: Font = ff[0]
	var n: int = UIKit.fit_lines(f, name, size.x - 14, ff[1], ff[1], 2)[1].size()
	return [ff, roundf(f.get_height(ff[1])) * (n - 1)]

func _process(dt: float) -> void:
	_t += dt
	scl.target = 1.0  # rest at 1.0 (Task 8F: on the PX grid); the focus kick still bounces
	scl.step(dt)
	scale = Vector2.ONE * scl.value
	z_index = 2 if focused else 0
	queue_redraw()
	_overlay.queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var fill := Color("243b46")
	var border := Color(1, 1, 1, 0.12)
	if locked:
		fill = Color("333b43")
	elif completed >= 0:
		var lc := UIKit.level_colors(completed, _t)
		fill = lc[0]
		border = lc[1]
	draw_style_box(UIKit.box(fill, 10, border), r)

func _draw_overlay() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var name := DisplayNames.of(title)
	var ff: Array = peer_face if not peer_face.is_empty() else TextFit.fit_face(UIKit.font("display"), name, size.x - 14, UIKit.D_S, 18)
	var f: Font = ff[0]
	# A name too long for the tile wraps to two lines in the roster's one face (the name bar grows upward).
	var fit := UIKit.fit_lines(f, name, size.x - 14, ff[1], ff[1], 2)
	var lh := roundf(f.get_height(ff[1]))
	var extra: float = lh * (fit[1].size() - 1)
	UIKit.draw_fade(_overlay, Rect2(4, size.y - 46 - extra, size.x - 8, 42 + extra), Color(0.016, 0.063, 0.086, 0.85))
	var ink := Color("b9bfc2") if locked else UIKit.TEXT
	for i in fit[1].size():
		var l: String = fit[1][i]
		var w: float = f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, ff[1]).x
		UIKit.outline_string(_overlay, f, Vector2(size.x / 2.0 - w / 2.0, size.y - 12 - extra + lh * i), l, ff[1], ink)
	if completed >= 5 and not locked:
		# Completed: a soft gold inner glow (web golden-complete).
		# web .performance-mode .portrait.golden-complete: the glow stands still (no pulse) in Performance Mode and with
		# Reduce Motion.
		var glow := 0.65 if GameSettings.still() else 0.55 + 0.2 * sin(_t * 1.75)
		var sb := PixelBox.new()
		sb.draw_center = false
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(4)
		sb.border_color = Color(UIKit.IN_DECK, glow)
		sb.anti_aliasing = true
		_overlay.draw_style_box(sb, r.grow(-2))
	if star:
		var c := Vector2(size.x - 18, 18)
		PixelDraw.disc(_overlay, c, 13, Color(0.027, 0.094, 0.141, 0.85))
		PixelDraw.circle_ring(_overlay, c, 13, 1, Color(0.83, 0.96, 1, 0.45))
		PixelGlyphs.icon(_overlay, "star", c, Color("e5f9ff"))
	if focused:
		UIKit.draw_focus(_overlay, r, 10, _t)
	elif selected:
		# The chosen duelist: the "current" ring (teal, as a selected tab), allocation-free.
		PixelDraw.ring(_overlay, PixelDraw.snap_rect(r.grow(1)), UIKit.PX, 2, UIKit.CURRENT_EDGE)
	elif hover:
		PixelDraw.ring(_overlay, PixelDraw.snap_rect(r.grow(1)), UIKit.PX, 2, Color(1, 1, 1, 0.55))

## One face and size for a whole roster: the largest on-grid step at which the longest name fits `width`, in the display
## face if every name fits it, else in the body face (never one tile in each).
static func share_face(tiles: Array, width: float) -> void:
	var longest := ""
	var widest := 0.0
	var d := UIKit.font("display")
	for t in tiles:
		var name := DisplayNames.of(t.title)
		var w := d.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.D_S).x
		if w > widest:
			widest = w
			longest = name
	var ff: Array = TextFit.fit_face(d, longest, width, UIKit.D_S, 18)
	for t in tiles:
		t.peer_face = ff
