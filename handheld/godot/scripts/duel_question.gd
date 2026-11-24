class_name DuelQuestion
extends DuelPromptUI
## A question the engine asks you (web reactionMarkup / promptMarkup for chain windows, "Activate effect?", "Confirm
## effect", option lists and rock-paper-scissors): a small panel beside the card concerned, never over it and never
## dimming the board, with the web's heading, the chain context line, the effect's own text and the engine's labelled
## choices as buttons (a decline in red). The card concerned carries a gold rim and the card panel shows it (for a
## chain window, the card of the focused effect). Up / down move (LT/RT page a long list), A answers, B declines where
## a decline exists, X inspects the card. The focus starts on the safe choice: "Do not chain" / "Do not activate" in a
## chain window that can be passed, else the first choice (the web's order: Yes before No, option 1 first).

const W := 600.0
const ROW := 64.0
const PER_PAGE := 6

## [{label, response, code, source}] (source: the card the choice is about, for the rim and the panel).
var rows: Array = []
var sel := 0
var page := 0
var buttons: Array[GameButton] = []
var _lines: Array = []
var _top := 0.0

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
	super(owner, prompt, prompt_info, Vector2(W, 200), "")
	title = _heading(t, coin)
	for line in [str(prompt_info.get("context", "")), str(prompt_info.get("notice", ""))]:
		if line != "" and not _lines.has(line):
			_lines.append(line)
	_layout()
	sel = 0
	if t == DuelActions.M_CHAIN:
		for i in rows.size():
			if _is_decline(rows[i]):
				sel = i
	page = sel / PER_PAGE
	_build()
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
	return maxi(1, ceili(rows.size() / float(PER_PAGE)))

## The panel's height from its text lines and rows, and its place beside the card concerned.
func _layout() -> void:
	var tf := UIKit.font("text")
	var y := 92.0
	for line in _lines:
		var fs := UIKit.fit_block(tf, line, Vector2(W - 60, 64), 24, 18)
		y += minf(64.0, tf.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, W - 60, fs, -1, UIKit.WRAP).y) + 8.0
	_top = y + 4.0
	var n := mini(rows.size(), PER_PAGE)
	card.size = Vector2(W, _top + n * ROW + (40.0 if pages() > 1 else 16.0))
	card.pivot_offset = card.size / 2.0
	var anchor := _anchor()
	var at := Vector2(1190 - W / 2.0, 462 - card.size.y / 2.0)
	if anchor.size != Vector2.ZERO:
		at.x = anchor.end.x + 24.0 if anchor.end.x + 24.0 + W <= 1910.0 else anchor.position.x - 24.0 - W
		at.y = anchor.get_center().y - card.size.y / 2.0
	at.x = clampf(at.x, 410.0, 1910.0 - W)
	at.y = clampf(at.y, 70.0, 990.0 - card.size.y)
	card.position = at

## The card concerned: the focused effect's card in a chain window, the effect's card otherwise; for a question that
## names no card (a yes/no, an option list), the resolving effect's card where it lies face up on the field.
func _source() -> Dictionary:
	if sel < rows.size() and not (rows[sel].source as Dictionary).is_empty():
		return rows[sel].source
	for r in rows:
		if not (r.source as Dictionary).is_empty():
			return r.source
	if kind == DuelActions.M_EFFECTYN:
		return m
	return _effect_card()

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

func _build() -> void:
	for b in buttons:
		b.queue_free()
	buttons.clear()
	var shown := rows.slice(page * PER_PAGE, (page + 1) * PER_PAGE)
	for i in shown.size():
		var b := GameButton.make(str(shown[i].label), Vector2(24, _top + i * ROW), Vector2(W - 48, ROW - 10))
		b.font_size = 26
		if _is_decline(shown[i]):
			b.tint = Color("4a2630")
		buttons.append(b)
		card.add_child(b)

func _moved() -> void:
	var r: Dictionary = rows[sel] if sel < rows.size() else {}
	var src := _source()
	var code := int(r.get("code", 0))
	if code <= 0 and int(info.get("effect", 0)) > 0:
		code = int(info.effect)
	if not src.is_empty() and not focus_item(src).is_empty():
		show_detail(src, true)
	elif code > 0:
		screen.detail.show_card({"code": code, "live": {}})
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

func _process(dt: float) -> void:
	super(dt)
	for i in buttons.size():
		buttons[i].focused = live() and page * PER_PAGE + i == sel

func pad_dir(d: Vector2i) -> void:
	if not live() or d.y == 0:
		return
	var to := clampi(sel + d.y, page * PER_PAGE, mini(rows.size(), (page + 1) * PER_PAGE) - 1)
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
				buttons[sel - page * PER_PAGE].punch()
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
			var next := clampi(page + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != page:
				page = next
				sel = page * PER_PAGE
				Sfx.play("tick")
				_build()
				_moved()

func _answer(i: int) -> void:
	cancelled = _is_decline(rows[i])
	if not cancelled:
		Sfx.play("press")
	Pad.rumble(0.35, 0.25, 0.1)
	send(rows[i].response)

## The card concerned keeps a gold rim while the question is open.
func _draw() -> void:
	super()
	var r := _anchor()
	if r.size != Vector2.ZERO:
		draw_rim(r)

func draw_card(_time: float) -> void:
	var tf := UIKit.font("text")
	var y := 92.0
	for line in _lines:
		var fs := UIKit.fit_block(tf, line, Vector2(W - 60, 64), 24, 18)
		var h := minf(64.0, tf.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, W - 60, fs, -1, UIKit.WRAP).y)
		UIKit.draw_block(card, tf, Rect2(30, y, W - 60, h), line, 24, UIKit.GOLD if line == str(info.get("notice", "")) else UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, false, 18)
		y += h + 8.0
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(W - 30 - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, card.size.y - 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UIKit.MUTED)
