class_name DuelDrag
extends Control
## The duel's drags in desk mode (web hand-drag.js and attack-drag.js), through Pointer's drag contract (DuelScreen
## forwards pointer_drag here). A press on a hand card or on a monster that can attack only becomes a drag after
## DRAG_START px; a press let go before that is a click (focus, then A, as Pointer does for any other target).
## Hand drag (your prompt on the board): the card follows the pointer; when it has something to do, the zones it could
## go to carry the selectable rim and over one it shrinks to the zone and is pulled towards it. Let go on your field:
## a card with one way onto the field (a Trap: Set; or one action at all) plays it, one with several opens its action
## menu above the zone; the zone it was dropped on then answers the "choose a zone" prompt that follows (a drop
## between zones takes the nearest offered one). Let go along the hand: the card takes that place (display only: the
## engine's hand and every answer keep their order; DuelHand.preferred). Anywhere else, or with nothing to do, it
## flies back (its position springs). Attack drag (Battle Phase): the aim arrow from the attacker to the pointer; let
## go on an opponent's monster to attack it, on their empty field (or their Spell & Trap Zones when the attacker can
## attack directly past monsters, or their portrait) for a direct attack. A drop never invents an answer: it replays
## the menu's (Attack, then "Attack directly?" yes / no, then the target), owed() gives the duel loop the rest.

const DRAG_START := 12.0
## A drop's owed answers are forgotten after this long (web: 5 s for an attack; a play waits as long as its menu).
const OWE_MS := 5000

var s: DuelScreen
var active := false
var _press := {}
## Hand drag: legal zones [{loc, seq, rect}], the field's rect, the zone under the card, the grab offset.
var _legal: Array = []
var _field := Rect2()
var _over := {}
var _grab := Vector2.ZERO
var _slots: Array = []
var _hand_box := Rect2()
var _in_hand := false
## Attack drag: [{kind: "monster" | "direct", seq, rect}], the arrow's tip.
var _targets: Array = []
var _tip := Spring.new(Vector2.ZERO, 420.0, 30.0)
var _t := 0.0
## What a drop still owes: {zone: {loc, seq}, at, serial, until} for a play, {seq, target, direct, until} for an attack.
var _drop := {}
var _intent := {}
## The engine index of a played hand card parked on its zone while its answer resolves (DuelHand.dragging).
var _parked := false

func _init(owner: DuelScreen) -> void:
	s = owner
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 15

## Pointer's drag contract (DuelScreen.pointer_drag).
func pointer(id: Variant, phase: String, pos: Vector2) -> bool:
	match phase:
		"start":
			return _start(str(id), pos)
		"move":
			_move(pos)
		"end":
			_end(pos)
	return false

func _start(key: String, pos: Vector2) -> bool:
	if not Pad.desk() or not s._live() or active:
		return false
	if key.begins_with("h:"):
		var i := int(key.substr(2))
		if i < 0 or i >= s.hand.own.size():
			return false
		_press = {"key": key, "kind": "hand", "i": i, "at": pos, "serial": s.session.serial}
		return true
	var parts := key.split(":")
	if parts.size() == 4 and parts[0] == "z" and int(parts[1]) == 0 and int(parts[2]) == DuelSession.MZONE:
		var seq := int(parts[3])
		if not _attack_for(seq).is_empty():
			_press = {"key": key, "kind": "attack", "seq": seq, "at": pos, "serial": s.session.serial}
			return true
	return false

## The Battle Phase attack entry of your monster in that zone ({} when it cannot attack now).
func _attack_for(seq: int) -> Dictionary:
	if int(s.session.pending().get("type", -1)) != DuelActions.M_BATTLECMD:
		return {}
	var c := s.session.at(0, DuelSession.MZONE, seq)
	for e in s.actions.for_card(0, DuelSession.MZONE, seq, int(c.get("code", 0))):
		if int(e.response.get("action", -1)) == DuelActions.BATTLE_ATTACK:
			return e
	return {}

func _move(pos: Vector2) -> void:
	if _press.is_empty():
		return
	if not active:
		if pos.distance_to(_press.at) < DRAG_START:
			return
		if not s._live() or s.session.serial != int(_press.serial):
			_press = {}
			return
		if _press.kind == "hand":
			_begin_hand(pos)
		else:
			_begin_attack(pos)
	if _press.kind == "hand":
		_move_hand(pos)
	else:
		_move_attack(pos)
	queue_redraw()

