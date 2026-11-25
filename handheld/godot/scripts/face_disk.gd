class_name FaceDisk
extends RefCounted
## The disk cache of composed randomized card pictures (RandomCardFace): <saves>/random-faces/<id>-<hash>.jpg, the hash
## of the composer's VERSION and the card's data, so a picture of other data or from an older composer is never reused.
## It lives under the saves root (YGO_SAVES), which every game and probe run has its own. A file is written under a
## temporary name, checked (written, not empty) and renamed into place, so a crash never leaves a truncated picture
## under a real name; one that still fails to read is deleted and made again (RandomCardFace.disk_failed). prune()
## keeps only the current run's pictures and at most MAX_BYTES.

## Bump when the composed picture changes (layout, size, fonts): older files are then not reused.
const VERSION := 2
const MAX_BYTES := 256 * 1024 * 1024

## Probe fault hooks (set on the main thread; a job copies them): saves fail / are written broken.
static var fault_save := false
static var fault_corrupt := false

static func dir() -> String:
	return Backend.saves_dir().path_join("random-faces")

static func file(id: int, sig: String) -> String:
	return "%s/%d-%s.jpg" % [dir(), id, ("v%d|%s" % [VERSION, sig]).md5_text().substr(0, 12)]

## A finished picture, written and readable by size (not empty).
static func valid(path: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_size(path) > 0

static func remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

## A save job for the worker: {img, file, fail, corrupt, ok}.
static func job(img: Image, path: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dir())
	return {"img": img, "file": path, "fail": fault_save, "corrupt": fault_corrupt, "ok": false}

## Worker thread: written as JPEG under a temporary name, checked, renamed into place; then RGBA with mip levels for the
## upload. `ok` only when the file is in place.
static func save(j: Dictionary) -> void:
	var img: Image = j.img
	img.convert(Image.FORMAT_RGB8)
	var tmp: String = j.file + ".tmp"
	var err := ERR_CANT_CREATE if j.fail else img.save_jpg(tmp, 0.92)
	if err == OK and FileAccess.get_size(tmp) > 0 and DirAccess.rename_absolute(tmp, j.file) == OK:
		j.ok = true
		if j.corrupt:
			var f := FileAccess.open(j.file, FileAccess.WRITE)
			if f:
				f.store_string("not a jpeg")
				f.close()
	else:
		remove(tmp)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()

## Keeps only the files named in `keep` (file names), then the newest up to MAX_BYTES.
static func prune(keep: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(dir()):
		return
	var files: Array = []
	for name in DirAccess.get_files_at(dir()):
		var path := dir().path_join(name)
		if name.ends_with(".tmp"):
			# A save in progress writes here; only an abandoned one (a minute old) goes.
			if Time.get_unix_time_from_system() - FileAccess.get_modified_time(path) > 60:
				DirAccess.remove_absolute(path)
		elif not keep.has(name):
			DirAccess.remove_absolute(path)
		else:
			files.append([FileAccess.get_modified_time(path), FileAccess.get_size(path), path])
	files.sort_custom(func(a, b): return a[0] > b[0])
	var total := 0
	for f in files:
		total += int(f[1])
		if total > MAX_BYTES:
			DirAccess.remove_absolute(f[2])
