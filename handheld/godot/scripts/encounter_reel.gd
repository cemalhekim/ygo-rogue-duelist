class_name EncounterReel
extends Control
## The route map's cut-ins (web encounter-reveal.js playEncounterReveal):
##  "slot"    a boss round opens with FATE IS TURNING: one window per boss spinning through random duelists (never the
##            one it lands on), landing after 1.45 s (2.3 s in all);
##  "final"   Duel 9's single boss comes out of the dark instead: ONE LAST DUELIST, the figure settling, then lit and
##            named (4 s);
##  "versus"  starting a duel: IT'S TIME TO DUEL, the player's duelist and LP, VS, then the opponent sliding in (2.8 s).
## The whole overlay fades in and out. A skips it (handheld design §1.6: cut-ins can be skipped).

signal finished

var mode := "slot"
var opponents: Array = []
var players: Array = []
var lp := [8000, 8000]
var collectors := {}
var _t := 0.0
var _duration := 2.3
var _landed := false
var _faces: Array = []
var _spin := 0.0
var _pool: Array = []
var _done := false
var _ticks := 0
## The boss's name line (RouteRules.boss_voice), played as the reel lands.
var voice := ""

## Opponents shown under another face and name (the shop secret's Angry Grandpa: Solomon Muto's art), by index;
## only the opponent's side uses it (the player may be the same duelist).
var overrides := {}

func setup(kind: String, opp: Array, who: Array = [], life: Array = [8000, 8000], uc: Dictionary = {}) -> EncounterReel:
	mode = kind
	opponents = opp
	players = who
	lp = life
	collectors = uc
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 70
	_duration = {"slot": 2.3, "final": 4.0, "versus": 2.8}[mode]
	for i in Game.content.get("playable", []):
		if not int(i) in opponents:
			_pool.append(int(i))
	_faces = opponents.duplicate()
	if mode == "slot":
		for n in opponents.size():
			_faces[n] = _pool[n % _pool.size()] if not _pool.is_empty() else opponents[n]
		Sfx.play("diceroll")
	else:
		Sfx.play("nextturn")
	return self

func skip() -> void:
	if not _done:
		_t = maxf(_t, _duration - 0.25)

func _process(dt: float) -> void:
	_t += dt
	if mode == "slot" and not _landed:
		_spin += dt
		if _spin >= 0.09:
			_spin = 0.0
			# web slotTickSound: draw.wav on every third spin.
			_ticks += 1
			if _ticks % 3 == 0:
				Sfx.play("slot-tick")
			for n in _faces.size():
				if not _pool.is_empty():
					var pick: int = _pool[randi() % _pool.size()]
					if pick == _faces[n] and _pool.size() > 1:
						pick = _pool[(_pool.find(pick) + 1) % _pool.size()]
					_faces[n] = pick
		# Spin/Slots Effects off (or Reduce Motion): the reel stops on the bosses at once (web playEncounterReveal reduced).
		if _t >= 1.45 or GameSettings.spin_off():
			_land()
	elif mode == "final" and not _landed and _t >= 2.1:
		_land()
	elif mode == "versus" and not _landed and _t >= 0.85:
		_land()
	if _t >= _duration and not _done:
		_done = true
		finished.emit()
		queue_free()
	queue_redraw()

func _land() -> void:
	_landed = true
	_faces = opponents.duplicate()
	# web: the dice roll sound is cut at 1.45 s and the tick stopped; the summon sound and the boss's name follow.
	Sfx.stop(["slot-tick", "diceroll"])
	Sfx.play("specialsummon")
	if voice != "" and mode != "versus":
		Sfx.play_asset(voice)
	Pad.rumble(0.5, 0.4, 0.2)

## Overall fade: in over the first 15 %, out over the last 17 % (web overlay keyframes).
func _alpha() -> float:
	var p := _t / _duration
	if p < 0.15:
		return p / 0.15
	if p > 0.83:
		return maxf(0.0, (1.0 - p) / 0.17)
	return 1.0

func _draw() -> void:
	var a := _alpha()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.04, 0.9 * a))
	var glow := Color(0.55, 0.2, 0.7, 0.22 * a) if mode != "versus" else Color(0.2, 0.45, 0.7, 0.22 * a)
	for k in 5:
		PixelDraw.disc(self, Vector2(960, 560), 620.0 - k * 110.0, Color(glow, glow.a * (0.4 + k * 0.15)))
	var d := UIKit.font("display")
	match mode:
		"slot":
			_title("FATE IS TURNING", 220, a)
			_draw_windows(a)
		"final":
			_draw_final(a)
		"versus":
			_title("IT’S TIME TO DUEL", 200, a)
			_draw_versus(a, d)

func _title(text: String, y: float, a: float) -> void:
	UIKit.draw_outlined(self, UIKit.font("display"), text, 960, y, 1600, 120, Color(UIKit.NAME, a), 40)

