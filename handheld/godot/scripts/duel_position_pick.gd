class_name DuelPositionPick
extends DuelPromptUI
## The position of a card being summoned or placed (web "Choose position" with the engine's labelled choices), in the
## prompt strip: the heading, then each offered position as a small picture of the card (attack upright, defence
## sideways, face down as its back) with the engine's label beside it. Left / right move, A chooses. The card
## concerned is shown in the card panel, and the place it comes from (your hand, a pile) carries the selectable rim. Nothing
## on the field is covered.

const THUMB_H := 46.0

## [{label, response, position, rect}]
var options: Array = []
var sel := 0
var code := 0
var _face: Texture2D
var _back: Texture2D

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	for c in prompt_info.get("choices", []) if prompt_info.get("choices") is Array else []:
		if c is Dictionary and c.get("response") is Dictionary:
			options.append({"label": str(c.get("label", "")), "response": c.response, "position": int(c.response.get("position", 1))})
	code = int(prompt.get("code", 0))
	_face = Backend.texture(Game.card_image(code)) if code > 0 else null
	_back = Backend.texture(DuelLook.back_for(0))
	if code > 0:
		owner.detail.show_card({"code": code, "live": {}})
	_layout()
	set_legend([["a", "Choose"]])

## Each option: the picture, then its label; the row centred in the strip after the heading.
func _layout() -> void:
	var tf := UIKit.font("text")
	var x := STRIP.position.x + 260.0
	for o in options:
		var w := THUMB_H + 12.0 + tf.get_string_size(str(o.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 24.0
		o.rect = Rect2(x, STRIP.position.y + 4, w, STRIP.size.y - 8)
		x += w + 14.0

## Where the card comes from: your hand, else your Graveyard or banished pile when it lies there, else your Extra
## Deck for an Extra Deck monster (Fusion, Synchro, Xyz), else your Deck; a token comes from nowhere.
func _hand_rect() -> Rect2:
	var hand := screen.session.hand(0)
	for i in hand.size():
		if int(hand[i].get("code", 0)) == code:
			return screen.hand.own_rect(i)
	for pile in ["grave", "banished"]:
		for c in screen.session.pile_cards(0, pile):
			if int(c.get("code", 0)) == code:
				return DuelBoard.pile_rect(0, pile)
	var t := CardFacts.type_bits(Game.card(code))
	if t & 0x4000 or code <= 0:
		return Rect2()
	return DuelBoard.pile_rect(0, "extra" if t & (0x40 | 0x2000 | 0x800000) else "deck")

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

func _draw() -> void:
	var hr := _hand_rect()
	if hr.size != Vector2.ZERO:
		draw_rim(hr)
	var k := clampf(_shown.value * 1.4, 0.0, 1.0)
	draw_style_box(UIKit.panel(Color(0.02, 0.06, 0.09, 0.97 * k), 10, Color(1.0, 0.84, 0.3, 0.75 * k)), STRIP)
	var tf := UIKit.font("text")
	draw_string(tf, Vector2(STRIP.position.x + 16, STRIP.get_center().y + 8), "Choose position", HORIZONTAL_ALIGNMENT_LEFT, 230, 22, Color(UIKit.GOLD, k))
	for i in options.size():
		var o: Dictionary = options[i]
		var r: Rect2 = o.rect
		draw_style_box(UIKit.panel(UIKit.PANEL_HI, 8, Color(1, 1, 1, 0.18 * k)), r)
		var pos: int = o.position
		var down := pos & 10 != 0 and pos & 5 == 0
		var sideways := pos & 12 != 0
		var tex := _back if down or _face == null else _face
		var pic := Vector2(THUMB_H / DuelCard.RATIO, THUMB_H) * (0.72 if sideways else 0.9)
		var center := r.position + Vector2(8 + THUMB_H / 2.0, r.size.y / 2.0)
		draw_set_transform(center, PI / 2.0 if sideways else 0.0, Vector2.ONE)
		if tex:
			draw_texture_rect(tex, Rect2(-pic / 2.0, pic), false, Color(1, 1, 1, k))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(tf, Vector2(r.position.x + THUMB_H + 20, r.get_center().y + 7), str(o.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(UIKit.TEXT, k))
		if i == sel and live():
			UIKit.draw_focus(self, r, 8.0, _t)
