class_name DuelPositionPick
extends DuelPromptUI
## The position of a card being summoned or placed (web "Choose position" with the engine's labelled choices): a small
## panel over the middle of the mat shows the card in each offered position (attack upright, defence sideways, face
## down as its back), the engine's label under each. Left / right move, A chooses. The card panel shows the card.

const SLOT := Vector2(230, 250)
const PIC_H := 170.0

## [{label, response, position}]
var options: Array = []
var sel := 0
var code := 0
var _face: Texture2D
var _back: Texture2D

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	for c in prompt_info.get("choices", []) if prompt_info.get("choices") is Array else []:
		if c is Dictionary and c.get("response") is Dictionary:
			options.append({"label": str(c.get("label", "")), "response": c.response, "position": int(c.response.get("position", 1))})
	var w := options.size() * SLOT.x + 60.0
	super(owner, prompt, prompt_info, Vector2(maxf(w, 700.0), 380), "Choose position")
	card.position = Vector2(1190 - card.size.x / 2.0, 462 - card.size.y / 2.0)
	code = int(prompt.get("code", 0))
	_face = Backend.texture(Game.card_image(code)) if code > 0 else null
	_back = Backend.texture(DuelLook.back_for(0))
	if code > 0:
		owner.detail.show_card({"code": code, "live": {}})
	# The web lists Face-up attack first; the focus starts there.
	set_legend([["a", "Choose"]])

func _slot(i: int) -> Rect2:
	var x0 := (card.size.x - options.size() * SLOT.x) / 2.0
	return Rect2(x0 + i * SLOT.x + 10, 96, SLOT.x - 20, SLOT.y)

func pad_dir(d: Vector2i) -> void:
	if not live() or d.x == 0:
		return
	var to := clampi(sel + d.x, 0, options.size() - 1)
	if to != sel:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if not live() or name != "a" or sel >= options.size():
		return
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send(options[sel].response)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	for i in options.size():
		var r := _slot(i)
		var pos: int = options[i].position
		var down := pos & 10 != 0 and pos & 5 == 0
		var sideways := pos & 12 != 0
		var tex := _back if down or _face == null else _face
		var pic := Vector2(PIC_H / DuelCard.RATIO, PIC_H)
		var center := r.position + Vector2(r.size.x / 2.0, 96)
		card.draw_style_box(UIKit.panel(UIKit.PANEL_HI if i == sel else UIKit.PANEL, 12, Color(1, 1, 1, 0.12)), r)
		card.draw_set_transform(center, PI / 2.0 if sideways else 0.0, Vector2.ONE)
		if tex:
			card.draw_texture_rect(tex, Rect2(-pic / 2.0, pic), false)
		card.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		UIKit.draw_block(card, tf, Rect2(r.position.x + 8, r.end.y - 62, r.size.x - 16, 54), str(options[i].label), 24, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		if i == sel and live():
			UIKit.draw_focus(card, r, 12.0, _t)
