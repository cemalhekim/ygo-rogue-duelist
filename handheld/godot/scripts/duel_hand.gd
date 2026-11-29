class_name DuelHand
extends Node2D
## Both hands (web .hand and .enemy-hand). Yours along the bottom, face up and fanned: up to seven cards sit side by
## side, more overlap so the hand never leaves its strip (web --hand-overlap); the focused card lifts and straightens.
## The opponent's across the top, face down, except cards an effect showed you (web engine.handRevealed). Every card is a DuelCard node.

static var OWN_CENTER := Vector2(DuelBoard.CENTER.x, 900)
const ARC := 14.0
const OWN_W := 1300.0
const OWN_H := 196.0
const LIFT := 30.0
## No corner of a tilted card (nor its glow rim) runs below this: the legend bar's top (1008) less a margin. A large
## hand is raised as a whole by its largest overshoot, so the arc keeps its shape.
const FOOT := 996.0
static var ENEMY_CENTER := Vector2(DuelBoard.CENTER.x, 110)
const ENEMY_W := 560.0
const ENEMY_H := 74.0

var session: DuelSession
var own: Array[DuelCard] = []
var enemy: Array[DuelCard] = []
## Index of the focused own hand card, -1 for none.
var focus := -1
## Desk mode (web hand-drag.js): the card codes in the order the player arranged the hand by dragging (display only:
## the engine's hand, the focus keys and every answer keep the engine order); empty: the engine order.
var preferred: Array = []
## The own card being dragged (engine index, -1 for none): layout leaves it where the pointer holds it.
var dragging := -1
## While a drag runs along the hand: the slot the dragged card would take (the others close up round it), -1 for none.
var preview := -1

## Matches the card nodes to the snapshot's hands; cards keep their node by position in the hand.
func refresh(entering: bool = false) -> void:
	_sync(own, session.hand(0), 0, entering)
	_sync(enemy, session.hand(1), 1, entering)
	if dragging >= own.size():
		dragging = -1
	layout()

func _sync(list: Array[DuelCard], hand: Array, p: int, entering: bool) -> void:
	while list.size() > hand.size():
		var gone: DuelCard = list.pop_back()
		gone.vanish()
	for i in hand.size():
		var c: Dictionary = hand[i]
		var up := p == 0 or session.hand_revealed(c)
		if i >= list.size():
			var node := DuelCard.new()
			add_child(node)
			list.append(node)
			# New cards rise in from below your hand / above theirs.
			var from := Vector2(OWN_CENTER.x, 1180) if p == 0 else Vector2(ENEMY_CENTER.x, -60)
			node.snap_to(from, Vector2(OWN_H / DuelCard.RATIO, OWN_H) if p == 0 else Vector2(ENEMY_H / DuelCard.RATIO, ENEMY_H))
			if entering:
				node.pos.velocity = Vector2(0, -400 - i * 80) if p == 0 else Vector2.ZERO
		list[i].set_face(int(c.get("code", 0)), up, DuelLook.back_for(p))
		var lvl := int(c.get("level", 0))
		var base := int(Game.card(int(c.get("code", 0))).get("level", 0))
		list[i].level_note = lvl if p == 0 and lvl >= 1 and base >= 1 and lvl != base else 0
		list[i].fade.target = 1.0
		list[i].mark_dirty()

