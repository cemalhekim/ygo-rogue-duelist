class_name DuelPrompts
## The one place that decides which window answers an engine prompt you hold that is not your Main or Battle Phase
## command (those are answered on the board: the action menu and the phase bar). Every prompt type has its own
## controller window (all DuelPromptUI, all answering through `answer(response)` → DuelFlow.answer):
##   card picks (cards, tributes, sum and select/unselect materials) on the board, or in a candidate grid when some
##   candidates are off the board; zone picks on the board; positions; chain windows, effect and yes/no questions,
##   option lists and rock-paper-scissors beside the card concerned; card order; counters; Type / Attribute / number
##   declarations; card-name declaration with the controller keyboard.
## Battle: the attack target pick and "Attack directly?" are aimed with the arrow (DuelAim).
## The generic DuelPromptDialog stays as the fallback: for a prompt type this seam does not know, for zones the mat does not show, and once the engine refused two answers
## in a row, where it offers "Use the engine's choice" so no prompt can dead-end.

## `refused`: answers the engine refused for this prompt in a row.
static func ui_for(screen: DuelScreen, m: Dictionary, info: Dictionary, refused: int = 0) -> DuelPromptUI:
	var kind := int(m.get("type", 0))
	if refused >= 2:
		return DuelPromptDialog.new(screen, m, info, refused)
	if info.get("direct", false):
		return DuelAim.new(screen, m, info, "direct")
	if info.get("attackTarget", false) and (m.get("selects", []) as Array).all(func(c): return int(c.get("location", 0)) == DuelSession.MZONE and int(c.get("controller", 0)) != 0):
		return DuelAim.new(screen, m, info, "target")
	match kind:
		DuelActions.M_CARD, DuelActions.M_TRIBUTE, DuelActions.M_SUM, DuelActions.M_UNSELECT:
			if DuelPick.new(m, info).all_on_board():
				return DuelPickInPlace.new(screen, m, info)
			return DuelPickGrid.new(screen, m, info)
		DuelActions.M_PLACE, DuelActions.M_DISFIELD:
			if DuelZonePick.drawable(info):
				return DuelZonePick.new(screen, m, info)
		DuelActions.M_POSITION:
			return DuelPositionPick.new(screen, m, info)
		DuelActions.M_CHAIN, DuelActions.M_EFFECTYN, DuelActions.M_YESNO, DuelActions.M_OPTION, DuelActions.M_RPS:
			return DuelQuestion.new(screen, m, info)
		DuelActions.M_SORT_CARD, DuelActions.M_SORT_CHAIN:
			return DuelSort.new(screen, m, info)
		DuelActions.M_COUNTER:
			return DuelCounters.new(screen, m, info)
		DuelActions.M_RACE, DuelActions.M_ATTRIB, DuelActions.M_ANN_NUMBER:
			if not (info.get("icons" if kind != DuelActions.M_ANN_NUMBER else "choices", []) as Array).is_empty():
				return DuelAnnounce.new(screen, m, info)
		DuelActions.M_ANN_CARD:
			return DuelAnnounceCard.new(screen, m, info)
	return DuelPromptDialog.new(screen, m, info, refused)
