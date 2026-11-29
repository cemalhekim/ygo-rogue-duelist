class_name DuelAnnounceCard
extends DuelPromptUI
## Declaring a card name (web ANNOUNCE_CARD: a "Search card name" field over the engine's declarable cards, filtered
## as you type; controls §5: the controller keyboard with X as backspace and Start as OK). The keyboard sits on the
## left of a panel over the mat, the matching names on the right with their pictures, 8 a page (LT/RT, "page n/m"),
## asked from the host as you type (only cards the engine lets you declare, as the web lists them). Right from the
## keyboard's last column (or Start) goes to the names, left from a name back to the keys; A on a name declares it.
## The card panel shows the focused name's card.

const SIZE := Vector2(1480, 760)
const AT := Vector2(424, 110)
const PER_PAGE := 8
const LIST := Rect2(930, 96, 500, 8 * 72.0)

var kb: DuelKeyboard
## "keys" or "list"
var area := "keys"
var results: Array = []
var total := 0
var page := 0
var sel := 0
var loading := false
var _asked := 0
var _textures := {}

func _init(owner: DuelScreen, prompt: Dictionary, prompt_info: Dictionary) -> void:
	super(owner, prompt, prompt_info, SIZE, "Resolve effect")
	card.position = AT
	kb = DuelKeyboard.new(Vector2(56, 96))
	show_effect()
	_search.call_deferred()
	_refresh()

func pages() -> int:
	return maxi(1, ceili(total / float(PER_PAGE)))

func _row(i: int) -> Rect2:
	return Rect2(LIST.position + Vector2(0, i * 72.0), Vector2(LIST.size.x, 64))

## The host lists the declarable names containing the typed text (web announce-search); a reply to older text is
## dropped. The request runs in a static function holding only a weak reference, so a window freed (or a game quit)
## while it is on its way leaves nothing pending behind.
func _search() -> void:
	_asked += 1
	loading = true
	_ask(weakref(self), kb.text, page * PER_PAGE, _asked)

static func _ask(me: WeakRef, text: String, offset: int, asked: int) -> void:
	var reply = await Backend.duel("announceCards", [text, offset, PER_PAGE])
	var ui = me.get_ref()
	if ui == null or not is_instance_valid(ui) or asked != ui._asked:
		return
	ui._got(reply)

func _got(reply: Variant) -> void:
	loading = false
	results = reply.get("cards", []) if reply is Dictionary else []
	total = int(reply.get("total", 0)) if reply is Dictionary else 0
	if not reply is Dictionary:
		status = "The card list could not be read: " + Backend.last_error
	sel = mini(sel, maxi(0, results.size() - 1))
	if area == "list" and results.is_empty():
		area = "keys"
	# Desk mode: the names take the arrows and Enter while you type (no on-screen keys to walk).
	if Pad.desk() and not results.is_empty():
		area = "list"
	_refresh()

func _refresh() -> void:
	if area == "list" and sel < results.size():
		screen.detail.show_card({"code": int(results[sel].code), "live": {}})
	var list: Array = [["a", "Declare" if area == "list" else "Type"]]
	if area == "keys":
		list.append(["x", "Backspace"])
	else:
		list.append(["x", "Inspect"])
	if pages() > 1:
		list.append([["lt", "rt"], "Page"])
	if area == "keys" and not results.is_empty():
		list.append(["start", "OK"])
	if area == "list":
		list.append(["b", "Keyboard", ""])
	set_legend(list)

func pad_dir(d: Vector2i) -> void:
	if not live():
		return
	if area == "keys":
		if kb.move(d):
			_tick()
		elif d.x > 0 and not results.is_empty():
			area = "list"
			sel = clampi(int((kb.keys[kb.sel].rect as Rect2).get_center().y - LIST.position.y) / 72, 0, results.size() - 1)
			_tick()
		_refresh()
		return
	if d.x < 0:
		area = "keys"
		_tick()
	elif d.y != 0:
		var to := clampi(sel + d.y, 0, results.size() - 1)
		if to != sel:
			sel = to
			_tick()
	_refresh()

func _tick() -> void:
	Sfx.play("tick")
	Pad.rumble(0.15, 0.0, 0.04)