## Places every card: the fan (step, tilt and arc) is recomputed for the hand's size.
func layout() -> void:
	var n := own.size()
	var w := OWN_H / DuelCard.RATIO
	var step := w + 12.0
	if n > 1:
		step = minf(step, (OWN_W - w) / (n - 1))
	var mid := (n - 1) / 2.0
	var shown := display()
	# An arranged hand (desk drag) is drawn left to right as shown, so what a click hits is what is drawn on top.
	if not preferred.is_empty() or dragging >= 0:
		for i in shown:
			move_child(own[i], -1)
	var tilt := deg_to_rad(clampf(14.0 / maxf(1.0, n), 1.2, 2.6))
	# The arc drops the outer cards by up to ARC; the whole fan then rises by the one amount its lowest corner overshoots
	# FOOT, so the arc keeps its shape (middle highest) for every hand size.
	var raise := 0.0
	for i in n:
		var a := (i - mid) * tilt
		raise = maxf(raise, _arc_y(i - mid, mid) + (OWN_H / 2.0) * cos(a) + (w / 2.0) * absf(sin(a)) - FOOT)
	for slot in n:
		var i: int = shown[slot]
		var k := slot - mid
		var center := Vector2(OWN_CENTER.x + k * step, _arc_y(k, mid) - raise)
		var angle := k * tilt
		if i == focus:
			center.y -= LIFT
			angle = 0.0
		if i != dragging:
			own[i].move_to(center, Vector2(w, OWN_H), angle)
		own[i].set_focused(i == focus)
		own[i].z_index = 3 if i == dragging else (2 if i == focus else 0)
	var m := enemy.size()
	var ew := ENEMY_H / DuelCard.RATIO
	var estep := ew + 4.0
	if m > 1:
		estep = minf(estep, (ENEMY_W - ew) / (m - 1))
	for i in m:
		enemy[i].move_to(ENEMY_CENTER + Vector2((i - (m - 1) / 2.0) * estep, 0), Vector2(ew, ENEMY_H))
		enemy[i].z_index = 0

## Your hand's engine indices in the order shown, left to right (web handOrder: the arranged codes first, each taking
## the leftmost unused copy, then the rest, new draws, in engine order). Without an arrangement: 0, 1, 2, …
func display() -> Array:
	var left: Array = []
	for i in own.size():
		left.append(i)
	var out: Array = []
	for code in preferred:
		for j in left.size():
			if own[left[j]].code == int(code):
				out.append(left[j])
				left.remove_at(j)
				break
	out += left
	if dragging >= 0 and preview >= 0 and out.has(dragging):
		out.erase(dragging)
		out.insert(clampi(preview, 0, out.size()), dragging)
	return out

## Keeps the shown order as the arrangement (after a drag along the hand put a card in a new place).
func keep_order() -> void:
	preferred = display().map(func(i): return own[i].code)

## The settled centre y of the own hand card k places from the middle, before the fan is raised clear of FOOT.
static func _arc_y(k: float, mid: float) -> float:
	return OWN_CENTER.y + ARC * pow(k / maxf(mid, 1.0), 2.0)

## The slot size of a hand card (yours or theirs).
static func card_box(p: int) -> Vector2:
	return Vector2(OWN_H / DuelCard.RATIO, OWN_H) if p == 0 else Vector2(ENEMY_H / DuelCard.RATIO, ENEMY_H)

## Where a card leaving or entering a hand flies from / to when it has no node: the middle of that hand.
static func anchor(p: int) -> Vector2:
	return OWN_CENTER if p == 0 else ENEMY_CENTER

## A card leaves the hand (web MOVE from the hand): its node is handed over to travel, the rest close up.
func take(p: int, i: int) -> DuelCard:
	var list := own if p == 0 else enemy
	if i < 0 or i >= list.size():
		return null
	var node: DuelCard = list[i]
	list.remove_at(i)
	# A played card parked where it was dropped (desk drag) leaves from there; the indices after it close up.
	if p == 0:
		if i == dragging:
			dragging = -1
		elif dragging > i:
			dragging -= 1
	if p == 0 and focus >= list.size():
		focus = list.size() - 1
	layout()
	return node

## A card joins the hand at a position (a draw: the end) and travels into the fan from where it is now.
func put(p: int, i: int, node: DuelCard) -> void:
	var list := own if p == 0 else enemy
	if node.get_parent() != self:
		node.reparent(self, true)
	list.insert(clampi(i, 0, list.size()) if i >= 0 else list.size(), node)
	node.dims.target = card_box(p)
	node.set_sideways(false)
	layout()

## The rect a hand card occupies when settled (focus moves and the focus frame use it).
func own_rect(i: int) -> Rect2:
	return own[i].slot_rect() if i >= 0 and i < own.size() else Rect2()

## The opponent's revealed hand cards can be inspected (web .enemy-hand button[data-inspect]).
func enemy_items() -> Array:
	var out: Array = []
	for i in enemy.size():
		if enemy[i].face_up:
			out.append({"key": "e:%d" % i, "p": 1, "loc": DuelSession.HAND, "seq": i, "pile": "", "rect": enemy[i].slot_rect()})
	return out
