class_name InstanceLock
extends RefCounted
## The single-instance lock: a folder "instance.lock" in the saves root holding "pid". Creating a folder is atomic, so of
## two starts in the same instant exactly one wins. A lock is held while its process is alive and runs this game's
## executable (asked from the system: Godot itself only sees its own child processes); when that cannot be asked, the
## owner's heartbeat decides (it rewrites "pid" every few seconds; older than STALE_S seconds is stale). A stale lock is
## taken over at once: renamed to a name unique to this start (only one start's rename can succeed), checked to still be
## the lock that was judged stale, removed, and the folder created again; only the start whose make_dir succeeds runs.
## claim() returns 0 when this process owns the lock, else the running game's process id.
const STALE_S := 15
const HEARTBEAT_MS := 3000
## The lock folder this process holds ("" when none).
var folder := ""
var _heartbeat_at := 0

func claim(root: String) -> int:
	DirAccess.make_dir_recursive_absolute(root)
	var dir := root.path_join("instance.lock")
	var pid_file := dir.path_join("pid")
	for attempt in 80:
		if DirAccess.make_dir_absolute(dir) == OK:
			folder = dir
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

func tick() -> void:
	if folder != "" and Time.get_ticks_msec() >= _heartbeat_at:
		_beat()

func _beat() -> void:
	_heartbeat_at = Time.get_ticks_msec() + HEARTBEAT_MS
	var f := FileAccess.open(folder.path_join("pid"), FileAccess.WRITE)
	if f:
		f.store_string(str(OS.get_process_id()))
		f.close()

func release() -> void:
	if folder == "":
		return
	if int(FileAccess.get_file_as_string(folder.path_join("pid")).strip_edges()) == OS.get_process_id():
		DirAccess.remove_absolute(folder.path_join("pid"))
		DirAccess.remove_absolute(folder)
	folder = ""

## Brings the running game's window to the front (Windows; best effort, the shell may refuse it).
static func focus_process(pid: int) -> void:
	if OS.get_name() != "Windows":
		return
	OS.create_process("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command",
		"(New-Object -ComObject WScript.Shell).AppActivate(%d) | Out-Null" % pid])
