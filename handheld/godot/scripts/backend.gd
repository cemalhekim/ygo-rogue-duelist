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
	# One game per saves folder: a second start (a double launch from a shortcut) hands the focus to the running game and
	# exits before it starts a host of its own.
	var other := _claim_instance()
	if other > 0:
		duplicate_of = other
		print("Backend: the game is already running (process %d); this start exits" % other)
		_focus_process(other)
		_stopping = true
		get_tree().root.mode = Window.MODE_MINIMIZED
		get_tree().quit.call_deferred(0)
		return
	_start_host()

## Seconds the engine may take to print READY and accept the connection before it counts as stopped.
const START_S := 30
var _ready_deadline := 0

func _start_host() -> void:
	# A packaged build carries its own Node and Python (runtime\node\node.exe, runtime\python\python.exe next to the .exe);
	# the host finds that Python through YGO_PYTHON. An environment override and the checkout's PATH lookup still win.
	var python := _bundled("runtime/python/python.exe")
	if OS.get_environment("YGO_PYTHON") == "" and python != "":
		OS.set_environment("YGO_PYTHON", python)
	var node := OS.get_environment("YGO_NODE")
	if node == "":
		node = _bundled("runtime/node/node.exe")
	if node == "":
		node = repo.path_join("runtime/ai/node.exe") if OS.get_name() == "Windows" and FileAccess.file_exists(repo.path_join("runtime/ai/node.exe")) else "node"
	_ready_deadline = Time.get_ticks_msec() + START_S * 1000
	# The host prints "READY <port> <token>" once it listens; connecting earlier is refused (and macOS reports the refused
	# socket as connected for a moment). A thread reads the host's output, so its log never fills the pipe.
	var proc := OS.execute_with_pipe(node, [repo.path_join("handheld/host/host.mjs")], false)
	if proc.is_empty():
		_host_lost("could not start %s" % node)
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
		if lost or _stopping:
			return
	_host_lost("could not connect to it on port %d" % port)

func _find_repo() -> String:
	var env := OS.get_environment("YGO_REPO")
	if env != "":
		return env
	var packaged := OS.get_executable_path().get_base_dir().path_join("game")
	if not OS.has_feature("editor") and DirAccess.dir_exists_absolute(packaged):
		return packaged
	return ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()

## Set when this start found the game already running (that process id): it starts nothing and exits.
var duplicate_of := 0
var _lock_dir := ""

## The single-instance lock: a folder "instance.lock" in the saves root holding "pid". Creating a folder is atomic, so of
## two starts in the same instant exactly one wins. A lock is held while its process is alive and runs this game's
## executable (asked from the system: Godot itself only sees its own child processes); when that cannot be asked, the
## owner's heartbeat decides (it rewrites "pid" every few seconds; older than STALE_S seconds is stale). A stale lock is
## taken over at once: renamed to a name unique to this start (only one start's rename can succeed), checked to still be
## the lock that was judged stale, removed, and the folder created again; only the start whose make_dir succeeds runs.
## Returns 0 when this process owns the lock, else the running game's process id.
const STALE_S := 15
const HEARTBEAT_MS := 3000
var _heartbeat_at := 0

func _claim_instance() -> int:
	var root := _saves_dir()
	DirAccess.make_dir_recursive_absolute(root)
	var dir := root.path_join("instance.lock")
	var pid_file := dir.path_join("pid")
	for attempt in 80:
		if DirAccess.make_dir_absolute(dir) == OK:
			_lock_dir = dir
			_beat()
			return 0
		var pid := int(FileAccess.get_file_as_string(pid_file).strip_edges()) if FileAccess.file_exists(pid_file) else 0
		if pid > 0 and _lock_held(pid, pid_file):
			return pid
		# A stale lock (or one whose owner never wrote its pid within ~2 s) is moved away; the loop then tries again.
		if pid > 0 or attempt >= 79:
			var moved := "%s.stale-%d-%d" % [dir, OS.get_process_id(), attempt]
			if DirAccess.rename_absolute(dir, moved) == OK:
				var was := int(FileAccess.get_file_as_string(moved.path_join("pid")).strip_edges())
				if was != pid and was > 0 and _lock_held(was, moved.path_join("pid")) and not DirAccess.dir_exists_absolute(dir):
					# Another start took the lock over between our look and our rename: give it back.
					DirAccess.rename_absolute(moved, dir)
					continue
				DirAccess.remove_absolute(moved.path_join("pid"))
				DirAccess.remove_absolute(moved)
			else:
				OS.delay_msec(25)
			continue
		OS.delay_msec(25)
	push_error("Backend: could not take the single-instance lock %s" % dir)
	return 0

