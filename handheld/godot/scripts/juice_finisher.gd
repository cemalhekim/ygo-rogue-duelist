class_name JuiceFinisher
extends JuiceFx
## A finishing-blow banner (web juice.js finisher / perfect, .fx-banner; Settings › Effects › Finishing Blow Banners)
## over the field at 60 % of the height. Exact lethal is PERFECT: the word is cut by a blade (a line sweeps across its
## middle and the halves slide apart), "EXACT LETHAL" under it. Overkill names its word by the 1000s (OVERKILL, BRUTAL,
## SAVAGE, DEVASTATING, ANNIHILATION, CATACLYSM, APOCALYPSE, GODLIKE) with "+N DAMAGE": each word bigger and hotter —
## a double rule from SAVAGE, fire-gradient letters that slam in one by one from DEVASTATING, a violet glow at CATACLYSM
## and GODLIKE, a split colour fringe from APOCALYPSE. The banner zooms in and holds 1.5 s (+0.12 s a word; PERFECT
## 1.9 s). Reduce Motion: it only fades in and out; Performance Mode keeps it but drops the letter slam. The flash,
## rings, shake and voice lines around it are DuelJuice's.

const WORDS := ["OVERKILL", "BRUTAL", "SAVAGE", "DEVASTATING", "ANNIHILATION", "CATACLYSM", "APOCALYPSE", "GODLIKE"]
const CENTER := Vector2(1171, 648)
## web .fx-banner.lv<n> colours: [[stop, colour], …] for the gradient words (lv3+), the flat colour below.
const FLAT := ["fff2c4", "ffd27a", "ff9a3d"]
const GRADIENTS := {
	3: [[0.15, "fff3c0"], [0.6, "ff7a2a"], [1.0, "c81e00"]],
	4: [[0.1, "ffffff"], [0.4, "ffd34d"], [0.75, "e8141e"], [1.0, "5a0010"]],
	5: [[0.1, "ffe9ff"], [0.45, "d26bff"], [0.85, "6a1bd8"]],
	6: [[0.05, "ffd9b0"], [0.45, "ff3d00"], [0.92, "2a0000"]],
	7: [[0.0, "ffffff"], [0.25, "fff2a8"], [0.55, "7ce8ff"], [0.82, "c58bff"]],
}
const SHADER := "shader_type canvas_item;\nuniform vec4 cols[4];\nuniform float stops[4];\nuniform int count = 0;\nuniform float y0 = 0.0;\nuniform float y1 = 1.0;\nuniform float lo = -100000.0;\nuniform float hi = 100000.0;\nvarying float vy;\nvoid vertex() { vy = VERTEX.y; }\nvoid fragment() {\n\tif (vy < lo || vy > hi) discard;\n\tif (count > 0 && COLOR.r > 0.98 && COLOR.g > 0.98 && COLOR.b > 0.98) {\n\t\tfloat t = clamp((vy - y0) / (y1 - y0), 0.0, 1.0);\n\t\tvec3 g = cols[0].rgb;\n\t\tfor (int i = 1; i < 4; i++) { if (i < count && t > stops[i - 1]) { g = mix(cols[i - 1].rgb, cols[i].rgb, clamp((t - stops[i - 1]) / max(stops[i] - stops[i - 1], 0.001), 0.0, 1.0)); } }\n\t\tif (t >= stops[count - 1]) g = cols[count - 1].rgb;\n\t\tCOLOR.rgb = g;\n\t}\n}\n"

static var _shader: Shader
static var _plates := {}

## -1: PERFECT; else the word's level 0-7.
var level := -1
var word := "PERFECT"
var small := "EXACT LETHAL"
var reduced := false
var lite := false
var fs := 64
var _spacing := 0.0
var _letters: Array = []
var _word_w := 0.0
var _top := 0.0
var _halves: Array = []

func _init(overkill: int, is_reduced: bool, is_lite: bool) -> void:
	reduced = is_reduced
	lite = is_lite
	if overkill > 0:
		level = mini(WORDS.size() - 1, overkill / 1000)
		word = WORDS[level]
		small = "+%s DAMAGE" % _thousands(overkill)
	super(1.9 if level < 0 else 1.5 + maxi(level, 0) * 0.12)
	position = CENTER
	var f := UIKit.font("display")
	# web: clamp(30px, 6vw, 64px) x (1 + level x .09), letter-spacing .06em (PERFECT .16em), kept inside the field.
	fs = int(64.0 * (1.0 + maxi(level, 0) * 0.09) * 1.25)
	_spacing = 0.16 if level < 0 else 0.06
	while fs > 40 and _measure(f) > 1250.0:
		fs -= 4
	_word_w = _measure(f)
	var x := -_word_w / 2.0
	for ch in word:
		_letters.append({"ch": ch, "x": x})
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * _spacing
	# The block (word, 6 px, the small line at .38 em) is centred on the banner's point.
	_top = -(fs + 6.0 + fs * 0.38) / 2.0
	if level < 0:
		for half in [-1, 1]:
			_halves.append(_layer(half))
	else:
		_halves.append(_layer(0))

