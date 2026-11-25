extends Node
## Background music (web track() / screenMusic()): one playlist per screen from the web's music-config.js (read at
## runtime), a random track of it that avoids the one played last, the next one when it ends. The volume is Music x
## Master Volume (Settings › Sound) and follows a change at once. The web streams assets/music/<track>.m4a; Godot has
## no AAC decoder, so the same tracks are played from the repo's assets/music/<track>.mp3.
## Probe runs are silent: the log shows what would play ("music: <context> -> <track> (<level>)").

var context := ""
var track := ""
var _playlists := {}
var _boss := {}
var _previous := {}
var _player: AudioStreamPlayer
var _logging := false
var _level := INF

func _ready() -> void:
	_logging = OS.get_environment("YGO_PROBE") != ""
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(func(): _start(context))
	var text := FileAccess.get_file_as_string(Backend.asset("music-config.js"))
	for line in text.split("\n"):
		# Lists added after the table (playlists["summon-epic"]=[…]: the legendary summon themes).
		var extra := RegEx.create_from_string("^playlists\\[\"([^\"]+)\"\\]=(\\[.*\\]);").search(line)
		if extra and JSON.parse_string(extra.get_string(2)) is Array:
			_playlists[extra.get_string(1)] = JSON.parse_string(extra.get_string(2))
			continue
		var m := RegEx.create_from_string("^export const (playlists|bossThemes)=(\\{.*\\});").search(line)
		if m:
			var parsed = JSON.parse_string(m.get_string(2))
			if parsed is Dictionary:
				if m.get_string(1) == "playlists":
					_playlists = parsed
				else:
					_boss = parsed
	Game.changed.connect(_on_changed)

func _on_changed() -> void:
	GameSettings.apply()

## web screenMusic(): the playlist of a screen of this client.
func for_screen(screen: Node) -> String:
	var r: Dictionary = Game.state.get("run") if Game.state.get("run") is Dictionary else {}
	var boss_round := (int(r.get("round", 0)) + 1) % 3 == 0
	if screen is DuelScreen:
		if r.get("encore_active", false):
			return "champion"
		if boss_round:
			var who := str(Game.character(int(r.get("opponent", -1))).get("name", ""))
			return _boss.get(who, (_playlists.get("boss", ["boss"]) as Array)[0])
		return "duel"
	if screen is RunEnd:
		return "victory" if str(r.get("stage", "")) == "complete" else "defeat"
	if screen is CharacterSelect:
		return "characters"
	if screen is RouteMap:
		return "boss" if boss_round else "draft"
	if screen is DeckEditor:
		# web rewardMusic: the deck editor opened from the reward slots keeps the pack music.
		return "packs" if r.get("reward_slots") is Dictionary and r.reward_slots.get("pending", false) else "draft"
	if screen is ShopScreen:
		return "boss" if r.get("cursed_offer") is Dictionary else "shop"
	if screen is PackTheatre:
		return "packs"
	return "title"

## Plays a playlist (or one named track, a boss theme); the same one keeps playing.
func play(name: String) -> void:
	if name == context and (_player.playing or _logging):
		volume()
		return
	_start(name)

func _start(name: String) -> void:
	context = name
	var all: Array = _playlists.get(name, [name])
	var others := all.filter(func(x): return x != _previous.get(name, ""))
	var choices := others if not others.is_empty() else all
	track = str(choices[randi() % choices.size()])
	_previous[name] = track
	_level = GameSettings.level_db("music")
	if _logging:
		print("music: ", name, " -> ", track, " (", _describe(_level), ")")
		return
	var bytes := FileAccess.get_file_as_bytes(Backend.repo.path_join("assets/music/%s.mp3" % track))
	_player.stop()
	_player.stream = AudioStreamMP3.load_from_buffer(bytes) if not bytes.is_empty() else null
	volume()

## Follows Music / Master Volume: 0 stops the music, anything else plays it at that level.
func volume() -> void:
	var level := GameSettings.level_db("music")
	if _logging:
		if level != _level and context != "":
			print("music: volume ", _describe(level))
		_level = level
		return
	_level = level
	if level == -INF or _player.stream == null:
		_player.stop()
		return
	_player.volume_db = level
	if not _player.playing:
		_player.play()

static func _describe(level: float) -> String:
	return "muted" if level == -INF else "%.1f dB" % level

## Quitting: the stream is let go so no playback is left at exit.
func release() -> void:
	_player.stop()
	_player.stream = null

func _exit_tree() -> void:
	release()
