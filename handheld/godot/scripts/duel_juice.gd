class_name DuelJuice
extends Node
## The duel's juice (web juice.js and its callers in mobile.js playLifeCue / playBoardCue / playDuelCue): the effects
## that scale with the numbers, each behind its Settings › Effects switch (web effect-options.js) and the web's
## prefs(): Reduce Motion (`reduced`) and Performance Mode (`lite`) drop what the web drops. DuelMotion (the cue player)
## calls in here; every effect is its own small node (Juice*), made under one of three layers and freed when it ends:
##   under the mat  — Low LP Warning (JuiceDanger), Floating Particles (JuiceParticles), a heal's green edge
##                    (JuiceEdge), the Deck warning glow (JuiceWarnings, which also sways an over-full hand),
##                    Monster Flames (JuiceFlames: behind the zone frames, the phase row and every card);
##   over the field — hit flashes and shockwaves (JuiceFlash, JuiceRing), heal sparks (JuiceSparks), dust rings,
##                    stat pop-ups (JuiceStatPop), the signature glow (JuiceGlow); above them the finishing-blow
##                    banners (JuiceFinisher) and the summon cut-ins (JuiceFusion, JuiceCutin).
## Screen Shake (JuiceShake) moves the mat only. Portrait Reactions (JuicePortrait) pose the duelists' portraits.
## Nothing here waits on its own: the cue player waits only where the web's does (a cut-in, the lethal-hit pulse, a
## finisher before the duel's end), always on the screen's tracked timers. Durations are the web's wall-clock ones
## (wallMs): Faster Animations shortens the cue windows (DuelMotion), never an effect.

## An effect started (the probe's duel:until=<name> catches it mid-way): hit, heal, finisher, summon, stat, flames,
## cutin, fusion, signature, shake, chain.
signal fired(effect: String)

var screen: DuelScreen
var shake := JuiceShake.new()
var portrait: JuicePortrait
var danger: JuiceDanger
var warnings: JuiceWarnings
var flames: JuiceFlames
var _under: Control
var _over: Node2D
var _top: Node2D
var _clip: Control
var _clip_top: Control
var _finisher: JuiceFinisher
## [{at, call}] — effects that start a moment later (the summon's dust, a finisher's voice), dropped with the screen.
var _later: Array = []
var _t := 0.0
## "p:loc:seq" -> (code, attack) for the stat pop-ups.
var _stats := {}
## The most recent defeat line (web defeatVoice never repeats one).
static var _last_defeat := -1

func _init(owner: DuelScreen) -> void:
	screen = owner
	name = "DuelJuice"
	_under = Control.new()
	_under.size = Vector2(1920, 1080)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	owner.add_child(_under)
	# Right over the backdrop: under the mat, the hands and the LP bar.
	owner.move_child(_under, 1)
	danger = JuiceDanger.new(owner.lp_bar)
	_under.add_child(danger)
	_under.add_child(JuiceParticles.new())
	warnings = JuiceWarnings.new(owner)
	_under.add_child(warnings)
	# Under the mat (it moves with the mat's shake): the zone frames, the phase row and every card draw over it.
	flames = JuiceFlames.new(owner.board)
	_under.add_child(flames)
	_over = Node2D.new()
	_over.z_index = 14
	owner.add_child(_over)
	# Rings are kept to the field (DuelBoard.FIELD): the card panel on the left stays clear.
	_clip = Control.new()
	_clip.position = DuelBoard.FIELD.position
	_clip.size = DuelBoard.FIELD.size
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(_clip)
	_top = Node2D.new()
	_top.z_index = 16
	owner.add_child(_top)
	_clip_top = Control.new()
	_clip_top.position = _clip.position
	_clip_top.size = _clip.size
	_clip_top.clip_contents = true
	_clip_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_clip_top)
	portrait = JuicePortrait.new(owner.lp_bar)
	owner.add_child(self)

static func reduced() -> bool:
	return GameSettings.reduced_motion()

static func lite() -> bool:
	return GameSettings.lite()

static func damage_tier(n: int) -> int:
	return 5 if n >= 4000 else 4 if n >= 2000 else 3 if n >= 1000 else 2 if n >= 500 else 1

func _process(dt: float) -> void:
	_t += dt
	var off := shake.step(dt)
	screen.board.position = off
	warnings.position = off
	flames.position = off
	# The mat's own layers enter and leave with it (DuelScreen._set_shown: its fade and its 0.92 → 1 scale).
	_under.modulate.a = screen.board.modulate.a
	_under.pivot_offset = screen.board.pivot_offset
	_under.scale = screen.board.scale
	portrait.step(dt)
	screen.lp_bar.set_turn(int(screen.session.snap.get("player", -1)) if not screen.session.snap.is_empty() else -1)
	if not _later.is_empty():
		for x in _later.duplicate():
			if _t >= float(x.at):
				_later.erase(x)
				x.call.call()
	_watch_stats()

