class_name ShopFlow
extends RefCounted
## What the shop's actions do (web mobile.js action() for select-purchase, buy-selected, shop-reroll, relic-lock,
## item-info, shopkeeper-secret, and go('shop')'s windows): the victory reward slots, free packs, relic fusions and the
## choices relics ask for, in the web's order; every command is the web's.

## Fusion reveals already played (web seenFusions, keyed run:loop:round:index:relic).
static var seen_fusions := {}

var s: ShopScreen

func _init(screen: ShopScreen) -> void:
	s = screen

## The shop has left (another screen, or quitting): a step that waited stops here.
func _gone() -> bool:
	return not is_instance_valid(s) or s.gone

## The backend's refusal text, or `fallback` when it gave none.
static func error_text(fallback: String) -> String:
	return Game.last_error if Game.last_error != "" else fallback

## web go('shop'): the reward slots while a victory's rewards wait, then Absolute Random's free packs, the fusion
## reveals and the choices owed; the shopkeeper welcomes a new visit.
func enter() -> void:
	s.busy = true
	s.refresh()
	await rewards()
	if _gone():
		return
	await settle()
	if _gone():
		return
	s.busy = false
	welcome()

## web renderShop's last steps: the shopkeeper welcomes a new visit, and the tour shows by itself on this device's
## first shop without a window open (shopTourAfterRender). Not while the shadow relic choice is shown.
func welcome() -> void:
	s.refresh()
	if s.shadow:
		return
	var r := s.run()
	var visit := JSON.stringify([r.get("started_at"), r.get("loop"), r.get("round")])
	if visit != ShopScreen.visit_key:
		ShopScreen.visit_key = visit
		s.counter.say(ShopTalk.pick("empty" if ShopRules.relic_only(r) and ShopRules.level(r) == -1 else "welcome"))
	if not ShopTour.seen() and s.modals.is_empty():
		s.push(ShopTour.new(s))

## After a shadow relic was chosen (or the extra pick skipped): the shop shows, then any fusion the relic made, the
## choices owed, the welcome and the tour (web: cursed-choose → render → renderShop). Runs here, not in the shadow
## screen, which the rebuild frees.
func after_shadow() -> void:
	s.build(true)
	s.busy = true
	s._apply_focus()
	await settle()
	if _gone():
		return
	s.busy = false
	welcome()

## After the rewards, a shadow relic or a purchase: free packs, fusion reveals, then the choices (web showFreePacks,
## queueFusionReveal, offerGoldenCards).
func settle() -> void:
	await free_packs()
	if _gone():
		return
	await fusions()
	if _gone():
		return
	await choices()
	if _gone():
		return
	await notices()
	if _gone():
		return

## web showRewardSlots (Copycat accepts its card at once, outside a deck choice).
func rewards() -> void:
	var r := s.run()
	var offer = r.get("reward_slots")
	if not (offer is Dictionary and offer.get("pending", false)):
		return
	# web rewardMusic: the reward windows play the pack music, the shop's own after them.
	Music.play("packs")
	# Continue from the title (web load-slot → go('shop') → showVictoryReceipt): the receipt comes first.
	if s.resumed:
		s.resumed = false
		var receipt := VictoryReceipt.new()
		s.push(receipt)
		await receipt.closed
		if _gone():
			return
	if bool(ShopRules.character(r).get("copycat", false)) and str(offer.get("kind", "")) != "deck":
		await Game.command("reward-accept", null, true)
		if _gone():
			return
		if not Game.last_ok:
			s.toast(error_text("The reward could not be taken."))
		return
	var m := RewardSlots.new()
	m.deck_editor.connect(func(): s.edit_deck_from_rewards())
	m.relics.connect(func(): s.push(RelicLedger.new(false)))
	m.breakdown.connect(func(): s.push(CoinBreakdown.new()))
	m.inspect.connect(func(id: int): s.push(CardDialog.new(id)))
	m.view_deck.connect(func(d: Dictionary): s.push(DeckItemDialog.new(str(d.get("name", "Deck")) + (" - Tier %d" % int(d.tier) if d.get("tier") else ""), "", (d.get("main", []) as Array) + (d.get("extra", []) as Array))))
	s.push(m)
	await m.closed
	if _gone():
		return
	Music.play(Music.for_screen(s))
	s.build()

