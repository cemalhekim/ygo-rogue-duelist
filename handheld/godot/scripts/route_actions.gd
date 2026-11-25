class_name RouteActions
extends RefCounted
## The route map's opponent actions (web reveal-opponent and peek-deck), kept apart from RouteMap's layout and input.

var m: RouteMap

func _init(map: RouteMap) -> void:
	m = map

## web reveal-opponent: "Confirm Reveal" with the price on its primary button, then the portrait flashes white, the
## opponent is revealed (command 'reveal-opponent') and the flash fades from the new portrait.
func ask_reveal(card: EncounterCard) -> void:
	if not card.can_reveal():
		Sfx.play("back")
		Pad.rumble(0.2, 0.3, 0.12)
		return
	# web: dialog('Confirm Reveal') holding only the primary "Reveal · [coin] 15" (LP icon under Blood Toll, "Free")
	# and Cancel.
	var cost := RouteRules.reveal_cost(m.run())
	var dialog := ConfirmDialog.new("Confirm Reveal", "", "Reveal · ")
	var yes := dialog.primary()
	yes.tint = EncounterCard.PRIMARY
	if int(cost.amount) == 0:
		yes.text = "Reveal · Free"
	else:
		yes.icon = Backend.texture("assets/icons/yugipedia/genres-reduce-life-points.png" if cost.unit == "LP" else "assets/ui/coins.png")
		yes.suffix = str(cost.amount)
	dialog.confirmed.connect(reveal.bind(card, dialog))
	m._push(dialog)

func reveal(card: EncounterCard, dialog: ConfirmDialog) -> void:
	dialog.close()
	m.busy = true
	var tw := m.create_tween()
	tw.tween_property(card, "flash", 1.0, 0.1)
	await tw.finished
	var opponent := card.opponent
	await Game.command("reveal-opponent", opponent, true)
	if not Game.last_ok:
		m.busy = false
		card.flash = 0.0
		m.toast(Game.last_error if Game.last_error != "" else "The opponent could not be revealed.")
		return
	m._build()
	m.busy = false
	# The focus stays on the same opponent, now on its next part.
	var ci := 0
	for k in m.cards.size():
		if m.cards[k].opponent == opponent:
			ci = k
	m.focus = {"card": ci, "key": str(m.cards[ci].items()[0].key)}
	m.cards[ci].flash = 1.0
	Sfx.play("specialsummon")
	Pad.rumble(0.4, 0.3, 0.12)
	var out := m.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	out.tween_property(m.cards[ci], "flash", 0.0, 0.3)
	m._apply_focus()

## web peek-deck (Deck Spyglass): the opponent's deck in a card grid.
func peek(card: EncounterCard) -> void:
	m.busy = true
	var ids = await Game.command("peek-deck", card.opponent, true)
	m.busy = false
	if not ids is Array:
		m.toast(Game.last_error if Game.last_error != "" else "The deck could not be shown.")
		return
	var grid := CardGridDialog.new("Opponent deck")
	var list: Array = []
	for id in ids:
		list.append({"id": int(id)})
	grid.inspect.connect(m._inspect)
	m._push(grid)
	grid.set_entries(list)