func _soon(seconds: float, call: Callable) -> void:
	_later.append({"at": _t + seconds, "call": call})

func _spawn(fx: Node, layer: Node = null) -> void:
	if fx is JuiceRing:
		layer = _clip_top if layer == _top else _clip
		fx.position = -_clip.position
	(layer if layer else _over).add_child(fx)
	_log(fx.get_script().get_global_name())

## The log names every effect drawn and every shake (what a run under Reduce Motion must not show).
func _log(what: String) -> void:
	print("juice: ", what)

## A new debug duel: the LP highs, the poses and the stat memory start again.
func reset() -> void:
	danger.reset()
	portrait.reset()
	_stats.clear()

## §4 action juice: an acting card jolts in scale and rotation and settles in about 0.4 s; your own act rumbles.
func action(node: DuelCard, strength: float, mine: bool) -> void:
	if node == null:
		return
	node.scl.kick(strength)
	node.rot.kick(strength * (0.7 if randf() < 0.5 else -0.7))
	if mine:
		Pad.rumble(0.45, 0.35, 0.12)

## web playLifeCue's effects: the board shakes from 1000 damage (not on PERFECT), then the hit or the heal.
## `lethal`: the blow the lethal-hit cue announced (exact lethal: a clean cut, no shake).
func life(cue: Dictionary, lethal: bool = false) -> void:
	var p := int(cue.get("player", 0))
	var amount := int(cue.get("amount", 0))
	var before := int(cue.get("before", 0))
	var damage := -amount if amount < 0 else 0
	var tier := damage_tier(damage) if damage > 0 else 0
	var perfect := lethal or (p == 1 and damage > 0 and damage == before)
	if tier >= 3 and not perfect and not reduced() and not lite():
		shake.start([5.0, 8.0, 11.0][tier - 3], [0.3, 0.38, 0.48][tier - 3])
	if damage > 0 and not cue.get("cost", false):
		_hit(p, damage, before)
	elif amount > 0:
		_heal(p, amount)

## web juice.js hit: the rumble, the portrait's flinch (and KO), from 1000 a flash at that side, from 2000 a
## shockwave from its LP bar; the opponent's last LP lost starts a finisher.
func _hit(p: int, amount: int, before: int) -> void:
	var tier := damage_tier(amount)
	# web buzz: your own LP loss always (harder for bigger hits), the opponent's only from 1000.
	if p == 0:
		Pad.rumble(0.35 + 0.1 * tier, 0.15 * tier, 0.07 if tier >= 4 else 0.045 if tier >= 3 else 0.02)
	elif tier >= 3:
		Pad.rumble(0.4, 0.3, 0.03)
	var portraits := GameSettings.effect_on("portrait")
	if portraits:
		portrait.hit(p, tier)
	var killed := before - amount <= 0
	if killed and portraits:
		portrait.knock_out(p)
	if not reduced() and not lite() and GameSettings.effect_on("impact"):
		if tier >= 3:
			var peak: float = [0.0, 0.0, 0.16, 0.26, 0.4][tier - 1]
			_spawn(JuiceFlash.new(0.15 if p == 1 else 0.85, [[0.0, peak], [1.0, 0.0]], 0.14 + tier * 0.06), _over)
		if tier >= 4:
			var bar := _bar(p)
			_spawn(JuiceRing.new(bar.get_center(), 800.0, 8.0, Color(1.0, 200 / 255.0, 170 / 255.0, 0.9), Vector2(0.03, 1.35 if tier == 5 else 0.9), 0.95, 0.52))
	fired.emit("hit")
	if killed and p == 1:
		_finish(amount - before)

## The LP bar half of a side (where its sparks and shockwave start).
func _bar(p: int) -> Rect2:
	var bar := DuelLpBar.BAR
	var half := (bar.size.x - DuelLpBar.TURN_W) / 2.0
	return Rect2(bar.position.x + (half + DuelLpBar.TURN_W if p == 1 else 0.0), 0, half, bar.size.y)

## web juice.js heal: the portrait bobs; green sparks from the LP bar and a green edge on that side.
func _heal(p: int, amount: int) -> void:
	if GameSettings.effect_on("portrait"):
		portrait.heal(p)
	if reduced() or lite() or not GameSettings.effect_on("impact"):
		return
	_spawn(JuiceSparks.new(_bar(p), amount))
	_spawn(JuiceEdge.new(p, amount), _under)
	fired.emit("heal")

