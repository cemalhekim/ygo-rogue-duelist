class_name DuelInput
## The duel board's desk mode (keyboard and mouse plan; web mobile.js duel clicks, duel-keys.js and the hotkeys of the
## "duel" scope). DuelScreen forwards its pointer_* and hotkey calls here; DuelDrag owns the hand and attack drags.
## Targets while your prompt is on the board: every place the D-pad can focus (your hand cards, the occupied zones,
## the piles, the opponent's revealed hand cards, the rail's relics and curses; hover focuses as the D-pad would, a
## click is A: the action menu, a pile's list; a right click on a card inspects it) and the phase pills the engine
## offers now (hot: a click enters that phase; End turn opens the phase bar armed, so the turn ends only on a second
## click). The duel's result: the whole stage is one target, a click is A. While the duel runs nothing is a target.
## A right click on empty space does nothing on the board (it would open the phase bar, B's pad path).
## Keys: Space next phase, B Battle Phase, M Main Phase 2, E end turn (the web's own keys, direct as there), C chain
## mode, O Options, P Settings, X passes a response window, R held restarts the run (RunRestart); Enter is A.

static func targets(s: DuelScreen) -> Array:
	if s.commands.saving:
		return []
	if s.ending.active():
		return [{"id": "end", "rect": Rect2(0, 0, 1920, 1080)}] if s.ending.stage in ["failed", "result"] else []
	if not s._live() or s.drag.active:
		return []
	var out: Array = []
	if s.actions.command_prompt():
		for i in DuelBoard.PHASES.size():
			if s.actions.phase_action(int(DuelBoard.PHASES[i][0])) != null:
				out.append({"id": "ph:%d" % i, "rect": DuelBoard.phase_rect(i), "hot": true})
	var hand: Array = []
	for it in s.focus.items():
		var t := {"id": str(it.key), "rect": it.rect, "inspect": s.places.inspectable(it) > 0}
		if str(it.key).begins_with("h:"):
			hand.append(t)
		else:
			out.append(t)
	# The hand as drawn: left to right as shown (a card overlaps its left neighbour), the lifted card in front.
	var shown := s.hand.display()
	hand.sort_custom(func(a, b): return shown.find(int(str(a.id).substr(2))) < shown.find(int(str(b.id).substr(2))))
	for t in hand:
		if str(t.id) != s.focus.key:
			out.append(t)
	for t in hand:
		if str(t.id) == s.focus.key:
			out.append(t)
	return out

static func focus(s: DuelScreen, id: Variant) -> void:
	var key := str(id)
	if key in ["end"] or key.begins_with("ph:") or key == s.focus.key or not s._live():
		return
	s._move_focus(key)

static func click(s: DuelScreen, id: Variant, button: MouseButton) -> bool:
	var key := str(id)
	if key == "end":
		if button == MOUSE_BUTTON_LEFT:
			s.pad_button("a")
		return true
	if key.begins_with("ph:"):
		if button == MOUSE_BUTTON_LEFT:
			phase_click(s, int(key.substr(3)))
		return true
	return false

static func pages(s: DuelScreen) -> bool:
	return s.ending.active() and s.ending.result != null and s.ending.result.pages() > 1

## A click on a phase pill: that phase at once (web .phases button), End turn through the phase bar, armed: the turn
## ends on the second click (or Enter), as the pad's End turn takes its second A.
static func phase_click(s: DuelScreen, i: int) -> void:
	var r = s.actions.phase_action(int(DuelBoard.PHASES[i][0]))
	if r == null or not s._live():
		return
	if int(DuelBoard.PHASES[i][0]) == 512:
		open_bar(s, i, true)
		return
	Sfx.play("press")
	s.flow.answer(r)

static func open_bar(s: DuelScreen, sel: int, armed: bool) -> void:
	var bar := s.commands.phase_bar()
	if bar == null:
		return
	bar.sel = sel
	bar.armed = armed
	bar._update_legend()
	if armed:
		Sfx.play("open")
	bar.chosen.connect(func(r): s.flow.answer(r))
	s.push(bar)

