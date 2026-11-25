class_name DuelPeek
extends Control
## Hold LT on the duel (handheld design §2): a look at both Graveyards and both banished piles over the field, newest
## card first, closed by letting go. Only public cards show their face (a face-down banished card shows its back). A
## section with more cards than fit is paged with RT while LT is held ("Page n/m").

const AREA := Rect2(472, 78, 1430, 916)
const COLS := 9
const ROWS := 2
const SECTIONS := [[0, "grave", "Your Graveyard"], [1, "grave", "Opponent’s Graveyard"], [0, "banished", "Your Banished cards"], [1, "banished", "Opponent’s Banished cards"]]

var session: DuelSession
var page := 0
var open := false
var _shown := Spring.new(0.0, 260.0, 24.0)
var _lists: Array = []
## The shown page's card pictures, held while it is open (the card cache may drop what nobody holds).
var _held := {}

func _init() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 30
	visible = false

func show_peek() -> void:
	_lists = []
	for s in SECTIONS:
		var cards := session.pile_cards(int(s[0]), str(s[1]))
		cards.reverse()
		_lists.append(cards)
	page = 0
	open = true
	visible = true
	_shown.target = 1.0
	queue_redraw()

func hide_peek() -> void:
	open = false
	_held.clear()
	_shown.target = 0.0

func per_page() -> int:
	return COLS * ROWS

func pages() -> int:
	var most := 0
	for l in _lists:
		most = maxi(most, l.size())
	return maxi(1, ceili(most / float(per_page())))

func next_page() -> bool:
	if pages() < 2:
		return false
	page = (page + 1) % pages()
	queue_redraw()
	return true

func _process(dt: float) -> void:
	if not visible:
		return
	_shown.step(dt)
	var k := clampf(_shown.value, 0.0, 1.1)
	modulate.a = clampf(_shown.value * 1.3, 0.0, 1.0)
	scale = Vector2.ONE * lerpf(0.94, 1.0, k)
	pivot_offset = AREA.get_center()
	if not open and _shown.value < 0.02:
		visible = false
	if not _shown.settled():
		queue_redraw()

func _draw() -> void:
	draw_style_box(UIKit.box(Color("0b1c25f2"), 20, Color(UIKit.EDGE, 1.0)), AREA)
	var half := Vector2((AREA.size.x - 60) / 2.0, (AREA.size.y - 90) / 2.0)
	for i in SECTIONS.size():
		var at := AREA.position + Vector2(20 + (i % 2) * (half.x + 20), 20 + (i / 2) * (half.y + 10))
		_section(Rect2(at, half), str(SECTIONS[i][2]), _lists[i] if i < _lists.size() else [], int(SECTIONS[i][0]))
	if pages() > 1:
		var d := UIKit.font("display")
		var text := "Page %d/%d" % [page + 1, pages()]
		var w := d.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var x := AREA.end.x - 40 - 52 - w
		var y := AREA.end.y - 20
		draw_string(d, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UIKit.TEXT)
		UIKit.draw_prompt(self, "rt", Rect2(x + w + 16, y - 31, 36, 36))

func _section(r: Rect2, title: String, cards: Array, p: int) -> void:
	var f := UIKit.font("display")
	var head := "%s (%d)" % [title, cards.size()]
	var fs := UIKit.fit_line(f, head, r.size.x, 34, 18)
	draw_string(f, r.position + Vector2(0, 32), head, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.NAME)
	var grid := Rect2(r.position + Vector2(0, 46), r.size - Vector2(0, 46))
	if cards.is_empty():
		UIKit.draw_block(self, UIKit.font("text"), Rect2(grid.position, Vector2(grid.size.x, 40)), "This pile is empty.", 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, false, 18)
		return
	var gap := 8.0
	var h := (grid.size.y - gap) / ROWS
	var w := minf((grid.size.x - (COLS - 1) * gap) / COLS, h / DuelCard.RATIO)
	h = w * DuelCard.RATIO
	var shown := cards.slice(page * per_page(), (page + 1) * per_page())
	for i in shown.size():
		var c: Dictionary = shown[i]
		var cell := Rect2(grid.position + Vector2((i % COLS) * (w + gap), (i / COLS) * (h + gap)), Vector2(w, h))
		var public := DuelSession.face_up(c) or int(c.get("location", 0)) == DuelSession.GRAVE
		var tex := Game.card_texture(int(c.get("code", 0))) if public else null
		_held["%d:%s:%d" % [p, title, i + page * per_page()]] = tex
		if tex == null:
			tex = Backend.texture(DuelLook.back_for(p))
		draw_rect(Rect2(cell.position + Vector2(0, 3), cell.size), Color(0, 0, 0, 0.45))
		PixelDraw.card(self, tex, cell)