func _end(pos: Vector2) -> void:
	if _press.is_empty():
		return
	var p := _press
	if not active:
		_press = {}
		# A press that never moved far enough: a click (focus, then A), while the board still takes it.
		if Pad.desk() and Pad.top_layer() == s and s._live():
			s.pointer_focus(p.key)
			Pad.press("a")
		return
	_move(pos)
	if p.kind == "hand":
		_drop_hand()
	else:
		_drop_attack()
	_press = {}
	active = false
	queue_redraw()

# --- Hand drag -----------------------------------------------------------------------------------------------------

func _begin_hand(pos: Vector2) -> void:
	active = true
	var i: int = _press.i
	var node: DuelCard = s.hand.own[i]
	_grab = pos - node.pos.value
	var code := node.code
	_press.code = code
	_press.choices = s.actions.for_card(0, DuelSession.HAND, i, code)
	_legal = _legal_zones(code) if not (_press.choices as Array).is_empty() else []
	_field = Rect2()
	for loc in [DuelSession.MZONE, DuelSession.SZONE]:
		for seq in (5 if loc == DuelSession.MZONE else 6):
			var r := DuelBoard.zone_rect(0, loc, seq)
			_field = r if _field.size == Vector2.ZERO else _field.merge(r)
	var shown := s.hand.display()
	_press.from = shown.find(i)
	_slots = shown.map(func(k): return s.hand.own[k].pos.target.x)
	_hand_box = Rect2(_slots.min() - 120.0, DuelHand.OWN_CENTER.y - DuelHand.OWN_H / 2.0 - 60.0, _slots.max() - _slots.min() + 240.0, 400.0)
	s.hand.dragging = i
	s.hand.preview = int(_press.from)
	s.hand.focus = -1
	s.hand.layout()
	Sfx.play("tick")

## web legalZones: where the card could go (a Level 5+ monster may tribute, so occupied Monster Zones count for it).
func _legal_zones(code: int) -> Array:
	var c := Game.card(code)
	var t := CardFacts.type_bits(c)
	var level := int(c.get("level", 0))
	var out: Array = []
	for seq in 5:
		var empty := s.session.at(0, DuelSession.MZONE, seq).is_empty()
		if t & 1 and (empty or level >= 5):
			out.append({"loc": DuelSession.MZONE, "seq": seq, "rect": DuelBoard.zone_rect(0, DuelSession.MZONE, seq)})
	for seq in 6:
		if not s.session.at(0, DuelSession.SZONE, seq).is_empty():
			continue
		var ok := false
		if t & 0x80000:
			ok = seq == 5
		elif t & (2 | 4):
			ok = seq < 5
		elif t & 0x1000000:
			ok = seq == 0 or seq == 4
		if ok:
			out.append({"loc": DuelSession.SZONE, "seq": seq, "rect": DuelBoard.zone_rect(0, DuelSession.SZONE, seq)})
	return out

func _move_hand(pos: Vector2) -> void:
	var i: int = _press.i
	if i >= s.hand.own.size():
		return
	var node: DuelCard = s.hand.own[i]
	var on_field := _field.has_point(pos)
	_over = {}
	if on_field:
		for z in _legal:
			if (z.rect as Rect2).has_point(pos):
				_over = z
	var box := DuelHand.card_box(0)
	var center := pos - _grab
	if not _over.is_empty():
		var r: Rect2 = _over.rect
		var k := minf(minf(r.size.x / box.x, r.size.y / box.y), 1.0)
		box *= k
		center = center.lerp(r.get_center(), 0.35)
	node.snap_to(center, box)
	_in_hand = not on_field and _hand_box.has_point(pos)
	var to: int = _press.from
	if _in_hand:
		to = 0
		for k in _slots.size():
			if k != int(_press.from) and float(_slots[k]) < pos.x:
				to += 1
	if to != s.hand.preview:
		s.hand.preview = to
		s.hand.layout()