## The next phase the engine offers after the current one (web nextPhaseButton), null when none.
static func next_phase(s: DuelScreen) -> Variant:
	var here := DuelBoard.phase_index(int(s.session.snap.get("phase", 0)))
	for i in range(here + 1, DuelBoard.PHASES.size()):
		var r = s.actions.phase_action(int(DuelBoard.PHASES[i][0]))
		if r != null:
			return r
	return null

static func hotkey(s: DuelScreen, action: String) -> bool:
	if s.commands.saving or s.ending.active():
		return false
	# web choiceButtons in a response window: the n-th card that can respond. It responds (A's path) and the chain
	# window that follows starts on that card's choice.
	if action.begins_with("choice-") and s.chain.window:
		var cards := reacting(s)
		var n := int(action.substr(7))
		if n < 1 or n > cards.size():
			return false
		s.chain.pick = {"index": cards[n - 1], "serial": s.session.serial}
		s.pad_button("a")
		return true
	match action:
		"duel.options":
			if not s.commands.options_ok():
				return false
			s.commands.options()
			return true
		"settings":
			if not s._live():
				return false
			s.push(SettingsWindow.new())
			return true
		"duel.chain":
			return s.chain.pad_button("select")
		"duel.cancel":
			# A response window while the duel runs: pass (B's path).
			if not s.chain.window:
				return false
			s.pad_button("b")
			return true
		"run.restart":
			if not s._live() or not RunRestart.allowed():
				return false
			s.restart.press()
			return true
	if not s._live() or not s.actions.command_prompt():
		return false
	var r = null
	match action:
		"duel.next-phase":
			r = next_phase(s)
		"duel.battle":
			r = s.actions.phase_action(8)
		"duel.main2":
			r = s.actions.phase_action(256)
		"duel.end-turn":
			r = s.actions.phase_action(512)
		_:
			return false
	if r == null:
		return false
	Sfx.play("press")
	s.flow.answer(r)
	return true

static func hotkey_release(s: DuelScreen, action: String) -> void:
	if action == "run.restart":
		s.restart.release()

## The cards that can respond in the open response window, as the web numbers them (duel-keys.js choiceButtons: its
## .reaction-available anchors in document order: the mat row by row, left to right, then your hand left to right; one
## per card even when it offers several effects). Each is the select index of its first effect.
static func reacting(s: DuelScreen) -> Array:
	var seen := {}
	var list: Array = []
	var selects: Array = s.chain.window_prompt.get("selects", [])
	for i in selects.size():
		var c: Dictionary = selects[i]
		var p := int(c.get("controller", 0))
		var loc := int(c.get("location", 0))
		var seq := int(c.get("sequence", -1))
		var r := Rect2()
		var order := 0.0
		if loc == DuelSession.HAND:
			if p != 0:
				continue
			r = s.hand.own_rect(seq)
			order = 1e7 + s.hand.display().find(seq)
		elif loc in [DuelSession.MZONE, DuelSession.SZONE]:
			r = DuelBoard.zone_rect(p, loc, seq)
		else:
			var pile: String = {DuelSession.GRAVE: "grave", DuelSession.REMOVED: "banished", DuelSession.DECK: "deck", DuelSession.EXTRA: "extra"}.get(loc, "")
			r = DuelBoard.pile_rect(p, pile) if pile != "" else Rect2()
		if r.size == Vector2.ZERO:
			continue
		if loc != DuelSession.HAND:
			order = r.position.y * 10000.0 + r.position.x
		var key := "%d:%d:%d" % [p, loc, seq if loc in [DuelSession.HAND, DuelSession.MZONE, DuelSession.SZONE] else -1]
		if seen.has(key):
			continue
		seen[key] = true
		list.append([order, i])
	list.sort_custom(func(a, b): return a[0] < b[0])
	return list.map(func(e): return e[1])
