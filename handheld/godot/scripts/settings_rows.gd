class_name SettingsRows
## The Settings window's tabs and rows (web renderSettings / duelSettingsMarkup: soundSettings, effectSettings,
## gameplaySettings, displaySettings + duelBackgroundSetting), with the web's names, descriptions, ranges, units, keys
## and defaults — every row whose effect this client draws or applies. Left out (controller adjudication): Text Size,
## UI Scale, Deck Card Size, Split Deck Editor, Screen Orientation (fixed 1920x1080 stage); Language (English strings);
## Duel Look, Card Sleeve, Tutorial (screens outside the plan); Controller Button Guide (the legend is always on);
## Pause When Tabbed Out, Keyboard Shortcuts (the Hotkeys tab replaces it), Compatibility Mode, Preload Game Assets, Devices & App, Replays & Stats
## (touch, web, online, cloud). Every one of the web's visual effects (Effects tab) is drawn (DuelJuice and earlier).
##
## A row: {kind: "slider"|"toggle"|"effect"|"device"|"pixel"|"fullscreen", key, title, desc, min, max, step, unit}. An "effect" row is on
## while its key is not in effectsOff (web effect-options.js). "pixel": the Pixel look, Off / Soft / Strong (PixelArt).

const TABS := [
	["Sound", ""],
	["Effects", "Turn off anything you would rather not see. Duels play out the same either way."],
	["Gameplay", ""],
	["Display", ""],
	# Settings > Hotkeys (keyboard and mouse plan): drawn by SettingsHotkeys, no rows here.
	["Hotkeys", ""],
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
			return [
				# web effect-options.js VISUAL_EFFECTS, in its order (three pages of five under the intro line).
				_effect("flames", "Monster Flames", "Behind monsters with 2000 or more ATK."),
				_effect("shake", "Screen Shake", "On heavy hits and big summons."),
				_effect("impact", "Hit & Heal Effects", "Flashes, sparkles and big damage numbers."),
				_effect("finisher", "Finishing Blow Banners", "OVERKILL, PERFECT and the others."),
				_effect("lp", "Low LP Warning", "Red field and heartbeat at low LP."),
				_effect("portrait", "Portrait Reactions", ""),
				_effect("chain", "Chain Effects", "Chain badges and a darker field."),
				_effect("summon", "Heavy Summon Effects", "When high-Level monsters land."),
				_effect("cutins", "Summon Cut-ins", "Fusion Summons and legendary monsters."),
				_effect("stat", "Stat Change Pop-ups", "The \"+500 ATK\" texts."),
				_effect("warnings", "Hand & Deck Warnings", "Full hand and low Deck."),
				_effect("particles", "Floating Particles", ""),
				_effect("coins", "Coin & Shop Effects", "Coin bursts and shop reels."),
				_effect("coinText", "Coin Reward Pop-ups", "The \"+15 Tribute Summon\" texts."),
				_effect("vibration", "Vibration", "On big hits and chain prompts."),
			]
		2:
			return [
				{"kind": "device", "key": "ygo-deck-stacks", "title": "Stack Duplicate Cards", "desc": "Copies of a card show as one card in the deck editor."},
				_toggle("fasterAnimations", "Faster Animations", "Only your own actions."),
				_toggle("skipPackAnimations", "Skip Pack Animations", "Opened packs go straight to the summary of your pulls."),
				_toggle("spinEffects", "Spin/Slots Effects", "Boss and reward slot reels spin before they stop."),
				_toggle("explainActions", "Explain Unavailable Actions", "Greyed-out Activate buttons tell you why."),
				_toggle("autoPlacement", "Auto-Placement", "Picks the zone for your cards."),
				_toggle("autoPickSingle", "Auto-Pick Single Choices", "When a prompt has only one possible card, it is picked for you."),
				# On a pad the window is at least one second (controller ruling): the slider starts there; a shorter saved
				# value (the web's default 200) shows as 1000.
				_slider("manualResponseWindow", "Response Window", "Time to chain on the opponent’s turn. At least one second on a controller.", GameSettings.PAD_RESPONSE_MIN, 2000, 50, " ms"),
			]
		3:
			return [
				_toggle("reduceMotion", "Reduce Motion", ""),
				_toggle("japaneseNames", "Original Japanese Names", "Duelists use their original Japanese names. Card names stay the same."),
				_slider("fpsCap", "FPS Cap", "Lower uses less power.", 30, 120, 10, " FPS"),
				_toggle("performanceMode", "Performance Mode", "Fewer decorative effects."),
				_toggle("simpleBackgrounds", "Simple Backgrounds", "Uses less battery."),
				# Handheld only (user, 2026-11-25): a device preference like Stack Duplicate Cards.
				{"kind": "pixel", "key": PixelArt.KEY, "title": "Pixel look", "desc": "Picture block size (Off: smooth). The pixel GUI and fonts are always on."},
				# web "Fullscreen (F11)": a device preference (WindowMode), the same one F11 / Alt+Enter change, so a
				# controller-only player can always get back to full screen.
				{"kind": "fullscreen", "key": WindowMode.KEY, "title": "Fullscreen (F11)", "desc": "Also Alt+Enter. Remembered on this device."},
			]
	return []

static func _slider(key: String, title: String, desc: String, lo: int, hi: int, step: int, unit: String) -> Dictionary:
	return {"kind": "slider", "key": key, "title": title, "desc": desc, "min": lo, "max": hi, "step": step, "unit": unit}

static func _effect(key: String, title: String, desc: String) -> Dictionary:
	return {"kind": "effect", "key": key, "title": title, "desc": desc}

static func _toggle(key: String, title: String, desc: String) -> Dictionary:
	return {"kind": "toggle", "key": key, "title": title, "desc": desc}

## The row's current value: a slider's number, a toggle's on/off.
static func read(row: Dictionary) -> Variant:
	match row.kind:
		"slider":
			return clampi(GameSettings.number(row.key), row.min, row.max)
		"effect":
			return GameSettings.effect_on(row.key)
		"device":
			return GameSettings.stacks()
		"pixel":
			return PixelArt.mode()
		"fullscreen":
			return WindowMode.fullscreen()
		_:
			return GameSettings.flag(row.key)

## Changes the row by `dir` (-1 / +1 on a slider or the Pixel look; a toggle flips) and applies it at once. True when
## it changed. `wrap`: the Pixel look goes round from Strong to Off (A).
static func change(row: Dictionary, dir: int, wrap: bool = false) -> bool:
	match row.kind:
		"pixel":
			var n := PixelArt.MODES.size()
			var i: int = PixelArt.MODES.find(PixelArt.mode()) + dir
			i = posmod(i, n) if wrap else clampi(i, 0, n - 1)
			if PixelArt.MODES[i] == PixelArt.mode():
				return false
			PixelArt.set_mode(PixelArt.MODES[i])
		"slider":
			var now: int = read(row)
			# A value off the step (a web slider moved by 1) snaps to the step in the pressed direction.
			var step: int = row.step
			var steps := now / step + 1 if dir > 0 else (now + step - 1) / step - 1
			var next := clampi(steps * step, row.min, row.max)
			if next == now:
				return false
			GameSettings.put(row.key, next)
		"fullscreen":
			WindowMode.toggle()
		"device":
			# web setStacks: a device preference, not part of the saved settings.
			GameSettings.set_device(row.key, "0" if GameSettings.stacks() else "1")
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
