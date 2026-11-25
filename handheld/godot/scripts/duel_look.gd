class_name DuelLook
## What the duel shows of the run (web mobile.js): the two duelists, the card backs (sleeves.js) and the LP text
## (lp-cap.js).

const CARD_BACK := "assets/card-back.jpg"
const LP_CAP := 10000000

static func run() -> Dictionary:
	return Game.state.get("run") if Game.state.get("run") is Dictionary else {}

## web character(): your duelist, the alternate's look for a randomized variant run.
static func own() -> Dictionary:
	var r := run()
	var c := Game.character(int(r.get("character", -1)))
	var alt = c.get("alternate")
	if r.get("variant", false) and alt is Dictionary and alt.get("randomized", false):
		var merged := c.duplicate()
		merged.merge(alt, true)
		merged["name"] = c.get("name", "")
		return merged
	return c

## web renderDuel opponent: Angry Grandpa (the relicless secret challenge's Solomon Muto) or the run's opponent.
static func opponent() -> Dictionary:
	var r := run()
	if r.get("secret_challenge") == "relicless":
		for c in Game.content.get("characters", []):
			if c.get("name") == "Solomon Muto":
				var g: Dictionary = c.duplicate()
				g["name"] = "Angry Grandpa"
				return g
	return Game.character(int(r.get("opponent", -1)))

## The name on the opponent's LP bar (the World Champion's encore keeps its title).
static func opponent_name() -> String:
	var r := run()
	if r.get("encore_active", false) and r.get("secret_challenge") != "relicless":
		return "World Champion"
	return str(opponent().get("name", "Opponent"))

static func lp_text(lp) -> String:
	return "∞" if int(lp) >= LP_CAP else str(int(lp))

## sleeves.js backFor: your face-down cards and piles show your chosen sleeve (if still unlocked), the CPU's the
## normal back.
static func back_for(player: int) -> String:
	if player != 0:
		return CARD_BACK
	var settings: Dictionary = Game.state.get("settings") if Game.state.get("settings") is Dictionary else {}
	var key = settings.get("sleeve")
	var profile := Game.profile()
	if key == null or str(key) in ["", "-1", "<null>"]:
		return CARD_BACK
	var text := str(key)
	if text.is_valid_int() or key is float or key is int:
		var index := int(key)
		var levels = profile.get("character_levels", {})
		var level := int(levels.get(str(index), -1)) if levels is Dictionary else -1
		if index < 0 or not (profile.get("sleeves_all", false) or level >= 6):
			return CARD_BACK
		var playable: Array = Game.content.get("playable", [])
		var c := Game.character(index)
		if c.is_empty() or not (index in playable or float(index) in playable):
			return CARD_BACK
		return "assets/sleeves/%s.jpg" % _slug(str(c.get("name", "")))
	if not (profile.get("sleeves_all", false) or text in profile.get("sleeves_earned", [])):
		return CARD_BACK
	for s in Game.content.get("cardSleeves", []):
		if s is Dictionary and s.get("id") == text:
			return "assets/sleeves/cards/%s.jpg" % text
	return CARD_BACK

static var _slug_re: RegEx
static var _slugs := {}
## A name's slug, computed once per name (DuelistArt looks it up every frame).
static func _slug(name: String) -> String:
	if _slugs.has(name):
		return _slugs[name]
	if _slug_re == null:
		_slug_re = RegEx.create_from_string("[^a-z0-9]+")
	var s := _slug_re.sub(name.to_lower(), "-", true).trim_prefix("-").trim_suffix("-")
	_slugs[name] = s
	return s

## ui-art.js relicImage: art names with an extension as they are, card ids as <id>.jpg.
static func relic_art(key: String) -> String:
	var info = Game.content.get("artifactInfo", {}).get(key)
	if not info is Dictionary or info.get("art") == null:
		return ""
	var art := str(info.art)
	if art.ends_with(".png") or art.ends_with(".svg"):
		return "assets/relics/" + art
	return "assets/relics/%d.jpg" % int(float(art))

static func relic_name(key: String) -> String:
	var row = Game.content.get("artifacts", {}).get(key)
	return str(row[0]) if row is Array and row.size() > 0 else key

static func relic_text(key: String) -> String:
	var row = Game.content.get("artifacts", {}).get(key)
	return str(row[2]) if row is Array and row.size() > 2 else ""

