class_name DuelQuestion
extends DuelPromptUI
## A question the engine asks you (web reactionMarkup / promptMarkup for chain windows, "Activate effect?", "Confirm
## effect", option lists and rock-paper-scissors). It never hides a card: it lies in the prompt strip over the phase
## row, the only band of the mat with no zone in it (the web puts its reaction controls there too). On the left the
## web's heading with the chain context and the effect's own text; on the right the engine's labelled choices side by
## side (a decline in red), as many as fit, the rest on further pages. The card concerned carries the selectable rim
## and the card panel shows it (for a chain window, the card of the focused effect). Left / right move (and turn the
## page at its end), LT/RT page, A answers, B declines where a decline exists, X inspects the card. The focus starts
## on the safe choice: "Do not chain" / "Do not activate" in a chain window that can be passed, else the first choice
## (the web's order: Yes before No, option 1 first).

const GAP := 10.0
const BUTTON_H := 50.0
const PAD := 30.0

## [{label, response, code, source}] (source: the card the choice is about, for the rim and the panel).
var rows: Array = []
var sel := 0
## Row indices per page, and each row's rect in the strip.
var _pages: Array = []
var _rects := {}
var _line1 := ""
var _line2 := ""
var _text_w := 0.0
## Rows on a page of their own across the whole strip.
var _wide := {}

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	var t := int(prompt.get("type", 0))
	var choices: Array = prompt_info.get("choices", []) if prompt_info.get("choices") is Array else []
	var coin: bool = t == DuelActions.M_OPTION and prompt_info.get("timeWizard", false) == true
	for c in choices:
		if not c is Dictionary or not c.get("response") is Dictionary:
			continue
		var r: Dictionary = c.response
		var source: Dictionary = {}
		if t == DuelActions.M_CHAIN and r.get("index") != null and int(r.index) < (prompt.get("selects", []) as Array).size():
			source = prompt.selects[int(r.index)]
		elif t == DuelActions.M_EFFECTYN:
			source = prompt
		var label := str(c.get("label", ""))
		# web coinCallLabel: Time Wizard's call shows Heads / Tails alone.
		if coin and label.find(": ") > 0:
			label = label.substr(label.find(": ") + 2)
		rows.append({"label": label, "response": r, "code": int(c.get("code", 0)), "source": source})
	super(owner, prompt, prompt_info, Vector2(10, 10), "")
	var context := str(prompt_info.get("context", ""))
	_line1 = _heading(t, coin) + (" · " + context if context != "" else "")
	_line2 = str(prompt_info.get("notice", ""))
	_layout()
	sel = 0
	# A chain window you asked for (A held or pressed into the response window) starts on the first card to activate;
	# any other starts on the decline.
	if t == DuelActions.M_CHAIN and not owner.chain.asked(owner.session.serial):
		for i in rows.size():
			if _is_decline(rows[i]):
				sel = i
	# Desk mode: a number key in the response window before it named the card (DuelChain.pick), for this prompt only.
	if t == DuelActions.M_CHAIN and not owner.chain.pick.is_empty():
		if int(owner.chain.pick.serial) == owner.session.serial:
			for i in rows.size():
				if rows[i].response.get("index") != null and int(rows[i].response.index) == int(owner.chain.pick.index):
					sel = i
		owner.chain.pick = {}
	_moved()

## web promptMarkup's names (reaction heading for chain windows).
func _heading(t: int, coin: bool) -> String:
	if t == DuelActions.M_CHAIN:
		return "Chain a response?" if int(info.get("chainDepth", 0)) > 0 else "Activate a card?"
	if t == DuelActions.M_EFFECTYN:
		return "Activate effect?"
	if t == DuelActions.M_YESNO:
		return "Reroll?" if int(m.get("description", 0)) == 0x7f34a1 else "Confirm effect"
	if t == DuelActions.M_OPTION:
		return "Call heads or tails" if coin else "Choose effect"
	return "Resolve effect"

func _is_decline(r: Dictionary) -> bool:
	var resp: Dictionary = r.response
	if kind == DuelActions.M_CHAIN:
		return resp.has("index") and resp.index == null
	if kind in [DuelActions.M_YESNO, DuelActions.M_EFFECTYN]:
		return resp.get("yes") == false
	return false

