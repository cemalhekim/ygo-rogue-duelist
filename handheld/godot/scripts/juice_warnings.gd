class_name JuiceWarnings
extends Control
## Hand & Deck Warnings (web juice.js handLimit / deckWarning; Settings › Effects › Hand & Deck Warnings).
## Hand over the limit (web handSizeLimit: 6, changed by the run's relics and curses, none on the first player's first
## turn): your hand row sways in small stepped jolts every 0.6 s, harder for 2 and for 3+ cards over, and the extra
## cards get a red rim. Reduce Motion and Performance Mode keep the row still (the rims stay), as mobile.css does.
## Deck running out: your Deck's count turns amber at 10 cards, red at 5, and from 5 a red glow pulses behind the pile
## (every 1.6 s; 0.8 s at 2 or fewer; held at .6 under Reduce Motion or Performance Mode). Drawn under the mat,
## behind the pile.

## web @keyframes fx-jitter-1/2/3 (degrees at 20 %, 45 %, 70 %, 88 %), sampled in 6 steps over 0.6 s.
const JITTER := [[0.25, -0.25, 0.18, -0.1], [0.35, -0.35, 0.25, -0.15], [0.5, -0.5, 0.35, -0.2]]
## web @keyframes fx-pile-pulse, 16 even samples.
const PULSE := [0.25, 0.27, 0.334, 0.44, 0.575, 0.71, 0.816, 0.88, 0.9, 0.88, 0.816, 0.71, 0.575, 0.44, 0.334, 0.27]

var board: DuelBoard
var hand: DuelHand
var session: DuelSession
var _t := 0.0
var _level := ""
static var _glow: GradientTexture2D

func _init(owner: DuelScreen) -> void:
	board = owner.board
	hand = owner.hand
	session = owner.session
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## web handSizeLimit(s).
func limit() -> int:
	var r: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	if r.is_empty():
		return 6
	if int(r.get("first_player", 0)) == 1 and int(session.snap.get("turn", 0)) == 1:
		return 99
	var curses: Array = r.get("curses", []) if r.get("curses") is Array else []
	var sealed := int(r.get("challenge_level", 0)) == -1 or "relic_seal" in curses
	var relics: Array = r.get("artifacts", []) if r.get("artifacts") is Array else []
	var mirror := str(r.get("mirror_copy", ""))
	var n := maxi(0, (3 if _copies(relics, mirror, sealed, "cursed_starving_library") > 0 else 6) + 3 * _copies(relics, mirror, sealed, "deep_pockets") + 2 * _copies(relics, mirror, sealed, "endless_archive") - 2 * _copies(relics, mirror, sealed, "mass_grave") - 2 * _copies(relics, mirror, sealed, "cursed_empty_hand_pact") - 4 * _copies(relics, mirror, sealed, "cursed_crowded_crypt"))
	var limiters := curses.count("hand_limiter")
	return maxi(0, n - (3 if int(r.get("challenge_level", 0)) >= 2 else 2) * limiters) if limiters > 0 else n

static func _copies(relics: Array, mirror: String, sealed: bool, key: String) -> int:
	return 0 if sealed else relics.count(key) + (1 if mirror == key else 0)

func _process(dt: float) -> void:
	_t += dt
	var on := GameSettings.effect_on("warnings")
	var cards := hand.own
	var excess := cards.size() - limit() if on and not session.snap.is_empty() else 0
	var angle := 0.0
	if excess > 0 and not GameSettings.still():
		var j: Array = JITTER[clampi(excess, 1, 3) - 1]
		var step := int(fmod(_t, 0.6) / 0.1)
		angle = deg_to_rad([0.0, j[0], j[1], j[2], j[3], 0.0][step])
	var lim := cards.size() - excess
	for i in cards.size():
		cards[i].excess = excess > 0 and i >= lim
		# The focused card holds still, so the focus frame stays on it.
		cards[i].set_sway(0.0 if i == hand.focus else angle, DuelHand.OWN_CENTER)
	var count := board.pile_count_shown(0, "deck")
	var level := "" if not on or session.snap.is_empty() else "critical" if count <= 2 else "danger" if count <= 5 else "warn" if count <= 10 else ""
	board.deck_warn = level
	var period := 0.8 if level == "critical" else 1.6
	var step := -1 if GameSettings.still() or level not in ["danger", "critical"] else int(fmod(_t, period) / period * PULSE.size())
	if level != _level or step != _step:
		_level = level
		_step = step
		queue_redraw()

var _step := -2

func _draw() -> void:
	if _level not in ["danger", "critical"]:
		return
	if _glow == null:
		_glow = JuiceFx.glow(Color(1.0, 40 / 255.0, 40 / 255.0, 0.75), Color(1.0, 40 / 255.0, 40 / 255.0, 0.3), 0.5)
	var period := 0.8 if _level == "critical" else 1.6
	# Reduce Motion and Performance Mode: no pulse, the glow holds at .6 (mobile.css).
	var a: float = 0.6 if GameSettings.still() else PULSE[int(fmod(_t, period) / period * PULSE.size()) % PULSE.size()]
	var r := DuelBoard.pile_rect(0, "deck")
	# web inset -12 %: the pile here is opaque to its edge, so the halo reaches further out (40 %) to show around it.
	draw_texture_rect(_glow, r.grow_individual(r.size.x * 0.4, r.size.y * 0.3, r.size.x * 0.4, r.size.y * 0.3), false, Color(1, 1, 1, a))
