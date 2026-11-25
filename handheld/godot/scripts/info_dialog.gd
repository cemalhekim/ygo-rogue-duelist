class_name InfoDialog
extends Modal
## A dialog that only tells something (web dialog(title, text)): a curse's description (curse-info, with "×N" for a
## stacked curse). B closes it.

var message := ""
var badge := ""

func _init(heading: String, text: String, count_badge: String = "") -> void:
	super(Vector2(980, 380), heading)
	message = text
	badge = count_badge
	legend_entries = [["b", "Close"]]

func draw_card(_time: float) -> void:
	var top := 100.0
	if badge != "":
		var f := UIKit.font("display")
		var w := f.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x + 20.0
		var r := Rect2((card.size.x - w) / 2.0, 92, w, 40)
		card.draw_style_box(UIKit.panel(Color("49192b"), 8, Color("dc879a")), r)
		card.draw_string(f, Vector2(r.position.x + 10, r.position.y + 31), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color("ffd7df"))
		top = 144.0
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, top, card.size.x - 120, card.size.y - top - 40), message, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
