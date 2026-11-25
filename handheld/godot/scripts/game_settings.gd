class_name GameSettings
## The saved settings (the campaign's storage.settings(), sent with the web's "settings" command) read with the web's
## defaults, and what a setting does in this client the moment it changes: Reduce Motion stills every spring (handheld
## design §4), FPS Cap sets the engine's frame cap, the volumes reach Sfx and Music, Vibration gates the rumble.

## The web's defaults (storage.settings()) for the keys this client reads.
const DEFAULTS := {
	"master": 100, "music": 40, "sound": 30, "voice": 30, "menu": 30,
	"reduceMotion": false, "performanceMode": false, "simpleBackgrounds": false, "fpsCap": 120,
	"skipPackAnimations": false, "spinEffects": true, "explainActions": true, "autoPlacement": true,
	"autoPickSingle": true, "manualResponseWindow": 200, "effectsOff": [],
}

static func all() -> Dictionary:
	return Game.state.get("settings") if Game.state.get("settings") is Dictionary else {}

static func value(key: String) -> Variant:
	var v = all().get(key)
	return v if v != null else DEFAULTS.get(key)

static func flag(key: String) -> bool:
	return bool(value(key))

static func number(key: String) -> int:
	var v = value(key)
	return int(v) if v is float or v is int else int(DEFAULTS.get(key, 0))

static func reduced_motion() -> bool:
	return flag("reduceMotion")

## web vector-backgrounds.js: Simple Backgrounds or Performance Mode draw the plain backdrop.
static func simple_backgrounds() -> bool:
	return flag("simpleBackgrounds") or flag("performanceMode")

## web spinOff() || reduced motion: the boss and reward reels stop without spinning.
static func spin_off() -> bool:
	return not flag("spinEffects") or reduced_motion()

## web effect-options.js effectOn: a visual effect is on until it is listed in effectsOff.
static func effect_on(key: String) -> bool:
	var off = value("effectsOff")
	return not (off is Array and key in off)

## A sound group's level as a volume offset in dB (web balancedVolume: slider x Master Volume); -INF when silent.
## `group`: music, sound (game sounds), voice (spoken lines), menu (menu sounds).
static func level_db(group: String) -> float:
	var k := clampf(number("master") / 100.0, 0.0, 1.0) * clampf(number(group) / 100.0, 0.0, 1.0)
	return linear_to_db(k) if k > 0.0 else -INF

## Applies what the settings do outside the screens that read them: called on start and after every command.
static func apply() -> void:
	Spring.reduced = reduced_motion()
	Engine.max_fps = clampi(number("fpsCap"), 30, 120)
	Music.volume()

## Changes one setting at once, before it is saved (the Settings window saves a moment after the last change, so a held
## slider sends one command, not one per step).
static func put(key: String, v: Variant) -> void:
	if not Game.state.get("settings") is Dictionary:
		Game.state["settings"] = {}
	Game.state.settings[key] = v
	if key == "autoPlacement":
		Game.state.settings["autoPlacementSet"] = true
	apply()

## Saves the settings with `changes` merged in (web: state.settings.key = v; command('settings', state.settings)), and
## applies them. Auto-Placement records that the player chose it (web autoPlacementSet). True when saved.
static func save(changes: Dictionary) -> bool:
	var merged := all().duplicate(true)
	merged.merge(changes, true)
	if changes.has("autoPlacement"):
		merged["autoPlacementSet"] = true
	Game.state["settings"] = merged
	apply()
	await Game.command("settings", merged, true)
	apply()
	return Game.last_ok

## save(), then `done(ok)` unless its object is gone by then (a window closed meanwhile).
static func save_then(changes: Dictionary, done: Callable) -> void:
	var ok := await save(changes)
	if done.is_valid():
		done.call(ok)