func _measure(f: Font) -> float:
	var w := 0.0
	for ch in word:
		w += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + fs * _spacing
	return w - fs * _spacing

static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

## A child that draws the word (PERFECT: one half of it, clipped at the word's middle) with the gradient shader.
func _layer(half: int) -> Node2D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var n := Node2D.new()
	var m := ShaderMaterial.new()
	m.shader = _shader
	var base := _top + fs * 0.85
	var mid := base - fs * 0.36
	m.set_shader_parameter("lo", mid if half > 0 else -100000.0)
	m.set_shader_parameter("hi", mid if half < 0 else 100000.0)
	var grad: Array = GRADIENTS.get(level, [])
	m.set_shader_parameter("count", grad.size())
	if not grad.is_empty():
		var cols: Array[Vector4] = []
		var stops := PackedFloat32Array()
		for i in 4:
			var g: Array = grad[mini(i, grad.size() - 1)]
			var c := Color(str(g[1]))
			cols.append(Vector4(c.r, c.g, c.b, 1.0))
			stops.append(float(g[0]))
		m.set_shader_parameter("cols", cols)
		m.set_shader_parameter("stops", stops)
		m.set_shader_parameter("y0", base - fs * 0.85)
		m.set_shader_parameter("y1", base + fs * 0.15)
	n.material = m
	n.draw.connect(_draw_word.bind(n))
	add_child(n)
	return n

func _process(dt: float) -> void:
	super(dt)
	var t := k()
	if reduced:
		modulate.a = JuiceFx.keys(t, [[0.0, 0.0], [0.15, 1.0], [0.8, 1.0], [1.0, 0.0]])
		scale = Vector2.ONE
	elif level < 0:
		var e := JuiceFx.ease_out(t)
		modulate.a = JuiceFx.keys(e, [[0.0, 0.0], [0.1, 1.0], [0.85, 1.0], [1.0, 0.0]])
		scale = Vector2.ONE * JuiceFx.keys(e, [[0.0, 1.12], [0.1, 1.0], [1.0, 1.0]])
		# The blade: the halves part from 22 % to 40 %, then drift on.
		var part: float = JuiceFx.keys(e, [[0.0, 0.0], [0.22, 0.0], [0.4, 1.0], [1.0, 1.2]])
		_halves[0].position = Vector2(-16, -3) * part
		_halves[1].position = Vector2(16, 3) * part
	else:
		var e := JuiceFx.ease_out(t)
		modulate.a = JuiceFx.keys(e, [[0.0, 0.0], [0.12, 1.0], [0.82, 1.0], [1.0, 0.0]])
		scale = Vector2.ONE * JuiceFx.keys(e, [[0.0, 2.4], [0.12, 0.94], [0.2, 1.0], [0.82, 1.03 + level * 0.01], [1.0, 1.1]])
	for n in _halves:
		n.queue_redraw()

func _plate() -> GradientTexture2D:
	var key := "perfect" if level < 0 else "violet" if level in [5, 7] else "fire"
	if not _plates.has(key):
		match key:
			"perfect":
				_plates[key] = JuiceFx.glow(Color(120 / 255.0, 210 / 255.0, 1.0, 0.45), Color(60 / 255.0, 140 / 255.0, 1.0, 0.12))
			"violet":
				_plates[key] = JuiceFx.glow(Color(200 / 255.0, 120 / 255.0, 1.0, 0.5), Color(120 / 255.0, 40 / 255.0, 1.0, 0.18))
			_:
				_plates[key] = JuiceFx.glow(Color(1.0, 60 / 255.0, 20 / 255.0, 0.55), Color(1.0, 40 / 255.0, 0.0, 0.18))
	return _plates[key]

