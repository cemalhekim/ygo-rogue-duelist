class_name ProbeGallery
extends Control
## Probe only (Task 8F evidence): every duelist with Duel Links full-body art in one kind of frame, drawn by the same
## code and at the same frame sizes as the real screens, so a single screenshot shows that no head is cut.
## Kinds: tile (real PortraitTile nodes, the roster's size), hero (the character select hero panel, waist-up bust),
## slot (save-slot / Continue dialog portrait), map (the run map's encounter hero, name room at its foot),
## reel (the encounter reel's faces), runend (the run card's portrait).

var kind := "tile"
var page := 0
var _entries: Array = []

static func open(parent: Node, what: String) -> ProbeGallery:
	var g := ProbeGallery.new()
	g.kind = what.get_slice(":", 0)
	g.page = int(what.get_slice(":", 1)) if what.contains(":") else 0
	g.size = Vector2(1920, 1080)
	g.z_index = 100
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(g)
	return g

func _ready() -> void:
	var m := FileAccess.get_file_as_string(Backend.repo.path_join("handheld/assets/duel-characters/manifest.json"))
	var data = JSON.parse_string(m)
	var keys: Array = (data.get("duelists", {}) as Dictionary).keys() if data is Dictionary else []
	keys.sort()
	for k in keys:
		var c := {"name": str(k).replace("-", " "), "sprite": ""}
		var index := -1
		var chars: Array = Game.content.get("characters", [])
		for i in chars.size():
			if chars[i] is Dictionary and DuelLook.art_key(chars[i], "figure") == k:
				c = chars[i]
				index = i
				break
		_entries.append({"key": k, "c": c, "index": index})
	if kind == "tile":
		var rows := ceili(Game.content.get("playable", []).size() / float(CharacterSelect.COLS))
		var tw := (CharacterSelect.ROSTER.size.x - CharacterSelect.GAP * (CharacterSelect.COLS - 1)) / CharacterSelect.COLS
		var th := minf(tw * 0.75, (CharacterSelect.ROSTER.size.y - CharacterSelect.GAP * (rows - 1)) / rows)
		var cols := int(1880.0 / (tw + 12.0))
		var tiles: Array = []
		for n in _entries.size():
			var e: Dictionary = _entries[n]
			if e.index < 0:
				continue
			var at := Vector2(24 + (n % cols) * (tw + 12), 24 + (n / cols) * (th + 12))
			var t := PortraitTile.new().setup(e.index, at, Vector2(tw, th))
			# Un-dimmed: the art as an unlocked duelist shows it.
			t.locked = false
			t.get_child(0).modulate = Color.WHITE
			PixelArt.attach(t.get_child(0), false)
			tiles.append(t)
			add_child(t)
		PortraitTile.share_face(tiles, tw - 14)

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UIKit.INK)
	if kind == "tile":
		return
	var box: Vector2 = {"hero": Vector2(614, 291), "slot": Vector2(188, 188), "map": Vector2(297, 332), "reel": Vector2(320, 350), "runend": Vector2(210, 250)}.get(kind, Vector2(188, 188))
	var part := "bust" if kind == "hero" else "head"
	var room: float = 78.0 / box.y if kind == "map" else 0.0
	# True size, paged: "hero:1" is the second page.
	var cols := maxi(1, int(1880.0 / (box.x + 8.0)))
	var per := cols * maxi(1, int(1060.0 / (box.y + 8.0)))
	var f := UIKit.font("text")
	for m in per:
		var n := page * per + m
		if n >= _entries.size():
			break
		var e: Dictionary = _entries[n]
		var r := Rect2(Vector2(20 + (m % cols) * (box.x + 8.0), 10 + (m / cols) * (box.y + 8.0)), box)
		draw_rect(r, UIKit.PANEL_HI)
		DuelistArt.draw(self, e.c, r, part, Color.WHITE, r, room)
		if room > 0.0:
			draw_rect(Rect2(r.position.x, r.end.y - r.size.y * room, r.size.x, r.size.y * room), Color(0, 0, 0, 0.55))
		PixelDraw.ring(self, r, UIKit.PX, 0, UIKit.EDGE)
		draw_string(f, r.position + Vector2(4, r.size.y - 6), str(e.key), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, UIKit.T_S, UIKit.TEXT)
