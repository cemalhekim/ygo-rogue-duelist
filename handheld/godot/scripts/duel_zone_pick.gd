class_name DuelZonePick
extends DuelPromptUI
## A zone pick on the board (web placePromptMarkup + the zone taps of a place / disable-field prompt): the legal zones
## light up, the D-pad moves between them only, A picks one. A prompt for several zones (web placeSet) marks them in
## order, A again unmarks, and the answer goes as soon as the count is reached, with every marked zone. The strip
## says which zone is asked for in the web's words.

## [{place: {player, location, sequence}, rect}] from the engine's labelled choices.
var zones: Array = []
var chosen: Array = []
var count := 1
var sel := 0
var _type := 0

## Whether every offered zone is one the mat shows (the generic window answers the rest).
static func drawable(prompt_info: Dictionary) -> bool:
	for c in prompt_info.get("choices", []) if prompt_info.get("choices") is Array else []:
		var p = _place(c)
		if p == null:
			return false
		var loc := int(p.get("location", 0))
		var seq := int(p.get("sequence", -1))
		if not ((loc == DuelSession.MZONE and seq >= 0 and seq < 5) or (loc == DuelSession.SZONE and seq >= 0 and seq <= 5)):
			return false
	return true

static func _place(c) -> Variant:
	if not c is Dictionary or not c.get("response") is Dictionary:
		return null
	var places = c.response.get("places")
	return places[0] if places is Array and not places.is_empty() and places[0] is Dictionary else null

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	count = maxi(1, int(prompt.get("count", 1)))
	for c in prompt_info.get("choices", []):
		var p = _place(c)
		if p == null:
			continue
		_type = int(c.response.get("type", 0))
		zones.append({"place": p, "rect": DuelBoard.zone_rect(int(p.player), int(p.location), int(p.sequence))})
	var here := owner.focus.current()
	var at: Vector2 = (here.rect as Rect2).get_center() if not here.is_empty() else DuelBoard.zone_rect(0, DuelSession.MZONE, 2).get_center()
	sel = maxi(0, FocusNav.closest(zones.map(func(z): return z.rect), at))
	# The card panel shows the card being placed (web placementCode), else the card whose effect asks.
	if int(prompt_info.get("placement", 0)) > 0 and kind == DuelActions.M_PLACE:
		owner.detail.show_card({"code": int(prompt_info.placement), "live": {}})
	else:
		show_effect()
	_refresh()

## web placePromptMarkup: the line names the kind of zone asked for.
func _text() -> String:
	if count > 1:
		return "Choose %d zones." % count
	var kinds := {}
	for z in zones:
		kinds[int(z.place.location)] = true
	if kind == DuelActions.M_PLACE and kinds.size() == 1 and kinds.has(DuelSession.MZONE):
		return "Choose a Monster Zone."
	if kind == DuelActions.M_PLACE and kinds.size() == 1 and kinds.has(DuelSession.SZONE):
		return "Choose a Spell & Trap Zone."
	return "Choose a zone."

func _marked(i: int) -> int:
	for k in chosen.size():
		if chosen[k] == i:
			return k
	return -1

func _refresh() -> void:
	set_legend([["a", "Unmark" if _marked(sel) >= 0 else "Choose"]])

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	var to := FocusNav.nearest(zones.map(func(z): return z.rect), sel, d)
	if to < 0:
		return
	sel = to
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)
	_refresh()

func pad_button(name: String) -> void:
	if not live() or name != "a" or sel >= zones.size():
		return
	var k := _marked(sel)
	if k >= 0:
		chosen.remove_at(k)
		Sfx.play("back")
		_refresh()
		return
	chosen.append(sel)
	if chosen.size() < count:
		Sfx.play("tick")
		Pad.rumble(0.25, 0.1, 0.05)
		_refresh()
		return
	Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send({"type": _type, "places": chosen.map(func(i): return zones[i].place)})

func _draw() -> void:
	draw_strip(_text(), "%d/%d chosen" % [chosen.size(), count] if count > 1 else "")
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	for i in zones.size():
		var r: Rect2 = zones[i].rect
		var k := _marked(i)
		if k >= 0:
			draw_picked(r.grow(-2), k + 1 if count > 1 else 0)
			continue
		draw_rect(r.grow(-3), Color(0.43, 0.9, 0.82, 0.14 + 0.12 * pulse))
		draw_rim(r)
	if live() and sel < zones.size():
		UIKit.draw_focus(self, (zones[sel].rect as Rect2).grow(4), 8.0, _t)

# Desk mode: the offered zones ("z:<i>"); hover focuses, a click picks (or unmarks) one.
func desk_targets() -> Array:
	var out: Array = []
	for i in zones.size():
		out.append({"id": "z:%d" % i, "rect": zones[i].rect})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= zones.size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_refresh()
