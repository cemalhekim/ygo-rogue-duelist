class_name CardView
extends Control
## The full card view (web inspect(), the "Card Details" content): the card picture on the left; on the right the name,
## the facts (card type, and for monsters Attribute, Level, Monster Type, ATK, DEF) and the effect / card text. Draws
## inside its own size, so a dialog, a side panel or a duel overlay can host it. Text shrinks to fit, never spills.

const NAME_GOLD := Color("efca79")
const SUBTYPE_GOLD := Color("ffd77a")
const SMALL := Color("b4c5cd")
const GAP := 36.0
const ROW_H := 66.0

var card_id := 0
## The gold name over the facts; a host that already names the card (CardDialog's title) turns it off, as the web
## hides .inspect-card-name in its short landscape layout.
var show_name := true
var card: Dictionary = {}
var _art: Texture2D
var _rows: Array = []
var _icons: Array = []
var _text := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_card(id: int) -> void:
	card_id = id
	card = Game.card(id)
	_art = Backend.texture("assets/cards/%d.jpg" % id)
	if _art == null:
		_art = Backend.texture("assets/card-back.jpg")
	_rows = CardFacts.rows(card)
	_icons = []
	for r in _rows:
		var path: String = r[2]
		_icons.append(Backend.texture(path) if path != "" and FileAccess.file_exists(Backend.asset(path)) else null)
	_text = CardFacts.text(card)
	queue_redraw()

## The picture column: 42% of the width at most, as tall as the view allows at the card's 59:86 shape.
func art_rect() -> Rect2:
	var w := minf(size.x * 0.42, size.y * 288.0 / 420.0)
	return Rect2(Vector2.ZERO, Vector2(w, w * 420.0 / 288.0))

func _draw() -> void:
	if card.is_empty():
		return
	var art := art_rect()
	draw_rect(art.grow(4), Color(0, 0, 0, 0.5))
	if _art:
		draw_texture_rect(_art, art, false)
	var x := art.end.x + GAP
	var w := size.x - x
	var y := 0.0
	if show_name:
		var name_font := UIKit.font("name")
		var title := str(card.get("name", ""))
		var ns := UIKit.fit_line(name_font, title, w, 44, 24)
		draw_string(name_font, Vector2(x, 44), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, NAME_GOLD)
		y = 74.0
	# Facts in two columns (web .inspect-facts).
	var col_w := (w - 20.0) / 2.0
	for i in _rows.size():
		var at := Vector2(x + (i % 2) * (col_w + 20.0), y + (i / 2) * ROW_H)
		_draw_fact(_rows[i], _icons[i], Rect2(at, Vector2(col_w, ROW_H - 8)))
	y += ceili(_rows.size() / 2.0) * ROW_H + 18.0
	var head_font := UIKit.font("display")
	draw_string(head_font, Vector2(x, y + 30), "Effect / card text", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UIKit.TEXT)
	draw_line(Vector2(x, y + 42), Vector2(size.x, y + 42), Color(1, 1, 1, 0.12), 2.0)
	var box := Rect2(x, y + 56, w, size.y - y - 56)
	UIKit.draw_block(self, UIKit.font("text"), box, _text, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)

func _draw_fact(row: Array, icon: Texture2D, r: Rect2) -> void:
	var tx := r.position.x
	if icon:
		var ir := Rect2(r.position + Vector2(0, (r.size.y - 36) / 2.0), Vector2(36, 36))
		draw_texture_rect(icon, UIKit.contain(icon, ir), false)
		tx += 48
	var text_font := UIKit.font("text")
	draw_string(text_font, Vector2(tx, r.position.y + 20), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, SMALL)
	var prefix := str(row[3])
	var value := str(row[1])
	var bold := UIKit.font("text")
	var room := r.end.x - tx
	var fs := UIKit.fit_line(bold, prefix + value, room, 28, 18)
	var vy := r.position.y + 52
	if prefix != "":
		draw_string(bold, Vector2(tx, vy), prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, SUBTYPE_GOLD)
		tx += bold.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(bold, Vector2(tx, vy), value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.TEXT)