func _decline() -> int:
	for i in rows.size():
		if _is_decline(rows[i]):
			return i
	return -1

func pages() -> int:
	return maxi(1, _pages.size())

func _page() -> int:
	for p in _pages.size():
		if (_pages[p] as Array).has(sel):
			return p
	return 0

## The text block takes what its two lines need (at most 42 % of the strip; a longer text wraps over both lines); the
## choices share the rest, each as wide as its label, as many to a page as fit. A label that does not fit two lines
## there gets a page of its own across the whole strip (the text block steps aside), its button as tall as its
## measured lines, so no label ever spills out of its button.
var _wrapped := PackedStringArray()
var _extra := 0.0

func _layout() -> void:
	var tf := UIKit.font("text")
	var fs := UIKit.T_S
	var need := maxf(tf.get_string_size(_line1, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, tf.get_string_size(_line2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	_text_w = clampf(need + 8.0, 220.0, STRIP.size.x * 0.42)
	# Pixel text never shrinks below 22. Heading and text too long for their two lines share the lines, wrapped; the
	# block widens (up to 70 % of the strip) until they fit two lines, so the strip keeps its height and never covers
	# the pile labels or cards above and below it. Only a text too long for even that grows the band upward.
	_wrapped = PackedStringArray()
	if _line2 != "" and tf.get_string_size(_line2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > _text_w:
		var joined := _line1 + ": " + _line2
		_wrapped = TextFit.wrap_lines(tf, joined, _text_w, fs)
		while _wrapped.size() > 2 and _text_w < STRIP.size.x * 0.7:
			_text_w = minf(_text_w + 30.0, STRIP.size.x * 0.7)
			_wrapped = TextFit.wrap_lines(tf, joined, _text_w, fs)
	_extra = maxf(0.0, (_wrapped.size() - 2) * 24.0)
	var x0 := STRIP.position.x + PAD / 2.0 + _text_w + GAP
	var room := STRIP.end.x - x0 - 64.0
	var page: Array = []
	var x := x0
	var lh := roundf(tf.get_height(fs))
	for i in rows.size():
		# Each button is as wide as its label at the size it is drawn (body face, 22); a label wider than the room left
		# beside the text gets a page of its own across the strip, wrapped there if it must, its button as tall as its
		# lines.
		var label := str(rows[i].label)
		var w := maxf(120.0, tf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 36.0)
		if w > room:
			if not page.is_empty():
				_pages.append(page)
				page = []
				x = x0
			var full := STRIP.size.x - PAD - 64.0
			var n: int = UIKit.fit_lines(tf, label, full - 20.0, fs, fs, 4)[1].size()
			var h := maxf(BUTTON_H, n * lh + 12.0)
			_rects[i] = Rect2(STRIP.position.x + PAD / 2.0, STRIP.get_center().y - h / 2.0, full, h)
			_wide[i] = true
			_pages.append([i])
			continue
		if not page.is_empty() and x + w > x0 + room:
			_pages.append(page)
			page = []
			x = x0
		_rects[i] = Rect2(x, STRIP.get_center().y - BUTTON_H / 2.0, w, BUTTON_H)
		page.append(i)
		x += w + GAP
	if not page.is_empty():
		_pages.append(page)

## The card concerned: the focused choice's card in a chain window (none for the pass), the effect's card otherwise;
## for a question that names no card (a yes/no, an option list), the resolving effect's card face up on the field.
func _source() -> Dictionary:
	if sel < rows.size() and not (rows[sel].source as Dictionary).is_empty():
		return rows[sel].source
	# A chain window's own choices name their cards: a choice without one (the pass) marks none.
	if kind == DuelActions.M_CHAIN:
		return {}
	for r in rows:
		if not (r.source as Dictionary).is_empty():
			return r.source
	if kind == DuelActions.M_EFFECTYN:
		return m
	var c := _effect_card()
	return c if not c.is_empty() else _named_card()

## A yes/no that names its card only in its text (Fiend's Sanctuary: Pay 1000LP to maintain "Metal Fiend Token"?):
## the first face-up card on the field with a quoted name.
func _named_card() -> Dictionary:
	var parts := str(info.get("notice", "")).split("\"")
	for i in range(1, parts.size(), 2):
		for p in 2:
			for key in ["monsters", "spells"]:
				for c in screen.session.side(p).get(key, []):
					if c is Dictionary and DuelSession.face_up(c) and str(Game.card(int(c.get("code", 0))).get("name", "")) == parts[i]:
						return c
	return {}

func _effect_card() -> Dictionary:
	var code := int(info.get("effect", 0))
	if code <= 0:
		return {}
	var p := int(info.get("effectPlayer", 0))
	for key in ["monsters", "spells"]:
		for c in screen.session.side(p).get(key, []):
			if c is Dictionary and int(c.get("code", 0)) == code and DuelSession.face_up(c):
				return c
	return {}

func _anchor() -> Rect2:
	var c := _source()
	return place_rect(c) if not c.is_empty() else Rect2()

func _moved() -> void:
	var r: Dictionary = rows[sel] if sel < rows.size() else {}
	# The card panel, in this order: the focused choice's card, else the card the question is about, else the
	# resolving effect's card, else the question's own context; never the place focused before it opened.
	var src := _source()
	var code := int(r.get("code", 0))
	if code > 0:
		if not (r.source as Dictionary).is_empty() and not focus_item(r.source).is_empty():
			show_detail(r.source, true)
		else:
			screen.detail.show_card({"code": code, "live": {}})
	elif not src.is_empty():
		show_detail(src, true)
	elif int(info.get("effect", 0)) > 0:
		screen.detail.show_card({"code": int(info.effect), "live": {}})
	else:
		var note := str(info.get("notice", "")) if str(info.get("notice", "")) != "" else str(info.get("context", ""))
		screen.detail.show_card({"hidden": true, "title": _line1 if kind != DuelActions.M_CHAIN else str(r.get("label", "")), "note": note if kind != DuelActions.M_CHAIN else str(info.get("context", "")), "back": ""})
	var list: Array = [["a", "Choose"]]
	if _code() > 0:
		list.append(["x", "Inspect"])
	if pages() > 1:
		list.append([["lt", "rt"], "Page"])
	if _decline() >= 0:
		list.append(["b", str(rows[_decline()].label).split(" · ")[0]])
	set_legend(list)

## The card X inspects: the focused choice's card, else the effect's card.
func _code() -> int:
	var code := int(rows[sel].code) if sel < rows.size() else 0
	return code if code > 0 else int(info.get("effect", 0))

func pad_dir(d: Vector2i) -> void:
	if not live() or d.x == 0:
		return
	var to := clampi(sel + d.x, 0, rows.size() - 1)
	if to != sel:
		sel = to
		Sfx.play("tick")
		Pad.rumble(0.15, 0.0, 0.04)
		_moved()

func pad_button(name: String) -> void:
	if not live():
		return
	match name:
		"a":
			if sel < rows.size():
				_answer(sel)
		"b":
			if _decline() >= 0:
				Sfx.play("back")
				_answer(_decline())
		"x":
			var code := _code()
			if code > 0:
				Sfx.play("open")
				screen.push(CardDialog.new(code))
		"lt", "rt":
			var next := clampi(_page() + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != _page():
				sel = _pages[next][0]
				Sfx.play("tick")
				_moved()

func _answer(i: int) -> void:
	cancelled = _is_decline(rows[i])
	if not cancelled:
		Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send(rows[i].response)

## The strip: the text block on the left, the page's choices on the right; the card concerned keeps the rim.
func _draw() -> void:
	var r := _anchor()
	if r.size != Vector2.ZERO:
		draw_rim(r)
	# A chain window: every card of yours that can respond carries the rim (web .reaction-available); the focused
	# choice's card is the one the card panel shows.
	if kind == DuelActions.M_CHAIN:
		for row in rows:
			var src: Dictionary = row.source
			var at := place_rect(src) if not src.is_empty() else Rect2()
			if at.size != Vector2.ZERO and at != r:
				draw_rim(at)
	var k := clampf(_shown.value * 1.4, 0.0, 1.0)
	var shown: Array = _pages[_page()] if not _pages.is_empty() else []
	var wide: bool = shown.size() == 1 and _wide.has(shown[0])
	var band := STRIP.grow_individual(0, _extra, 0, 0)
	if wide:
		# A label of its own page: the band grows round its button when it needs more than two lines.
		var b0: Rect2 = _rects[shown[0]]
		band = band.merge(b0.grow(5))
	draw_style_box(UIKit.box(Color(0.02, 0.06, 0.09, 0.97 * k), 10, Color(UIKit.CURRENT_EDGE, 0.75 * k)), band)
	var tf := UIKit.font("text")
	var tx := STRIP.position.x + PAD / 2.0
	if wide:
		pass
	elif _line2 == "":
		var one := TextFit.fit_one(tf, _line1, _text_w, UIKit.T_S)
		draw_string(tf, Vector2(tx, STRIP.get_center().y + roundf(one[1] * 0.36)), one[2], HORIZONTAL_ALIGNMENT_LEFT, _text_w, one[1], Color(UIKit.NAME, k))
	elif not _wrapped.is_empty():
		# Too long for one line: heading and text share the lines, wrapped (24 px apart).
		for i in _wrapped.size():
			draw_string(tf, Vector2(tx, STRIP.position.y - _extra + 24.0 + i * 24.0), _wrapped[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.T_S, Color(UIKit.TEXT, k))
	else:
		var fs1 := UIKit.fit_line(tf, _line1, _text_w, 22, 18)
		draw_string(tf, Vector2(tx, STRIP.position.y + 24), _line1, HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, Color(UIKit.NAME, k))
		var fs2 := UIKit.fit_line(tf, _line2, _text_w, 22, 18)
		draw_string(tf, Vector2(tx, STRIP.position.y + 47), _line2, HORIZONTAL_ALIGNMENT_LEFT, _text_w, fs2, Color(UIKit.TEXT, k))
	for i in shown:
		var b: Rect2 = _rects[i]
		var decline := _is_decline(rows[i])
		draw_style_box(UIKit.box(Color("4a2630") if decline else UIKit.PANEL_HI, 8, Color(1, 1, 1, 0.18 * k)), b)
		# The label at the size its button was measured for (body face, 22), centred in the button.
		var fit := UIKit.fit_lines(tf, str(rows[i].label), b.size.x - 20.0, UIKit.T_S, UIKit.T_S, 4)
		var lh := roundf(tf.get_height(UIKit.T_S))
		var top: float = b.get_center().y - lh * fit[1].size() / 2.0 + tf.get_ascent(UIKit.T_S)
		UIKit.draw_lines(self, tf, Vector2(b.position.x + 10.0, roundf(top)), fit, b.size.x - 20.0, Color(UIKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
		if i == sel and live():
			# Drawn 8 px inside the button's top and bottom, so the frame (UIKit.FOCUS_REACH) stays clear of the stat
			# labels of the monster row above the strip.
			UIKit.draw_focus(self, b.grow_individual(0, -8, 0, -8), 8.0, _t)
	if pages() > 1:
		var text := "%d/%d" % [_page() + 1, pages()]
		var w := tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string(tf, Vector2(STRIP.end.x - 14 - w, STRIP.get_center().y + 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UIKit.MUTED, k))

# Desk mode: the choices of the page ("q:<i>"; a click answers) and, in a chain window, the cards that can respond
# ("src:<i>": hover focuses that choice, a click answers it, a right click inspects the card).
func desk_targets() -> Array:
	var out: Array = []
	if kind == DuelActions.M_CHAIN:
		for i in rows.size():
			var src: Dictionary = rows[i].source
			var at := place_rect(src) if not src.is_empty() else Rect2()
			if at.size != Vector2.ZERO:
				out.append({"id": "src:%d" % i, "rect": at, "inspect": int(rows[i].code) > 0})
	for i in _pages[_page()] if not _pages.is_empty() else []:
		out.append({"id": "q:%d" % i, "rect": _rects[i]})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= rows.size() or i == sel or not live():
		return
	sel = i
	Sfx.play("tick")
	_moved()

## web choiceButtons: the n-th choice shown.
func choose_nth(n: int) -> bool:
	var shown: Array = _pages[_page()] if not _pages.is_empty() else []
	if n < 1 or n > shown.size():
		return false
	sel = shown[n - 1]
	_moved()
	_answer(sel)
	return true
