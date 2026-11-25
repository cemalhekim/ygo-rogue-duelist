extends Node
## Game data shared by every screen: the static content (android/web/content.json, the same file the web client
## reads) and the campaign state, refreshed by every campaign command exactly as the web client's command() does.

signal changed
## A message for whatever screen is showing (main.gd's toast above every screen): a sleeve just unlocked (web
## announceSleeves), a save that failed after its window closed.
signal notice(text: String)

var content: Dictionary = {}
var state: Dictionary = {}
## Whether the last command() got a reply (false when the backend refused it or is not running).
var last_ok := false
## Why the last command was refused (the backend's message without its exception type), "" when it was not.
var last_error := ""
## The deck editor's view (web draftTab, draftSort, deckSearches.draft): kept across screens of a run; the tab and the
## filters reset after a duel (web resetDraftFilters(false) on "finish") and for a new run.
var deck_view := {"tab": "All", "sort": "Newest", "filters": {}}
## Actions whose reply is only an answer, never a new state (web executeCommand's early return).
const QUERIES := ["reward-progress", "pack-inspect", "card-sources", "cpu-catalog", "draft-duel-setup", "draft-random-cards"]
var _card_by_name := {}
var _card_by_id := {}
## Card ids with a high-resolution scan (handheld/assets/cards-hd), listed once.
var _hd := {}

func load_content() -> void:
	if not content.is_empty():
		return
	var text := FileAccess.get_file_as_string(Backend.asset("content.json"))
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		content = parsed
		for c in content.get("cards", []):
			_card_by_name[c.name] = c
			_card_by_id[int(c.id)] = c
		# Tokens appear only in duels; the duel looks them up by id like any card (web card(): cardsById holds them).
		for c in content.get("tokenCards", []):
			if not _card_by_id.has(int(c.id)):
				_card_by_id[int(c.id)] = c

## Runs a campaign command. A full reply replaces the state; a partial reply ({partial:true, result, ...patch}) patches
## it as the web's applyCommandUpdate (state-update.js) does: runPatch merges into the run, settings replace the settings,
## a duelResponse joins the mobile duel's responses.
## `refusable`: the screen shows a rule refusal to the player (via last_error); without it every failure is an ERROR in
## the log (Backend._request).
func command(action: String, value: Variant = null, refusable: bool = false) -> Variant:
	var sleeves_before: Array = (profile().get("sleeves_earned", []) as Array).duplicate() if profile().get("sleeves_earned") is Array else []
	var reply = await Backend.campaign(action, value, refusable)
	last_ok = reply is Dictionary
	last_error = ""
	if not last_ok:
		var e := Backend.last_error
		var colon := e.find(": ")
		last_error = e.substr(colon + 2) if colon >= 0 and e.substr(0, colon).ends_with("Error") else e
		return null
	# Queries answer with their result only and leave the state alone (web executeCommand).
	if action in QUERIES:
		return reply.get("result")
	if action in ["finish", "new", "restart-run"]:
		deck_view.tab = "All"
		deck_view.filters = {}
	if reply.get("partial", false):
		if reply.get("runPatch") is Dictionary and state.get("run") is Dictionary:
			state.run.merge(reply.runPatch, true)
		if reply.has("settings") and reply.settings != null:
			state["settings"] = reply.settings
		if reply.has("duelResponse") and state.get("run") is Dictionary and state.run.get("mobile_duel") is Dictionary:
			state.run.mobile_duel.get("responses", []).append(reply.duelResponse)
	else:
		state = reply
		await sync_random()
		_announce_sleeves(action, sleeves_before)
	_compose_ahead()
	changed.emit()
	return reply.get("result")

## The run's randomized (Random Pack) cards [{card, script}] (web random-cards.js syncRandomCards): fetched with the
## campaign's "random-cards" whenever the state's randomCards key changes, so Game.card names them and the duel engine
## can be taught them (DuelSession, web prepareEngine). A different run's cards are dropped first.
var random_cards: Array = []
var _random_key := ""
var _faces_pruned := false