func _draw() -> void:
	var block := Vector2(_word_w, fs + 6.0 + fs * 0.38)
	# The glow plate behind it (web ::before, inset -35 % -18 %).
	var plate := Rect2(-block / 2.0 - block * Vector2(0.18, 0.35), block * Vector2(1.36, 1.7))
	draw_texture_rect(_plate(), plate, false)
	var base := _top + fs * 0.85
	if level == 2:
		# web .lv2 .word: a 3 px double rule above and below, .2 em out to the sides.
		var x0 := -_word_w / 2.0 - fs * 0.2
		var x1 := _word_w / 2.0 + fs * 0.2
		for y in [_top - 2.0, _top + 2.0, _top + fs - 2.0, _top + fs + 2.0]:
			draw_line(Vector2(x0, y), Vector2(x1, y), Color("ffb070"), 1.5)
	var sf := UIKit.font("text")
	var ss := maxi(20, int(fs * 0.38))
	var sp := ss * (0.24 if level >= 4 else 0.12)
	var w := 0.0
	for ch in small:
		w += sf.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x + sp
	var x := -(w - sp) / 2.0
	var sy := _top + fs + 6.0 + ss * 0.85
	var col := Color("bfefff") if level < 0 else Color("ffd2a8")
	for ch in small:
		draw_string_outline(sf, Vector2(x, sy), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, 5, Color(0, 0, 0, 0.85))
		draw_string(sf, Vector2(x, sy), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, col)
		x += sf.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x + sp
	if level < 0 and not reduced:
		_draw_cut(base - fs * 0.36)

## PERFECT's blade (web .fx-cut): a white line across the field sweeps in from the left between 12 % and 24 % of 1.1 s,
## holds, then thins and fades.
func _draw_cut(y: float) -> void:
	var t := clampf(age / 1.1, 0.0, 1.0)
	var e := JuiceFx.bezier(t, 0.7, 0.0, 0.3, 1.0)
	var sx: float = JuiceFx.keys(e, [[0.0, 0.0], [0.12, 0.0], [0.24, 1.0], [1.0, 1.0]])
	var sy: float = JuiceFx.keys(e, [[0.0, 1.0], [0.5, 1.0], [1.0, 0.1]])
	var a: float = JuiceFx.keys(e, [[0.0, 1.0], [0.5, 1.0], [1.0, 0.0]])
	if t >= 1.0 or sx <= 0.0 or a <= 0.0:
		return
	var left := 460.0 - CENTER.x
	var right := left + 1460.0 * sx
	var h := 3.0 * sy
	draw_line(Vector2(left, y), Vector2(right, y), Color(159 / 255.0, 230 / 255.0, 1.0, 0.5 * a), h + 10.0)
	draw_line(Vector2(left, y), Vector2(right, y), Color(1, 1, 1, a), h)

## The word's letters into `n` (its material colours and clips them). From DEVASTATING, without Reduce Motion or
## Performance Mode, each letter slams in from above, 1.8 x, 45 ms after the one before.
func _draw_word(n: Node2D) -> void:
	var f := UIKit.font("display")
	var base := _top + fs * 0.85
	var grad := GRADIENTS.has(level)
	var slam := level >= 3 and not reduced and not lite
	var flat := Color("f4fbff") if level < 0 else Color(FLAT[mini(level, 2)]) if level <= 2 else Color.WHITE
	for i in _letters.size():
		var L: Dictionary = _letters[i]
		var a := 1.0
		var s := 1.0
		var dy := 0.0
		if slam:
			var t := (age - 0.06 - i * 0.045) / 0.22
			if t <= 0.0:
				continue
			var e := JuiceFx.bezier(minf(t, 1.0), 0.3, 1.6, 0.5, 1.0)
			a = clampf(e, 0.0, 1.0)
			s = lerpf(1.8, 1.0, e)
			dy = lerpf(-0.4 * fs, 0.0, e)
		# Scaling is drawn as a font size (rounded), so the gradient shader keeps the word's own coordinates.
		var size := maxi(8, int(round(fs * s / 4.0)) * 4)
		var cw := f.get_string_size(L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sw := f.get_string_size(L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var at := Vector2(L.x + cw / 2.0 - sw / 2.0, base + dy + (size - fs) * 0.36)
		if level >= 6:
			n.draw_string(f, at + Vector2(4, -2), L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(60 / 255.0, 220 / 255.0, 1.0, 0.5 * a))
			n.draw_string(f, at + Vector2(-4, 2), L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 40 / 255.0, 90 / 255.0, 0.5 * a))
		if grad:
			n.draw_string_outline(f, at, L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(26 / 255.0, 4 / 255.0, 0.0, a))
		else:
			# web text-shadow: a coloured glow and a 3 px black drop.
			var glow := Color("7fd8ff") if level < 0 else Color("ff3b1a")
			n.draw_string(f, at + Vector2(3, 3), L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, a))
			n.draw_string_outline(f, at, L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(glow, 0.45 * a))
		n.draw_string(f, at, L.ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(flat, a))