func _drop_hand() -> void:
	var i: int = _press.i
	var on_field := _field.has_point(Pointer.pos)
	if _in_hand:
		if s.hand.preview != int(_press.from):
			s.hand.keep_order()
		_release_card()
		return
	var choices: Array = _press.choices
	if not on_field or choices.is_empty() or not s._live() or s.session.serial != int(_press.serial):
		_release_card()
		return
	_drop = {"zone": {"loc": _over.get("loc", -1), "seq": _over.get("seq", -1)}, "at": Pointer.pos, "serial": int(_press.serial), "until": Time.get_ticks_msec() + 15000}
	s.hand.preview = -1
	_parked = true
	var choice := _drop_choice(choices, CardFacts.type_bits(Game.card(int(_press.code))))
	if not choice.is_empty():
		Sfx.play("press")
		s.flow.answer(choice.response)
		return
	var at: Rect2 = _over.rect if not _over.is_empty() else Rect2(Pointer.pos - DuelHand.card_box(0) / 2.0, DuelHand.card_box(0))
	var it := s.focus.current().duplicate()
	if str(it.get("key", "")) != "h:%d" % i:
		s.focus.set_key("h:%d" % i)
		it = s.focus.current().duplicate()
	it.rect = at
	var menu := await s.commands.open_menu(it)
	if menu == null:
		_drop = {}
		_release_card()
		return
	# The menu closed without a choice (B, a click elsewhere): the card goes back to the hand.
	menu.closed.connect(func():
		if s.flow.yours:
			_drop = {}
			_release_card())

## web dropChoice: the action a drop plays without asking, {} when the player chooses from the menu.
static func _drop_choice(choices: Array, type: int) -> Dictionary:
	var field := choices.filter(func(e):
		var a := int(e.response.get("action", -1))
		return a in [0, 1, 3, 4] or (a == DuelActions.IDLE_ACTIVATE and type & 2))
	if type & 4:
		for e in field:
			if int(e.response.get("action", -1)) == 4:
				return e
	if field.size() == 1:
		return field[0]
	if field.is_empty() and choices.size() == 1:
		return choices[0]
	return {}

## The card is let go: it springs back to its place in the hand.
func _release_card() -> void:
	_parked = false
	s.hand.dragging = -1
	s.hand.preview = -1
	s.hand.focus = s.focus.hand_index() if not s.busy else -1
	s.hand.layout()

# --- Attack drag ---------------------------------------------------------------------------------------------------

func _begin_attack(pos: Vector2) -> void:
	active = true
	var seq: int = _press.seq
	var e := _attack_for(seq)
	_press.response = e.response
	var attacks: Array = s.session.pending().get("attacks", [])
	var ai := int(e.response.get("index", -1))
	var can_direct: bool = ai >= 0 and ai < attacks.size() and attacks[ai] is Dictionary and attacks[ai].get("can_direct", false)
	_targets = []
	var monsters := 0
	for k in 5:
		if not s.session.at(1, DuelSession.MZONE, k).is_empty():
			monsters += 1
			_targets.append({"kind": "monster", "seq": k, "rect": DuelBoard.zone_rect(1, DuelSession.MZONE, k)})
	if can_direct:
		if monsters == 0:
			var box := Rect2()
			for loc in [DuelSession.MZONE, DuelSession.SZONE]:
				for k in (5 if loc == DuelSession.MZONE else 6):
					var r := DuelBoard.zone_rect(1, loc, k)
					_targets.append({"kind": "direct", "rect": r})
					box = r if box.size == Vector2.ZERO else box.merge(r)
			_targets.append({"kind": "direct", "rect": box})
		else:
			for k in 6:
				_targets.append({"kind": "direct", "rect": DuelBoard.zone_rect(1, DuelSession.SZONE, k)})
		_targets.append({"kind": "direct", "rect": s.lp_bar.enemy_rect()})
	_press.from_pt = DuelBoard.zone_rect(0, DuelSession.MZONE, seq).get_center()
	_tip.value = _press.from_pt
	Sfx.play("tick")

## web dropTarget: monsters win over the direct-attack areas behind them.
func _target_at(pos: Vector2) -> Dictionary:
	for t in _targets:
		if t.kind == "monster" and (t.rect as Rect2).has_point(pos):
			return t
	for t in _targets:
		if t.kind == "direct" and (t.rect as Rect2).has_point(pos):
			return t
	return {}

func _move_attack(pos: Vector2) -> void:
	_over = _target_at(pos)
	_tip.target = pos if _over.is_empty() else pos.lerp((_over.rect as Rect2).get_center(), 0.35)

