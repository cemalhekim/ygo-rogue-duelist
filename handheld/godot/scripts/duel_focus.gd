class_name DuelFocus
extends RefCounted
## Where the focus is on the duel screen (handheld design §3): on a card of your hand ("h:<i>") or on the field (an
## occupied zone "z:p:loc:seq", a pile "p:p:kind", a revealed card in the opponent's hand "e:<i>", a relic or
## curse on the rail "r:<i>"). Left/right in the
## hand follow card order and wrap; every other move picks the nearest place in a 90° cone. Each area remembers its
## last place; after a change the focus returns to the nearest place that still exists.

var board: DuelBoard
var hand: DuelHand
var rail: DuelRail
var key := ""
var last_hand := 0
var last_field := ""
var _last_center := Vector2.ZERO

func in_hand() -> bool:
	return key.begins_with("h:")

func hand_index() -> int:
	return int(key.substr(2)) if in_hand() else -1

## Every focusable place with its rect: [{key, p, loc, seq, pile, rect}].
func items() -> Array:
	var out: Array = []
	for i in hand.own.size():
		out.append({"key": "h:%d" % i, "p": 0, "loc": DuelSession.HAND, "seq": i, "pile": "", "rect": hand.own_rect(i)})
	out += board.items()
	out += hand.enemy_items()
	out += rail.focus_items()
	return out

func field_items() -> Array:
	return items().filter(func(it): return not str(it.key).begins_with("h:"))

func current() -> Dictionary:
	for it in items():
		if it.key == key:
			return it
	return {}

func set_key(k: String) -> void:
	key = k
	if in_hand():
		last_hand = hand_index()
	elif k != "":
		last_field = k
	var it := current()
	if not it.is_empty():
		_last_center = (it.rect as Rect2).get_center()

## The place a move leads to, "" when nothing lies that way.
func step(d: Vector2i) -> String:
	if in_hand() and d.x != 0 and hand.own.size() > 0:
		# Card order as shown (the same as the engine's unless the hand was arranged by dragging in desk mode).
		var shown := hand.display()
		return "h:%d" % shown[posmod(shown.find(hand_index()) + d.x, shown.size())]
	var list := items()
	var rects: Array = []
	var from := -1
	for i in list.size():
		rects.append(list[i].rect)
		if list[i].key == key:
			from = i
	var to := FocusNav.nearest(rects, from, d)
	return list[to].key if to >= 0 else ""

## RB: the hand's or the field's remembered place; "" when the other area is empty.
func jump() -> String:
	if in_hand():
		var field := field_items()
		for it in field:
			if it.key == last_field:
				return last_field
		# First visit: your Monster Zones' middle is the nearest field place.
		var rects: Array = []
		for it in field:
			rects.append(it.rect)
		var i := FocusNav.closest(rects, DuelBoard.zone_rect(0, DuelSession.MZONE, 2).get_center())
		return field[i].key if i >= 0 else ""
	if hand.own.is_empty():
		return ""
	return "h:%d" % clampi(last_hand, 0, hand.own.size() - 1)

## After the duel changed: keep the place if it still exists, else the nearest one in the same area.
func settle() -> void:
	if not current().is_empty():
		set_key(key)
		return
	if in_hand() and not hand.own.is_empty():
		set_key("h:%d" % clampi(hand_index(), 0, hand.own.size() - 1))
		return
	var list := field_items() if not in_hand() or hand.own.is_empty() else items()
	var rects: Array = []
	for it in list:
		rects.append(it.rect)
	var i := FocusNav.closest(rects, _last_center)
	set_key(list[i].key if i >= 0 else "")