## Whether the lock's owner still runs: the process is alive and is this game (same executable name), asked from the
## system; when the system cannot be asked, a heartbeat younger than STALE_S seconds.
func _lock_held(pid: int, pid_file: String) -> bool:
	if pid == OS.get_process_id():
		return false
	var name := _process_name(pid)
	if name != "?":
		return name != "" and name.to_lower() == OS.get_executable_path().get_file().to_lower()
	return Time.get_unix_time_from_system() - FileAccess.get_modified_time(pid_file) < STALE_S

## The executable file name of a process ("" when no such process runs, "?" when it cannot be asked).
func _process_name(pid: int) -> String:
	var out := []
	if OS.get_name() == "Windows":
		if OS.execute("tasklist.exe", ["/FI", "PID eq %d" % pid, "/FO", "CSV", "/NH"], out) != 0 or out.is_empty():
			return "?"
		var line := str(out[0]).strip_edges()
		# '"YGO Handheld.exe","1234",…' or 'INFO: No tasks are running which match the specified criteria.'
		return line.get_slice("\"", 1) if line.begins_with("\"") else ""
	if OS.execute("ps", ["-p", str(pid), "-o", "comm="], out) == -1 or out.is_empty():
		return "?"
	return str(out[0]).strip_edges().get_file()

func _beat() -> void:
	_heartbeat_at = Time.get_ticks_msec() + HEARTBEAT_MS
	var f := FileAccess.open(_lock_dir.path_join("pid"), FileAccess.WRITE)
	if f:
		f.store_string(str(OS.get_process_id()))
		f.close()

func _release_instance() -> void:
	if _lock_dir == "":
		return
	if int(FileAccess.get_file_as_string(_lock_dir.path_join("pid")).strip_edges()) == OS.get_process_id():
		DirAccess.remove_absolute(_lock_dir.path_join("pid"))
		DirAccess.remove_absolute(_lock_dir)
	_lock_dir = ""

## Brings the running game's window to the front (Windows; best effort, the shell may refuse it).
func _focus_process(pid: int) -> void:
	if OS.get_name() != "Windows":
		return
	OS.create_process("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command",
		"(New-Object -ComObject WScript.Shell).AppActivate(%d) | Out-Null" % pid])

## A file of the packaged build next to the executable ("" in the editor, a checkout run or when it is missing).
func _bundled(rel: String) -> String:
	var file := OS.get_executable_path().get_base_dir().path_join(rel)
	return file if not OS.has_feature("editor") and FileAccess.file_exists(file) else ""

## The saves root (YGO_SAVES, else the user data folder's saves): every game and probe run has its own.
func saves_dir() -> String:
	return _saves_dir()

func _saves_dir() -> String:
	var env := OS.get_environment("YGO_SAVES")
	if env != "":
		return env
	return OS.get_user_data_dir().path_join("saves")