func sync_random() -> void:
	var wanted := str(state.get("randomCards")) if state.get("randomCards") != null else ""
	if wanted == "" and not _faces_pruned:
		# No randomized cards in this run: earlier sessions' composed pictures go (FaceDisk).
		_faces_pruned = true
		faces().prune([])
	if wanted == _random_key:
		return
	if wanted.split(":")[0] != _random_key.split(":")[0] or wanted == "":
		_drop_random()
		# Another run numbers its cards from the same first id: none of the old pictures may show on its cards.
		if _faces:
			_faces.clear()
	if wanted == "":
		return
	var reply = await Backend.campaign("random-cards")
	var result = reply.get("result") if reply is Dictionary else null
	if not result is Dictionary:
		return
	_drop_random()
	for x in result.get("cards", []):
		if x is Dictionary and x.get("card") is Dictionary:
			random_cards.append(x)
			_card_by_id[int(x.card.id)] = x.card
			_card_by_name[str(x.card.name)] = x.card
	_random_key = str(result.get("key", wanted))
	# The disk cache keeps only this run's composed pictures.
	_faces_pruned = true
	faces().prune(random_cards.map(func(x): return x.card))

func _drop_random() -> void:
	for x in random_cards:
		_card_by_id.erase(int(x.card.id))
		if _card_by_name.get(str(x.card.name)) == x.card:
			_card_by_name.erase(str(x.card.name))
	random_cards = []
	_random_key = ""

## The one place every screen gets a card's picture from (a path for Backend.texture): the scan, or for a randomized
## card its own composed picture (RandomCardFace, web randomized-card-art.js), made on first request and kept for the
## run. Face-down and unknown cards never come here with a real id.
func card_image(id: int) -> String:
	var c := card(id)
	if c.get("randomized") is Dictionary and c.get("data") is Dictionary:
		return faces().face_path(id, c)
	return scan_path(id)

## A card's own scan: the high-resolution one (handheld/assets/cards-hd, 600x875) when it has one, else the game's
## 288x420 scan (custom cards, tokens).
func scan_path(id: int) -> String:
	if _hd.is_empty():
		_hd = {0: true}
		for f in DirAccess.get_files_at(Backend.repo.path_join("handheld/assets/cards-hd")):
			if f.ends_with(".jpg"):
				_hd[int(f.get_basename())] = true
	return "handheld/assets/cards-hd/%d.jpg" % id if id > 0 and _hd.has(id) else "assets/cards/%d.jpg" % id

## The card's picture as a texture (card_image through Backend.texture); null when the card has none.
func card_texture(id: int) -> Texture2D:
	return Backend.texture(card_image(id))

## Whether a card's picture can be shown face up now: its picture loaded (a scan off the disk, a randomized card's
## picture composed), asking requests it. The pack theatre holds a card's flip until then.
func card_ready(id: int) -> bool:
	return Backend.texture_ready(card_image(id))

## Loads these cards' pictures ahead of display (the next deck page, the pulls of a pack about to open).
func prefetch_cards(ids: Array) -> void:
	Backend.cards.prefetch(ids.map(func(id): return card_image(int(id))))

## The run's randomized cards that screens will show next are composed ahead of display (web drawInBackground of the
## pool after every command, drawShopStock, and the pack pulls behind the hat): the pool (deck and collection, every
## pulled card lands there), the shop stock with its bundles and the free packs. Not all of the run's cards: a
## Randomizer run has 1,000, and the web draws only these too.
func _compose_ahead() -> void:
	var run = state.get("run")
	if random_cards.is_empty() or not run is Dictionary:
		return
	var ids: Array = (run.get("pool") as Array).duplicate() if run.get("pool") is Array else []
	for x in run.get("shop", []) if run.get("shop") is Array else []:
		if x is Dictionary and x.get("kind") == "single":
			ids.append(x.get("id"))
			ids.append_array(x.get("bundle", []) if x.get("bundle") is Array else [])
	for p in run.get("free_packs", []) if run.get("free_packs") is Array else []:
		if p is Dictionary and p.get("cards") is Array:
			ids.append_array(p.cards)
	for raw in ids:
		var c := card(int(raw)) if raw != null else {}
		if c.get("randomized") is Dictionary and c.get("data") is Dictionary:
			faces().face_path(int(raw), c, true)

var _faces: RandomCardFace

func faces() -> RandomCardFace:
	if _faces == null:
		_faces = RandomCardFace.new()
		_faces.name = "RandomCardFaces"
		add_child.call_deferred(_faces)
	return _faces

