extends Node
## Translation layer client. Starts handheld/host/host.mjs (duel engine + CPU in Node, campaign rules in CPython) and
## talks JSON lines to it over a local socket. Every call is awaitable:
##   var state = await Backend.campaign("init")
##   var pending = await Backend.duel_get("pending")

signal connected
signal _reply(id: int, msg: Dictionary)
## Request ids still waiting for the host's reply.
var _waiting := {}

## Repository root: the game data, the campaign and the host live there. In a packaged build the repo layout sits in a
## "game" folder next to the executable.
var repo := ""
var ready_ok := false
## The message of the last refused request ("ValueError: …").
var last_error := ""
var _peer := StreamPeerTCP.new()
var _pid := -1
var _port := 0
var _buffer := ""
var _next := 0

func _ready() -> void:
	repo = _find_repo()
	OS.set_environment("YGO_SAVES", _saves_dir())
	var node := OS.get_environment("YGO_NODE")
	if node == "":
		node = repo.path_join("runtime/ai/node.exe") if OS.get_name() == "Windows" and FileAccess.file_exists(repo.path_join("runtime/ai/node.exe")) else "node"
	# The host prints "READY <port> <token>" once it listens; connecting earlier is refused (and macOS reports the refused
	# socket as connected for a moment). A thread reads the host's output, so its log never fills the pipe.
	var proc := OS.execute_with_pipe(node, [repo.path_join("handheld/host/host.mjs")], false)
	if proc.is_empty():
		push_error("Backend: could not start the host with %s" % node)
		return
	_pid = proc.pid
	_out_thread = Thread.new()
	_out_thread.start(_read_host.bind(proc.stdio))
	_err_thread = Thread.new()
	_err_thread.start(_drain.bind(proc.stderr))

var _out_thread: Thread
var _err_thread: Thread

var _stopping := false

## Pipe reads return at once with nothing when the host is quiet, so the readers nap between looks and stop as soon as
## the game shuts down.
func _read_host(pipe: FileAccess) -> void:
	while not _stopping and pipe.is_open():
		var line := pipe.get_line()
		if line.begins_with("READY "):
			var parts := line.split(" ")
			_connect.call_deferred(int(parts[1]), parts[2] if parts.size() > 2 else "")
		elif line != "":
			print("[host] ", line)
		else:
			OS.delay_msec(15)

func _drain(pipe: FileAccess) -> void:
	while not _stopping and pipe.is_open():
		var line := pipe.get_line()
		if line != "":
			printerr(line)
		else:
			OS.delay_msec(15)

func _connect(port: int, token: String) -> void:
	_port = port
	_peer = StreamPeerTCP.new()
	_peer.connect_to_host("127.0.0.1", port)
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		_peer.poll()
		if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			# The host only obeys a connection that opens with the token it printed to us.
			_peer.put_data((JSON.stringify({"id": 0, "op": "hello", "token": token}) + "\n").to_utf8_buffer())
			ready_ok = true
			connected.emit()
			return
		await get_tree().process_frame
	push_error("Backend: could not connect to the host on port %d" % port)

func _find_repo() -> String:
	var env := OS.get_environment("YGO_REPO")
	if env != "":
		return env
	var packaged := OS.get_executable_path().get_base_dir().path_join("game")
	if not OS.has_feature("editor") and DirAccess.dir_exists_absolute(packaged):
		return packaged
	return ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()

func _saves_dir() -> String:
	var env := OS.get_environment("YGO_SAVES")
	if env != "":
		return env
	return OS.get_user_data_dir().path_join("saves")

func _process(_delta: float) -> void:
	if not ready_ok:
		return
	_peer.poll()
	var n := _peer.get_available_bytes()
	if n <= 0:
		return
	var got: Array = _peer.get_data(n)
	if got[0] != OK:
		return
	_buffer += (got[1] as PackedByteArray).get_string_from_utf8()
	var lines := _buffer.split("\n")
	_buffer = lines[lines.size() - 1]
	for i in lines.size() - 1:
		var msg = JSON.parse_string(lines[i])
		if msg is Dictionary:
			_reply.emit(int(msg.get("id", 0)), msg)

func _request(msg: Dictionary, refusable: bool = false) -> Variant:
	if _stopping:
		return null
	if not ready_ok:
		await connected
		if _stopping:
			return null
	_next += 1
	var id := _next
	msg["id"] = id
	_waiting[id] = true
	_peer.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())
	while true:
		var r: Array = await _reply
		if r[0] == id:
			_waiting.erase(id)
			var reply: Dictionary = r[1]
			if _stopping:
				last_error = "the game is closing"
				return null
			if not reply.get("ok", false):
				last_error = str(reply.get("error", ""))
				# A rule refusal (the campaign raises ValueError with the player-facing message, "Maximum three copies of a
				# card.") is a game answer the calling screen shows, and stays quiet only when that screen asked to handle
				# refusals. Any other failure (another exception type, a refusal nobody handles, a duel engine failure) is
				# an error in the log.
				if msg.get("op") == "campaign" and refusable and last_error.begins_with("ValueError: "):
					print("Backend campaign refused: ", last_error)
				else:
					push_error("Backend %s %s failed: %s" % [msg.get("op"), msg.get("action", msg.get("method", "")), last_error])
				return null
			return reply.get("result")
	return null

