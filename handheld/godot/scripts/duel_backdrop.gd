class_name DuelBackdrop
extends Control
## Behind the duel (web .duel background): textures/bg.png, then the opponent's scene (opponent-backgrounds.js) centred
## on the board and large enough to reach every edge (vector-backgrounds.js centreOnBoard), and the shade under your
## hand (web .hand). Drawn once; `show_scene()` adds the scene when the duel has started.
## With Simple Backgrounds or Performance Mode (Settings › Display) neither picture is drawn, only the plain gradient
## (mobile.css .simple-backgrounds .page / .duel); a change made in the duel's Settings redraws it at once.

var scene := false
static var _plain: GradientTexture2D

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

var _simple := false
## The chain's field tint (0..0.85), set by DuelFx; drawn over the backdrop, under the board.
static var chain_tint := 0.0
var _tint_drawn := 0.0

## Redrawn the moment the setting changes (the Settings window applies it before saving).
func _process(_dt: float) -> void:
	if GameSettings.simple_backgrounds() != _simple or absf(chain_tint - _tint_drawn) > 0.01:
		queue_redraw()

func show_scene() -> void:
	scene = true
	queue_redraw()

## mobile.css: radial-gradient(ellipse at center, #173846, #06121a 85%).
static func plain() -> GradientTexture2D:
	if _plain == null:
		var g := Gradient.new()
		g.set_color(0, Color("173846"))
		g.set_color(1, Color("06121a"))
		g.set_offset(1, 0.85)
		_plain = GradientTexture2D.new()
		_plain.gradient = g
		_plain.fill = GradientTexture2D.FILL_RADIAL
		_plain.fill_from = Vector2(0.5, 0.5)
		_plain.fill_to = Vector2(1.0, 0.5)
		_plain.width = 256
		_plain.height = 256
	return _plain

func _draw() -> void:
	_simple = GameSettings.simple_backgrounds()
	_tint_drawn = chain_tint
	if _simple:
		draw_texture_rect(plain(), Rect2(-260, -150, 2440, 1380), false)
	else:
		var tex := Backend.texture("textures/bg.png")
		if tex:
			PixelArt.region(self, tex, Rect2(0, 0, 1920, 1080), UIKit.cover(tex, Vector2(1920, 1080)))
		if scene:
			var still := Backend.texture(DuelLook.scene_image(str(DuelLook.opponent().get("name", ""))))
			if still:
				var c := DuelBoard.CENTER
				var side := 2.0 * maxf(maxf(c.x - 460.0, 1920.0 - c.x), maxf(c.y, 1080.0 - c.y))
				UIKit.draw_clipped(self, still, Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(460, 0, 1460, 1080))
		UIKit.draw_fade(self, Rect2(0, 0, 1920, 1080), Color("031017aa"))
		draw_rect(Rect2(0, 0, 1920, 1080), Color("04171988"))
	if _tint_drawn > 0.0:
		draw_rect(Rect2(460, 0, 1460, 1080), Color(0.12, 0.03, 0.2, _tint_drawn))
	UIKit.draw_fade(self, Rect2(460, 780, 1460, 300), Color("06121ed9"))

## The loading screen's words while the engine starts (DuelScreen's loading layer).
static func draw_loading(ci: CanvasItem) -> void:
	UIKit.draw_outlined(ci, UIKit.font("display"), "ENTERING THE DUEL", 960, 520, 1200, 80, UIKit.TEXT, 40)
	UIKit.draw_block(ci, UIKit.font("text"), Rect2(460, 560, 1000, 50), "Loading the offline EDOPro core…", 30, UIKit.MUTED)
