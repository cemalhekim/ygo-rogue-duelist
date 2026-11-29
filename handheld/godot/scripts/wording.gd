class_name Wording
## Texts that name a control (keyboard and mouse plan): one template, worded for the input mode in use. Pad mode names
## the pad button; desk mode names what the Legend shows for the same action (a mouse button, or the live key of a
## hotkey, so a rebinding shows here too). A template names controls in braces:
##   {press a}       pad "Press A"      desk "Click" (a), "Right click" (x), "Press Esc" (b), "Press <key>" (a key)
##   {press_on a}    pad "Press A on"   desk "Click" (a mouse button takes its object directly), "Press <key> on"
##   {name a}        pad "A"            desk "left click", "right click", "the wheel", "the arrow keys", "Esc", "C", …
## After the pad button an optional "=<DeskGlyphs token>" names the desk control: {press start=hk:duel.next-phase}.
## With the keyboard in use (desk mode before any real mouse use, or after a key press) the mouse controls are named by
## their keys (KEYBOARD): "Press Enter on a card", "Press I to read it".
## Without it: a = left click, x = right click (inspect), b = the Back key, dpad = the arrow keys (DESK). A phrase that
## does not start a sentence begins in lower case ("…, then press Start.").

const PAD := {
	"a": "A", "b": "B", "x": "X", "y": "Y", "lb": "LB", "rb": "RB", "lt": "LT", "rt": "RT", "start": "Start",
	"select": "Select", "dpad": "the D-pad",
}
const DESK := {"a": "mouse:left", "x": "mouse:right", "b": "hk:back", "dpad": "keys:arrows"}
const MOUSE := {
	"mouse:left": ["Click", "left click"], "mouse:right": ["Right click", "right click"],
	"mouse:wheel": ["Turn the wheel", "the wheel"], "keys:arrows": ["Use the arrow keys", "the arrow keys"],
	"keys:pages": ["Press Page Up / Page Down", "Page Up / Page Down"],
}
## With the keyboard in use (desk mode, Pointer not active) a mouse control is named by its key: a click is Enter,
## a right click (inspect) the inspect key, the wheel Page Up / Page Down.
const KEYBOARD := {"mouse:left": "key:Enter", "mouse:right": "hk:inspect", "mouse:wheel": "keys:pages"}

## Every control-naming template drawn outside the classes that keep their own (all() adds EngineStoppedNotice.TEXT,
## SettingsHotkeys.INTRO and ShopTour's steps). Call sites use Wording.text(id); fill() warns once about a template
## that is in none of them, so wording:check (which checks all()) can never miss one.
const TEMPLATES := {
	"inspect_card": "{press x} to inspect a card",
	"deck_empty": "{press_on a} a card in your collection to add it.",
	"sort_desk": "Top card first. Click to pick up and put down, then {press start=hk:duel.next-phase}.",
	"sort_pad": "Top card first. Pick a card up with {name a}, move it with {name dpad}, then {press start=hk:duel.next-phase}.",
	"wheel_spin": "{press a} to start the wheel spin",
	"toss": "{press a} to start the %s",
	"engine_quits": "{name b} quits.",
	"starting_deck": "{press_on a} the cards to change your deck.",
}

static var _re: RegEx
static var _all: Array = []
## Templates already warned about (not registered).
static var _unknown := {}
## Buttons already warned about (no desk control named): one warning each, not one per frame.
static var _warned := {}

static func _regex() -> RegEx:
	if _re == null:
		_re = RegEx.create_from_string("\\{(press_on|press|name) ([a-z]+)(?:=([^}]+))?\\}")
	return _re

## The controls of a template that have no desk control ("y" in "{press y}" without "=<token>"): a template bug that
## would read "press —" in desk mode. wording:check fails on any.
static func missing(template: String) -> Array:
	var out: Array = []
	for m in _regex().search_all(template):
		if m.get_string(3) == "" and not DESK.has(m.get_string(2)):
			out.append(m.get_string(2))
	return out

## Every registered template (TEMPLATES and the classes that keep their own).
static func all() -> Array:
	if _all.is_empty():
		_all = TEMPLATES.values() + [EngineStoppedNotice.TEXT, SettingsHotkeys.INTRO]
		for s in ShopTour.STEPS:
			_all.append(s[2])
	return _all

## A registered template, worded for the input mode in use.
static func text(id: String) -> String:
	return fill(TEMPLATES[id])

## The template worded for the input mode in use.
static func fill(template: String) -> String:
	if template.contains("{") and not _unknown.has(template) and not template in all():
		_unknown[template] = true
		push_warning("Wording: template not registered (add it to Wording.TEMPLATES): " + template)
	var out := ""
	var at := 0
	for m in _regex().search_all(template):
		out += template.substr(at, m.get_start() - at)
		var verb := m.get_string(1)
		var said := phrase(verb, m.get_string(2), m.get_string(3))
		# A verb phrase inside a sentence starts in lower case; a name (A, Esc, LB) never changes.
		var lead := out.strip_edges(false, true)
		var starts := lead == "" or lead[-1] in [".", "!", "?", "·"]
		if verb != "name" and not starts:
			said = said.substr(0, 1).to_lower() + said.substr(1)
		out += said
		at = m.get_end()
	return out + template.substr(at)

## One phrase: `verb` press / press_on / name for pad button `button`, desk token `desk` ("" = DESK's default).
static func phrase(verb: String, button: String, desk: String = "") -> String:
	if not Pad.desk():
		var pad: String = PAD.get(button, button.to_upper())
		match verb:
			"press":
				return "Press " + pad
			"press_on":
				return "Press %s on" % pad
		return pad
	var token: String = desk if desk != "" else DESK.get(button, "")
	if not Pointer.active:
		token = KEYBOARD.get(token, token)
	if token == "":
		if not _warned.has(button):
			_warned[button] = true
			push_warning("Wording: no desk control for pad button '%s' (add =<token> to the template)" % button)
		token = "key:" + PAD.get(button, button)
	if MOUSE.has(token):
		return MOUSE[token][1] if verb == "name" else MOUSE[token][0]
	var key := desk_name(token)
	match verb:
		"press":
			return "Press " + key
		"press_on":
			return "Press %s on" % key
	return key

## The key a DeskGlyphs token stands for, as a key cap reads it ("Esc", "Space", "C"); "—" for an unbound action.
static func desk_name(token: String) -> String:
	if MOUSE.has(token):
		return MOUSE[token][1]
	return Hotkeys.key_label(DeskGlyphs.key_of(token))

## How pages turn, in the mode in use (pad "LT / RT turn the pages", desk "The wheel turns the pages").
static func pages() -> String:
	if not Pad.desk():
		return "LT / RT turn the pages"
	return "The wheel turns the pages" if Pointer.active else "Page Up / Page Down turn the pages"
