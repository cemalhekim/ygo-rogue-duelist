class_name PointerCursor
extends CanvasLayer
## The desk mode cursor: a pixel-art arrow from the kit (no system arrow: main.gd hides it), above every layer, drawn
## only in desk mode while the mouse is in use, gone again after the first pad input or key press. The gold focus frame stays the selection marker.

## The arrow, rows top to bottom: "k" keyline, "w" face, "." empty. Its tip (0, 0) is the hot spot.
const ARROW := [
	"k.........",
	"kk........",
	"kwk.......",
	"kwwk......",
	"kwwwk.....",
	"kwwwwk....",
	"kwwwwwk...",
	"kwwwwwwk..",
	"kwwwwwwwk.",
	"kwwwwwkkkk",
	"kwwkwwk...",
	"kwk.kwwk..",
	"kk..kwwk..",
	"k....kwwk.",
	".....kwwk.",
	"......kk..",
]
const FACE := Color("f2efe6")

var _view := _View.new()

func _init() -> void:
	layer = 128
	add_child(_view)
	_view.visible = false

func refresh() -> void:
	# Only while the mouse is the desk input in use: before the first real mouse event and after a key press there is no
	# cursor.
	_view.visible = Pad.desk() and Pointer.active
	_view.queue_redraw()

class _View extends Control:
	func _init() -> void:
		size = Vector2(1920, 1080)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# The hovered click-only control's hover look (Pointer "hot" targets), under the arrow.
		if Pointer.hot_rect.size.x > 0.0:
			UIKit.draw_hot(self, Pointer.hot_rect)
		var b := PixelDraw.P
		var o := Vector2(roundf(Pointer.pos.x), roundf(Pointer.pos.y))
		# A one-block hard shadow down-right, then the keyline and the face.
		for pass_i in 2:
			for y in ARROW.size():
				var row: String = ARROW[y]
				for x in row.length():
					var c := row[x]
					if c == ".":
						continue
					var at := o + Vector2(x, y) * b
					if pass_i == 0:
						draw_rect(Rect2(at + Vector2(b, b), Vector2(b, b)), UIKit.SHADOW)
					else:
						draw_rect(Rect2(at, Vector2(b, b)), UIKit.KEYLINE if c == "k" else FACE)
