class_name DuelBackdrop
extends Control
## Behind the duel (web .duel background): textures/bg.png, then the opponent's scene (opponent-backgrounds.js) centred
## on the board and large enough to reach every edge (vector-backgrounds.js centreOnBoard), and the shade under your
## hand (web .hand). Drawn once; `show_scene()` adds the scene when the duel has started.

var scene := false

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_scene() -> void:
	scene = true
	queue_redraw()

func _draw() -> void:
	var tex := Backend.texture("textures/bg.png")
	if tex:
		draw_texture_rect_region(tex, Rect2(0, 0, 1920, 1080), UIKit.cover(tex, Vector2(1920, 1080)))
	if scene:
		var still := Backend.texture(DuelLook.scene_image(str(DuelLook.opponent().get("name", ""))))
		if still:
			var c := Vector2(1190, 462)
			var side := 2.0 * maxf(maxf(c.x - 460.0, 1920.0 - c.x), maxf(c.y, 1080.0 - c.y))
			UIKit.draw_clipped(self, still, Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(460, 0, 1460, 1080))
	UIKit.draw_fade(self, Rect2(0, 0, 1920, 1080), Color("031017aa"))
	draw_rect(Rect2(0, 0, 1920, 1080), Color("04171988"))
	UIKit.draw_fade(self, Rect2(460, 780, 1460, 300), Color("06121ed9"))
