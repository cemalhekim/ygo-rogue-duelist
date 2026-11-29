class_name DuelCommands
extends RefCounted
## Your side of the duel screen's controls (split from DuelScreen): the prompt you hold handed to the board (your Main
## or Battle Phase command: action menu, phase bar, the "can act" highlight) or to its answer window (DuelPrompts),
## the action menu beside a card, the Options window on Start and the reveal window of a reveal cue.

var s: DuelScreen

func _init(owner: DuelScreen) -> void:
	s = owner

## The engine waits for you: your Main / Battle Phase prompt is played on the board, every other one in its window.
func your_prompt() -> void:
	# web: a decision for you puts the chain panel away, so it never covers the prompt.
	s.fx.retire_chain()
	await s.actions.load()
	if s.actions.command_prompt():
		s.busy = false
		s.focus.settle()
		glow()
		s._apply_focus()
		# Desk mode: a resting pointer focuses what lies under it now that the board takes input again.
		Pointer.request_hover()
		return
	# The chain panel is gone before an answer window opens, so their texts never overlap mid-animation.
	for i in 20:
		if s.fx.chain.is_empty() or s.closing:
			break
		await s.wait(0.03)
	var info = await Backend.duel("promptInfo")
	var ui := DuelPrompts.ui_for(s, s.session.pending(), info if info is Dictionary else {}, s.flow.refusals)
	ui.answer.connect(_prompt_answer.bind(ui))
	if not ui.dim:
		s.fx.clear_banner()
	s.busy = false
	s.push(ui)

func _prompt_answer(response: Dictionary, ui: DuelPromptUI) -> void:
	if response.get("auto", false):
		var r = await Backend.duel("auto")
		response = r if r is Dictionary else {}
	if ui.cancelled:
		s.actions.guard_battle()
		s.after(0.51, s._update_legend)
	if response.is_empty():
		s.toast("Selection could not resolve: " + Backend.last_error)
		ui.busy = false
		return
	if not await s.flow.answer(response):
		ui.busy = false

## web reveal cue: the shown cards in a window, the duel waits until you close it.
func reveal(text: String, cards: Array) -> void:
	var grid := CardGridDialog.new(text)
	var list: Array = []
	for c in cards:
		if c is Dictionary:
			list.append({"id": int(c.get("code", 0))})
	grid.inspect.connect(func(id): s.push(CardDialog.new(id)))
	s.push(grid)
	grid.set_entries(list)
	await grid.closed

## Cards you can act with carry the web's highlight (your hand and field, while your command prompt waits).
func glow() -> void:
	var on := not s.busy and s.actions.command_prompt()
	var own := s.session.hand(0)
	for i in s.hand.own.size():
		s.hand.own[i].glow = on and i < own.size() and not s.actions.for_card(0, DuelSession.HAND, i, int(own[i].get("code", 0))).is_empty()
	for key in s.board.cards:
		var parts: PackedStringArray = str(key).split(":")
		var c := s.session.at(int(parts[0]), int(parts[1]), int(parts[2]))
		s.board.cards[key].glow = on and int(parts[0]) == 0 and not s.actions.for_card(0, int(parts[1]), int(parts[2]), int(c.get("code", 0))).is_empty()
	for kind in DuelActions.PILE_LOC:
		s.board.pile_glow["0" + kind] = on and not s.actions.pile_cards(kind).is_empty()
	s.board.queue_redraw()

## The focused card's action menu entries: the engine's legal actions for it, then Inspect when it shows a card.
func entries(it: Dictionary) -> Array:
	if it.is_empty() or str(it.pile) != "" or str(it.key).begins_with("r:"):
		return []
	var code := s.places.inspectable(it)
	var list: Array = []
	if int(it.p) == 0 and (str(it.key).begins_with("h:") or str(it.key).begins_with("z:")):
		var c: Dictionary = s.session.hand(0)[it.seq] if str(it.key).begins_with("h:") and int(it.seq) < s.session.hand(0).size() else s.session.at(0, int(it.loc), int(it.seq))
		list = s.actions.for_card(0, int(it.loc), int(it.seq), int(c.get("code", 0)))
	if code > 0:
		list.append({"label": "Inspect", "inspect": code})
	return list

func phase_bar() -> DuelPhaseBar:
	var bar := DuelPhaseBar.new(s.actions, int(s.session.snap.get("phase", 0)))
	if bar.any():
		return bar
	bar.free()
	return null

