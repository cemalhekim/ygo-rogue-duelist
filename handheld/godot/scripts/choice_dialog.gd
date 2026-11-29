class_name ChoiceDialog
extends Modal
## A required choice between a few buttons (web dialog(..., false) without a close button): a weighted relic's face
## (choice-relics-ui.js weightPickMarkup: "Choose the face your coins will favour." Heads / Tails, or "Choose the number
## your dice will favour." 1-6 → weight-pick) and DNA Rewrite's monster Type (web offerGoldenCards: "Choose a monster
## Type for this run." with the Type icons → choose-monster-type). D-pad moves, A chooses; it cannot be closed.
## Desk mode: hover focuses an option, a click chooses it.

const MONSTER_TYPES := ["Warrior", "Spellcaster", "Fairy", "Fiend", "Zombie", "Machine", "Aqua", "Pyro", "Rock", "Winged Beast", "Plant", "Insect", "Thunder", "Dragon", "Beast", "Beast-Warrior", "Dinosaur", "Fish", "Sea Serpent", "Reptile", "Psychic", "Divine-Beast", "Creator God", "Wyrm", "Cyberse", "Illusion"]

var message := ""
var action := ""
## [{label, value, icon}]
var options: Array = []
var cols := 6
var sel := 0
var _tile := Vector2(220, 90)
var _tex := {}

static func weight(key: String) -> ChoiceDialog:
	var coins := key == "weighted_coins"
	var opts: Array = [{"label": "Heads", "value": 1}, {"label": "Tails", "value": 0}] if coins else range(1, 7).map(func(n): return {"label": str(n), "value": n})
	var d := ChoiceDialog.new(DuelLook.relic_name(key), "Choose the face your coins will favour." if coins else "Choose the number your dice will favour.", "weight-pick", opts)
	d.cols = opts.size()
	return d

## type-attribute-icons.js iconChoices('race'): only Types some monster in the game has, in the engine's bit order.
static func dna_rewrite() -> ChoiceDialog:
	var have := 0
	for c in Game.content.get("cards", []):
		var data = c.get("data")
		if data is Dictionary and int(data.get("type", 0)) & 1:
			have |= int(str(data.get("race", "0")))
	var opts: Array = []
	for bit in MONSTER_TYPES.size():
		if have >> bit & 1:
			var name: String = MONSTER_TYPES[bit]
			opts.append({"label": name, "value": name, "icon": "assets/icons/yugipedia/types-%s.png" % name.to_lower().replace("-", "").replace(" ", "")})
	var d := ChoiceDialog.new("DNA Rewrite", "Choose a monster Type for this run.", "choose-monster-type", opts)
	d.cols = 7
	d._tile = Vector2(200, 150)
	return d

func _init(heading: String, text: String, act: String, opts: Array) -> void:
	super(Vector2(1640, 400 if opts.size() <= 6 else 860), heading)
	message = text
	action = act
	options = opts
	for o in options:
		if o.has("icon"):
			_tex[o.icon] = Backend.texture(o.icon)
	set_legend([["dpad", "Browse"], ["a", "Choose"]])

func _rect(i: int) -> Rect2:
	var n := mini(cols, options.size())
	var w := n * _tile.x + (n - 1) * 16.0
	return Rect2((card.size.x - w) / 2.0 + (i % cols) * (_tile.x + 16.0), 170 + (i / cols) * (_tile.y + 16.0), _tile.x, _tile.y)

func draw_card(t: float) -> void:
	UIKit.draw_block(card, UIKit.font("text"), Rect2(60, 96, card.size.x - 120, 50), message, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var d := UIKit.font("display")
	for i in options.size():
		var r := _rect(i)
		card.draw_style_box(UIKit.box(UIKit.PANEL_HI if i == sel else UIKit.PANEL, 12, Color(1, 1, 1, 0.14)), r)
		var tex: Texture2D = _tex.get(options[i].get("icon", ""))
		var text_box := r.grow(-8)
		if tex:
			PixelArt.rect(card, tex, UIKit.contain(tex, Rect2(r.position.x + 10, r.position.y + 10, r.size.x - 20, r.size.y - 56)))
			text_box = Rect2(r.position.x + 6, r.end.y - 44, r.size.x - 12, 38)
		UIKit.draw_block(card, d, text_box, str(options[i].label), 36, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		if i == sel and not covered and not busy:
			UIKit.draw_focus(card, r, 12, t)

func pad_dir(dv: Vector2i) -> void:
	if busy or is_closing():
		return
	var to := sel
	if dv.x != 0 and (sel % cols + dv.x) >= 0 and (sel % cols + dv.x) < cols:
		to = sel + dv.x
	elif dv.y != 0:
		to = sel + dv.y * cols
	if to != sel and to >= 0 and to < options.size():
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if busy or is_closing() or name != "a":
		return
	Sfx.play("press")
	Pad.rumble(0.5, 0.4, 0.15)
	busy = true
	await Game.command(action, options[sel].value, true)
	busy = false
	if not Game.last_ok:
		status = Game.last_error
		return
	close()

func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var out: Array = []
	for i in options.size():
		out.append({"id": i, "rect": to_stage(_rect(i))})
	return out

func pointer_focus(id: Variant) -> void:
	if id is int and id != sel:
		sel = id
		Sfx.play("tick")