func _process(_delta: float) -> void:
	if _lock_dir != "" and Time.get_ticks_msec() >= _heartbeat_at:
		_beat()
	if not _stopping:
		cards.tick(get_tree())
	if _stopping or lost:
		return
	if not ready_ok:
		# Before the connection: the engine died (our own child, so Godot can tell) or took too long to get ready.
		if _pid > 0 and not OS.is_process_running(_pid):
			_pid = -1  # reaped: asking about it again is an error
			_host_lost("it stopped while starting")
		elif Time.get_ticks_msec() > _ready_deadline:
			_host_lost("it did not get ready within %d s" % START_S)
		return
	_peer.poll()
	# A killed engine can leave the socket looking connected until something is read, so the process is checked too.
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		if _pid > 0 and not OS.is_process_running(_pid):
			_pid = -1
		_host_lost("it closed the connection")
		return
	if _pid > 0 and not OS.is_process_running(_pid):
		_pid = -1
		_host_lost("its process ended")
		return
	_watchdog()
	if lost:
		return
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

## A request the engine never answers (a hung but running engine) would wait forever: after REPLY_S it counts as stopped.
const REPLY_S := 20

func _watchdog() -> void:
	var now := Time.get_ticks_msec()
	for id in _waiting:
		var w: Dictionary = _waiting[id]
		if now - int(w.at) > REPLY_S * 1000:
			_host_lost("it did not answer a request (%s) within %d s" % [w.what, REPLY_S])
			return

## The engine stopped (it closed the connection, died or never got ready): said once in the log, every waiting request
## and every request waiting for the connection gets a failed reply at once, later requests fail at once, and the
## player sees EngineStoppedNotice (A restarts the game, B quits). No request ever waits for an engine that is gone.
signal host_lost
var lost := false
var _notice: EngineStoppedNotice

func _host_lost(why: String = "") -> void:
	if lost or _stopping:
		return
	ready_ok = false
	lost = true
	last_error = "the game's backend stopped"
	push_error("Backend: the game engine stopped (%s); campaign and duel requests fail from now on" % why)
	for id in _waiting.keys():
		_reply.emit(int(id), {"id": id, "ok": false, "error": last_error})
	connected.emit()
	host_lost.emit()
	_notice = EngineStoppedNotice.new()
	_notice.detail = why
	_notice.chosen.connect(_on_notice)
	add_child(_notice)
	Pad.overlay = _notice
	Pad.lock()

## A: a fresh game process (it starts a new engine and opens the title); this one gives up its single-instance lock first
## so the new one can take it, then quits. B: quit.
func _on_notice(button: String) -> void:
	if button == "a":
		_release_instance()
		var after := OS.get_environment("YGO_PROBE_AFTER_RESTART")
		OS.set_environment("YGO_PROBE", after)
		var pid := OS.create_process(OS.get_executable_path(), OS.get_cmdline_args())
		print("Backend: restarting the game (new process %d)" % pid)
	else:
		print("Backend: quitting after the engine stopped")
	shutdown()
	get_tree().quit(0)

func _request(msg: Dictionary, refusable: bool = false) -> Variant:
	if _stopping or lost:
		return null
	if not ready_ok:
		await connected
		if _stopping or lost:
			return null
	_next += 1
	var id := _next
	msg["id"] = id
	_waiting[id] = {"at": Time.get_ticks_msec(), "what": "%s %s" % [msg.get("op"), msg.get("action", msg.get("method", ""))]}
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

## Probe only (duelfail:<methods>): each listed duel method fails once without reaching the engine.
var fail_methods: Array = []

func duel(method: String, args: Array = []) -> Variant:
	if method in fail_methods:
		fail_methods.erase(method)
		last_error = "probe: %s failed on purpose" % method
		return null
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

## Every asset but the card pictures, kept for the session (a bounded set), plus the textures made at runtime.
var _textures := {}
## Card scans, HD scans and composed randomized faces: loaded off the main thread, within a memory budget.
var cards := CardCache.new()

## A texture made at runtime (a tinted curse icon) served by texture() under its own path.
func register_texture(rel: String, tex: Texture2D) -> void:
	_textures[rel] = tex

func forget_texture(rel: String) -> void:
	_textures.erase(rel)

func has_texture(rel: String) -> bool:
	return _textures.has(rel)

## A card picture path (served by the card cache).
static func is_card_path(rel: String) -> bool:
	return rel.begins_with("assets/cards/") or rel.begins_with("handheld/assets/cards-hd/") or rel.begins_with("random-cards/")

