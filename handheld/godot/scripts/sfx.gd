extends Node
## UI sounds (handheld design §4): a soft paper tick on every focus move at a random pitch (0.9-1.1, Balatro),
## a press sound, an open sound. The game's own sounds (android/web/sound, android/web/assets/sfx) are reused; the pack
## opening plays the web's pack sounds (mobile.js packSound).

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _playing := {}
## Paths relative to android/web.
const FILES := {
	"tick": "sound/flip.wav", "press": "sound/set.wav", "open": "sound/activate.wav", "back": "sound/shuffle.wav",
	"pack-rustle": "assets/sfx/pack-rustle.wav", "card-reveal": "assets/sfx/card-reveal.wav",
	"rare-shimmer": "assets/sfx/rare-shimmer.wav", "pack-rare": "assets/sfx/pack-rare.mp3",
	"diceroll": "sound/diceroll.wav", "coinflip": "sound/coinflip.wav", "specialsummon": "sound/specialsummon.wav", "nextturn": "sound/nextturn.wav",
	"slot-tick": "sound/draw.wav",
}
const VOLUME := {"tick": -14.0, "press": -8.0, "open": -6.0, "back": -12.0, "rare-shimmer": -9.0, "card-reveal": -7.0, "pack-rustle": -6.0, "pack-rare": -6.0, "diceroll": -14.0, "coinflip": -12.0, "specialsummon": -10.0, "nextturn": -10.0, "slot-tick": -12.0}

var _logging := false
## Set once the game is quitting: a sound asked for after release() (a dialog opened while the duel drains) would hold
## a playback again and leak it at exit.
var _released := false

func _ready() -> void:
	_logging = OS.get_environment("YGO_PROBE") != ""
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func _load(name: String) -> AudioStream:
	var path: String = FILES.get(name, name if name.contains("/") else FILES.tick)
	var bytes := FileAccess.get_file_as_bytes(Backend.asset(path))
	if bytes.is_empty():
		return null
	if path.ends_with(".mp3"):
		return AudioStreamMP3.load_from_buffer(bytes)
	# Some of the game's WAVs end in an odd-sized chunk without its RIFF pad byte (activate.wav: a 603-byte "bext"
	# chunk); Godot's reader then seeks past the end and logs errors, so the missing pad byte is added back and the
	# RIFF size updated to match.
	if bytes.size() % 2 == 1:
		bytes.append(0)
		bytes.encode_u32(4, bytes.size() - 8)
	return AudioStreamWAV.load_from_buffer(bytes)

## A sound named by its path under android/web (a boss's name line, "assets/sfx/boss/boss-12.mp3").
func play_asset(path: String, volume_db: float = -2.0) -> void:
	play(path, volume_db, "voice")

## The menu sounds (Settings › Sound › Menu Sounds); every other sound is a game sound (Sound Effects) unless the caller
## names its group (a boss's name line: Voice Lines).
const MENU := ["tick", "press", "open", "back"]

func play(name: String, volume_db: float = INF, group: String = "") -> void:
	if _released:
		return
	if group == "":
		group = "menu" if name in MENU else "sound"
	# web balancedVolume: the slider times Master Volume; a sound at 0 never starts.
	var level := GameSettings.level_db(group)
	# Probe runs are silent (user, 2026-11-24): the log shows what would have played (with its group's level) and
	# nothing is played. Under the Dummy audio driver a playback still held at exit was never freed (the once-seen
	# ObjectDB leak at quit).
	if _logging:
		print("sfx: ", name, " (", group, " ", "muted" if level == -INF else "%.1f dB" % level, ")")
		return
	if level == -INF:
		return
	if not _streams.has(name):
		_streams[name] = _load(name)
	var stream: AudioStream = _streams[name]
	if stream == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = stream
			p.volume_db = (volume_db if volume_db != INF else VOLUME.get(name, -10.0)) + level
			p.pitch_scale = randf_range(0.9, 1.1) if name == "tick" else 1.0
			p.play()
			_playing[p] = name
			return

## Stops every player of these sounds (web stopPackSounds when a pack closes or the next one shows).
func stop(names: Array) -> void:
	for p in _players:
		if p.playing and _playing.get(p, "") in names:
			p.stop()

## Players still holding a stream at exit leak it (seen with the Dummy audio driver): stop and release them.
func _exit_tree() -> void:
	release()

func release() -> void:
	_released = true
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()
