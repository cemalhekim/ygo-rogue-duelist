class_name ShadowRelics
extends Control
## The shadow relic choice after a won boss duel (web renderCursedRelics, shown in the shop's place while the run holds
## a cursed_offer): "BOSS DEFEATED", "Choose a shadow relic" (a Champion Trophy's extra pick: "Choose a second / third
## shadow relic" and "Champion Trophy: choose 1 more, or skip it."), the run's LP and coins, three shadow relics with
## their benefit and drawback, and the footer's "Reroll · Rerolls: N" and the skip of an extra pick; the top bar keeps
## Edit deck and Relics.
## Pad: left/right between the relics, A chooses (cursed-choose), LB rerolls (cursed-reroll), Y skips an extra pick
## (cursed-skip), X opens the run's relics, Select Edit deck.
## Desk mode (ShopScreen forwards the pointer here): hover focuses a relic, a click chooses it, a right click on one (or
## the inspect key over it) shows that relic's card (web relicCard); the top bar's Relics button (the web's relic eye,
## desk only: the pad's X has no key) opens the run's relics; the footer's Reroll and Skip buttons are clicked; D
## (shop.deck) is Edit deck. Keyboard alone: Up from the relics focuses the Relics button (Enter opens it, Down goes
## back), the inspect key shows the focused relic's card, R rerolls, Y skips.

var shop: ShopScreen
var offer: Dictionary = {}
var sel := 0
var _deal := Spring.new(0.0, 200.0, 18.0)
var _t := 0.0
## The footer buttons drawn this frame (desk mode targets): {"reroll" / "skip": rect}.
var _foot := {}
## Desk mode: the top bar's Relics button (right of the run strip).
const RELICS_BUTTON := Rect2(1700, 24, 172, 66)
## Desk mode: the arrow keys put the focus on the Relics button (Up from the relics).
var relics_focus := false

func _init(host: ShopScreen) -> void:
	shop = host
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh() -> void:
	offer = ShopRules.run().get("cursed_offer") if ShopRules.run().get("cursed_offer") is Dictionary else {}
	sel = clampi(sel, 0, maxi(0, (offer.get("options", []) as Array).size() - 1))
	_deal.value = 0.0
	_deal.target = 1.0

func _options() -> Array:
	return offer.get("options", []) if offer.get("options") is Array else []

func _picked() -> Array:
	return offer.get("picked", []) if offer.get("picked") is Array else []

func legend() -> Array:
	# Desk mode: right click inspects the relic under the mouse; the run's relics are the top bar's Relics button.
	if relics_focus and Pad.desk():
		return [["a", "Open relics"], ["", "Back to the relics", "key:ArrowDown"]]
	var list: Array = [["a", "Choose relic"], ["", "Inspect", ["mouse:right", "hk:inspect"]], ["x", "Relics", "key:ArrowUp"]]
	if int(RouteRules.num(offer.get("rerolls_left"))) > 0:
		list.append(["lb", "Reroll", "hk:shop.reroll"])
	if not _picked().is_empty():
		list.insert(3, ["y", "Skip third relic" if _picked().size() > 1 else "Skip second relic", "hk:pad.y"])
	if not DeckRules.fixed(ShopRules.run()):
		list.append(["select", "Edit deck", "hk:shop.deck"])
	return list

func _process(dt: float) -> void:
	_t += dt
	_deal.step(dt)
	if relics_focus and not Pad.desk():
		relics_focus = false
		shop._update_legend()
	queue_redraw()

func _box(i: int) -> Rect2:
	var n := maxi(1, _options().size())
	var w := minf(560.0, (1824.0 - (n - 1) * 32.0) / n)
	var x := 48.0 + (1824.0 - (n * w + (n - 1) * 32.0)) / 2.0
	return Rect2(x + i * (w + 32.0), 330 + (1.0 - _deal.value) * 60.0, w, 560)