## An asset's texture. A card picture comes from the card cache (CardCache: a placeholder until it is loaded). Any
## other asset is loaded here once, mipmapped, as a CanvasTexture with a plain linear filter: drawn exactly as before
## (no mip levels) whatever its canvas item's filter; PixelArt draws it through its "mip" twin, which uses them.
## Pack art and the logo carry the "logo" meta (PixelArt keeps their blocks small).
func texture(rel: String) -> Texture2D:
	if _textures.has(rel):
		return _textures[rel]
	if is_card_path(rel):
		return cards.get_texture(rel)
	var img := Image.load_from_file(asset(rel)) if FileAccess.file_exists(asset(rel)) else null
	var tex: Texture2D = null
	if img:
		img.generate_mipmaps()
		tex = twin(ImageTexture.create_from_image(img))
		if rel.begins_with("assets/packs/") or rel.contains("logo"):
			tex.set_meta("logo", true)
	_textures[rel] = tex
	return tex

## `tex` as drawn before mip levels existed (linear, level 0), with its mip-filtered twin in the "mip" meta.
static func twin(tex: Texture2D) -> Texture2D:
	var plain := CanvasTexture.new()
	plain.diffuse_texture = tex
	plain.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mip := CanvasTexture.new()
	mip.diffuse_texture = tex
	mip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	plain.set_meta("mip", mip)
	return plain

## Whether a card picture is loaded (requests it).
func texture_ready(rel: String) -> bool:
	return cards.is_ready(rel) if is_card_path(rel) else true

## The card cache's size: [pictures kept, bytes].
func card_cache() -> Array:
	return cards.stats()

## Clean shutdown: stopping the host closes its pipes, which ends the two reader threads; they are joined before the
## engine frees them (a thread destroyed while blocked in a read crashed the game on exit).
func _exit_tree() -> void:
	shutdown(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		shutdown()

## Quitting: a campaign command on its way (a save being written) gets its reply first, up to `ms`; the reply itself is
## dropped (the waiting coroutine gets "the game is closing" with the rest).
func _await_campaign(ms: int) -> void:
	var deadline := Time.get_ticks_msec() + ms
	var open := _waiting.keys().filter(func(id): return str(_waiting[id].what).begins_with("campaign"))
	while not open.is_empty() and ready_ok and Time.get_ticks_msec() < deadline:
		_peer.poll()
		if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		var n := _peer.get_available_bytes()
		if n <= 0:
			OS.delay_msec(10)
			continue
		var got: Array = _peer.get_data(n)
		_buffer += (got[1] as PackedByteArray).get_string_from_utf8()
		var lines := _buffer.split("\n")
		_buffer = lines[lines.size() - 1]
		for i in lines.size() - 1:
			var msg = JSON.parse_string(lines[i])
			if msg is Dictionary:
				open.erase(int(msg.get("id", 0)))

## `release`: every request still waiting for the host gets a null reply now (before the screens are freed), so no
## coroutine is left pending at exit; later requests return null at once.
func shutdown(release: bool = true) -> void:
	if _stopping:
		return
	_stopping = true
	_release_instance()
	_await_campaign(3000)
	if release:
		for id in _waiting.keys():
			_reply.emit(int(id), {"id": id, "ok": false, "error": "the game is closing"})
		_waiting.clear()
		connected.emit()
		# Screens with coroutines still waiting (the duel's loop and cues) let them run out now, while they exist.
		get_tree().call_group("drain_on_close", "drain")
	cards.drain()
	ready_ok = false
	# Closing the socket is the host's signal to stop: its campaign process finishes the command it holds and exits
	# (the host kills it after 3 s), then the host exits; it is forced only if it lingers past that.
	if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_peer.disconnect_from_host()
	var deadline := Time.get_ticks_msec() + 4000
	while _pid > 0 and OS.is_process_running(_pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(20)
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	for t in [_out_thread, _err_thread]:
		if t and t.is_started():
			t.wait_to_finish()
