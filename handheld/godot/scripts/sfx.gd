extends Node
## UI sounds (handheld design §4): a soft paper tick on every focus move at a random pitch (0.9-1.1, Balatro),
## a press sound, an open sound. The game's own duel sounds (android/web/sound) are reused.

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
const FILES := {"tick": "flip.wav", "press": "set.wav", "open": "activate.wav", "back": "shuffle.wav"}
const VOLUME := {"tick": -14.0, "press": -8.0, "open": -6.0, "back": -12.0}

func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func play(name: String) -> void:
	if not _streams.has(name):
		# Some of the game's WAVs end in an odd-sized chunk without its RIFF pad byte (activate.wav: a 603-byte "bext"
		# chunk); Godot's reader then seeks past the end and logs errors, so the missing pad byte is added back and the
		# RIFF size updated to match.
		var bytes := FileAccess.get_file_as_bytes(Backend.repo.path_join("android/web/sound").path_join(FILES.get(name, "flip.wav")))
		if bytes.size() % 2 == 1:
			bytes.append(0)
			bytes.encode_u32(4, bytes.size() - 8)
		_streams[name] = AudioStreamWAV.load_from_buffer(bytes) if bytes.size() else null
	var stream: AudioStream = _streams[name]
	if stream == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = stream
			p.volume_db = VOLUME.get(name, -10.0)
			p.pitch_scale = randf_range(0.9, 1.1) if name == "tick" else 1.0
			p.play()
			return