## A: the card's menu beside it (web showCardActions); an action goes to the engine, Inspect opens the card view.
func open_menu(it: Dictionary) -> DuelActionMenu:
	var list := entries(it)
	if list.is_empty():
		return null
	var reason := await activation_reason(it, list)
	if reason != "":
		list.push_front({"label": "Activate", "reason": reason})
	# The focus moved on while the reason was asked: no menu for the card left behind.
	if not s.modals.is_empty() or s.busy or s.focus.key != str(it.get("key", "")):
		return null
	Pad.rumble(0.3, 0.2, 0.08)
	var menu := DuelActionMenu.new(list, it.rect)
	menu.chosen.connect(func(i: int):
		var e: Dictionary = list[i]
		if e.has("inspect"):
			menu.close()
			s.push(CardDialog.new(int(e.inspect)))
		elif _direct_only(e.response):
			menu.close()
			_aim_direct(e.response, int(it.seq))
		else:
			s.flow.answer(e.response))
	s.push(menu)
	return menu

## An attack whose only option is a direct one (web attack entry can_direct, the opponent has no monster): the engine
## would declare it without asking, so the aim asks for the one confirm first.
func _direct_only(r: Dictionary) -> bool:
	if int(r.get("type", -1)) != DuelActions.R_BATTLECMD or int(r.get("action", -1)) != DuelActions.BATTLE_ATTACK:
		return false
	var attacks: Array = s.session.pending().get("attacks", [])
	var i := int(r.get("index", -1))
	if i < 0 or i >= attacks.size() or not attacks[i] is Dictionary or not attacks[i].get("can_direct", false):
		return false
	return not (s.session.side(1).get("monsters", []) as Array).any(func(c): return c is Dictionary)

func _aim_direct(r: Dictionary, seq: int) -> void:
	var aim := DuelAim.new(s, s.session.pending(), {}, "declare", r, seq)
	aim.answer.connect(_prompt_answer.bind(aim))
	s.push(aim)

## web activationReason ("Why can't I?", setting Explain Actions on by default): for your Spell or Trap in hand or Set
## whose actions hold no Activate, the reason the host reads (activation-reasons.js); "" when none applies.
func activation_reason(it: Dictionary, list: Array) -> String:
	var loc := int(it.get("loc", 0))
	if int(it.get("p", 1)) != 0 or not loc in [DuelSession.HAND, DuelSession.SZONE] or s.flow._setting("explainActions", true) == false:
		return ""
	if list.any(func(e): return str(e.label) == "Activate"):
		return ""
	var code := s.places.inspectable(it)
	if code > 0 and CardFacts.is_monster(Game.card(code)):
		return ""
	var r = await Backend.duel("activationReason", [loc, int(it.seq)])
	return str(r) if r is String else ""

## A on a pile card that has actions: the same action menu (its actions, then Inspect) beside the tile.
func open_pile_menu(entry: Dictionary, rect: Rect2) -> void:
	var list: Array = (entry.get("actions", []) as Array).duplicate()
	list.append({"label": "Inspect", "inspect": int(entry.id)})
	var menu := DuelActionMenu.new(list, rect)
	menu.chosen.connect(func(i: int):
		var e: Dictionary = list[i]
		if e.has("inspect"):
			menu.close()
			s.push(CardDialog.new(int(e.inspect)))
		else:
			s.flow.answer(e.response))
	s.push(menu)

## Start: web Options (Settings: the Settings window over the duel; Save / Menu: the duel is saved, then "Duel saved"
## offers the title; Surrender ends the run).
func options() -> void:
	var dialog := DuelOptionsDialog.new()
	dialog.chosen.connect(func(label: String):
		if label == "Settings":
			s.push(SettingsWindow.new())
		elif label == "Save / Menu":
			dialog.busy = true
			dialog.status = "Saving the duel…"
			await s.session.checkpoint()
			dialog.busy = false
			if not Game.last_ok:
				dialog.status = "The duel could not be saved."
				return
			var saved := ConfirmDialog.new("Duel saved", "Your complete duel is saved and can be resumed from Continue.", "Main menu", "Return to duel")
			saved.confirmed.connect(func(): s.left.emit())
			s.push(saved)
		else:
			var sure := ConfirmDialog.new("Surrender this run?", "This ends the current run.", "Confirm surrender", "Keep dueling")
			sure.cancel_first()
			sure.confirmed.connect(func(): s.finish(1))
			s.push(sure))
	s.push(dialog)

