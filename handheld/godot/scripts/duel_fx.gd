class_name DuelFx
extends Control
## The duel's passing effects (web duel-motion.js / mobile.js playBoardCue, playLifeCue, playChainCue): the banner
## over the field (turn, phase, captions such as "Destroyed"), the floating LP amounts, the attack streak from the
## attacker to its target, and the chain panel (card picture, "⛓ Chain n", its name and stage). Every piece fades on
## its own clock; nothing here waits on the duel.

static var FIELD_CENTER := DuelBoard.CENTER

## {text, turn, life, age}
var _banner: Dictionary = {}
## [{text, at, heal, age}]
var _floats: Array = []
## {from, to, age, life}
var _beam: Dictionary = {}
## {code, link, text, stage, tex}
var chain: Dictionary = {}
var _chain_in := Spring.new(0.0, 260.0, 24.0)
var _t := 0.0

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 15

## web .duel-cue: a banner across the field for `life` seconds (turn banners get the sweep look).
func banner(text: String, life: float, turn: bool = false) -> void:
	_banner = {"text": text, "turn": turn, "life": life, "age": 0.0}

## web .float-lp: the amount rises by that player's LP bar and fades in 1.8 s.
func float_lp(p: int, amount: int) -> void:
	var lane := _floats.filter(func(x): return x.p == p).size() % 3
	# The opponent's amounts rise below the chain panel (it ends at y 280), yours above your hand.
	var at := Vector2(FIELD_CENTER.x - 120 + lane * 120, 400.0 if p == 1 else 690.0)
	# web juice.js scaleNumber (Hit & Heal Effects): the amount grows with its size; with the effect off it stays plain.
	var k := 1.0
	if GameSettings.effect_on("impact") and amount != 0:
		var steps := log(absf(amount) / 250.0) / log(2.0)
		k = clampf(0.75 + 0.25 * steps, 0.75, 1.8) if amount > 0 else clampf(0.75 + 0.32 * steps, 0.75, 2.3)
	_floats.append({"p": p, "text": ("+" if amount > 0 else "") + str(amount), "at": at, "heal": amount > 0, "age": 0.0, "size": UIKit.size(UIKit.font("display"), 60 * k)})

## web .attack-beam: a streak from the attacker to its target for the attack's window.
func beam(from: Vector2, to: Vector2, life: float) -> void:
	_beam = {"from": from, "to": to, "age": 0.0, "life": life}

## web chain panel: shown or updated in place while chain cues follow one another.
func show_chain(code: int, link: int, text: String, stage: String) -> void:
	chain = {"code": code, "link": link, "text": text, "stage": stage, "tex": Game.card_texture(code) if code > 0 else null}
	_chain_in.target = 1.0

## A prompt takes the strip over the phase row: a banner still showing there goes at once.
func clear_banner() -> void:
	_banner = {}

## web retireChainPanel.
func retire_chain() -> void:
	_chain_in.target = 0.0

func busy() -> bool:
	return not _banner.is_empty() or not _floats.is_empty() or not _beam.is_empty()

func _process(dt: float) -> void:
	_t += dt
	_chain_in.step(dt)
	if not _banner.is_empty():
		_banner.age += dt
		if _banner.age > _banner.life:
			_banner = {}
	for x in _floats:
		x.age += dt
	_floats = _floats.filter(func(x): return x.age < 1.8)
	if not _beam.is_empty():
		_beam.age += dt
		if _beam.age > _beam.life:
			_beam = {}
	if _chain_in.value < 0.01 and _chain_in.target == 0.0:
		chain = {}
	# web juice.js chainLink (Chain Effects): from link 2 the field darkens toward violet, deeper with each link.
	var link := int(chain.get("link", 0)) if not chain.is_empty() else 0
	DuelBackdrop.chain_tint = minf(0.85, (link - 1) * 0.22) * clampf(_chain_in.value, 0.0, 1.0) if link >= 2 and GameSettings.effect_on("chain") else 0.0
	queue_redraw()