## web juice.js finisher: the opponent's last LP. Off, only its voice line plays.
func _finish(overkill: int) -> void:
	var level := mini(JuiceFinisher.WORDS.size() - 1, overkill / 1000)
	var word := "perfect" if overkill <= 0 else str(JuiceFinisher.WORDS[level]).to_lower()
	if not GameSettings.effect_on("finisher"):
		_soon(0.2, _voice.bind("assets/sfx/kill-%s.wav" % word))
		return
	_finisher = JuiceFinisher.new(overkill, reduced(), lite())
	_spawn(_finisher, _top)
	if overkill <= 0:
		_soon(0.25, Sfx.play.bind("assets/sfx/perfect-chime.wav", -6.0))
		_soon(0.38 + 0.2, _voice.bind("assets/sfx/kill-perfect.wav"))
		if not reduced() and not lite():
			_spawn(JuiceFlash.new(0.55, [[0.0, 0.0], [0.2, 0.0], [0.26, 0.4], [1.0, 0.0]], 1.0, true))
	else:
		if not reduced() and not lite():
			if level >= 4:
				_spawn(JuiceFlash.new(0.5, [[0.0, 0.25 + level * 0.05], [1.0, 0.0]], 0.5))
			if level >= 5:
				var tint: Color = {5: Color(210 / 255.0, 140 / 255.0, 1.0, 0.85), 6: Color(1.0, 90 / 255.0, 40 / 255.0, 0.85), 7: Color(160 / 255.0, 235 / 255.0, 1.0, 0.9)}[level]
				for i in level - 4:
					_spawn(JuiceRing.new(JuiceFinisher.CENTER - Vector2(0, _finisher.fs * 0.2), 800.0, 6.0, tint, Vector2(0.045, (7 + i * 2) * 0.15), 0.9, 0.7 + i * 0.14, 0.12 + i * 0.16))
			# A 120 ms freeze-frame, then a final shake that grows with the word.
			shake.start(minf(18.0, 12.0 + level), 0.48 + level * 0.03, 0.12)
		_soon(0.09 + 0.2, _voice.bind("assets/sfx/kill-%s.wav" % word))
	fired.emit("finisher")

## Finisher voices sit 3 dB above the other effects (web gain 1.4).
func _voice(path: String) -> void:
	Sfx.play(path, 1.0, "voice")

## A finishing-blow banner is still up (the duel's end waits for it, web finisherDone).
func finishing() -> bool:
	return _finisher != null and is_instance_valid(_finisher)

## web defeatVoice: a lost duel's voice line, the original or one of the taunts (assets/sfx/lose), never the same
## one twice in a row, 0.2 s after the blow.
static func defeat_voice() -> void:
	var lines: Array = ["assets/sfx/you-lose.wav"]
	for f in Game.content.get("loseVoices", []):
		lines.append("assets/sfx/lose/" + str(f))
	var i := randi() % lines.size()
	if i == _last_defeat:
		i = (i + 1) % lines.size()
	_last_defeat = i
	Sfx.play(str(lines[i]), 1.0, "voice")

## web juice.js summonWeight: Level 5+ lands heavier — dust rings (1, 2 from Level 7, 3 from 10), a board shake from 7,
## a flash from 10 — a beat after it lands (0.26 s, 0.36 s from 7).
func summon(cue: Dictionary) -> void:
	var code := int(cue.get("code", 0))
	var level := int(Game.card(code).get("level", 0)) & 0xff
	if level < 5 or not GameSettings.effect_on("summon"):
		return
	var c: Dictionary = cue.get("card") if cue.get("card") is Dictionary else {}
	var zone := DuelBoard.zone_rect(int(c.get("controller", 0)), int(c.get("location", DuelSession.MZONE)), int(c.get("sequence", 0)))
	var heavy := level >= 7
	var huge := level >= 10
	_soon(0.36 if heavy else 0.26, func():
		if not reduced() and not lite():
			for i in (3 if huge else 2 if heavy else 1):
				_spawn(JuiceRing.new(zone.get_center(), zone.size.x * 1.2, 3.0, Color(1.0, 240 / 255.0, 210 / 255.0, 0.85), Vector2(0.6, 3.2 if huge else 2.4 if heavy else 1.7), 0.9, 0.52 + i * 0.12, i * 0.09, Vector4(0.0, 0.0, 0.58, 1.0)))
			if heavy:
				shake.start(9.0 if huge else 5.0, 0.42 if huge else 0.3)
			if huge:
				_spawn(JuiceFlash.new(0.55, [[0.0, 0.35], [1.0, 0.0]], 0.42))
		fired.emit("summon"))