func pad_button(name: String) -> void:
	if not live():
		return
	match name:
		"a":
			if area == "keys" and Pad.desk():
				return
			if area == "list":
				if sel < results.size():
					Sfx.play("press")
					Pad.rumble(0.35, 0.25, 0.1)
					send({"type": 18, "card": int(results[sel].code)})
				return
			var r := kb.press()
			Sfx.play("tick")
			Pad.rumble(0.2, 0.05, 0.04)
			if r == "edit":
				_edited()
			elif r == "ok":
				_ok()
		"x":
			if area == "keys":
				if kb.backspace() == "edit":
					Sfx.play("tick")
					_edited()
			elif sel < results.size():
				Sfx.play("open")
				screen.push(CardDialog.new(int(results[sel].code)))
		"start":
			if area == "keys":
				_ok()
		"b":
			if area == "list" and not Pad.desk():
				Sfx.play("back")
				area = "keys"
				_refresh()
		"lt", "rt":
			var next := clampi(page + (1 if name == "rt" else -1), 0, pages() - 1)
			if next != page:
				page = next
				Sfx.play("tick")
				_search()

## OK: the names take the focus (web: the keyboard closes over the filtered list).
func _ok() -> void:
	if results.is_empty():
		Sfx.play("back")
		return
	Sfx.play("press")
	area = "list"
	sel = 0
	_refresh()

func _edited() -> void:
	page = 0
	sel = 0
	_search()

func draw_card(_time: float) -> void:
	if Pad.desk():
		# Desk mode: the field the physical keyboard types into, no on-screen keys (web: the search input).
		kb.draw_field(card, _t, "Search card name", Color(UIKit.NAME, 0.6), true)
		var field := kb.field_rect()
		UIKit.draw_block(card, UIKit.font("text"), Rect2(field.position.x, field.end.y + 20, field.size.x, 120), "Type a card name · Backspace deletes · Click a name, or pick it with the arrow keys and Enter, to declare it.", 26, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
	else:
		kb.draw(card, live() and area == "keys", _t, "Search card name")
	var tf := UIKit.font("text")
	var head := "Loading…" if loading and results.is_empty() else ("%d %s" % [total, "card" if total == 1 else "cards"] if total > 0 else "No card matches.")
	card.draw_string(tf, Vector2(LIST.position.x, 76), head, HORIZONTAL_ALIGNMENT_LEFT, LIST.size.x, 22, UIKit.MUTED)
	for i in results.size():
		var r := _row(i)
		var e: Dictionary = results[i]
		card.draw_style_box(UIKit.box(UIKit.PANEL_HI if area == "list" and i == sel else UIKit.PANEL, 10, Color(1, 1, 1, 0.12)), r)
		var path := Game.card_image(int(e.code))
		if not _textures.has(path):
			_textures[path] = Backend.texture(path)
		if _textures[path]:
			PixelDraw.card(card, _textures[path], Rect2(r.position + Vector2(8, 4), Vector2(56.0 / DuelCard.RATIO, 56)))
		var name := str(e.get("name", ""))
		var fs := UIKit.fit_line(tf, name, r.size.x - 70, 26, 18)
		card.draw_string(tf, Vector2(r.position.x + 62, r.get_center().y + fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, fs, UIKit.TEXT)
		if live() and area == "list" and i == sel:
			UIKit.draw_focus(card, r, 10.0, _t)
	if pages() > 1:
		var text := "Page %d/%d" % [page + 1, pages()]
		card.draw_string(tf, Vector2(LIST.end.x - tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x, LIST.end.y + 34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.MUTED)
		desk_pager(text, LIST.end.x, LIST.end.y + 34, page, pages())

# Desk mode: typing goes into the search field (Pad's text_input: letters, digits, Space, Backspace; Enter and Escape
# stay A and B); the names are pointer targets ("r:<i>": hover focuses, a click declares, a right click inspects).
func text_input(e: InputEventKey) -> bool:
	if not live() or not Pad.desk():
		return false
	var did := ""
	if e.keycode == KEY_BACKSPACE:
		did = kb.backspace()
	elif e.unicode >= 32 and e.unicode != 127:
		did = kb.put(String.chr(e.unicode).to_lower())
	else:
		return false
	if did == "edit":
		Sfx.play("tick")
		_edited()
	return true

func desk_targets() -> Array:
	var out: Array = []
	for i in results.size():
		out.append({"id": "r:%d" % i, "rect": to_stage(_row(i)), "inspect": true})
	return out

func pointer_focus(id: Variant) -> void:
	var i := _id_index(id)
	if i < 0 or i >= results.size() or (area == "list" and i == sel) or not live():
		return
	area = "list"
	sel = i
	Sfx.play("tick")
	_refresh()