func _drop_attack() -> void:
	var over := _target_at(Pointer.pos)
	_over = {}
	if over.is_empty() or not s._live() or s.session.serial != int(_press.serial):
		Sfx.play("back")
		return
	_intent = {"seq": int(_press.seq), "target": int(over.get("seq", -1)), "direct": over.kind == "direct", "until": Time.get_ticks_msec() + OWE_MS}
	Sfx.play("press")
	s.flow.answer(_press.response)

# --- Owed answers --------------------------------------------------------------------------------------------------

## The answer a drop still owes the prompt `m` you now hold, {} for none (the duel loop asks before anything else
## answers it): the zone of a play's "choose a zone", an attack's "Attack directly?" and its target.
func owed(m: Dictionary) -> Dictionary:
	if int(m.get("player", -1)) != 0:
		return {}
	var kind := int(m.get("type", -1))
	var now := Time.get_ticks_msec()
	if kind in [DuelActions.M_IDLECMD, DuelActions.M_BATTLECMD]:
		# A new command prompt ends any play or attack in progress; a played card still in hand goes back.
		_drop = {}
		_intent = {}
		if _parked and not active:
			_release_card()
		return {}
	if not _drop.is_empty() and now < int(_drop.until) and kind == DuelActions.M_PLACE and int(m.get("count", 1)) <= 1:
		var d := _drop
		_drop = {}
		var info = await Backend.duel("promptInfo")
		return _place_for(d, info.get("choices", []) if info is Dictionary and info.get("choices") is Array else [])
	if not _intent.is_empty():
		var it := _intent
		if now > int(it.until):
			_intent = {}
			return {}
		var info = await Backend.duel("promptInfo")
		if not info is Dictionary:
			return {}
		if info.get("direct", false):
			if it.direct:
				_intent = {}
			for c in info.get("choices", []):
				if c is Dictionary and c.get("response") is Dictionary and c.response.get("yes") == it.direct:
					return c.response
			return {}
		_intent = {}
		if info.get("attackTarget", false) and not it.direct:
			var list: Array = m.get("selects", [])
			for k in list.size():
				var c: Dictionary = list[k]
				if int(c.get("controller", 0)) == 1 and int(c.get("location", 0)) == DuelSession.MZONE and int(c.get("sequence", -1)) == int(it.target):
					return {"type": DuelActions.R_CARD, "indicies": [k]}
	return {}

## web dropPlace: the offered zone the card was dropped on, else the nearest offered one of yours.
static func _place_for(d: Dictionary, choices: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	for c in choices:
		if not c is Dictionary or not c.get("response") is Dictionary:
			continue
		var places = c.response.get("places")
		if not places is Array or places.is_empty() or not places[0] is Dictionary or int(places[0].get("player", 1)) != 0:
			continue
		var p: Dictionary = places[0]
		if int(p.location) == int(d.zone.loc) and int(p.sequence) == int(d.zone.seq):
			return c.response
		var dist := DuelBoard.zone_rect(0, int(p.location), int(p.sequence)).get_center().distance_to(d.at)
		if dist < best_d:
			best_d = dist
			best = c.response
	return best

func _process(dt: float) -> void:
	_t += dt
	if active:
		_tip.step(dt)
		queue_redraw()

func _draw() -> void:
	if not active or _press.is_empty():
		return
	if _press.kind == "hand":
		for z in _legal:
			var r: Rect2 = z.rect
			if not _over.is_empty() and _over.rect == r:
				draw_rect(r.grow(-3), Color(0.43, 0.9, 0.82, 0.3))
			DuelPromptUI.rim_on(self, r, _t)
		return
	for t in _targets:
		if t.kind == "monster" or (_over.get("rect") == t.rect):
			DuelPromptUI.rim_on(self, t.rect, _t)
	var src := PixelBox.new()
	src.draw_center = false
	src.set_corner_radius_all(6)
	src.set_border_width_all(4)
	src.border_color = DuelAim.TRAIL_B
	src.shadow_color = Color(DuelAim.TRAIL_B, 0.6)
	src.shadow_size = 14
	draw_style_box(src, DuelBoard.zone_rect(0, DuelSession.MZONE, int(_press.seq)).grow(3))
	DuelAim.draw_arrow(self, _press.from_pt, _tip.value, _over.get("kind", "") == "direct", _t)