## Start opens Options whenever the loop is not running and the duel is not ending (the web's menu always is): over the
## board, a stalled board, or an answer window that does not use Start itself. Not in the moment the prompt is being
## handed to you (the board is still busy, the answer window not open yet), nor while "Save and menu" saves.
func options_ok() -> bool:
	if not s.flow.started or s.flow.running or s.flow.ended or s.ending.active() or s.peek.open or saving:
		return false
	if s.modals.is_empty():
		return not s.busy or s.flow.stalled
	var top: Modal = s.modals[-1]
	return top is DuelPromptUI and not top.busy and not _uses_start(top.legend_entries)

## An answer window's legend with Options added (Start sits before Select and B in the fixed order).
func with_options(list: Array) -> Array:
	if not options_ok() or _uses_start(list):
		return list
	var out := list.duplicate()
	var at := out.size()
	for i in out.size():
		if str(out[i][0]) in ["select", "b"]:
			at = i
			break
	out.insert(at, ["start", "Options", "hk:duel.options"])
	return out

## The legend for the screen's state (fixed order a, x, y, lb, rb, lt, rt, start, select, b): the result, the top
## dialog (an answer window with Options added), the peek, the idle board, a stalled board, or the chain controls.
func legend() -> Array:
	var list: Array = []
	if s.ending.active():
		list = s.ending.legend()
	elif not s.modals.is_empty():
		list = with_options(s.modals[-1].legend_entries) if s.modals[-1] is DuelPromptUI else s.modals[-1].legend_entries
	elif s.peek.open:
		# Desk mode: the peek is a held Page Up; Page Down (RT) turns its pages.
		list = [["lt", "Release to close", "key:PageUp"]]
		if s.peek.pages() > 1:
			list.append(["rt", "Page", "key:PageDown"])
	elif not s.busy:
		var it := s.focus.current()
		if s.places.listable(it):
			list.append(["a", "Open"])
		elif not entries(it).is_empty():
			list.append(["a", "Actions"])
		if s.places.inspectable(it) > 0:
			list.append(["x", "Inspect", "mouse:right"])
		var phases := s.actions.command_prompt() and (s.actions.phase_action(8) != null or s.actions.phase_action(256) != null or s.actions.phase_action(512) != null)
		# Desk mode: the phases by key (Space: the next one) or a click on the phase bar; no hand / field jump, no peek
		# (the piles open on a click).
		if phases:
			list.append(["y", "Phases", "hk:pad.y"])
			list.append(["", "Next phase", "hk:duel.next-phase"])
		if s.focus.jump() != "":
			list.append(["rb", "Field" if s.focus.in_hand() else "Hand", ""])
		list.append(["lt", "Peek", "key:PageUp"])
		list.append(["start", "Options", "hk:duel.options"])
		list.append(["select", "Chain", "hk:duel.chain"])
		list += RunRestart.legend_entry(s._live())
	elif saving:
		list = []
	elif s.flow.stalled:
		list = [["a", "Retry", "key:Enter"], ["start", "Options", "hk:duel.options"]]
	else:
		list = s.chain.legend()
	return list

static func _uses_start(list: Array) -> bool:
	for e in list:
		if e[0] is Array and "start" in e[0] or str(e[0]) == "start":
			return true
	return false

## The loop stopped without handing you a prompt: Retry runs it again, Save and menu saves the duel and leaves (B closes
## the window; A on the board retries, Start opens Options).
func stalled() -> void:
	var d := ConfirmDialog.new("The duel stopped", "The duel is not moving on. Retry, or save it and resume it later from Continue.", "Retry", "Save and menu")
	d.confirmed.connect(func():
		d.close()
		s.flow.retry())
	d.declined.connect(save_and_leave)
	s.push(d)

## True from "Save and menu" until the screen leaves or the save fails: the pad does nothing meanwhile (A would retry the
## loop and the screen would leave with it running).
var saving := false

func save_and_leave() -> void:
	saving = true
	s._update_legend()
	s.toast("Saving the duel…")
	await s.session.checkpoint()
	if Game.last_ok:
		s.left.emit()
		return
	saving = false
	s._update_legend()
	s.toast("The duel could not be saved.")
