class_name JuiceFlames
extends Node2D
## Monster Flames (web juice.js powerFlame, Settings › Effects › Monster Flames): from 2000 ATK a flame burns behind a
## face-up monster, growing with its ATK up to 8000 (1.45 to 2.45 x the card's width, 5:4 tall); from 5000 it burns
## blue. The flames are a layer under the mat — its zone frames, phase row and every card draw over them — so they
## never cover a card, a number or a label, and they move and shake with the board. The web's flame is an animated image; Godot draws the still frame (assets/effects/
## flame[-hot]-still.png) and makes it flicker (three phases, so neighbours are out of step) unless Reduce Motion or
## Performance Mode keep it still. Raising a monster's ATK flares its flame once (not under Reduce Motion). The ATK
## number warms with it (DuelCard.power: 2000, 3000, 4000, 5000 blue, 8000).

const BLUE_AT := 5000
const MAX_AT := 8000

var board: DuelBoard
## key -> {atk, flare (age of the flare, -1 none), phase}
var _burning := {}
var _t := 0.0

func _init(owner: DuelBoard) -> void:
	board = owner

static func growth(atk: int) -> float:
	return clampf((atk - 2000.0) / (MAX_AT - 2000.0), 0.0, 1.0)

static func power(atk: int) -> int:
	return 5 if atk >= 8000 else 4 if atk >= BLUE_AT else 3 if atk >= 4000 else 2 if atk >= 3000 else 1 if atk >= 2000 else 0

func _process(dt: float) -> void:
	_t += dt
	var on := GameSettings.effect_on("flames")
	var still := GameSettings.still()
	# A still flame redraws only when something it shows changed (a card moved, an ATK changed, a flame came or went).
	var look := 0.0
	var flaring := false
	for key in board.cards:
		var node: DuelCard = board.cards[key]
		if not is_instance_valid(node):
			continue
		# Only a face-up monster carries stats (DuelBoard._dress).
		var atk := int(node.stats.get("attack", -1))
		var was := node.power
		node.power = power(atk) if on else 0
		if (was == 0) != (node.power == 0):
			board.queue_redraw()
		var b: Dictionary = _burning.get(key, {})
		if not on or atk < 2000:
			if not b.is_empty():
				_burning.erase(key)
				look += 1.0
			continue
		if b.is_empty():
			b = {"atk": atk, "flare": -1.0, "phase": _burning.size() % 3, "seen": 0}
			_burning[key] = b
		elif atk > int(b.atk) and not GameSettings.reduced_motion():
			b.flare = 0.0
		b.atk = atk
		b.seen = Engine.get_process_frames()
		if float(b.flare) >= 0.0:
			flaring = true
			b.flare = float(b.flare) + dt
			if b.flare > 0.46:
				b.flare = -1.0
		look += node.position.x * 0.37 + node.position.y * 1.13 + atk + node.picture_size().x
	for key in _burning.keys():
		if int(_burning[key].seen) != Engine.get_process_frames():
			_burning.erase(key)
			look += 1.0
	look += _burning.size() * 7.0
	if (not _burning.is_empty() and (not still or flaring)) or look != _look:
		queue_redraw()
	_look = look

var _look := -1.0

func _draw() -> void:
	var still := GameSettings.still()
	for key in _burning:
		var node: DuelCard = board.cards.get(key)
		if node == null or not is_instance_valid(node):
			continue
		var b: Dictionary = _burning[key]
		var atk := int(b.atk)
		var blue := atk >= BLUE_AT
		var tex := Backend.texture("assets/effects/flame-hot-still.png" if blue else "assets/effects/flame-still.png")
		# web placeBlaze: W = card width x (1.45 + growth), H = W / .8, the base 2 % under the card's foot.
		var pic := node.picture_size()
		var w := pic.x
		var h := pic.y
		if node.sideways:
			w = pic.y
			h = pic.x
		var c := node.position
		var W := w * (1.45 + growth(atk))
		var H := W / 0.8
		var foot := Vector2(c.x, c.y + h / 2.0 + h * 0.02)
		var sx := 1.0
		var sy := 1.0
		if not still:
			var ph := float(b.phase) * 2.1
			sx = 1.0 + 0.03 * sin(_t * 9.0 + ph)
			sy = 1.0 + 0.06 * sin(_t * 7.0 + ph) + 0.03 * sin(_t * 13.0 + ph * 1.7)
		if float(b.flare) >= 0.0:
			var f := float(b.flare) / 0.46
			sx *= JuiceFx.keys(JuiceFx.ease_out(f), [[0.0, 1.0], [0.3, 1.12], [1.0, 1.0]])
			sy *= JuiceFx.keys(JuiceFx.ease_out(f), [[0.0, 1.0], [0.3, 1.3], [1.0, 1.0]])
		var box := Rect2(foot.x - W * sx / 2.0, foot.y - H * sy, W * sx, H * sy)
		# web .fx-glow: a soft glow at the flame's base (inset 38 % -4 % -4 %).
		var glow := Rect2(box.position.x - box.size.x * 0.04, box.position.y + box.size.y * 0.38, box.size.x * 1.08, box.size.y * 0.66)
		draw_texture_rect(_glow(blue), glow, false)
		if tex:
			draw_texture_rect(tex, box, false)

static var _glows := {}

static func _glow(blue: bool) -> GradientTexture2D:
	if not _glows.has(blue):
		_glows[blue] = JuiceFx.glow(Color(130 / 255.0, 210 / 255.0, 1.0, 0.75), Color(70 / 255.0, 90 / 255.0, 1.0, 0.28)) if blue else JuiceFx.glow(Color(1.0, 140 / 255.0, 40 / 255.0, 0.7), Color(1.0, 60 / 255.0, 0.0, 0.25))
	return _glows[blue]
