class_name SettingsRows
## The Settings window's tabs and rows (web renderSettings / duelSettingsMarkup: soundSettings, effectSettings,
## gameplaySettings, displaySettings + duelBackgroundSetting), with the web's names, descriptions, ranges and units —
## only the rows that do something in this client. Left out (web-, touch- or device-only, or not built here): Text
## Size, UI Scale, Deck Card Size, Split Deck Editor, Language, Screen Orientation, Original Japanese Names, Duel Look,
## Compatibility Mode, Preload Game Assets, Stack Duplicate Cards, Pause When Tabbed Out, Faster Animations, Controller
## Button Guide, Keyboard Shortcuts, the visual effects this client does not draw, and the Devices & App, Replays &
## Stats and About and Tutorial tabs.
##
## A row: {kind: "slider"|"toggle"|"effect", key, title, desc, min, max, step, unit}. An "effect" row is on while its
## key is not in effectsOff (web effect-options.js).

const TABS := [
	["Sound", ""],
	["Effects", "Turn off anything you would rather not see. Duels play out the same either way."],
	["Gameplay", ""],
	["Display", ""],
]

static func rows(tab: int) -> Array:
	match tab:
		0:
			return [
				_slider("master", "Master Volume", "", 0, 100, 5, "%"),
				_slider("music", "Music", "", 0, 100, 5, "%"),
				_slider("sound", "Sound Effects", "", 0, 100, 5, "%"),
				_slider("voice", "Voice Lines", "Summons, finishers and taunts.", 0, 100, 5, "%"),
				_slider("menu", "Menu Sounds", "", 0, 100, 5, "%"),
			]
		1:
			return [{"kind": "effect", "key": "vibration", "title": "Vibration", "desc": "On big hits and chain prompts."}]
		2:
			return [
				_toggle("skipPackAnimations", "Skip Pack Animations", "Opened packs go straight to the summary of your pulls."),
				_toggle("spinEffects", "Spin/Slots Effects", "Boss and reward slot reels spin before they stop."),
				_toggle("explainActions", "Explain Unavailable Actions", "Greyed-out Activate buttons tell you why."),
				_toggle("autoPlacement", "Auto-Placement", "Picks the zone for your cards."),
				_toggle("autoPickSingle", "Auto-Pick Single Choices", "When a prompt has only one possible card, it is picked for you."),
				_slider("manualResponseWindow", "Response Window", "Time to chain on the opponent’s turn.", 0, 2000, 50, " ms"),
			]
		_:
			return [
				_toggle("reduceMotion", "Reduce Motion", ""),
				_slider("fpsCap", "FPS Cap", "Lower uses less power.", 30, 120, 10, " FPS"),
				_toggle("performanceMode", "Performance Mode", "Fewer decorative effects."),
				_toggle("simpleBackgrounds", "Simple Backgrounds", "Uses less battery."),
			]

static func _slider(key: String, title: String, desc: String, lo: int, hi: int, step: int, unit: String) -> Dictionary:
	return {"kind": "slider", "key": key, "title": title, "desc": desc, "min": lo, "max": hi, "step": step, "unit": unit}

static func _toggle(key: String, title: String, desc: String) -> Dictionary:
	return {"kind": "toggle", "key": key, "title": title, "desc": desc}

## The row's current value: a slider's number, a toggle's on/off.
static func read(row: Dictionary) -> Variant:
	match row.kind:
		"slider":
			return clampi(GameSettings.number(row.key), row.min, row.max)
		"effect":
			return GameSettings.effect_on(row.key)
		_:
			return GameSettings.flag(row.key)

## Changes the row by `dir` (-1 / +1 on a slider; a toggle flips) and applies it at once. True when it changed.
static func change(row: Dictionary, dir: int) -> bool:
	match row.kind:
		"slider":
			var now: int = read(row)
			# A value off the step (a web slider moved by 1) snaps to the step in the pressed direction.
			var step: int = row.step
			var steps := now / step + 1 if dir > 0 else (now + step - 1) / step - 1
			var next := clampi(steps * step, row.min, row.max)
			if next == now:
				return false
			GameSettings.put(row.key, next)
		"effect":
			var off: Array = (GameSettings.value("effectsOff") as Array).duplicate() if GameSettings.value("effectsOff") is Array else []
			if row.key in off:
				off.erase(row.key)
			else:
				off.append(row.key)
			GameSettings.put("effectsOff", off)
		_:
			GameSettings.put(row.key, not GameSettings.flag(row.key))
	return true
