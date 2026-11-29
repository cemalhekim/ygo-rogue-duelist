class_name RelicOfferDialog
extends Modal
## The Relic Picker's choice (web showRelicChoice → choice-relics-ui.js relicOfferMarkup): "Choose 1 relic to keep for
## this run." over three relics, each with its art, text, fusion hints, "Shop price N" and "Choose relic"; the footer's
## "Reroll · Rerolls: N" offers three others once. It must be answered (no B).
## Pad: left/right between the relics, A chooses the focused one (relic-pick), LB rerolls (relic-pick-reroll).
## Desk mode: hover focuses a relic, a click chooses it; the Reroll button is clicked.

var options: Array = []
var rerolls := 0
var sel := 0
var _deal := Spring.new(0.0, 200.0, 18.0)

func _init() -> void:
	super(Vector2(1700, 900), "Relic Picker")
	_load()

func _load() -> void:
	var offer = ShopRules.run().get("relic_offer")
	options = offer.get("options", []) if offer is Dictionary else []
	rerolls = int(RouteRules.num(offer.get("rerolls_left"))) if offer is Dictionary else 0
	sel = clampi(sel, 0, maxi(0, options.size() - 1))
	_deal.value = 0.0
	_deal.target = 1.0
	var list: Array = [["dpad", "Browse"], ["a", "Choose relic"]]
	if rerolls > 0:
		list.append(["lb", "Reroll", "hk:shop.reroll"])
	set_legend(list)

func _process(dt: float) -> void:
	super(dt)
	_deal.step(dt)

func _box(i: int) -> Rect2:
	var n := maxi(1, options.size())
	var w := minf(500.0, (card.size.x - 120.0 - (n - 1) * 30.0) / n)
	var x := (card.size.x - (n * w + (n - 1) * 30.0)) / 2.0
	return Rect2(x + i * (w + 30.0), 160 + (1.0 - _deal.value) * 60.0, w, 590)

func draw_card(t: float) -> void:
	var f := UIKit.font("text")
	UIKit.draw_block(card, f, Rect2(60, 96, card.size.x - 120, 44), "Choose 1 relic to keep for this run.", 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var r := ShopRules.run()
	for i in options.size():
		var box := _box(i)
		card.draw_style_box(UIKit.box(Color("0b1c26"), 14, Color(1, 1, 1, 0.12)), box)
		var key := str(options[i])
		RelicCard.draw(card, Rect2(box.position + Vector2(20, 20), box.size - Vector2(40, 100)), key, {"art": 190.0, "owned": RouteRules.artifacts(r), "price": "Shop price %d" % ShopRules.relic_price(key)})
		var b := Rect2(box.position.x + 30, box.end.y - 70, box.size.x - 60, 56)
		card.draw_style_box(UIKit.box(UIKit.PRIMARY, 12, UIKit.PRIMARY_EDGE), b)
		UIKit.draw_outlined(card, UIKit.font("display"), "Choose relic", b.get_center().x, b.position.y + 41, b.size.x - 20, 34, UIKit.TEXT, 18)
		if i == sel and not covered and not busy:
			UIKit.draw_focus(card, box, 14, t)
	var label := "Reroll · Rerolls: %d" % rerolls
	var d := UIKit.font("display")
	var rb := _reroll_rect()
	card.draw_style_box(UIKit.box(UIKit.PANEL if rerolls > 0 else UIKit.DISABLED, 12, Color(1, 1, 1, 0.2)), rb)
	card.draw_string(d, Vector2(rb.position.x + 20, rb.position.y + 44), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT if rerolls > 0 else UIKit.MUTED)
	if rerolls > 0:
		UIKit.draw_binding(card, "lb", "", Rect2(rb.position.x - 48, rb.get_center().y - 20, 40, 40))  # beside the button, not on its edge

func pad_dir(dv: Vector2i) -> void:
	if busy or is_closing() or dv.x == 0:
		return
	var to := clampi(sel + dv.x, 0, options.size() - 1)
	if to != sel:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	# A choice that must be made: B never closes it (the shop would only open it again), like GoldenSleeveDialog.
	if busy or is_closing() or name == "b":
		return
	if name == "a" and sel < options.size():
		Sfx.play("press")
		Pad.rumble(0.5, 0.4, 0.15)
		busy = true
		await Game.command("relic-pick", str(options[sel]), true)
		busy = false
		if not Game.last_ok:
			status = Game.last_error
			return
		Sfx.play("assets/sfx/perfect-chime.wav", -8.0)
		close()
	elif name == "lb" and rerolls > 0:
		Sfx.play("press")
		busy = true
		await Game.command("relic-pick-reroll", null, true)
		busy = false
		if not Game.last_ok:
			status = Game.last_error
			return
		Sfx.play("assets/sfx/reward-reel.wav", -10.0)
		_load()

## The footer's "Reroll · Rerolls: N" button (on `card`).
func _reroll_rect() -> Rect2:
	var lw := UIKit.font("display").get_string_size("Reroll · Rerolls: %d" % rerolls, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 40.0
	return Rect2((card.size.x - lw) / 2.0, 790, lw, 60)

## Keyboard alone: R rerolls (the shop's key; LB on a controller).
func hotkey_scope() -> String:
	return "shop"

func hotkey(action: String) -> bool:
	if action == "shop.reroll" and rerolls > 0 and not busy and not is_closing():
		pad_button("lb")
		return true
	return false

func pointer_targets() -> Array:
	if busy or is_closing():
		return []
	var out: Array = []
	for i in options.size():
		out.append({"id": i, "rect": to_stage(_box(i))})
	if rerolls > 0:
		out.append({"id": "reroll", "rect": to_stage(_reroll_rect()), "hot": true})
	return out

func pointer_focus(id: Variant) -> void:
	if id is int and id != sel:
		sel = id
		Sfx.play("tick")

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_LEFT and str(id) == "reroll":
		pad_button("lb")
		return true
	return false