## web juice.js chainLink: from the fourth link the board rattles (the badge and the tint are DuelFx's).
func chain_link(link: int) -> void:
	if not GameSettings.effect_on("chain"):
		return
	if link >= 4 and not reduced() and not lite():
		shake.start(minf(6.0, link), 0.2)
		fired.emit("chain")

## web playFusionSummonAnimation: the duel waits for it.
## `kept_back`: the places of the material moves left to the animation (their cards still stand there); the Fusion
## Monster's own zone is hidden too.
func fusion(cue: Dictionary, kept_back: Array = []) -> void:
	var fx := JuiceFusion.new(cue, reduced())
	_spawn(fx, _top)
	print("duel: fusion cut-in %d with %d material card(s)" % [fx.code, fx.material_count()])
	# web: the materials and the target zone's picture are hidden while it plays, so the result is revealed once.
	var hidden: Array[DuelCard] = []
	var places: Array = kept_back.duplicate()
	places.append(cue.get("card", {}))
	for c in places:
		if not c is Dictionary:
			continue
		var node: DuelCard = null
		var p := int(c.get("controller", 0))
		var loc := int(c.get("location", 0))
		var seq := int(c.get("sequence", 0))
		if loc == DuelSession.HAND:
			var list := screen.hand.own if p == 0 else screen.hand.enemy
			node = list[seq] if seq >= 0 and seq < list.size() else null
		elif loc == DuelSession.MZONE or loc == DuelSession.SZONE:
			node = screen.board.node_at(p, loc, seq)
		if node and node.visible:
			node.visible = false
			hidden.append(node)
	fired.emit("fusion")
	await screen.wait(fx.life)
	for node in hidden:
		if is_instance_valid(node):
			node.visible = true

## web playLegendarySummon: 3 s, waited for. Its music turns the duel's to the summon theme.
func legendary(code: int) -> void:
	var fx := JuiceCutin.new(code, reduced())
	_spawn(fx, _top)
	Music.play("summon-cute" if fx.hearts else "summon-epic")
	Sfx.play("specialsummon", -10.0)
	_soon(0.5, Sfx.play.bind("assets/sfx/summon-%d.mp3" % code, 1.0, "voice"))
	if not reduced():
		shake.start(5.0, 0.48, 0.0, true)
	fired.emit("cutin")
	await screen.wait(JuiceCutin.SPAN)

## web signature-summon: the zone flares cyan for 0.62 s, waited for; nothing under Reduce Motion.
func signature(cue: Dictionary) -> void:
	if reduced():
		return
	var c: Dictionary = cue.get("card") if cue.get("card") is Dictionary else {}
	_spawn(JuiceGlow.new(DuelBoard.zone_rect(int(c.get("controller", 0)), int(c.get("location", DuelSession.MZONE)), int(c.get("sequence", 0)))))
	Sfx.play("specialsummon", -10.0)
	fired.emit("signature")
	await screen.wait(0.62)

## web presentation-polish.js polishDuel → statPop: a face-up monster whose ATK changes where it stands pops "+N ATK";
## its card bobs (up for a raise, down for a cut).
func _watch_stats() -> void:
	for key in screen.board.cards:
		var node: DuelCard = screen.board.cards[key]
		if not is_instance_valid(node):
			continue
		var atk := int(node.stats.get("attack", -1))
		var now := Vector2i(node.code, atk)
		var was: Vector2i = _stats.get(key, Vector2i(-1, -1))
		if was == now:
			continue
		_stats[key] = now
		if was.x != node.code or was.y < 0 or atk < 0:
			continue
		var delta := atk - was.y
		if not GameSettings.effect_on("stat"):
			continue
		# Over the top of the card (its name; the panel on the left shows it), rising to the zone's top edge: clear of
		# the ATK strip and of the caption band over the phase row. Above the captions, as the web's (z 2100).
		var zone := node.slot_rect()
		_spawn(JuiceStatPop.new(Vector2(zone.get_center().x, zone.position.y + 46.0), delta, reduced()), _top)
		if not reduced():
			node.pos.kick(Vector2(0, -150 if delta > 0 else 90))
		fired.emit("stat")
	# Places that emptied are forgotten (only when there are more remembered than there are cards).
	if _stats.size() > screen.board.cards.size():
		for key in _stats.keys():
			if not screen.board.cards.has(key):
				_stats.erase(key)