## Absolute Random's free Random Packs, opened once as soon as the shop shows (web showFreePacks).
func free_packs() -> void:
	var r := s.run()
	var packs: Array = r.get("free_packs") if r.get("free_packs") is Array else []
	if packs.is_empty() or (r.get("reward_slots") is Dictionary and r.reward_slots.get("pending", false)):
		return
	await Game.command("free-packs-seen", null, true)
	if _gone():
		return
	if not Game.last_ok:
		s.toast(error_text("The free packs could not be opened."))
		return
	await theatre(packs, null)
	if _gone():
		return

## The pack theatre over the shop (web presentPacks): a Random Pack first shows the hat while its cards are drawn.
func theatre(packs: Array, owned) -> void:
	var random := packs.any(func(p): return str(p.get("id", "")) == "RANDOM-PACK")
	if random:
		var hat := HatLoader.new()
		s.add_child(hat)
		await hat.run(1.0)
		if _gone():
			return
	var t := PackTheatre.new(packs, owned)
	Music.play("packs")
	s.theatre = t
	s._apply_focus()
	s.add_child(t)
	s.move_child(s.legend, -1)
	s.legend.visible = false
	Pad.screen = t
	Pad.lock()
	await t.done
	if _gone():
		return
	s.theatre = null
	s._apply_focus()
	# The theatre has stepped past its last pack: it must not draw or process again before it is freed.
	t.set_process(false)
	t.visible = false
	t.queue_free()
	s.legend.visible = true
	Pad.screen = s
	Pad.lock()
	Music.play(Music.for_screen(s))

## web showRelicFusions: each fusion this visit made, once.
func fusions() -> void:
	var r := s.run()
	var events: Array = r.get("fusion_events") if r.get("fusion_events") is Array else []
	for i in events.size():
		var f = events[i]
		if not f is Dictionary or not Game.content.get("artifacts", {}).has(str(f.get("relic", ""))):
			continue
		var key := ":".join([str(r.get("started_at")), str(r.get("loop")), str(r.get("round")), str(i), str(f.relic)])
		if seen_fusions.has(key):
			continue
		seen_fusions[key] = true
		var fx := RelicFusion.new(f.get("pieces", []), str(f.relic))
		s.reel = fx
		s.add_child(fx)
		s.move_child(s.legend, -1)
		s._update_legend()
		Pad.lock()
		await fx.finished
		if _gone():
			return
		s.reel = null
		s._update_legend()
		Pad.lock()
	s.refresh()

## web offerGoldenCards: DNA Rewrite's Type, the relic choices (Relic Picker, Card Picker, weighted relics, Name
## Changer), then Golden Card Sleeve's cards, one window at a time until none is owed.
func choices() -> void:
	while true:
		var r := s.run()
		if ShopRules.level(r) == -1:
			return
		var m: Modal = null
		if ShopRules.type_pending(r):
			m = ChoiceDialog.dna_rewrite()
		elif ShopRules.pending_relic_choice(r):
			var offer = r.get("relic_offer")
			if offer is Dictionary and not (offer.get("options", []) as Array).is_empty():
				m = RelicOfferDialog.new()
			elif int(RouteRules.num(r.get("card_picks"))) > 0:
				m = CardPicker.new()
			elif r.get("weight_picks") is Array and not (r.weight_picks as Array).is_empty():
				m = ChoiceDialog.weight(str(r.weight_picks[0]))
			else:
				m = NamePicker.new()
		elif ShopRules.golden_pending(r) > 0 and not GoldenSleeveDialog.candidates(r).is_empty():
			m = GoldenSleeveDialog.new()
		if m == null:
			return
		if m.has_signal("inspect"):
			m.connect("inspect", func(id: int): s.push(CardDialog.new(id)))
		s.push(m)
		await m.closed
		if _gone():
			return
		s.build()

## web notices(): "Achievement complete: <name> — <reward>" for each new achievement.
func notices() -> void:
	var list = Game.profile().get("achievement_notices")
	if not list is Array or list.is_empty():
		return
	await Game.command("notices", null, true)
	if _gone():
		return
	if not Game.last_ok:
		s.toast(error_text("The achievement notices could not be read."))
		return
	for n in list:
		s.toast_box.queue_text("Achievement complete: %s — %s" % [DisplayNames.of(str(n.get("name", ""))), str(n.get("reward", ""))])