func _draw() -> void:
	if not _beam.is_empty():
		var k: float = _beam.age / _beam.life
		var a := sin(PI * clampf(k, 0.0, 1.0))
		var from: Vector2 = _beam.from
		var to: Vector2 = from.lerp(_beam.to, clampf(k * 1.6, 0.0, 1.0))
		PixelDraw.line(self, from, to, Color("ff8a6a", 0.35 * a), 7)
		PixelDraw.line(self, from, to, Color("ffe2da", 0.95 * a), 2)
	if not chain.is_empty():
		_draw_chain()
	if not _banner.is_empty():
		_draw_banner()
	var f := UIKit.font("display")
	for x in _floats:
		var k: float = x.age / 1.8
		var at: Vector2 = x.at - Vector2(0, 60.0 * k)
		var col := Color("8dff9c") if x.heal else Color("ff6b5b")
		col.a = 1.0 - k * k
		var fs: int = x.get("size", UIKit.D_M)
		var w := f.get_string_size(x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		UIKit.outline_string(self, f, at - Vector2(w / 2.0, 0), x.text, fs, col, Color(0, 0, 0, col.a * 0.9), HORIZONTAL_ALIGNMENT_LEFT, -1)

## The banner wipes open from its middle (its text shows once the band is wide enough to hold it), then band and
## text fade out together at the very end (the last fifth of its life, 0.2 s at most), so no empty band is ever left
## on screen and a short move caption's band stays opaque under its text (the phase pills never show through).
func _draw_banner() -> void:
	var life: float = _banner.life
	var age: float = _banner.age
	var k := clampf(age / 0.12, 0.0, 1.0)
	var open := 1.0 - pow(1.0 - k, 3.0)
	var fade := clampf((life - age) / clampf(life * 0.2, 0.01, 0.2), 0.0, 1.0)
	var f := UIKit.font("display")
	var turn: bool = _banner.turn
	var fs := 72 if turn else 36
	var text: String = _banner.text
	fs = UIKit.fit_line(f, text, 1100, fs, 24)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bh := maxf(fs * 1.5, 80.0)
	var full := Rect2(FIELD_CENTER.x - w / 2.0 - 60, FIELD_CENTER.y - bh / 2.0, w + 120, bh)
	var band := Rect2(FIELD_CENTER.x - full.size.x * open / 2.0, full.position.y, full.size.x * open, bh)
	# A phase pill the band only partly covers is covered whole, so no half label shows at its edges as it wipes.
	for i in DuelBoard.PHASES.size():
		var pill := DuelBoard.phase_rect(i)
		if band.intersects(pill) and not band.encloses(pill):
			band = band.merge(Rect2(pill.position.x - 3, band.position.y, pill.size.x + 6, bh))
	band = PixelDraw.snap_rect(band)
	draw_rect(band, Color(0.02, 0.05, 0.08, fade))
	# Edge rows of blocks in the "current" colour (never gold: gold is the focus frame).
	draw_rect(Rect2(band.position, Vector2(band.size.x, UIKit.PX)), Color(UIKit.CURRENT_EDGE, fade))
	draw_rect(Rect2(Vector2(band.position.x, band.end.y - UIKit.PX), Vector2(band.size.x, UIKit.PX)), Color(UIKit.CURRENT_EDGE, fade))
	# The text comes in as soon as the band can hold it.
	var room := full.size.x * open - w - 16.0
	if room < 0.0:
		return
	fade *= clampf(room / 40.0, 0.0, 1.0)
	if turn and not GameSettings.still():
		var sweep := fmod(age / maxf(life, 0.01), 1.0)
		draw_rect(Rect2(band.position.x + band.size.x * sweep - 40, band.position.y + 3, 80, band.size.y - 6), Color(1, 1, 1, 0.12 * fade))
	var base := Vector2(FIELD_CENTER.x - w / 2.0, FIELD_CENTER.y + fs * 0.36)
	UIKit.outline_string(self, f, base, text, fs, Color(UIKit.TEXT, fade), Color(0, 0, 0, 0.9 * fade), HORIZONTAL_ALIGNMENT_LEFT, -1)

## The chain panel's text room beside its card picture (probe_fit measures card names against it).
static func chain_name_room() -> float:
	return 600.0 - 14.0 - 100.0 / DuelCard.RATIO - 18.0 - 16.0

func _draw_chain() -> void:
	var k := clampf(_chain_in.value, 0.0, 1.0)
	var r := Rect2(FIELD_CENTER.x - 300, 160.0 - (1.0 - k) * 30.0, 600, 120)
	modulate.a = 1.0
	draw_style_box(UIKit.box(Color(0.03, 0.08, 0.11, 0.92 * k), 14, Color(UIKit.CURRENT_EDGE, 0.7 * k)), r)
	var tex: Texture2D = chain.get("tex")
	var pic := Rect2(r.position + Vector2(14, 10), Vector2(100.0 / DuelCard.RATIO, 100))
	if tex:
		PixelDraw.card(self, tex, pic, 0.0, Color(1, 1, 1, k))
	var x := pic.end.x + 18
	var room := r.end.x - x - 16
	var f := UIKit.font("display")
	var tf := UIKit.font("text")
	var head := "⛓ Chain %d" % int(chain.link)
	# web juice.js chainLink (Chain Effects): each link's badge is bigger (+18 % a link, up to the sixth).
	# On the body face's grid: 22, then 33 from the fourth link (24 px + 18 % a link, floored to the grid).
	var hs := UIKit.size(tf, 24 * (1.0 + 0.18 * mini(int(chain.link) - 1, 5))) if GameSettings.effect_on("chain") else UIKit.T_S
	draw_string(tf, Vector2(x, r.position.y + 34), head, HORIZONTAL_ALIGNMENT_LEFT, room, hs, Color(UIKit.CURRENT_EDGE, k))
	var name := str(chain.text)
	# The display face stepped down, then the body face, then a visible "…": never wider than the panel's room.
	var one := TextFit.fit_one(f, name, room, UIKit.D_S)
	draw_string(one[0], Vector2(x, r.position.y + 72), one[2], HORIZONTAL_ALIGNMENT_LEFT, room, one[1], Color(UIKit.TEXT, k))
	draw_string(tf, Vector2(x, r.position.y + 104), str(chain.stage), HORIZONTAL_ALIGNMENT_LEFT, room, 22, Color(UIKit.MUTED, k))