## `refusable`: the caller shows the campaign's rule refusals (ValueError messages) to the player, so they are not errors.
func campaign(action: String, value: Variant = null, refusable: bool = false) -> Variant:
	return await _request({"op": "campaign", "action": action, "value": value}, refusable)

func duel(method: String, args: Array = []) -> Variant:
	return await _request({"op": "duel", "method": method, "args": args})

## Drops the host's duel engine; the next duel call builds a fresh one (web startDuel's retry on a new MobileDuel).
func duel_reset() -> Variant:
	return await _request({"op": "duel.reset"})

func duel_get(path: String) -> Variant:
	return await _request({"op": "duel.get", "path": path})

## Absolute path of a game asset ("assets/cards/123.jpg" -> <repo>/android/web/assets/cards/123.jpg); a path under
## "handheld/" is the handheld's own (the high-resolution card scans, handheld/assets/cards-hd).
func asset(rel: String) -> String:
	if rel.begins_with("handheld/"):
		return repo.path_join(rel)
	return repo.path_join("android/web").path_join(rel)

## Every asset but the card scans, kept for the session (a bounded set), plus the textures made at runtime.
var _textures := {}
## Card scans are many and large (600x875 HD): the most recently used stay up to CARD_BUDGET bytes of texture memory
## (least recently used dropped first). A dropped one a screen still holds is found again through its weak ref
## instead of being loaded twice.
const CARD_BUDGET := 150 * 1024 * 1024
var _cards := {}
var _card_bytes := 0
var _dropped := {}

## A texture made at runtime (a tinted curse icon) served by texture() under its own path.
func register_texture(rel: String, tex: Texture2D) -> void:
	_textures[rel] = tex

func forget_texture(rel: String) -> void:
	_textures.erase(rel)

func has_texture(rel: String) -> bool:
	return _textures.has(rel)

## A loaded asset, mipmapped (PixelArt averages its blocks from the mip levels). A card scan comes as card_canvas():
## it is drawn through its mip levels at every Pixel look setting (small on the board it stays clean), while the other
## pictures keep their canvas item's filter (exactly as before with the Pixel look off).
func texture(rel: String) -> Texture2D:
	if _textures.has(rel):
		return _textures[rel]
	if rel.begins_with("assets/cards/") or rel.begins_with("handheld/assets/cards-hd/"):
		return _card_texture(rel)
	var tex := _load(rel)
	_textures[rel] = tex
	return tex

func _load(rel: String) -> Texture2D:
	# A card without a picture (a token, a generated card) is no error: the caller shows a back instead.
	var img := Image.load_from_file(asset(rel)) if FileAccess.file_exists(asset(rel)) else null
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _card_texture(rel: String) -> Texture2D:
	if _cards.has(rel):
		var hit: Texture2D = _cards[rel]
		_cards.erase(rel)
		_cards[rel] = hit
		return hit
	var held = _dropped[rel].get_ref() if _dropped.has(rel) else null
	_dropped.erase(rel)
	var tex: Texture2D = held if held is Texture2D else card_canvas(_load(rel))
	_cards[rel] = tex
	_card_bytes += texture_bytes(tex)
	while _card_bytes > CARD_BUDGET and _cards.size() > 1:
		var old: String = _cards.keys()[0]
		var gone: Texture2D = _cards[old]
		_cards.erase(old)
		_card_bytes -= texture_bytes(gone)
		if gone:
			_dropped[old] = weakref(gone)
	if _dropped.size() > 1024:
		for k in _dropped.keys():
			if _dropped[k].get_ref() == null:
				_dropped.erase(k)
	return tex

## A card picture as drawn: its own filter through the mip levels, whatever the canvas item's filter.
static func card_canvas(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var c := CanvasTexture.new()
	c.diffuse_texture = tex
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return c

## Texture memory of a mipmapped texture, an upper bound (4 bytes a pixel, plus a third for the mip levels).
static func texture_bytes(tex: Texture2D) -> int:
	return 0 if tex == null else int(tex.get_width() * tex.get_height() * 4 * 4 / 3.0)

## The card cache's size: [cards kept, bytes].
func card_cache() -> Array:
	return [_cards.size(), _card_bytes]

## Clean shutdown: stopping the host closes its pipes, which ends the two reader threads; they are joined before the
## engine frees them (a thread destroyed while blocked in a read crashed the game on exit).
func _exit_tree() -> void:
	shutdown(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		shutdown()

## `release`: every request still waiting for the host gets a null reply now (before the screens are freed), so no
## coroutine is left pending at exit; later requests return null at once.
func shutdown(release: bool = true) -> void:
	if _stopping:
		return
	_stopping = true
	if release:
		for id in _waiting.keys():
			_reply.emit(int(id), {"id": id, "ok": false, "error": "the game is closing"})
		_waiting.clear()
		connected.emit()
		# Screens with coroutines still waiting (the duel's loop and cues) let them run out now, while they exist.
		get_tree().call_group("drain_on_close", "drain")
	ready_ok = false
	# Closing the socket is the host's signal to stop its campaign process and exit; force it only if it lingers.
	if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_peer.disconnect_from_host()
	var deadline := Time.get_ticks_msec() + 1500
	while _pid > 0 and OS.is_process_running(_pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(20)
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	for t in [_out_thread, _err_thread]:
		if t and t.is_started():
			t.wait_to_finish()
