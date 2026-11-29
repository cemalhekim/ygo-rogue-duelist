class_name DuelChain
extends Control
## Chain control (web mobile.js chain toggle, chainStep, heldAlwaysChain / rightClickNoChain, the manual response
## window of scheduleAI; controls doc §2 "Chain windows"). Select cycles the web's chain mode Auto → Off → On
## ("Chain sometimes" → "No chain" → "Chain", web chainStep backwards); the indicator in the mat's free cell beside your
## Deck (the web's chain-toggle at grid column 9, row 5) always shows it. Holding A while the opponent acts (300 ms,
## the web's hold) forces a response window ("Always chain (held)"), and the prompt it was held on stays offered after
## the release (web heldChainPrompt); holding B skips one ("No chain" while held). When the mode would pass a window
## in the opponent's turn while you hold a card that could answer, the web waits its manual response window
## (setting manualResponseWindow; on the pad at least 1 s, controller ruling): your cards that can respond glow for the
## whole window, A opens the response window with them, B passes at once. An A pressed while the cues leading into
## that window played counts as asking to respond. Holds and those presses are only armed while the duel runs
## without you (the opponent acts, your answer resolves); on your own prompt A and B do their normal jobs only.
## The web keeps the mode in memory for the session (it is not part of the saved settings), so does this.

const MODES := ["sometimes", "never", "always"]
const WORDS := {"sometimes": "Auto", "never": "Off", "always": "On"}
const TITLES := {"sometimes": "Chain sometimes", "never": "No chain", "always": "Chain"}
const HOLD_MS := 300
static var BOX := DuelBoard.cell(9, 5)

## web chainMode: Auto by default (controls §2), kept while the game runs.
static var mode := "sometimes"

var screen: DuelScreen
## Engine prompt serial (DuelSession.serial) a release of A left offered (web heldChainPrompt), -1 for none.
var held_prompt := -1
## The manual response window is open (your responders glow; A answers, B passes).
var window := false
var _pressed := {"a": -1, "b": -1}
var _window_choice := ""
## When the cues of the duel loop's current step began (DuelFlow), and when A was last pressed while the duel ran.
var lead_from := 0
var _lead_a := -1
## The pad's floor for the manual response window (controller ruling), in seconds.
const WINDOW_FLOOR := 1.0
var _t := 0.0

## Desk mode: a number key pressed in a response window (choice-n) names a card: {index: the select index of the chain
## prompt, serial: that prompt}; the chain window that follows for the same prompt starts on its choice (DuelQuestion).
## Cleared when a window opens, and when it closes other than by "respond".
var pick := {}
## The chain prompt of the response window that is open ({} when none).
var window_prompt := {}

func _init(owner: DuelScreen) -> void:
	screen = owner
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Select: the next mode (web chainStep; a held prompt is forgotten).
func cycle() -> void:
	held_prompt = -1
	mode = MODES[(MODES.find(mode) + 1) % MODES.size()]
	Sfx.play("press")
	Pad.rumble(0.3, 0.2, 0.08)
	print("duel: chain mode ", mode)
	screen._update_legend()

func held(name: String) -> bool:
	return Pad.held(name) and int(_pressed[name]) >= 0 and Time.get_ticks_msec() - int(_pressed[name]) >= HOLD_MS

## The mode the duel loop asks playerPlan with for the prompt `serial`: "always" while A is held (or for the prompt it
## was released on), "off" while B is held (only a forced window shows), else the chosen mode.
## The chain window for prompt `serial` opens because you asked to respond (A held, or pressed into the window):
## it then starts on the first card to activate rather than on the decline.
func asked(serial: int) -> bool:
	return held("a") or held_prompt == serial

func plan_mode(serial: int) -> String:
	if held("a") or held_prompt == serial:
		return "always"
	if held("b"):
		return "off"
	return mode

## Every A / B press is timed (a hold is a press kept 300 ms); Select cycles the mode while nothing is open over the
## duel. True when the press was Select's.
func pad_button(name: String) -> bool:
	if name in ["a", "b"]:
		var running := screen.busy and screen.modals.is_empty() and screen.flow.started and not screen.ending.active()
		_pressed[name] = Time.get_ticks_msec() if running else -1
		if running and name == "a":
			_lead_a = Time.get_ticks_msec()
		if window:
			_window_choice = "respond" if name == "a" else "pass"
	if name == "select" and screen.modals.is_empty() and not screen.ending.active() and not screen.peek.open and screen.flow.started:
		cycle()
		return true
	return false

## A release ends a hold; A released after a hold keeps your current chain prompt offered (web releaseHeldAlwaysChain).
func pad_release(name: String) -> void:
	if not name in ["a", "b"]:
		return
	if name == "a" and int(_pressed.a) >= 0 and Time.get_ticks_msec() - int(_pressed.a) >= HOLD_MS:
		var m := screen.session.pending()
		if int(m.get("player", -1)) == 0 and int(m.get("type", 0)) == DuelActions.M_CHAIN:
			held_prompt = screen.session.serial
	_pressed[name] = -1