static func _known_relic(key) -> bool:
	return Game.content.get("artifacts", {}).has(str(key)) and Game.content.get("artifactInfo", {}).has(str(key))

## mobile.js ownedRelics: your relics once each, [{key, count}].
static func own_relics() -> Array:
	var out: Array = []
	var seen := {}
	var all: Array = run().get("artifacts", []) if run().get("artifacts") is Array else []
	for k in all:
		if _known_relic(k) and not seen.has(str(k)):
			seen[str(k)] = true
			out.append({"key": str(k), "count": all.count(k)})
	return out

## mobile.js relicNegated: Relic Seal turns your relics off for this duel.
static func relics_negated() -> bool:
	var curses = run().get("curses", [])
	return curses is Array and "relic_seal" in curses

## mobile.js duelCurseMarkup: the opponent's relics (their relic(s), and yours mirrored under Relic Mirror).
static func enemy_relics() -> Array:
	var r := run()
	var list: Array = [r.get("opponent_relic")]
	list += r.get("opponent_relics", []) if r.get("opponent_relics") is Array else []
	var curses = r.get("curses", [])
	if curses is Array and "relic_mirror" in curses and r.get("mirrored_relics") is Array:
		list += r.mirrored_relics
	var out: Array = []
	for k in list:
		if k != null and Game.content.get("artifactInfo", {}).has(str(k)) and not str(k) in out:
			out.append(str(k))
	return out

## ---- Duel Links character art (user, 2026-11-25) ----
## Two sets under handheld/assets, each with a manifest.json (`duelists`: slug of characters[].name -> {file, …};
## `sprite_to_key`: characters[].sprite -> slug): face portraits (duel-portraits, 118x141 with the frame baked in; a
## few entries are full-size character art instead) for the LP bar's face slots, and full-body art (duel-characters)
## for every picture of a duelist outside the duel (DuelistArt). This is the only place that knows about them: a duelist resolves by name
## slug, then by sprite, else has no art (the game's own sprite stays). Loaded at runtime from the repo, cached.

const ART_SETS := {"face": "duel-portraits", "figure": "duel-characters"}
## Names that are a known duelist under another name (the relicless secret challenge's Solomon Muto).
const ART_ALIASES := {"angry-grandpa": "solomon-muto"}
static var _manifests := {}
static var _art := {}

static func _manifest(kind: String) -> Dictionary:
	if not _manifests.has(kind):
		var text := FileAccess.get_file_as_string(Backend.repo.path_join("handheld/assets/%s/manifest.json" % ART_SETS[kind]))
		var data = JSON.parse_string(text) if text != "" else null
		_manifests[kind] = data if data is Dictionary else {}
	return _manifests[kind]

## The art slug of a duelist in one set: its name's slug, else its sprite's key; "" when the set has none.
static func art_key(c: Dictionary, kind: String) -> String:
	var m := _manifest(kind)
	var list: Dictionary = m.get("duelists", {}) if m.get("duelists") is Dictionary else {}
	var key := _slug(str(c.get("name", "")))
	key = ART_ALIASES.get(key, key)
	if list.has(key):
		return key
	var by_sprite: Dictionary = m.get("sprite_to_key", {}) if m.get("sprite_to_key") is Dictionary else {}
	var k := str(by_sprite.get(str(c.get("sprite", "")), ""))
	return k if list.has(k) else ""

## The texture of a duelist's art in one set (mipmapped, so a scaled figure stays smooth), null when none.
static func art(c: Dictionary, kind: String) -> Texture2D:
	var key := art_key(c, kind)
	if key == "":
		return null
	var path := "%s/%s" % [ART_SETS[kind], str(_manifest(kind).duelists[key].get("file", ""))]
	if not _art.has(path):
		var file := Backend.repo.path_join("handheld/assets/" + path)
		var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
		if img:
			img.generate_mipmaps()
		else:
			push_warning("DuelLook: %s art for %s is missing (%s); the game's sprite stays" % [kind, key, file])
		_art[path] = ImageTexture.create_from_image(img) if img else null
	return _art[path]