func _draw_windows(a: float) -> void:
	var n := _faces.size()
	var w := 360.0
	var gap := 40.0
	var x := 960.0 - (n * w + (n - 1) * gap) / 2.0
	for i in n:
		var r := Rect2(x + i * (w + gap), 320, w, 460)
		draw_style_box(UIKit.panel(Color(Color("0d1a24"), a), 18, Color(UIKit.NAME if _landed else Color("6d719a"), a)), r)
		var c := Game.character(int(_faces[i]))
		var sprite := Backend.texture("assets/" + str(c.get("sprite", "")))
		var shake := 0.0 if _landed or GameSettings.reduced_motion() else sin(_t * 70.0) * 40.0
		var fig_box := Rect2(r.position + Vector2(20, 20 + shake), r.size - Vector2(40, 110))
		if not DuelistArt.draw(self, c, fig_box, "head", Color(1, 1, 1, a), r.grow(-8)) and sprite:
			UIKit.draw_clipped(self, sprite, UIKit.contain(sprite, fig_box, 1.0), r.grow(-8), Color(1, 1, 1, a))
		UIKit.draw_outlined(self, UIKit.font("display"), DisplayNames.of(str(c.get("name", ""))), r.get_center().x, r.end.y - 30, w - 30, 46, Color(Color.WHITE, a), 22)
		if _landed and collectors.get(int(_faces[i]), false):
			draw_string(UIKit.font("display"), Vector2(r.end.x - 60, r.position.y + 44), "UC", HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color(Color("ff8fc0"), a))

func _draw_final(a: float) -> void:
	_title("ONE LAST DUELIST", 200, a)
	var c := Game.character(int(opponents[0]))
	var sprite := Backend.texture("assets/" + str(c.get("sprite", "")))
	var k := 1.2 - 0.2 * clampf(_t / 2.1, 0.0, 1.0)
	var lit := 0.15 if not _landed else minf(1.0, 0.15 + (_t - 2.1) * 2.0)
	var box := Rect2(960 - 300 * k, 270 - 40 * (k - 1.0), 600 * k, 620 * k)
	if not DuelistArt.draw(self, c, box, "full", Color(lit, lit, lit, a)) and sprite:
		# A game sprite (no Duel Links art, e.g. Breaker) has its own rectangular background: framed as a portrait card.
		PixelDraw.card(self, sprite, UIKit.contain(sprite, box, 1.0), 0.0, Color(lit, lit, lit, a))
	if _landed:
		UIKit.draw_outlined(self, UIKit.font("display"), DisplayNames.of(str(c.get("name", ""))), 960, 960, 1200, 84, Color(Color.WHITE, a * clampf((_t - 2.1) * 3.0, 0.0, 1.0)), 30)

func _draw_versus(a: float, d: Font) -> void:
	# The player's side slides in from the left at once; the opponent's arrives at 0.85 s, brightened, from the right.
	var lk := clampf(_t / 0.45, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - lk, 3.0)
	_side(players, Rect2(200 - 90 * (1.0 - ease), 300, 560, 600), lp[0], a * ease, 1.0, {})
	draw_string(d, Vector2(960 - d.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1, 149).x / 2.0, 640), "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, 149, Color(Color("ff6a5a"), a))
	if _landed:
		var rk := clampf((_t - 0.85) / 0.55, 0.0, 1.0)
		var re := 1.0 - pow(1.0 - rk, 3.0)
		_side(opponents, Rect2(1160 + 110 * (1.0 - re), 300, 560, 600), lp[1], a * re, 1.0 + 2.0 * (1.0 - re), overrides)

func _side(ids: Array, r: Rect2, life: int, a: float, bright: float, faces: Dictionary) -> void:
	var n := maxi(1, ids.size())
	var w := r.size.x / n
	for i in ids.size():
		var c: Dictionary = faces.get(int(ids[i]), Game.character(int(ids[i])))
		var sprite := Backend.texture("assets/" + str(c.get("sprite", "")))
		var box := Rect2(r.position.x + i * w, r.position.y, w, r.size.y - 170)
		if not DuelistArt.draw(self, c, box, "full", Color(bright, bright, bright, a)) and sprite:
			PixelDraw.card(self, sprite, UIKit.contain(sprite, box, 1.0), 0.0, Color(bright, bright, bright, a))
		UIKit.draw_outlined(self, UIKit.font("display"), DisplayNames.of(str(c.get("name", ""))), box.get_center().x, box.end.y + 50, w - 20, 54, Color(Color.WHITE, a), 24)
		if collectors.get(int(ids[i]), false):
			draw_string(UIKit.font("display"), Vector2(box.end.x - 70, box.position.y + 40), "UC", HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color(Color("ff8fc0"), a))
	var d := UIKit.font("display")
	var text := RouteRules.thousands(life)
	var lw := d.get_string_size("LP ", HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
	var tw := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	var x := r.get_center().x - (lw + tw) / 2.0
	draw_string(d, Vector2(x, r.end.y - 20), "LP ", HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color(UIKit.MUTED, a))
	draw_string(d, Vector2(x + lw, r.end.y - 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color(UIKit.NAME, a))
