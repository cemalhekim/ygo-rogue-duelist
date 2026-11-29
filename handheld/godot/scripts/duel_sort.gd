class_name DuelSort
extends DuelPromptUI
## Putting cards in order (web sort prompt for SORT_CARD / SORT_CHAIN: "Top card first", the cards in a row with their
## place number, "Confirm order"). The cards are not on the board, so they sit on a panel over the middle of the mat.
## Left / right move the focus; A picks the focused card up and the D-pad then carries it along the row, A puts it
## down; Start confirms the order; X inspects. The answer is the web's: for each card, its new position.

const TILE := Vector2(150, 219)
const GAP := 30.0

## Card indices in their current order, top first.
var order: Array = []
var sel := 0
var held := false
var _textures := {}

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	var cards: Array = prompt.get("cards", [])
	for i in cards.size():
		order.append(i)
	var w := maxf(cards.size() * (TILE.x + GAP) - GAP + 120.0, 760.0)
	super(owner, prompt, prompt_info, Vector2(minf(w, 1480.0), 470), "Resolve effect")
	card.position = Vector2(clampf(DuelBoard.CENTER.x - card.size.x / 2.0, 410.0, 1910.0 - card.size.x), DuelBoard.CENTER.y - card.size.y / 2.0)
	_moved()

func _cards() -> Array:
	return m.get("cards", [])

func _rect(pos: int) -> Rect2:
	var n := order.size()
	var w := n * (TILE.x + GAP) - GAP
	return Rect2((card.size.x - w) / 2.0 + pos * (TILE.x + GAP), 150, TILE.x, TILE.y)

func _moved() -> void:
	var c: Dictionary = _cards()[order[sel]] if sel < order.size() else {}
	if int(c.get("code", 0)) > 0:
		screen.detail.show_card({"code": int(c.code), "live": {}})
	var list: Array = [["a", "Put down" if held else "Pick up"]]
	if int(c.get("code", 0)) > 0:
		list.append(["x", "Inspect"])
	list.append(["start", "Confirm order"])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if not live() or d.x == 0:
		return
	var to := clampi(sel + d.x, 0, order.size() - 1)
	if to == sel:
		return
	if held:
		var x = order[sel]
		order[sel] = order[to]
		order[to] = x
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	match name:
		"a":
			held = not held
			Sfx.play("press" if held else "tick")
			Pad.rumble(0.25, 0.1, 0.05)
			_moved()
		"x":
			var c: Dictionary = _cards()[order[sel]]
			if int(c.get("code", 0)) > 0:
				Sfx.play("open")
				screen.push(CardDialog.new(int(c.code)))
		"start":
			Sfx.play("press")
			Pad.rumble(0.35, 0.25, 0.1)
			# web sort-confirm: order[i] is the new position of card i.
			var out: Array = []
			for i in order.size():
				out.append(order.find(i))
			send({"type": 15, "order": out})

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	if Pad.desk():
		# Desk mode: one line (the held card lifts into the space under it), shrunk to fit the panel.
		var help := Wording.fill("Top card first. Click to pick up and put down, then {press start=hk:duel.next-phase}.")
		var fs := UIKit.fit_line(tf, help, card.size.x - 80, 24, 18)
		var hw := tf.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		card.draw_string(tf, Vector2((card.size.x - hw) / 2.0, 104), help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
	else:
		UIKit.draw_block(card, tf, Rect2(40, 86, card.size.x - 80, 50), Wording.fill("Top card first. Pick a card up with {name a}, move it with {name dpad}, then {press start=hk:duel.next-phase}."), 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	for pos in order.size():
		var c: Dictionary = _cards()[order[pos]]
		var r := _rect(pos)
		if held and pos == sel:
			r.position.y -= 22.0
		var path: String = Game.card_image(int(c.get("code", 0))) if int(c.get("code", 0)) > 0 else DuelLook.back_for(0)
		if not _textures.has(path):
			_textures[path] = Backend.texture(path)
		if _textures[path]:
			PixelArt.rect(card, _textures[path], r)
		var name := "%d. %s" % [pos + 1, str(Game.card(int(c.get("code", 0))).get("name", ""))]
		UIKit.draw_block(card, tf, Rect2(r.position.x - 10, 150 + TILE.y + 8, r.size.x + 20, 50), name, 20, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		if pos == sel and live():
			UIKit.draw_focus(card, r, 8.0, _t)

# Desk mode: the cards in their row ("s:<pos>"); hover focuses one, and while a card is picked up hover carries it
# there (as the D-pad carries it); a click picks up / puts down, a right click inspects.
func desk_targets() -> Array:
	var out: Array = []
	for pos in order.size():
		var c: Dictionary = _cards()[order[pos]]
		out.append({"id": "s:%d" % pos, "rect": to_stage(_rect(pos)), "inspect": int(c.get("code", 0)) > 0})
	return out

func pointer_focus(id: Variant) -> void:
	var to := _id_index(id)
	if to < 0 or to >= order.size() or to == sel or not live():
		return
	var d := signi(to - sel)
	while sel != to:
		if held:
			var x = order[sel]
			order[sel] = order[sel + d]
			order[sel + d] = x
		sel += d
	Sfx.play("tick")
	_moved()