## Head rects for the face entries that are full-size Duel Links art instead of a portrait (manifest category
## "character"), set by eye on each image: the face centred, the portrait slot's 118:141 shape.
const HEADS := {
	"dartz": Rect2(305, 30, 160, 191), "rafael": Rect2(130, 50, 170, 203), "roland": Rect2(115, 38, 170, 203),
	"valon": Rect2(105, 113, 170, 203), "princess-adena": Rect2(75, 70, 150, 179),
}
## Real portraits whose shared frame (the pixels identical in all of them) frames a cut head the same way.
const FRAME_FROM := ["yami-yugi", "seto-kaiba", "joey-wheeler", "mai-valentine"]

## The face slot: {tex, region, framed} — a portrait whole, drawn 1:1 with its baked frame; for the full-art entries,
## the head cut out at HEADS, scaled to 118x141 and put inside the real portraits' frame and outline, so every face
## slot looks alike. {} when the duelist has no face.
static func face(c: Dictionary) -> Dictionary:
	var tex := art(c, "face")
	if tex == null:
		return {}
	var key := art_key(c, "face")
	if str(_manifest("face").duelists[key].get("category", "portrait")) == "portrait" or not HEADS.has(key):
		return {"tex": tex, "region": Rect2(Vector2.ZERO, tex.get_size()), "framed": true}
	var cache := "head:" + key
	if not _art.has(cache):
		var head := tex.get_image().get_region(Rect2i(HEADS[key]))
		head.convert(Image.FORMAT_RGBA8)
		head.resize(118, 141, Image.INTERPOLATE_LANCZOS)
		var frame := _frame()
		for y in 141:
			for x in 118:
				var f: Color = frame.get_pixel(x, y)
				if f.a > 0.0:
					head.set_pixel(x, y, f if f.a > 0.5 else Color(0, 0, 0, 0))
				else:
					# Art behind a cut head's transparent parts: the portraits' dark ground.
					var p := head.get_pixel(x, y)
					head.set_pixel(x, y, Color("0b1d2b").lerp(Color(p, 1.0), p.a))
		_art[cache] = ImageTexture.create_from_image(head)
	var framed: Texture2D = _art[cache]
	return {"tex": framed, "region": Rect2(0, 0, 118, 141), "framed": true}

## The portraits' frame as a 118x141 image: frame pixels opaque, the outside alpha 0.25 (drawn clear), the art
## area alpha 0. Read once from FRAME_FROM.
static func _frame() -> Image:
	if _art.has("frame"):
		return _art.frame
	var imgs: Array[Image] = []
	for k in FRAME_FROM:
		var file := Backend.repo.path_join("handheld/assets/duel-portraits/%s.png" % k)
		var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
		if img and img.get_width() == 118 and img.get_height() == 141:
			img.convert(Image.FORMAT_RGBA8)
			imgs.append(img)
	var out := Image.create(118, 141, false, Image.FORMAT_RGBA8)
	if imgs.size() < 2:
		push_warning("DuelLook: portrait frame could not be read")
	else:
		for y in 141:
			for x in 118:
				var first := imgs[0].get_pixel(x, y)
				if first.a < 0.5:
					out.set_pixel(x, y, Color(0, 0, 0, 0.25))
					continue
				var same := true
				for i in range(1, imgs.size()):
					var o := imgs[i].get_pixel(x, y)
					if absf(o.r - first.r) + absf(o.g - first.g) + absf(o.b - first.b) > 0.06:
						same = false
						break
				if same:
					out.set_pixel(x, y, Color(first, 1.0))
	_art["frame"] = out
	return out

static var _scenes := {}

## opponent-backgrounds.js opponentScene: every opponent duels in front of one of eight backdrops, by name. The web plays
## the scene's clip; its still (background-assets.js poster) is drawn here.
static func scene_image(name: String) -> String:
	if _scenes.is_empty():
		var text := FileAccess.get_file_as_string(Backend.asset("opponent-backgrounds.js"))
		var line_re := RegEx.create_from_string("(?m)^\\s*'?([a-z-]+)'?:\\[(.*)\\],?$")
		var name_re := RegEx.create_from_string("'((?:[^'\\\\]|\\\\.)*)'|\"((?:[^\"\\\\]|\\\\.)*)\"")
		for m in line_re.search_all(text):
			for n in name_re.search_all(m.get_string(2)):
				var who := n.get_string(1) if n.get_string(1) != "" else n.get_string(2)
				_scenes[who.replace("\\'", "'")] = m.get_string(1)
	var scene: String = _scenes.get(name, "duel")
	return "assets/duel-spiral-still.png" if scene == "duel" else "assets/backgrounds/%s.jpg" % scene