## web announceSleeves: a sleeve unlocked by anything the player did (not loading, importing or picking a slot) gets
## "Card sleeve unlocked: <name>".
func _announce_sleeves(action: String, before: Array) -> void:
	if action in ["init", "import-profile", "select-slot"] or action.begins_with("device-sync") or action.begins_with("cloud"):
		return
	var now = profile().get("sleeves_earned")
	for id in now if now is Array else []:
		if not id in before:
			notice.emit("Card sleeve unlocked: " + sleeve_name(id))

## web sleeves.js sleeveName: a card sleeve's art name, a duelist sleeve's duelist.
func sleeve_name(id) -> String:
	if id is String and not str(id).is_valid_int():
		for s in content.get("cardSleeves", []):
			if s is Dictionary and str(s.get("id", "")) == id:
				return str(s.get("art", ""))
		return ""
	return DisplayNames.of(str(character(int(id)).get("name", "")))

var _version := ""
## The game's version, from the web build's build.json (never written into the UI by hand: AGENTS.md).
func version() -> String:
	if _version == "":
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(Backend.asset("build.json")))
		_version = str(parsed.get("version", "?")) if parsed is Dictionary else "?"
	return _version

func card_named(name: String) -> Dictionary:
	return _card_by_name.get(name, {})

func card(id: int) -> Dictionary:
	return _card_by_id.get(id, {})

func character(index: int) -> Dictionary:
	var list: Array = content.get("characters", [])
	return list[index] if index >= 0 and index < list.size() else {}

## web character(): a run's duelist, with a randomized alternate (Copycat's Randomizer) merged over it, as the
## backend does (content.randomized_run / copies_deck): such a run is not the deck-copying Copycat.
func run_character(r: Dictionary) -> Dictionary:
	var c := character(int(r.get("character", -1)))
	var alt = c.get("alternate")
	if r.get("variant", false) and alt is Dictionary and alt.get("randomized", false):
		var merged := c.duplicate()
		merged.merge(alt, true)
		merged["name"] = c.get("name", "")
		return merged
	return c

func profile() -> Dictionary:
	return state.get("profile", {})

func unlocked(index: int) -> bool:
	for v in profile().get("unlocked", []):
		if int(v) == index:
			return true
	return false

func character_level(index: int) -> int:
	var levels = profile().get("character_levels", {})
	if levels is Dictionary:
		return int(levels.get(str(index), levels.get(index, -1)))
	if levels is Array and index < levels.size() and levels[index] != null:
		return int(levels[index])
	return -1

## The condition that unlocks a locked duelist (achievement row "character:<index>").
func unlock_text(index: int) -> String:
	for row in state.get("achievements", []):
		if row.get("id", "") == "character:%d" % index:
			return str(row.get("description", ""))
	return ""

## The alternate variant is open after Challenge LVL 2 or a relicless (LVL -1) clear (difficulty-preference.js
## alternateUnlocked).
func alternate_unlocked(index: int) -> bool:
	var p := profile()
	return bool(p.get("variants_unlocked", false)) or character_level(index) >= 2 or relicless_clear(index)

## A finished run on Challenge LVL -1 (difficulty-preference.js hasReliclessClear).
func relicless_clear(index: int) -> bool:
	var p := profile()
	if p.get("testing_all_clears", false):
		return true
	for r in p.get("run_history", []):
		# History rows are saved JSON: a field may be missing or null (RouteRules.num reads those as 0).
		if r is Dictionary and r.get("character") != null and int(RouteRules.num(r.character)) == index \
				and int(RouteRules.num(r.get("challenge_level"))) == -1 and r.get("result", "") == "complete" \
				and RouteRules.num(r.get("round")) >= 9:
			return true
	return false

## The challenge level the duelist was last started on, if it is still allowed (difficulty-preference.js
## rememberedLevel).
func remembered_level(index: int) -> int:
	var p := profile()
	var last = p.get("character_last_levels", {})
	var level := 0
	if last is Dictionary:
		level = int(last.get(str(index), 0))
	var top := mini(6, character_level(index) + 1)
	if level == -1:
		return -1 if p.get("relicless_unlocked", false) else 0
	return level if level >= 0 and level <= top else 0