## web manual response window: for `seconds` your cards that can answer `m` glow. "respond" (A pressed or held, the
## prompt then stays offered), "pass" (B) or "timeout".
func response_window(seconds: float, m: Dictionary) -> String:
	if _lead_a >= lead_from and lead_from > 0:
		print("duel: response window respond (A pressed during the cues before it)")
		return "respond"
	window = true
	window_prompt = m
	pick = {}
	_window_choice = ""
	_glow(m, true)
	screen._update_legend()
	var until := Time.get_ticks_msec() + int(maxf(seconds, WINDOW_FLOOR) * 1000.0)
	while Time.get_ticks_msec() < until and _window_choice == "" and not held("a") and not screen.closing:
		await screen.wait(0.02)
		# Nothing else may take the glow away while the window is open.
		_glow(m, true)
	var out := _window_choice if _window_choice != "" else ("respond" if held("a") else "timeout")
	window = false
	window_prompt = {}
	if out != "respond":
		pick = {}
	_glow(m, false)
	screen._update_legend()
	print("duel: response window ", out)
	return out

## Your hand and field cards listed in a chain prompt carry the "can act" glow while the window is open.
func _glow(m: Dictionary, on: bool) -> void:
	if not on:
		screen.commands.glow()
		return
	for c in m.get("selects", []):
		if not c is Dictionary or int(c.get("controller", c.get("player", 0))) != 0:
			continue
		var loc := int(c.get("location", 0))
		var seq := int(c.get("sequence", -1))
		if loc == DuelSession.HAND and seq >= 0 and seq < screen.hand.own.size():
			screen.hand.own[seq].glow = true
		var key := "0:%d:%d" % [loc, seq]
		if screen.board.cards.has(key):
			screen.board.cards[key].glow = true
	screen.board.queue_redraw()

## The legend while the duel runs (the opponent acts, your answer resolves): what A / Select / B do then.
func legend() -> Array:
	if not screen.flow.started or screen.flow.ended or screen.ending.active():
		return []
	if window:
		return [["a", "Respond", "key:Enter"], ["select", "Chain", "hk:duel.chain"], ["b", "Pass", "hk:duel.cancel"]]
	return [["a", "Force response", "key:Enter"], ["select", "Chain", "hk:duel.chain"], ["b", "Skip response", "hk:back"]]

func _process(dt: float) -> void:
	_t += dt
	queue_redraw()

## The indicator: chain icon, "CHAIN" and the mode word (Auto / Off / On, or the hold that overrides it), the Select
## glyph that changes it; Off is dimmed, On lit (the web's chain-disabled / chain-sometimes / pressed states).
func _draw() -> void:
	if not screen.flow.started:
		return
	var word: String = WORDS[mode]
	var lit := mode == "always"
	var dim := mode == "never"
	if held("a"):
		word = "On (held)"
		lit = true
		dim = false
	elif held("b"):
		word = "Off (held)"
		lit = false
		dim = true
	var edge := UIKit.LIT if lit else Color(1, 1, 1, 0.22)
	draw_style_box(UIKit.box(Color(0.03, 0.09, 0.13, 0.92) if not lit else Color("0f3a48"), 10, edge), BOX)
	var a := 0.45 if dim else 1.0
	# Two chain links as stepped pixel rings (the old chain texture read as a smooth anti-aliased circle).
	var mid := Vector2(BOX.position.x + 64, BOX.position.y + 33)
	PixelDraw.circle_ring(self, mid - Vector2(10, 0), 14, 2, Color(UIKit.MUTED.lightened(0.3), a))
	PixelDraw.circle_ring(self, mid + Vector2(10, 0), 14, 2, Color(UIKit.TEXT, a))
	var f := UIKit.font("display")
	UIKit.draw_block(self, f, Rect2(BOX.position.x + 4, BOX.position.y + 58, BOX.size.x - 8, 24), "CHAIN", 22, Color(UIKit.MUTED, a), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	UIKit.draw_block(self, f, Rect2(BOX.position.x + 4, BOX.position.y + 80, BOX.size.x - 8, 34), word.to_upper(), 32, UIKit.LIT if lit else Color(UIKit.TEXT, 0.55 if dim else 1.0), HORIZONTAL_ALIGNMENT_CENTER, false, 18)
	if dim:
		PixelDraw.line(self, Vector2(BOX.position.x + 30, BOX.position.y + 52), Vector2(BOX.end.x - 30, BOX.position.y + 14), Color(1.0, 0.45, 0.45, 0.9), 1)
	UIKit.draw_binding(self, "select", "hk:duel.chain", Rect2(BOX.get_center().x - 21, BOX.end.y - 31, 42, 30))