func _draw() -> void:
	var r := ShopRules.run()
	var d := UIKit.font("display")
	var f := UIKit.font("text")
	draw_rect(Rect2(0, 100, 1920, 980), Color(0.08, 0.02, 0.1, 0.55))
	if Pad.desk():
		var rb := RELICS_BUTTON
		draw_style_box(UIKit.box(UIKit.PANEL, 12, Color(1, 1, 1, 0.2)), rb)
		UIKit.draw_outlined(self, d, "Relics", rb.get_center().x, rb.position.y + 46, rb.size.x - 20, 40, UIKit.TEXT, 18)
		if relics_focus and shop.modals.is_empty() and not shop.busy:
			UIKit.draw_focus(self, rb, 12, _t)
	UIKit.draw_outlined(self, d, "BOSS DEFEATED", 960, 140, 800, 34, Color("d9a6ff"), 24)
	var picked := _picked()
	var head := "Choose a shadow relic" if picked.is_empty() else ("Choose a third shadow relic" if picked.size() > 1 else "Choose a second shadow relic")
	UIKit.draw_outlined(self, d, head, 960, 214, 1600, 76, UIKit.TEXT, 30)
	var line := "Choose 1. Its benefit and drawback last for this run." if picked.is_empty() else "Champion Trophy: choose 1 more, or skip it."
	UIKit.draw_block(self, f, Rect2(160, 230, 1600, 40), line, 30, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var standing := "%s LP · %s coins" % [RouteRules.thousands(int(r.get("lp", 0))), RouteRules.thousands(int(r.get("gold", 0)))]
	UIKit.draw_block(self, f, Rect2(160, 272, 1600, 36), standing, 26, UIKit.COIN, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	var opts := _options()
	for i in opts.size():
		var box := _box(i)
		draw_style_box(UIKit.box(Color("1a0f24"), 16, Color("c06bd8", 0.6)), box)
		RelicCard.draw(self, Rect2(box.position + Vector2(22, 22), box.size - Vector2(44, 104)), str(opts[i]), {"art": 170.0, "owned": RouteRules.artifacts(r)})
		var b := Rect2(box.position.x + 40, box.end.y - 72, box.size.x - 80, 56)
		draw_style_box(UIKit.box(UIKit.PRIMARY, 12, UIKit.PRIMARY_EDGE), b)
		UIKit.draw_outlined(self, d, "Choose relic", b.get_center().x, b.position.y + 41, b.size.x - 20, 34, UIKit.TEXT, 18)
		if i == sel and not relics_focus and shop.modals.is_empty() and shop.reel == null and not shop.busy:
			UIKit.draw_focus(self, box, 16, _t)
	var rerolls := int(RouteRules.num(offer.get("rerolls_left")))
	var foot: Array = [["Reroll · Rerolls: %d" % rerolls, "lb", rerolls > 0]]
	if not picked.is_empty():
		foot.append(["Skip third relic" if picked.size() > 1 else "Skip second relic", "y", true])
	# Each enabled button has its prompt glyph BESIDE it (48 px to its left), never on its edge.
	var total := 0.0
	for e in foot:
		total += d.get_string_size(e[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 40.0 + 30.0 + (48.0 if e[2] else 0.0)
	var x := 960.0 - (total - 30.0) / 2.0
	_foot = {}
	for e in foot:
		var w := d.get_string_size(e[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x + 40.0
		if e[2]:
			x += 48.0
		var rb := Rect2(x, 916, w, 60)
		draw_style_box(UIKit.box(UIKit.PANEL if e[2] else UIKit.DISABLED, 12, Color(1, 1, 1, 0.2)), rb)
		draw_string(d, Vector2(rb.position.x + 20, rb.position.y + 44), e[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT if e[2] else UIKit.MUTED)
		if e[2]:
			UIKit.draw_binding(self, e[1], "", Rect2(rb.position.x - 48, rb.get_center().y - 20, 40, 40))
			_foot["reroll" if e[1] == "lb" else "skip"] = rb
		x += w + 30.0

func pad_dir(dv: Vector2i) -> void:
	if shop.busy:
		return
	# Desk mode: Up reaches the top bar's Relics button, Down comes back to the relics.
	if Pad.desk() and dv.y != 0 and relics_focus != (dv.y < 0):
		relics_focus = dv.y < 0
		Sfx.play("tick")
		shop._update_legend()
		return
	if dv.x == 0 or relics_focus:
		return
	var to := clampi(sel + dv.x, 0, _options().size() - 1)
	if to != sel:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if shop.busy:
		return
	if name == "a" and relics_focus:
		name = "x"
	match name:
		"a":
			if sel < _options().size():
				Sfx.play("press")
				Pad.rumble(0.5, 0.4, 0.15)
				await _send("cursed-choose", str(_options()[sel]))
		"lb":
			if int(RouteRules.num(offer.get("rerolls_left"))) > 0:
				Sfx.play("press")
				await _send("cursed-reroll", null)
				Sfx.play("assets/sfx/reward-reel.wav", -10.0)
		"y":
			if not _picked().is_empty():
				Sfx.play("press")
				await _send("cursed-skip", null)
		"x":
			# web relic-ledger: the Run relics window offers selling here too (the backend refuses it until a shadow
			# relic is chosen, and the window shows its reason).
			Sfx.play("open")
			var ledger := RelicLedger.new(true)
			ledger.ask.connect(func(d: Modal): shop.push(d))
			ledger.sold.connect(func(text: String): shop.toast(text))
			shop.push(ledger)
		"select":
			if not DeckRules.fixed(ShopRules.run()):
				Sfx.play("open")
				shop.edit_deck.emit()

## A shadow relic command; once the offer is answered the shop takes over (ShopFlow.after_shadow: the rebuild frees
## this screen, so nothing runs here after it).
func _send(action: String, value) -> void:
	shop.busy = true
	await Game.command(action, value, true)
	if not is_instance_valid(shop) or shop.gone:
		return
	shop.busy = false
	if not Game.last_ok:
		shop.toast(ShopFlow.error_text("The shadow relic could not be chosen."))
		return
	if ShopRules.run().get("cursed_offer") is Dictionary:
		refresh()
		shop._update_legend()
		return
	shop.flow.after_shadow()

## Desk mode: the relics ("o:<i>"; a right click opens the run's relics, X) and the footer's enabled buttons.
func pointer_targets() -> Array:
	var out: Array = []
	for i in _options().size():
		out.append({"id": "o:%d" % i, "rect": _box(i), "inspect": true})
	for k in _foot:
		out.append({"id": k, "rect": _foot[k], "hot": true})
	out.append({"id": "relics", "rect": RELICS_BUTTON, "hot": true})
	return out

## The inspect key with the keyboard in use: the focused relic's card (as a right click on it).
func inspect_focused() -> bool:
	if relics_focus or sel >= _options().size():
		return false
	Sfx.play("open")
	shop.push(RelicInfoDialog.new(str(_options()[sel])))
	return true

func pointer_focus(id: Variant) -> void:
	if not str(id).begins_with("o:"):
		return
	if relics_focus:
		relics_focus = false
		shop._update_legend()
	var i := int(str(id).substr(2))
	if i != sel:
		sel = i
		Sfx.play("tick")

func pointer_click(id: Variant, button: MouseButton) -> bool:
	if button == MOUSE_BUTTON_RIGHT and str(id).begins_with("o:"):
		pointer_focus(id)
		Sfx.play("open")
		shop.push(RelicInfoDialog.new(str(_options()[sel])))
		return true
	if button == MOUSE_BUTTON_LEFT and str(id) in ["reroll", "skip", "relics"]:
		pad_button({"reroll": "lb", "skip": "y", "relics": "x"}[str(id)])
		return true
	return false
