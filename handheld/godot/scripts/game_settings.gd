class_name GameSettings
## The saved settings (the campaign's storage.settings(), sent with the web's "settings" command) read with the web's
## defaults, and what a setting does in this client the moment it changes: Reduce Motion stills every spring (handheld
## design §4), FPS Cap sets the engine's frame cap, the volumes reach Sfx and Music, Vibration gates the rumble.

## The web's defaults (storage.settings()) for the keys this client reads.
const DEFAULTS := {
	"master": 100, "music": 40, "sound": 30, "voice": 30, "menu": 30,
	"reduceMotion": false, "performanceMode": false, "simpleBackgrounds": false, "fpsCap": 120,
	"skipPackAnimations": false, "spinEffects": true, "explainActions": true, "autoPlacement": true,
	"autoPickSingle": true, "manualResponseWindow": 200, "effectsOff": [], "fasterAnimations": false,
	"japaneseNames": false,
}
## The Response Window on a pad never closes in under a second (controller ruling, duel_flow): the setting starts there.
const PAD_RESPONSE_MIN := 1000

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

## web .performance-mode / juice.js prefs().lite: Performance Mode drops the decorative extras (rays, particles, beams,
## confetti, glows, coin flights, shines); what carries information stays.
static func lite() -> bool:
	return flag("performanceMode")

## Decorative motion that only plays while neither Reduce Motion nor Performance Mode is on.
static func still() -> bool:
	return lite() or reduced_motion()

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
	# Never a settings dict of only the changed keys (save() would send it as the whole settings).
	if not Game.state.get("settings") is Dictionary:
		push_error("GameSettings: the settings are not loaded; %s not changed" % key)
		return
	Game.state.settings[key] = v
	if key == "autoPlacement":
		Game.state.settings["autoPlacementSet"] = true
	_edits += 1
	_local = Game.state.settings.duplicate(true)
	apply()

## Local edits stay authoritative: a reply to a save sent before the latest edit (the reply carries the values that
## were sent) does not overwrite that edit; the edit's own save follows.
static var _edits := 0
static var _local := {}

## Saves the settings with `changes` merged in (web: state.settings.key = v; command('settings', state.settings)), and
## applies them. Auto-Placement records that the player chose it (web autoPlacementSet). True when saved.
## `report`: a failure is told on any screen (Game.notice), for a save whose window has closed.
static func save(changes: Dictionary, report: bool = false) -> bool:
	# The backend stores the dict it gets as the whole settings: without the loaded settings only the changed keys would
	# be sent, so nothing is saved then.
	if not Game.state.get("settings") is Dictionary:
		push_error("GameSettings: the settings are not loaded; %s not saved" % JSON.stringify(changes.keys()))
		return false
	var merged := all().duplicate(true)
	merged.merge(changes, true)
	if changes.has("autoPlacement"):
		merged["autoPlacementSet"] = true
	Game.state["settings"] = merged
	apply()
	var at := _edits
	await Game.command("settings", merged, true)
	var ok := Game.last_ok
	if _edits != at:
		Game.state["settings"] = _local.duplicate(true)
	apply()
	if not ok and report:
		Game.notice.emit("The settings could not be saved: " + (Game.last_error if Game.last_error != "" else "no reply"))
	return ok

## save(), then `done(ok)` unless its object is gone by then (a window closed meanwhile).
static func save_then(changes: Dictionary, done: Callable) -> void:
	var ok := await save(changes)
	if done.is_valid():
		done.call(ok)

## Device preferences the web keeps in localStorage (Stack Duplicate Cards: "ygo-deck-stacks"), kept beside the saves
## (YGO_SAVES) in handheld-device.json under the web's keys.
static var _device = null

static func _device_path() -> String:
	return OS.get_environment("YGO_SAVES").path_join("handheld-device.json")

static func device(key: String, fallback: Variant) -> Variant:
	if _device == null:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(_device_path())) if FileAccess.file_exists(_device_path()) else null
		_device = parsed if parsed is Dictionary else {}
	return _device.get(key, fallback)

static func set_device(key: String, v: Variant) -> void:
	device(key, null)
	_device[key] = v
	if key == Hotkeys.DEVICE_KEY:
		Hotkeys.invalidate()
	# Written beside the file, then moved over it: a crash mid-write never leaves a cut file.
	var tmp := _device_path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_device))
		f.close()
		if DirAccess.rename_absolute(tmp, _device_path()) != OK:
			push_error("GameSettings: %s could not be replaced" % _device_path())

## web stacksOn(): localStorage "ygo-deck-stacks" === "1".
static func stacks() -> bool:
	return str(device("ygo-deck-stacks", "0")) == "1"
